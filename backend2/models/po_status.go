package models

import (
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"sort"
	"strings"

	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// PO approval flow (Order Book): every PO carries its own status, separate
// from its order's (OrderBook.Status). Codes follow the numbered-status
// convention (texora360/lib/model/status/statusmap.dart); the 29xx range
// is the PO's own.
//
//	Draft ──submit──▶ Pending Approval ──Audit──▶ Pending CEO ──CEO──▶ Approved
//	                         │                         │
//	                         └──Audit rejects──▶ Rejected ◀──CEO rejects──┘
//	Rejected ──edit──▶ Draft
//	Approved ──edit request──▶ Edit Requested ──Audit──▶ Approved
//	                                            ├─▶ Superseded (PO number change: a new PO replaces it)
//	                                            └─▶ Cancelled  (cancellation approved)
//	Draft ──merchant cancels──▶ Cancelled
//
// When a PO starts: one saved with its order (no cost sheet yet) is
// Approved with the order; one added once the order has a cost sheet goes
// straight to Pending Approval for Audit, then on to the CEO; one on an
// order still saved as a draft stays Draft until the order is added
// (controllers.settlePoOnSave). A PO's qty counts towards its cost sheet and
// the Capacity Board only once it is Approved — i.e. after the CEO's
// approval (PoCountsSQL).
const (
	PoStatusDraft           = "2910_po_draft"
	PoStatusPendingApproval = "2920_po_pending_approval"
	PoStatusPendingCeo      = "2925_po_pending_ceo"
	PoStatusApproved        = "2930_po_approved"
	PoStatusRejected        = "2940_po_rejected"
	PoStatusEditRequested   = "2950_po_edit_requested"
	PoStatusSuperseded      = "2960_po_superseded"
	PoStatusCancelled       = "2970_po_cancelled"
)

// PO change request statuses (PoChangeRequest.Status).
const (
	PoChangeRequestPending  = "2980_po_cr_pending"
	PoChangeRequestApproved = "2981_po_cr_approved"
	PoChangeRequestRejected = "2982_po_cr_rejected"
)

// PoStatusTransitions is every legal PO status move. The workflow
// endpoints (controllers/po_workflow_controller.go) are the only writers of
// PoOrderBook.Status, and each checks its move against this table.
var PoStatusTransitions = map[string][]string{
	PoStatusDraft:           {PoStatusPendingApproval, PoStatusCancelled, PoStatusApproved},
	PoStatusPendingApproval: {PoStatusPendingCeo, PoStatusRejected},
	PoStatusPendingCeo:      {PoStatusApproved, PoStatusRejected},
	PoStatusRejected:        {PoStatusDraft, PoStatusPendingApproval},
	PoStatusApproved:        {PoStatusEditRequested},
	PoStatusEditRequested:   {PoStatusApproved, PoStatusSuperseded, PoStatusCancelled},
	PoStatusSuperseded:      {},
	PoStatusCancelled:       {},
}

// CanPoTransition reports whether a PO may move from one status to another.
// An empty from is a row stored before the flow existed, read as Approved.
func CanPoTransition(from, to string) bool {
	from = NormalizePoStatus(from)
	for _, s := range PoStatusTransitions[from] {
		if s == to {
			return true
		}
	}
	return false
}

// NormalizePoStatus reads a row with no status (stored before the flow
// existed, and not backfilled) as Approved: it was already live data.
func NormalizePoStatus(s string) string {
	if s == "" {
		return PoStatusApproved
	}
	return s
}

// poReleasedStatuses free a PO number up for reuse: a PO in one of them no
// longer holds its (buyer, PO number).
var poReleasedStatuses = []string{PoStatusRejected, PoStatusCancelled, PoStatusSuperseded}

// IsPoNumberReleased reports whether a PO in status s no longer blocks
// another PO from taking its number.
func IsPoNumberReleased(s string) bool {
	for _, r := range poReleasedStatuses {
		if s == r {
			return true
		}
	}
	return false
}

// PoStatusLabel is the human wording of a PO status, for messages.
func PoStatusLabel(s string) string {
	switch NormalizePoStatus(s) {
	case PoStatusDraft:
		return "Draft"
	case PoStatusPendingApproval:
		return "Pending Approval"
	case PoStatusPendingCeo:
		return "Pending CEO Approval"
	case PoStatusApproved:
		return "Approved"
	case PoStatusRejected:
		return "Rejected"
	case PoStatusEditRequested:
		return "Edit Requested"
	case PoStatusSuperseded:
		return "Superseded"
	case PoStatusCancelled:
		return "Cancelled"
	}
	return s
}

// Fields an Approved / Edit Requested PO may still change directly: the
// logistics fields and the attachments. They don't move cost sheet
// material qty or capacity, so they apply at once with an audit-log entry.
// Every other business field (PO number, qty matrix, PO FOB, buyer, order)
// changes only through an approved edit request.
var poAutoApplyFields = map[string]bool{
	"destination": true, "pcd": true, "shipDate": true,
	"poSheet": true, "salesContract": true, "salesContractNumber": true,
}

// IsPoAutoApplyField reports whether an approved PO may change the JSON
// field name directly.
func IsPoAutoApplyField(field string) bool { return poAutoApplyFields[field] }

// PoMatrixOrderQty is one PO's quantity: its matrix's OrderQty with each
// colour row counted once (a colour row's OrderQty is repeated on each of
// its size entries, not split across them — see PoOrderBookMatrixEntry).
func PoMatrixOrderQty(matrix datatypes.JSON) int {
	var entries []PoOrderBookMatrixEntry
	if len(matrix) == 0 || json.Unmarshal(matrix, &entries) != nil {
		return 0
	}
	seen := map[string]bool{}
	total := 0
	for _, e := range entries {
		if seen[e.RowKey()] {
			continue
		}
		seen[e.RowKey()] = true
		total += e.OrderQty
	}
	return total
}

// PoValueFor is PO value = PO qty × PO FOB, to the cent.
func PoValueFor(qty int, fob float64) float64 {
	return math.Round(float64(qty)*fob*100) / 100
}

// SamePoMatrix reports whether two matrices hold the same entries,
// regardless of entry order or how the JSON was spelled (jsonb reorders
// keys, and the form rebuilds entries in its own size order).
func SamePoMatrix(a, b datatypes.JSON) bool {
	ea, okA := decodePoMatrix(a)
	eb, okB := decodePoMatrix(b)
	if !okA || !okB {
		return string(a) == string(b)
	}
	if len(ea) != len(eb) {
		return false
	}
	key := func(e PoOrderBookMatrixEntry) string { return e.Colour + "\x00" + e.Item + "\x00" + e.Size }
	sort.Slice(ea, func(i, j int) bool { return key(ea[i]) < key(ea[j]) })
	sort.Slice(eb, func(i, j int) bool { return key(eb[i]) < key(eb[j]) })
	for i := range ea {
		if ea[i] != eb[i] {
			return false
		}
	}
	return true
}

func decodePoMatrix(raw datatypes.JSON) ([]PoOrderBookMatrixEntry, bool) {
	if len(raw) == 0 || string(raw) == "null" {
		return nil, true
	}
	var out []PoOrderBookMatrixEntry
	if err := json.Unmarshal(raw, &out); err != nil {
		return nil, false
	}
	return out, true
}

// NormalizePoNumber is how a PO number is stored: trimmed, inner runs of
// whitespace collapsed to one space.
func NormalizePoNumber(s string) string { return strings.Join(strings.Fields(s), " ") }

// DuplicatePoError is a save refused because another live PO of the same
// buyer already holds the PO number. It names that PO and who created it,
// so a merchant can find the owner when several merchants share a buyer.
// controllers.writeServiceError answers it with 409 duplicate_po and the
// existing PO under "details".
type DuplicatePoError struct {
	Existing DuplicatePoInfo
}

// DuplicatePoInfo describes the PO that already holds a number.
type DuplicatePoInfo struct {
	PoID          uint   `json:"poId"`
	PoNumber      string `json:"poNumber"`
	OrderBookID   uint   `json:"orderBookId"`
	OrderNo       string `json:"orderNo"`
	StyleNum      string `json:"styleNum"`
	BuyerID       uint   `json:"buyerId"`
	BuyerName     string `json:"buyerName"`
	Status        string `json:"status"`
	CreatedByName string `json:"createdByName"`
}

func (e *DuplicatePoError) Error() string {
	x := e.Existing
	where := x.OrderNo
	if where == "" {
		where = fmt.Sprintf("order #%d", x.OrderBookID)
	}
	if x.StyleNum != "" {
		where += " (style " + x.StyleNum + ")"
	}
	who := x.CreatedByName
	if who == "" {
		who = "another user"
	}
	return fmt.Sprintf("PO %q already exists for buyer %s on %s, created by %s (status: %s)",
		x.PoNumber, x.BuyerName, where, who, PoStatusLabel(x.Status))
}

// AsDuplicatePoError reports whether err is (or wraps) a DuplicatePoError.
func AsDuplicatePoError(err error) (*DuplicatePoError, bool) {
	var d *DuplicatePoError
	if errors.As(err, &d) {
		return d, true
	}
	return nil, false
}

// FindDuplicatePo returns the live PO, other than any of excludeIDs, that
// already holds poNumber for buyerID — compared trimmed and
// case-insensitively — or nil. A PO that is Rejected, Cancelled or
// Superseded doesn't hold its number any more. The search ignores the
// caller's row scope on purpose: a PO entered by another merchant on the
// same buyer is exactly the clash this exists to catch.
func FindDuplicatePo(db *gorm.DB, buyerID uint, poNumber string, excludeIDs ...uint) (*DuplicatePoInfo, error) {
	num := strings.ToLower(NormalizePoNumber(poNumber))
	if buyerID == 0 || num == "" {
		return nil, nil
	}
	var rows []PoOrderBook
	q := db.Session(&gorm.Session{NewDB: true}).Model(&PoOrderBook{}).
		Where("buyer_id = ? AND LOWER(TRIM(po_number)) = ?", buyerID, num).
		Where("COALESCE(status, '') NOT IN ?", poReleasedStatuses)
	for _, id := range excludeIDs {
		if id != 0 {
			q = q.Where("id <> ?", id)
		}
	}
	if err := q.Order("id").Limit(1).Find(&rows).Error; err != nil {
		return nil, err
	}
	if len(rows) == 0 {
		return nil, nil
	}
	po := rows[0]
	info := &DuplicatePoInfo{
		PoID: po.ID, PoNumber: po.PoNumber, OrderBookID: po.OrderBookID,
		BuyerID: po.BuyerID, BuyerName: po.BuyerName,
		Status: NormalizePoStatus(po.Status), CreatedByName: firstNonBlank(po.CreatedByName, po.OUName),
	}
	var ob struct {
		OrderNo  string
		StyleNum string
	}
	if err := db.Session(&gorm.Session{NewDB: true}).Table("orderbook").
		Select("order_no, style_num").Where("id = ?", po.OrderBookID).Take(&ob).Error; err == nil {
		info.OrderNo, info.StyleNum = ob.OrderNo, ob.StyleNum
	}
	return info, nil
}

// CheckDuplicatePo is FindDuplicatePo as an error: a *DuplicatePoError when
// the number is taken, nil when it's free.
func CheckDuplicatePo(db *gorm.DB, buyerID uint, poNumber string, excludeIDs ...uint) error {
	info, err := FindDuplicatePo(db, buyerID, poNumber, excludeIDs...)
	if err != nil {
		return err
	}
	if info != nil {
		return &DuplicatePoError{Existing: *info}
	}
	return nil
}

func firstNonBlank(vals ...string) string {
	for _, v := range vals {
		if strings.TrimSpace(v) != "" {
			return v
		}
	}
	return ""
}

// PoLockedError is a direct edit refused because of the PO's status: a PO
// awaiting approval can't change at all, a finished one (Superseded,
// Cancelled) never again, and an approved one only in its logistics and
// attachment fields — anything else goes through an edit request.
// controllers.writeServiceError answers it with 409 po_locked.
type PoLockedError struct {
	Status string
	Fields []string
	// AiExtracted: the refused field is a PO number read by Auto Extract.
	AiExtracted bool
}

func (e *PoLockedError) Error() string {
	if e.AiExtracted {
		return "the PO number was read from the PO file by Auto Extract and can't be edited — delete this PO and add it manually to use a different number"
	}
	switch NormalizePoStatus(e.Status) {
	case PoStatusApproved, PoStatusEditRequested:
		return fmt.Sprintf("PO is %s: %s can only change through an edit request (ship date, PCD, destination and attachments can be edited directly)",
			PoStatusLabel(e.Status), strings.Join(e.Fields, ", "))
	default:
		return fmt.Sprintf("PO is %s and can't be edited", PoStatusLabel(e.Status))
	}
}

// AsPoLockedError reports whether err is (or wraps) a PoLockedError.
func AsPoLockedError(err error) (*PoLockedError, bool) {
	var l *PoLockedError
	if errors.As(err, &l) {
		return l, true
	}
	return nil, false
}

// CheckPoEditable decides whether a direct (PUT/PATCH) edit from before to
// after may stand, by before's status. See PoLockedError.
func CheckPoEditable(before, after *PoOrderBook) error {
	status := NormalizePoStatus(before.Status)
	switch status {
	case PoStatusDraft, PoStatusRejected:
		return nil
	case PoStatusApproved, PoStatusEditRequested:
		var locked []string
		if before.OrderBookID != after.OrderBookID {
			locked = append(locked, "order")
		}
		if before.BuyerID != after.BuyerID {
			locked = append(locked, "buyer")
		}
		if NormalizePoNumber(before.PoNumber) != NormalizePoNumber(after.PoNumber) {
			locked = append(locked, "PO number")
		}
		if before.PoFob != after.PoFob {
			locked = append(locked, "PO FOB")
		}
		if !SamePoMatrix(before.Matrix, after.Matrix) {
			locked = append(locked, "PO qty")
		}
		if len(locked) > 0 {
			return &PoLockedError{Status: status, Fields: locked}
		}
		return nil
	default:
		if PoBusinessFieldsChanged(before, after) {
			return &PoLockedError{Status: status}
		}
		return nil
	}
}

// PoBusinessFieldsChanged reports whether any field a merchant fills in
// differs between before and after.
func PoBusinessFieldsChanged(before, after *PoOrderBook) bool {
	return before.OrderBookID != after.OrderBookID ||
		before.BuyerID != after.BuyerID ||
		NormalizePoNumber(before.PoNumber) != NormalizePoNumber(after.PoNumber) ||
		before.PoFob != after.PoFob ||
		!SamePoMatrix(before.Matrix, after.Matrix) ||
		before.Destination != after.Destination ||
		before.Pcd != after.Pcd ||
		before.ShipDate != after.ShipDate ||
		before.PoSheet != after.PoSheet ||
		before.SalesContract != after.SalesContract ||
		before.SalesContractNumber != after.SalesContractNumber
}

// PoAiFieldPoNumber is the AiFields entry saying the PO number was read
// from the buyer's PO file by Auto Extract.
const PoAiFieldPoNumber = "poNumber"

// PoHasAiField reports whether a PO's AiFields lists field.
func PoHasAiField(raw datatypes.JSON, field string) bool {
	var names []string
	if len(raw) == 0 || json.Unmarshal(raw, &names) != nil {
		return false
	}
	for _, n := range names {
		if n == field {
			return true
		}
	}
	return false
}

// PoWithoutAiField returns raw (a JSON array of field names) without field.
func PoWithoutAiField(raw datatypes.JSON, field string) datatypes.JSON {
	var names []string
	if len(raw) == 0 || json.Unmarshal(raw, &names) != nil {
		return raw
	}
	kept := make([]string, 0, len(names))
	for _, n := range names {
		if n != field {
			kept = append(kept, n)
		}
	}
	out, err := json.Marshal(kept)
	if err != nil {
		return raw
	}
	return datatypes.JSON(out)
}

// CheckAiPoNumberKept refuses a direct edit that changes a PO number read
// by Auto Extract, or drops its Auto Extract marker: such a number stays as
// the buyer's PO file says, so the saved PO always matches its source
// document. (A PO number typed in by hand stays editable; a genuine number
// change on an approved PO goes through an edit request instead.)
func CheckAiPoNumberKept(before, after *PoOrderBook) error {
	if !PoHasAiField(before.AiFields, PoAiFieldPoNumber) {
		return nil
	}
	if NormalizePoNumber(before.PoNumber) != NormalizePoNumber(after.PoNumber) ||
		!PoHasAiField(after.AiFields, PoAiFieldPoNumber) {
		return &PoLockedError{Status: PoStatusDraft, Fields: []string{"PO number"}, AiExtracted: true}
	}
	return nil
}

// OrderHasCostSheet reports whether a (live) cost sheet has been saved for
// the order. From then on a PO saved for it goes to Audit (Pending
// Approval) instead of being approved with the order.
func OrderHasCostSheet(db *gorm.DB, orderBookID uint) (bool, error) {
	var n int64
	err := db.Session(&gorm.Session{NewDB: true}).Model(&CostSheet{}).
		Where("order_book_id = ?", orderBookID).Count(&n).Error
	return n > 0, err
}

// PoCountsSQL is the SQL condition, on the po_orderbook row aliased alias,
// for whether a PO's qty counts towards its cost sheet's material
// requirement and the Capacity Board's confirmed bookings:
//
//   - Approved (and Edit Requested — its approved figures stay in force
//     until the request is decided) always counts;
//   - Draft (a PO of an order still saved as a draft) counts only while the
//     order has no approved cost sheet;
//   - Pending Approval and Pending CEO — a PO added once the order has a
//     cost sheet — count only once the CEO approves it;
//   - Rejected, Superseded and Cancelled never count.
func PoCountsSQL(alias string) string {
	a := alias + "."
	return "(COALESCE(" + a + "status, '') IN ('', '" + PoStatusApproved + "', '" + PoStatusEditRequested + "')" +
		" OR (" + a + "status = '" + PoStatusDraft + "'" +
		" AND NOT EXISTS (SELECT 1 FROM cost_sheets cs_gate WHERE cs_gate.order_book_id = " + a + "order_book_id" +
		" AND cs_gate.deleted_at IS NULL AND cs_gate.status IN ('" + CostSheetStatusCeoApproved + "', '" + CostSheetStatusApproved + "'))))"
}

// PoVisibleSQL is the SQL condition for whether a PO still belongs on an
// order's lists and roll-ups: everything but Superseded (replaced by a new
// PO) and Cancelled.
func PoVisibleSQL(alias string) string {
	a := alias + "."
	return "COALESCE(" + a + "status, '') NOT IN ('" + PoStatusSuperseded + "', '" + PoStatusCancelled + "')"
}
