package models

import (
	"encoding/json"
	"fmt"
	"time"

	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
)

// PoOrderBook is a purchase-order row attached to one OrderBook (via
// OrderBookID — the "order no"): the buyer's PO details (PO number,
// destination, PCD/ship dates, PO sheet + sales contract uploads) plus a
// colour x size x qty booking matrix. Registered as a generic model (see
// controllers/registry.go), so it gets GET/POST/PUT/PATCH/DELETE for free
// via BaseController — same convention as OrderBook.
//
// BuyerName is deliberately NOT client-writable, same convention as
// OrderBook.BuyerName (models/orderbook.go) — a caller only supplies
// BuyerID, and BeforeCreate/BeforeUpdate below always overwrite BuyerName
// with the current name from the buyers table.
type PoOrderBook struct {
	BaseModel

	// OrderBookID is the "order no" this PO belongs to — a foreign key
	// onto orderbook.id (models.OrderBook), not enforced by a DB
	// constraint (same convention as OrderBook.BuyerID), just indexed.
	OrderBookID uint `json:"orderBookId" gorm:"index" validate:"required,gt=0"`

	BuyerID uint `json:"buyerId" gorm:"index" validate:"required,gt=0"`
	// BuyerName is looked up from the buyers table in BeforeCreate/
	// BeforeUpdate below — validate:"-" since it's never taken from the
	// request body.
	BuyerName string `json:"buyerName" gorm:"index" validate:"-"`

	PoNumber    string `json:"poNumber" gorm:"index" validate:"required,max=150"`
	Destination string `json:"destination" validate:"omitempty,max=150"`
	Pcd         string `json:"pcd" validate:"omitempty,isodate"`
	ShipDate    string `json:"shipDate" validate:"omitempty,isodate"`

	// PoSheet/SalesContract are hosted URLs from the generic upload
	// endpoint (fileuploader.UploadFileToFirebase) — any of its allowed
	// file types (pdf, doc/docx, xlsx/xlsm, images, txt), not restricted
	// to images. Same "frontend uploads first, then saves the URL"
	// convention as Buyer.Documents.
	PoSheet             string `json:"poSheet" validate:"omitempty,max=500"`
	SalesContractNumber string `json:"salesContractNumber" validate:"omitempty,max=150"`
	SalesContract       string `json:"salesContract" validate:"omitempty,max=500"`

	// Matrix is the colour x size x qty booking grid for this PO — a
	// jsonb array of {colour, size, qty, orderQty} entries, e.g.
	// [{"colour":"Red","size":"M","qty":120,"orderQty":360}]. Struct tags
	// can't validate jsonb contents, so it's tagged validate:"-" and
	// checked manually in Validate() (see PoOrderBookMatrixEntry below).
	Matrix datatypes.JSON `json:"matrix" gorm:"type:jsonb" validate:"-"`

	// PoFob is this PO's own negotiated price per piece — each PO of an
	// order can carry a different FOB from the style-level OrderBook.Fob.
	PoFob float64 `json:"poFob" gorm:"column:po_fob;type:numeric;default:0" validate:"gte=0"`
	// PoQty is the PO's quantity, worked out from Matrix (each colour row's
	// OrderQty counted once — PoMatrixOrderQty). PoValue = PoQty × PoFob.
	// Both are server-computed on every save (read-only).
	PoQty   int     `json:"poQty" gorm:"column:po_qty;default:0" validate:"-"`
	PoValue float64 `json:"poValue" gorm:"column:po_value;type:numeric;default:0" validate:"-"`

	// Status is the PO's approval state (PoStatus* in po_status.go).
	// Read-only: only the workflow endpoints move it
	// (controllers/po_workflow_controller.go). A new PO starts as Draft.
	Status string `json:"status" gorm:"column:status;size:50;index;default:'2910_po_draft'" validate:"-"`

	// Submitted*/Approved*/Rejected* record each decision's actor and time
	// (read-only, stamped by the workflow endpoints). Approved* is set when
	// the PO first becomes Approved — by Audit, or together with its cost
	// sheet — and again when an approved edit request or cancellation is
	// applied.
	SubmittedByID   uint       `json:"submittedById" gorm:"column:submitted_by_id" validate:"-"`
	SubmittedByName string     `json:"submittedByName" gorm:"column:submitted_by_name" validate:"-"`
	SubmittedAt     *time.Time `json:"submittedAt" gorm:"column:submitted_at" validate:"-"`
	// AuditApproved* is Audit's approval of a pending PO, which sends it on
	// to the CEO; Approved* is then the CEO's final approval.
	AuditApprovedByID   uint       `json:"auditApprovedById" gorm:"column:audit_approved_by_id" validate:"-"`
	AuditApprovedByName string     `json:"auditApprovedByName" gorm:"column:audit_approved_by_name" validate:"-"`
	AuditApprovedAt     *time.Time `json:"auditApprovedAt" gorm:"column:audit_approved_at" validate:"-"`
	ApprovedByID        uint       `json:"approvedById" gorm:"column:approved_by_id" validate:"-"`
	ApprovedByName      string     `json:"approvedByName" gorm:"column:approved_by_name" validate:"-"`
	ApprovedAt          *time.Time `json:"approvedAt" gorm:"column:approved_at" validate:"-"`
	RejectedByName      string     `json:"rejectedByName" gorm:"column:rejected_by_name" validate:"-"`
	RejectedAt          *time.Time `json:"rejectedAt" gorm:"column:rejected_at" validate:"-"`
	DecisionComment     string     `json:"decisionComment" gorm:"column:decision_comment" validate:"-"`

	// SupersedesPoID/SupersededByPoID link the two records of an approved
	// PO number change: the change creates a new PO and marks the old one
	// Superseded (never deleted, kept for audit). Read-only.
	SupersedesPoID   *uint `json:"supersedesPoId" gorm:"column:supersedes_po_id;index" validate:"-"`
	SupersededByPoID *uint `json:"supersededByPoId" gorm:"column:superseded_by_po_id" validate:"-"`

	// Source file of an AI Extract: the uploaded PO file (a hosted URL from
	// the generic upload endpoint) and its original name, kept for good
	// so a wrong order can be traced back to the document it was read
	// from. AiFields lists the JSON field names whose values came from the
	// extraction rather than being typed in.
	SourceFileName string         `json:"sourceFileName" gorm:"column:source_file_name" validate:"omitempty,max=300"`
	SourceFileURL  string         `json:"sourceFileUrl" gorm:"column:source_file_url" validate:"omitempty,max=500"`
	AiFields       datatypes.JSON `json:"aiFields" gorm:"column:ai_fields;type:jsonb" validate:"-"`
	// UploadedBy*/UploadedAt: who uploaded SourceFileURL and when — stamped
	// by the server from the writer's identity the first time a source
	// file is saved (read-only, never taken from the request body).
	UploadedByID   uint       `json:"uploadedById" gorm:"column:uploaded_by_id" validate:"-"`
	UploadedByName string     `json:"uploadedByName" gorm:"column:uploaded_by_name" validate:"-"`
	UploadedAt     *time.Time `json:"uploadedAt" gorm:"column:uploaded_at" validate:"-"`

	// AttachmentHistory keeps every replaced PO sheet / sales contract —
	// a JSON array of PoAttachmentVersion, append-only (read-only) — so an
	// old file stays viewable after a new one replaces it.
	AttachmentHistory datatypes.JSON `json:"attachmentHistory" gorm:"column:attachment_history;type:jsonb" validate:"-"`
}

