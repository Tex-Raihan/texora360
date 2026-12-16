package sourcing

import (
	"errors"
	"fmt"
	"math"
	"sort"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// quotation.go is what follows a closed bidding event (models.BidQuotation):
// checking how Sourcing splits each line between suppliers, "Re-Launch
// Bidding", and the Complete Bid / Approved Quotation lists.

// qtyTolerance is how far a line's awarded quantities may be from its
// required qty and still add up (rounding in the app's input).
const qtyTolerance = 0.001

// ErrInvalidAwards is wrapped by every award problem ValidateAwards finds.
var ErrInvalidAwards = errors.New("invalid awards")

// ErrRelaunch: the event can't be re-launched — it isn't a closed event,
// it was re-launched already, or its quotation is with Audit / the CEO or
// approved.
var ErrRelaunch = errors.New("only a closed bid whose quotation is not approved can be re-launched")

// AwardInput gives Qty of line ItemID to supplier SupplierID at
// ApprovedPrice. OfferID is the offer it is based on (optional; it must be
// that supplier's offer for the line or for the whole event).
type AwardInput struct {
	ItemID        uint    `json:"itemId"`
	SupplierID    uint    `json:"supplierId"`
	OfferID       *uint   `json:"offerId"`
	Qty           float64 `json:"qty"`
	ApprovedPrice float64 `json:"approvedPrice"`
}

func awardError(format string, args ...any) error {
	return fmt.Errorf("%w: %s", ErrInvalidAwards, fmt.Sprintf(format, args...))
}

// ValidateAwards checks awards against the event's lines and offers, and
// answers each award's supplier name:
//   - every award is for one of the lines, with a quantity and a price
//     above zero (zero quantity is allowed for a zero-quantity price approval),
//     and at most one award per supplier per line;
//   - its supplier has an offer for that line or for the whole event (and
//     OfferID, when given, is one of those offers);
//   - a line's awards add up to no more than its required qty — exactly
//     its qty when complete (a submit), and every line has awards then.
//
// A draft (complete false) may leave lines, or part of them, unawarded.
func ValidateAwards(lines []EventLine, offers []models.BiddingOffer, awards []AwardInput, complete bool) (map[uint]string, error) {
	lineQty := map[uint]float64{}
	usn := map[uint]string{}
	for _, l := range lines {
		lineQty[l.ItemID] = l.Qty
		usn[l.ItemID] = l.Usn
	}
	type key struct{ item, supplier uint }
	// offerFor[{item, supplier}] are the offers that let the supplier be
	// awarded the line; item 0 holds whole-event offers.
	offerFor := map[key][]uint{}
	names := map[uint]string{}
	for _, o := range offers {
		item := uint(0)
		if o.ItemID != nil {
			item = *o.ItemID
		}
		offerFor[key{item, o.SupplierID}] = append(offerFor[key{item, o.SupplierID}], o.ID)
		names[o.SupplierID] = o.SupplierName
	}

	awarded := map[uint]float64{}
	seen := map[key]bool{}
	for _, a := range awards {
		if _, ok := lineQty[a.ItemID]; !ok {
			return nil, awardError("item %d is not a line of this bid", a.ItemID)
		}
		if a.Qty < 0 || (a.Qty == 0 && lineQty[a.ItemID] != 0) || a.ApprovedPrice <= 0 {
			return nil, awardError("%s: quantity and approved price must be above zero", usn[a.ItemID])
		}
		k := key{a.ItemID, a.SupplierID}
		if seen[k] {
			return nil, awardError("%s is given to the same supplier twice", usn[a.ItemID])
		}
		seen[k] = true
		valid := append(append([]uint{}, offerFor[k]...), offerFor[key{0, a.SupplierID}]...)
		if len(valid) == 0 {
			return nil, awardError("%s: supplier %d has no offer for it", usn[a.ItemID], a.SupplierID)
		}
		if a.OfferID != nil && !containsID(valid, *a.OfferID) {
			return nil, awardError("%s: offer %d is not this supplier's offer for it", usn[a.ItemID], *a.OfferID)
		}
		awarded[a.ItemID] += a.Qty
	}
	for _, l := range lines {
		got := awarded[l.ItemID]
		if got > l.Qty+qtyTolerance {
			return nil, awardError("%s: %s awarded, more than its required %s", l.Usn, trimNum(got), trimNum(l.Qty))
		}
		if complete && math.Abs(got-l.Qty) > qtyTolerance {
			return nil, awardError("%s: %s of its required %s awarded; the suppliers' quantities must add up to it", l.Usn, trimNum(got), trimNum(l.Qty))
		}
	}
	return names, nil
}

func containsID(ids []uint, id uint) bool {
	for _, v := range ids {
		if v == id {
			return true
		}
	}
	return false
}

// trimNum prints a quantity without trailing zeros.
func trimNum(v float64) string {
	return strings.TrimRight(strings.TrimRight(fmt.Sprintf("%.4f", v), "0"), ".")
}

// Relaunch re-bids closed event old: the same event goes back to draft, inside
// the caller's transaction. Its bidding id (code), lines, groups, target price,
// currency, bidding days and every supplier — offers, their price history and
// invites — stay exactly as they are; only the closed round is cleared (its
// window and its quotation, which is dropped with its awards, so the event can
// close and be quoted again). comment is the CEO's re-bid note, kept on the
// event (CeoComment) for good: a later re-bid with no note leaves the existing
// one as it is, and only a new note replaces it. The caller then launches or
// schedules it.
func Relaunch(tx *gorm.DB, old *models.BiddingEvent, comment string) error {
	if old.Status != models.BiddingStatusClosed || old.RelaunchedEventID != nil {
		return ErrRelaunch
	}
	var q models.BidQuotation
	err := tx.Where("bidding_event_id = ?", old.ID).First(&q).Error
	// A quotation still with Audit or the CEO may be re-bid (the CEO's "Re-Bid");
	// an approved one may not.
	if err == nil && !q.Editable() && q.Status != models.BidQuotationStatusAuditReview &&
		q.Status != models.BidQuotationStatusCeoReview {
		return ErrRelaunch
	}
	if err != nil && !errors.Is(err, gorm.ErrRecordNotFound) {
		return err
	}
	if err == nil {
		// The quotation was drawn from the closed round: it goes (soft-deleted,
		// so a new one can be started), with the awards under it.
		if err := tx.Where("bid_quotation_id = ?", q.ID).Delete(&models.BidQuotationAward{}).Error; err != nil {
			return err
		}
		if err := tx.Delete(&q).Error; err != nil {
			return err
		}
	}

	changes := map[string]any{
		"status": models.BiddingStatusDraft, "start_at": nil, "end_at": nil,
		"launched_at": nil, "paused_at": nil, "ending_reminder_at": nil, "delivery_date": "", "version": gorm.Expr("version + 1"),
	}
	if comment != "" {
		changes["ceo_comment"] = comment
		old.CeoComment = comment
	}
	if err := tx.Model(&models.BiddingEvent{}).Where("id = ?", old.ID).UpdateColumns(changes).Error; err != nil {
		return err
	}
	if err := UpdateEventItemSourcingStatus(tx, old.ID, models.BiddingStatusDraft); err != nil {
		return err
	}
	// Its next launch takes the buyer documents then in force.
	if err := ClearBidDocuments(tx, old); err != nil {
		return err
	}
	old.Status = models.BiddingStatusDraft
	old.StartAt, old.EndAt, old.LaunchedAt, old.PausedAt = nil, nil, nil, nil
	old.EndingReminderAt = nil
	old.Version++
	return nil
}

// ---- The lists ---------------------------------------------------------

// QuotationListKind picks a list.
type QuotationListKind int

const (
	// CompleteBids: closed, not re-launched events whose quotation isn't
	// approved (none yet, draft, sent back, with Audit or the CEO).
	CompleteBids QuotationListKind = iota
	// ApprovedQuotations: approved quotations.
	ApprovedQuotations
)

// QuotationFilter narrows a list; zero values mean any.
type QuotationFilter struct {
	// Category is a line category, by code (fabric, trim, ...) or by its
	// cost sheet label (Fabric, Stitching Trims, ...).
	Category string
	Buyer    string
	Style    string
	// Search matches the bid or quotation code, who launched it, anything
	// on its lines (USN, item name, description, category, CS number,
	// buyer, style, factory) or an approved supplier's name.
	Search string
	// TabSearch is a second search, ANDed with Search: the Procurement
	// Dashboard's tab-table box, which narrows only the tabs.
	TabSearch string
	// Factory keeps bids holding a line of that factory.
	Factory string
	// Dates keeps bids completed on a selected day (the Approved list: or
	// approved on one); nil: any.
	Dates *DateSelection
}

// QuotationRow is one row of either list.
type QuotationRow struct {
	EventID     uint   `json:"eventId"`
	EventCode   string `json:"eventCode"`
	QuotationID *uint  `json:"quotationId"`
	// QuotationNo is the quotation's code, or the event's before one exists.
	QuotationNo string `json:"quotationNo"`
	// Item / Category: the lines' common item name and category label, or
	// "N items" / "Mixed" when they differ.
	Item     string `json:"item"`
	Category string `json:"category"`
	// Buyer / Style: the lines' cost sheets' buyers and styles, each once,
	// comma-separated.
	Buyer            string     `json:"buyer"`
	Style            string     `json:"style"`
	Source           string     `json:"source"`
	LineCount        int        `json:"lineCount"`
	BidCompleteDate  *time.Time `json:"bidCompleteDate"`
	SourceSubmitDate *time.Time `json:"sourceSubmitDate"`
	// EventAttend is how many suppliers bid.
	EventAttend int `json:"eventAttend"`
	// GroupLabel is what the bid is for: its one group's code or its one
	// USN, or how many of them. LaunchedByName is who launched it and
	// InviteCount how many suppliers it invited; all three live on the
	// bidding event, and are sent here so a list needs no read per row.
	GroupLabel     string `json:"groupLabel"`
	LaunchedByName string `json:"launchedByName"`
	InviteCount    int    `json:"inviteCount"`
	Status         string `json:"status"`
	StatusLabel    string `json:"statusLabel"`
	Currency       string `json:"currency"`

	// The Approved Quotation List's columns (zero on the Complete Bid List):
	// ApprovedPrice is the awards' quantity-weighted average price, and
	// CsPrice the lines' budget value ÷ their qty.
	ApprovedDate *time.Time `json:"approvedDate"`
	CsPrice      float64    `json:"csPrice"`
	// CsValue is the lines' budget value in total, ApprovedByName who gave
	// the final (CEO) approval.
	CsValue           float64  `json:"csValue"`
	ApprovedByName    string   `json:"approvedByName"`
	ApprovedPrice     float64  `json:"approvedPrice"`
	ApprovedValue     float64  `json:"approvedValue"`
	ApprovedSuppliers []string `json:"approvedSuppliers"`
}

// FilterOption is one choice in a list's filter dropdown.
type FilterOption struct {
	Value string `json:"value"`
	Label string `json:"label"`
}

// QuotationFilters are the dropdowns' choices: every value in the list,
// before its filters.
type QuotationFilters struct {
	Categories []FilterOption `json:"categories"`
	Buyers     []string       `json:"buyers"`
	Styles     []string       `json:"styles"`
}

// QuotationList is one page of a list.
type QuotationList struct {
	Items      []QuotationRow   `json:"items"`
	Page       int              `json:"page"`
	PageSize   int              `json:"pageSize"`
	TotalCount int64            `json:"totalCount"`
	Filters    QuotationFilters `json:"filters"`
}

// SectionLabel is a line category as the Cost Details page names it.
func SectionLabel(category string) string {
	if label, ok := categoryLabels[categoryKey(category)]; ok {
		return label
	}
	return strings.TrimSpace(category)
}

// listEvents is kind's events, before filters, as a query over
// bidding_events e LEFT JOIN bid_quotations q.
func listEvents(db *gorm.DB, kind QuotationListKind) *gorm.DB {
	q := db.Table("bidding_events AS e").
		Joins("LEFT JOIN bid_quotations AS q ON q.bidding_event_id = e.id AND q.deleted_at IS NULL").
		Where("e.deleted_at IS NULL AND e.status = ?", models.BiddingStatusClosed)
	if kind == ApprovedQuotations {
		return q.Where("q.status = ?", models.BidQuotationStatusApproved)
	}
	return q.Where("e.relaunched_event_id IS NULL AND (q.id IS NULL OR q.status <> ?)", models.BidQuotationStatusApproved)
}

// eventLineSQL is the lines of event e with their items and cost sheets.
const eventLineSQL = `SELECT 1 FROM bidding_event_items AS b
	JOIN items AS i ON i.id = b.item_id
	JOIN cost_sheets AS cs ON cs.id = i.cost_sheet_id
	WHERE b.bidding_event_id = e.id AND b.deleted_at IS NULL`

// eventSearchTextSQL is eventLineSQL with the order book joined and a
// match on every text column a quotation list shows for a line (one
// placeholder each).
const eventSearchTextSQL = `SELECT 1 FROM bidding_event_items AS b
	JOIN items AS i ON i.id = b.item_id
	JOIN cost_sheets AS cs ON cs.id = i.cost_sheet_id
	LEFT JOIN orderbook AS ob ON ob.id = cs.order_book_id
	LEFT JOIN item_groups AS g ON g.id = b.item_group_id AND g.deleted_at IS NULL
	WHERE b.bidding_event_id = e.id AND b.deleted_at IS NULL
	AND (LOWER(i.usn) LIKE ? OR LOWER(i.item_name) LIKE ? OR LOWER(i.description) LIKE ?
		OR LOWER(i.category) LIKE ? OR LOWER(cs.order_no) LIKE ? OR LOWER(cs.buyer) LIKE ?
		OR LOWER(COALESCE(cs.style, '')) LIKE ? OR LOWER(COALESCE(ob.factory, '')) LIKE ?
		OR LOWER(COALESCE(g.code, '')) LIKE ? OR LOWER(COALESCE(g.supplier_name, '')) LIKE ?
		OR ` + lineSourceSQL + `)`

// quotationSearch narrows a quotation list query (events e, quotations q)
// to what either list shows as text: the bid's code, its quotation's code,
// who launched it, who approved it (the Approved list's Approve By),
// anything on its lines (USN, item name, description, category, CS number,
// buyer, style, factory, group code, source and nominated supplier) or an
// approved supplier's name. The figures (values, prices, counts, dates)
// are not matched: they are computed and formatted on the way out. An
// empty search leaves q as it is.
func quotationSearch(q *gorm.DB, search string) *gorm.DB {
	s := strings.ToLower(strings.TrimSpace(search))
	if s == "" {
		return q
	}
	like := "%" + s + "%"
	return q.Where(`(LOWER(e.code) LIKE ? OR LOWER(COALESCE(q.code, '')) LIKE ?
		OR LOWER(COALESCE(e.created_by_name, '')) LIKE ?
		OR LOWER(COALESCE(q.ceo_by_name, '')) LIKE ?
		OR EXISTS (`+eventSearchTextSQL+`)
		OR EXISTS (SELECT 1 FROM bid_quotation_awards AS aw
			WHERE aw.bid_quotation_id = q.id AND aw.deleted_at IS NULL
			AND LOWER(COALESCE(aw.supplier_name, '')) LIKE ?))`,
		like, like, like, like, // the bid and its quotation
		like, like, like, like, like, like, like, like, like, like, like, like, like, // its lines (eventSearchTextSQL)
		like) // an approved supplier
}

// ListQuotations answers one page of kind's list, newest first (by bid
// completion for the Complete Bid List, by approval for the Approved one).
func ListQuotations(db *gorm.DB, kind QuotationListKind, f QuotationFilter, page, pageSize int) (QuotationList, error) {
	out := QuotationList{Items: []QuotationRow{}, Page: page, PageSize: pageSize}
	filters, err := listFilters(db, kind)
	if err != nil {
		return out, err
	}
	out.Filters = filters

	q := listEvents(db, kind)
	if c := strings.TrimSpace(f.Category); c != "" {
		q = q.Where("EXISTS ("+eventLineSQL+" AND LOWER(i.category) = ?)", categoryKey(c))
	}
	if b := strings.ToLower(strings.TrimSpace(f.Buyer)); b != "" {
		q = q.Where("EXISTS ("+eventLineSQL+" AND LOWER(TRIM(cs.buyer)) = ?)", b)
	}
	if s := strings.ToLower(strings.TrimSpace(f.Style)); s != "" {
		q = q.Where("EXISTS ("+eventLineSQL+" AND LOWER(TRIM(cs.style)) = ?)", s)
	}
	q = EventFactory(q, "e.id", f.Factory)
	if kind == ApprovedQuotations {
		q = f.Dates.Apply(q, "q.approved_at", "e.end_at")
	} else {
		q = f.Dates.Apply(q, "e.end_at")
	}
	q = quotationSearch(q, f.Search)
	q = quotationSearch(q, f.TabSearch)
	if err := q.Count(&out.TotalCount).Error; err != nil {
		return out, err
	}
	order := "e.end_at DESC, e.id DESC"
	if kind == ApprovedQuotations {
		order = "q.approved_at DESC, q.id DESC"
	}
	var heads []struct {
		EventID         uint
		EventCode       string
		EndAt           *time.Time
		SubmittedAt     *time.Time
		Currency        string
		CreatedByName   string
		QuotationID     *uint
		QuotationCode   *string
		Status          *string
		SentBackByStage *string
		TargetPrice     *float64
		ApprovedAt      *time.Time
		CeoByName       *string
	}
	if err := q.Select(`e.id AS event_id, e.code AS event_code, e.end_at, e.currency,
			e.created_by_name,
			q.id AS quotation_id, q.code AS quotation_code, q.status, q.sent_back_by_stage,
			q.target_price, q.approved_at, q.ceo_by_name, q.submitted_at`).
		Order(order).Offset((page - 1) * pageSize).Limit(pageSize).Scan(&heads).Error; err != nil {
		return out, err
	}
	if len(heads) == 0 {
		return out, nil
	}

	ids := make([]uint, len(heads))
	var quotationIDs []uint
	for i, h := range heads {
		ids[i] = h.EventID
		if h.QuotationID != nil {
			quotationIDs = append(quotationIDs, *h.QuotationID)
		}
	}
	byEvent, err := EventLines(db, ids)
	if err != nil {
		return out, err
	}
	styles, err := sheetStyles(db, byEvent)
	if err != nil {
		return out, err
	}
	bidders, err := bidderCounts(db, ids)
	if err != nil {
		return out, err
	}
	invites, err := InviteCounts(db, ids)
	if err != nil {
		return out, err
	}
	awards := map[uint][]models.BidQuotationAward{}
	if kind == ApprovedQuotations && len(quotationIDs) > 0 {
		var rows []models.BidQuotationAward
		if err := db.Where("bid_quotation_id IN ?", quotationIDs).Order("id ASC").Find(&rows).Error; err != nil {
			return out, err
		}
		for _, a := range rows {
			awards[a.BidQuotationID] = append(awards[a.BidQuotationID], a)
		}
	}

	for _, h := range heads {
		lines := byEvent[h.EventID]
		row := QuotationRow{
			EventID: h.EventID, EventCode: h.EventCode, QuotationNo: h.EventCode,
			SourceSubmitDate: h.SubmittedAt, BidCompleteDate: h.EndAt, EventAttend: bidders[h.EventID], Currency: h.Currency,
			LineCount: len(lines), ApprovedSuppliers: []string{},
			Status:         models.BidQuotationStatusNone,
			GroupLabel:     LinesGroupLabel(lines),
			LaunchedByName: h.CreatedByName,
			InviteCount:    invites[h.EventID],
		}
		if h.QuotationID != nil {
			row.QuotationID = h.QuotationID
			if h.QuotationCode != nil && *h.QuotationCode != "" {
				row.QuotationNo = *h.QuotationCode
			}
			row.Status = deref(h.Status)
		}
		row.StatusLabel = models.BidQuotationStatusLabel(row.Status, deref(h.SentBackByStage), deref(h.TargetPrice))
		if kind == CompleteBids && row.EventAttend == 0 {
			row.StatusLabel = "Closed – No Bids"
		}
		describeLines(&row, lines, styles)
		if kind == ApprovedQuotations && h.QuotationID != nil {
			row.ApprovedDate = h.ApprovedAt
			row.ApprovedByName = deref(h.CeoByName)
			var budget, qty, value, awardedQty float64
			for _, l := range lines {
				budget += l.TotalValue
				qty += l.Qty
			}
			row.CsValue = budget
			if qty > 0 {
				row.CsPrice = budget / qty
			}
			seen := map[uint]bool{}
			for _, a := range awards[*h.QuotationID] {
				value += a.Value
				awardedQty += a.Qty
				if !seen[a.SupplierID] {
					seen[a.SupplierID] = true
					row.ApprovedSuppliers = append(row.ApprovedSuppliers, a.SupplierName)
				}
			}
			row.ApprovedValue = value
			if awardedQty > 0 {
				row.ApprovedPrice = value / awardedQty
			}
		}
		out.Items = append(out.Items, row)
	}
	return out, nil
}

// describeLines fills a row's item, category, buyer, style and source from
// its lines.
func describeLines(row *QuotationRow, lines []EventLine, styles map[uint]string) {
	names, categories, buyers, styleList := distinctList{}, distinctList{}, distinctList{}, distinctList{}
	nominated, other := false, false
	for _, l := range lines {
		names.add(l.ItemName)
		categories.add(SectionLabel(l.Category))
		buyers.add(l.Buyer)
		styleList.add(styles[l.CostSheetID])
		if l.Nominated {
			nominated = true
		} else {
			other = true
		}
	}
	switch {
	case len(names) == 1:
		row.Item = names[0]
	case len(names) > 1:
		row.Item = fmt.Sprintf("%d items", len(names))
	}
	switch {
	case len(categories) == 1:
		row.Category = categories[0]
	case len(categories) > 1:
		row.Category = "Mixed"
	}
	row.Buyer = strings.Join(buyers, ", ")
	row.Style = strings.Join(styleList, ", ")
	switch {
	case nominated && other:
		row.Source = "Mixed"
	case nominated:
		row.Source = "Nominated"
	case other:
		row.Source = "Non-Nominated"
	}
}

// distinctList keeps non-empty values once each, ignoring case, in order.
type distinctList []string

func (d *distinctList) add(v string) {
	v = strings.TrimSpace(v)
	if v == "" {
		return
	}
	for _, have := range *d {
		if strings.EqualFold(have, v) {
			return
		}
	}
	*d = append(*d, v)
}

// sheetStyles is each cost sheet's style, for the sheets of byEvent's lines.
func sheetStyles(db *gorm.DB, byEvent map[uint][]EventLine) (map[uint]string, error) {
	idSet := map[uint]bool{}
	for _, lines := range byEvent {
		for _, l := range lines {
			idSet[l.CostSheetID] = true
		}
	}
	out := map[uint]string{}
	if len(idSet) == 0 {
		return out, nil
	}
	ids := make([]uint, 0, len(idSet))
	for id := range idSet {
		ids = append(ids, id)
	}
	var rows []struct {
		ID    uint
		Style string
	}
	if err := db.Table("cost_sheets").Select("id, COALESCE(style, '') AS style").
		Where("id IN ?", ids).Scan(&rows).Error; err != nil {
		return nil, err
	}
	for _, r := range rows {
		out[r.ID] = r.Style
	}
	return out, nil
}

// bidderCounts is how many suppliers bid on each of eventIDs.
func bidderCounts(db *gorm.DB, eventIDs []uint) (map[uint]int, error) {
	var rows []struct {
		BiddingEventID uint
		N              int
	}
	if err := db.Model(&models.BiddingOffer{}).
		Select("bidding_event_id, COUNT(DISTINCT supplier_id) AS n").
		Where("bidding_event_id IN ?", eventIDs).Group("bidding_event_id").Scan(&rows).Error; err != nil {
		return nil, err
	}
	out := make(map[uint]int, len(rows))
	for _, r := range rows {
		out[r.BiddingEventID] = r.N
	}
	return out, nil
}

// listFilters is the dropdowns' choices for kind's whole list.
func listFilters(db *gorm.DB, kind QuotationListKind) (QuotationFilters, error) {
	out := QuotationFilters{Categories: []FilterOption{}, Buyers: []string{}, Styles: []string{}}
	var rows []struct {
		Category string
		Buyer    string
		Style    string
	}
	if err := db.Table("bidding_event_items AS b").
		Select("DISTINCT i.category, COALESCE(cs.buyer, '') AS buyer, COALESCE(cs.style, '') AS style").
		Joins("JOIN items AS i ON i.id = b.item_id").
		Joins("JOIN cost_sheets AS cs ON cs.id = i.cost_sheet_id").
		Where("b.deleted_at IS NULL AND b.bidding_event_id IN (?)", listEvents(db, kind).Select("e.id")).
		Scan(&rows).Error; err != nil {
		return out, err
	}
	categories, buyers, styles := distinctList{}, distinctList{}, distinctList{}
	seenCategory := map[string]bool{}
	for _, r := range rows {
		if code := categoryKey(r.Category); code != "" && !seenCategory[code] {
			seenCategory[code] = true
			categories = append(categories, code)
		}
		buyers.add(r.Buyer)
		styles.add(r.Style)
	}
	sort.Strings(categories)
	for _, c := range categories {
		out.Categories = append(out.Categories, FilterOption{Value: c, Label: SectionLabel(c)})
	}
	sort.Strings(buyers)
	sort.Strings(styles)
	out.Buyers, out.Styles = append(out.Buyers, buyers...), append(out.Styles, styles...)
	return out, nil
}