// PoAttachmentVersion is one replaced file in PoOrderBook.AttachmentHistory.
type PoAttachmentVersion struct {
	Field          string    `json:"field"` // "poSheet" or "salesContract"
	URL            string    `json:"url"`
	ReplacedAt     time.Time `json:"replacedAt"`
	ReplacedByName string    `json:"replacedByName"`
}

// ReadOnlyFields: everything the server computes or the workflow stamps.
func (o *PoOrderBook) ReadOnlyFields() []string {
	return []string{
		"poQty", "poValue", "status",
		"submittedById", "submittedByName", "submittedAt",
		"approvedById", "approvedByName", "approvedAt",
		"rejectedByName", "rejectedAt", "decisionComment",
		"supersedesPoId", "supersededByPoId",
		"uploadedById", "uploadedByName", "uploadedAt",
		"attachmentHistory",
	}
}

// SetDefaults (create only): a new PO starts as a Draft.
func (o *PoOrderBook) SetDefaults() {
	if o.Status == "" {
		o.Status = PoStatusDraft
	}
}

// computeDerived normalises the PO number and works out PoQty/PoValue.
func (o *PoOrderBook) computeDerived() {
	o.PoNumber = NormalizePoNumber(o.PoNumber)
	o.PoQty = PoMatrixOrderQty(o.Matrix)
	o.PoValue = PoValueFor(o.PoQty, o.PoFob)
}

// stampWriter fills the modified-by name from the request's actor, and the
// uploader of a newly saved source file.
func (o *PoOrderBook) stampWriter(tx *gorm.DB, creating bool) {
	var info *dbmodel.WriteInfo
	if tx != nil && tx.Statement != nil && tx.Statement.Context != nil {
		info = dbmodel.WriteInfoFrom(tx.Statement.Context)
	}
	id, name, role := o.OUId, o.OUName, ""
	if info != nil && info.ActorUserID != 0 {
		id, name, role = info.ActorUserID, info.ActorName, info.ActorRole
	}
	if name != "" {
		if creating {
			o.CreatedByName = name
			if role != "" {
				o.CreatedByRole = role
			}
		}
		o.UpdatedByName = name
		if role != "" {
			o.UpdatedByRole = role
		}
	}
	if o.SourceFileURL != "" && o.UploadedByID == 0 && o.UploadedAt == nil {
		now := time.Now()
		o.UploadedByID, o.UploadedByName, o.UploadedAt = id, name, &now
	}
}

// PoOrderBookMatrixEntry is one row of PoOrderBook.Matrix: how many units
// of a given colour/size combination are booked on this PO, plus that
// colour row's own total Order Qty (OrderQty — entered once per colour
// row on the frontend, not derived by summing Qty across its sizes, so
// it's carried on every size entry of that same colour row rather than
// computed here).
//
// Size is "" on an order booked with "Add size later"
// (OrderBook.SizeLater): one entry per colour with Qty = OrderQty, so
// everything that sums Qty (the Capacity Board) still counts the pieces.
//
// Item tells apart two colour rows of the same colour on one PO — e.g. a
// buyer PO with two item codes/styles both in "PINK", read by Auto
// Extract (internal/poextract). It is the PO sheet's item code (or the
// row's serial number), and empty on every row entered by hand, so for
// those a colour row is still identified by its colour alone. Use RowKey
// to group entries into colour rows.
type PoOrderBookMatrixEntry struct {
	Colour   string `json:"colour" validate:"required"`
	Item     string `json:"item,omitempty" validate:"omitempty,max=100"`
	Size     string `json:"size"`
	Qty      int    `json:"qty" validate:"gte=0"`
	OrderQty int    `json:"orderQty" validate:"gte=0"`
}

// RowKey identifies the colour row an entry belongs to: its colour plus
// Item. A colour row's OrderQty is repeated on each of its size entries,
// so totals count it once per RowKey — two "PINK" rows with different
// items are two rows, and both count.
func (e PoOrderBookMatrixEntry) RowKey() string { return e.Colour + "\x00" + e.Item }

func (PoOrderBook) TableName() string { return "po_orderbook" }

// verifyOrderBookExists checks that OrderBookID references an existing,
// non-deleted OrderBook row, using tx so it participates in whatever
// transaction GORM is already running the hook inside. Fails the save with
// a validation error if it doesn't — same convention as applyBuyer
// below, which does the equivalent check for BuyerID.
func (o *PoOrderBook) verifyOrderBookExists(tx *gorm.DB) error {
	if o.OrderBookID == 0 {
		return nil
	}
	var count int64
	if err := tx.Model(&OrderBook{}).Where("id = ?", o.OrderBookID).Count(&count).Error; err != nil {
		return err
	}
	if count == 0 {
		return &ValidationErrors{Errors: []FieldValidationError{{
			Field:   "orderBookId",
			Tag:     "exists",
			Message: "order book not found",
		}}}
	}
	return nil
}

// applyBuyer loads BuyerName from the buyers table for the current BuyerID,
// using tx so it participates in whatever transaction GORM is already
// running the hook inside. Fails the save with a validation error if BuyerID
// doesn't reference an existing buyer.
//
// A PO's buyer is its order's buyer (#1850): on create and on every update,
// a BuyerID other than the order's is refused (422 order_buyer). The order's
// buyer was checked as selectable when the order was booked, and a change of
// the order's buyer is carried to its POs (OrderBook.applyBuyer), so the PO
// needs no selectable check of its own. Adding a PO (or the copy an approved
// PO number change makes) therefore still works after that buyer becomes
// Inactive.
func (o *PoOrderBook) applyBuyer(tx *gorm.DB, creating bool) error {
	if o.BuyerID == 0 {
		return nil
	}
	if o.OrderBookID != 0 {
		orderBuyer, found, err := storedBuyerID(tx, OrderBook{}.TableName(), o.OrderBookID)
		if err != nil {
			return err
		}
		if found && orderBuyer != o.BuyerID {
			name, _ := lookupBuyerName(tx, orderBuyer)
			return &ValidationErrors{Errors: []FieldValidationError{{
				Field: "buyerId", Tag: PoOrderBuyerTag,
				Message: fmt.Sprintf("a PO's buyer is its order's buyer (%s, id %d)", name, orderBuyer),
			}}}
		}
	}
	name, err := lookupBuyerName(tx, o.BuyerID)
	if err != nil {
		return err
	}
	o.BuyerName = name
	return nil
}

func (o *PoOrderBook) Validate() error {
	structErr := validateStruct(o)
	matrixErr := validatePoOrderBookMatrix(o.Matrix)
	err := mergeValidationErrors(structErr, matrixErr, o.validateDates())
	if len(o.AiFields) > 0 && string(o.AiFields) != "null" {
		var names []string
		if json.Unmarshal(o.AiFields, &names) != nil {
			err = mergeValidationErrors(err, &ValidationErrors{Errors: []FieldValidationError{{
				Field: "aiFields", Tag: "json_array", Message: "aiFields must be a JSON array of field names",
			}}})
		}
	}
	return err
}

func (o *PoOrderBook) validateDates() error {
	var fieldErrs []FieldValidationError
	var pcd, shipDate time.Time

	if o.Pcd != "" {
		parsed, err := time.Parse("2006-01-02", o.Pcd)
		if err != nil {
			fieldErrs = append(fieldErrs, FieldValidationError{
				Field: "pcd", Tag: "isodate", Message: "PCD must be a valid date in YYYY-MM-DD format",
			})
		} else {
			pcd = parsed
		}
	}
	if o.ShipDate != "" {
		parsed, err := time.Parse("2006-01-02", o.ShipDate)
		if err != nil {
			fieldErrs = append(fieldErrs, FieldValidationError{
				Field: "shipDate", Tag: "isodate", Message: "Ship Date must be a valid date in YYYY-MM-DD format",
			})
		} else {
			shipDate = parsed
		}
	}
	if !pcd.IsZero() && !shipDate.IsZero() && pcd.After(shipDate) {
		fieldErrs = append(fieldErrs, FieldValidationError{
			Field: "pcd", Tag: "ltefield", Message: "PCD date cannot be after the ship date",
		})
	}
	if len(fieldErrs) == 0 {
		return nil
	}
	return &ValidationErrors{Errors: fieldErrs}
}

// ValidatePoMatrix checks a proposed matrix the way a save would — for an
// edit request, whose matrix isn't saved onto the PO until it's approved.
func ValidatePoMatrix(raw datatypes.JSON) error { return validatePoOrderBookMatrix(raw) }

// validatePoOrderBookMatrix checks that Matrix, when present, decodes as
// a JSON array of PoOrderBookMatrixEntry and that every entry passes its
// own struct tags — same per-element-decode-then-validateStruct approach
// as OrderBreak.SizeBreakdown (models/order_break.go).
func validatePoOrderBookMatrix(raw datatypes.JSON) error {
	if len(raw) == 0 {
		return nil
	}
	var entries []PoOrderBookMatrixEntry
	if err := json.Unmarshal(raw, &entries); err != nil {
		return &ValidationErrors{Errors: []FieldValidationError{{
			Field:   "matrix",
			Tag:     "json_array",
			Message: "matrix must be a JSON array of {colour, size, qty} entries",
		}}}
	}

	var fieldErrs []FieldValidationError
	for i, entry := range entries {
		if err := validateStruct(entry); err != nil {
			if ve, ok := AsValidationErrors(err); ok {
				for _, fe := range ve.Errors {
					fieldErrs = append(fieldErrs, FieldValidationError{
						Field:   fmt.Sprintf("matrix[%d].%s", i, fe.Field),
						Tag:     fe.Tag,
						Message: fe.Message,
					})
				}
				continue
			}
			return err
		}
	}
	if len(fieldErrs) > 0 {
		return &ValidationErrors{Errors: fieldErrs}
	}
	return nil
}

func (o *PoOrderBook) BeforeCreate(tx *gorm.DB) error {
	o.SetDefaults()
	o.computeDerived()
	o.stampWriter(tx, true)
	if err := o.verifyOrderBookExists(tx); err != nil {
		return err
	}
	if err := o.applyBuyer(tx, true); err != nil {
		return err
	}
	return o.Validate()
}

func (o *PoOrderBook) BeforeUpdate(tx *gorm.DB) error {
	o.computeDerived()
	o.stampWriter(tx, false)
	if err := o.verifyOrderBookExists(tx); err != nil {
		return err
	}
	if err := o.applyBuyer(tx, false); err != nil {
		return err
	}
	return o.Validate()
}
