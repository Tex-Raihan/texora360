package models

import (
	"fmt"
	"time"

	"gorm.io/gorm"
)

// revision_log_update_order.go is the third tab of the Cost Details page's
// "Add Revision Log" popup: "Update Order Information" (see
// texora360/lib/pages/dev/cost_sheet/cost_details_page.dart's
// _addRevisionOrderInfoFields).
//
// The other two tabs change an item — a saved line, or a new one — and so
// store as Items. This one changes the order itself, which has no line
// behind it: an FOB upcharge or deduction, or an SMV increase or decrease.
// It therefore gets a table of its own rather than another Item category,
// and a usn of its own, tagged OI<order number>- (Order Information).
//
// A row is raised, sent to Audit and settled in the same four statuses
// every other Revision Log row uses (RevisionStatus*, see
// CanTransitionRevision in models/item.go).

// RevisionLogUpdateOrder.ChangeType values — the popup's own select, which
// decides what the rest of the row means.
const (
	RevisionOrderFobUpcharge  = "fob_upcharge"
	RevisionOrderFobDeduction = "fob_deduction"
	RevisionOrderSmvIncrease  = "smv_increase"
	RevisionOrderSmvDecrease  = "smv_decrease"
)

// RevisionOrderMeasure* is what a change type moves: the order's FOB, or
// its SMV. The two behave differently enough that each has its own columns.
const (
	RevisionOrderMeasureFob = "fob"
	RevisionOrderMeasureSmv = "smv"
)

// RevisionOrderUsnPrefix tags this table's usns the way usnPrefix tags an
// Item's (see models/item.go) — OI44-7K3M9QXA on cost sheet G26-44.
const RevisionOrderUsnPrefix = "OI"

// RevisionLogUpdateOrder is one order-level change raised from the Revision
// Log.
//
// Which columns carry the change follows ChangeType:
//
//   - fob_upcharge / fob_deduction move money. CurrentFob is the order's
//     FOB when the row was raised and LatestFob the one asked for, so
//     Value = TotalQty × LatestFob is the new order value and DeltaValue =
//     (LatestFob − CurrentFob) × TotalQty is what the approver is being
//     asked to accept. The SMV columns stay 0. The evidence is the buyer's
//     email.
//   - smv_increase / smv_decrease move no money at all: an SMV change
//     changes production pcs per day, and through that CM efficiency (MC
//     Earning/Day, Required Days), not COGS or CM value. CurrentSmv and
//     LatestSmv carry it, the FOB columns, Value and DeltaValue all stay 0,
//     and the evidence is the IE sheet.
//
// An upcharge / increase may only be above what the order carries today
// and a deduction / decrease only below it — see Validate.
type RevisionLogUpdateOrder struct {
	BaseModel

	// CostSheetID is the sheet whose Revision Log raised the row, and its
	// order number is what the usn carries. OrderBookID is the order the
	// change is against, where the sheet is booked from one.
	CostSheetID uint `json:"costSheetId" gorm:"not null;index" validate:"required"`
	OrderBookID uint `json:"orderBookId" gorm:"index"`

	// Usn is server-generated on create: OI<order number>-<8 characters>.
	Usn string `json:"usn" gorm:"size:40;uniqueIndex"`

	// RevNo is the Revision Log number (R01, R02, …) of the Save that
	// raised the row. Every row of one Save shares it, and it is set once
	// on create and never changes.
	RevNo int `json:"revNo" gorm:"not null;default:0"`

	// ChangeType is the popup's select, one of RevisionOrder* above.
	ChangeType string `json:"changeType" gorm:"size:20;not null;index" validate:"required,oneof=fob_upcharge fob_deduction smv_increase smv_decrease"`

	// ItemName is derived from ChangeType, never sent by the client: the
	// type itself on an FOB row, "SMV Change" on an SMV one.
	ItemName string `json:"itemName" gorm:"size:60;not null"`

	// Image is the uploaded evidence behind the change, and is required:
	// the buyer's email for an FOB change, the IE sheet for an SMV one.
	Image string `json:"image" gorm:"type:text" validate:"required"`

	// Source and Reason are both typed in the popup. Source is how the
	// evidence is identified ("Email", "As per Garments", an address).
	Source string `json:"source" gorm:"size:150" validate:"max=150"`
	Reason string `json:"reason" gorm:"type:text" validate:"max=2000"`

	// TotalQty is the order quantity the change applies to.
	TotalQty float64 `json:"totalQty" gorm:"type:numeric(18,4);not null;default:0" validate:"gte=0"`

	CurrentFob float64 `json:"currentFob" gorm:"column:current_fob;type:numeric(18,4);not null;default:0" validate:"gte=0"`
	LatestFob  float64 `json:"latestFob" gorm:"column:latest_fob;type:numeric(18,4);not null;default:0" validate:"gte=0"`
	CurrentSmv float64 `json:"currentSmv" gorm:"column:current_smv;type:numeric(18,4);not null;default:0" validate:"gte=0"`
	LatestSmv  float64 `json:"latestSmv" gorm:"column:latest_smv;type:numeric(18,4);not null;default:0" validate:"gte=0"`

	// Value and DeltaValue are worked out from the columns above rather
	// than sent, and are 0 on an SMV row. They are stored rather than
	// recomputed on read so an approved row keeps the figures it was
	// approved on, whatever the order's FOB does afterwards.
	Value      float64 `json:"value" gorm:"type:numeric(18,4);not null;default:0"`
	DeltaValue float64 `json:"deltaValue" gorm:"column:delta_value;type:numeric(18,4);not null;default:0"`

	// Status is where the row has got to in its own two-stage flow, one
	// of RevisionOrderStatus* — created at 510, checked by Audit, then by
	// the CEO. Nothing it says counts towards the order until 610.
	Status string `json:"status" gorm:"size:40;not null;index" validate:"required,oneof=510_cs_rev_order_draft 511_cs_rev_order_audit 530_cs_rev_order_audit_snd_back 531_cs_rev_order_snd_merToAud 540_cs_rev_order_ceo 550_cs_rev_order_ceo_snd_back 551_cs_rev_order_snd_merToCeo 610_cs_rev_order_approved"`

	// Comment is why an approver sent the row back, kept on the row so
	// the merchant sees what to fix. Cleared on each resubmission.
	Comment string `json:"comment" gorm:"type:text" validate:"max=2000"`

	// The latest pass through each step: who, and when. SubmittedAt is
	// also what says the row has ever left the merchant's hands, which is
	// what makes it undeletable (see Deletable).
	SubmittedAt     *time.Time `json:"submittedAt"`
	SubmittedByName string     `json:"submittedByName"`
	AuditAt         *time.Time `json:"auditAt"`
	AuditByName     string     `json:"auditByName"`
	CeoAt           *time.Time `json:"ceoAt"`
	CeoByName       string     `json:"ceoByName"`
	ApprovedAt      *time.Time `json:"approvedAt" gorm:"index"`
}

func (RevisionLogUpdateOrder) TableName() string { return "revision_log_update_orders" }

// ImmutableFields: the sheet the row was raised on, and what kind of
// change it is — a row that changed type would be a different row, with
// different columns filled in.
func (r *RevisionLogUpdateOrder) ImmutableFields() []string {
	return []string{"costSheetId", "changeType", "revNo"}
}

// ReadOnlyFields: all server-derived — the usn (BeforeCreate), the item
// name and the two worked-out figures (Recalculate).
func (r *RevisionLogUpdateOrder) ReadOnlyFields() []string {
	return []string{
		"usn", "itemName", "value", "deltaValue",
		// The flow's own columns: moved only by the status endpoint, so a
		// row can never talk itself through its own approval.
		"status", "comment",
		"submittedAt", "submittedByName",
		"auditAt", "auditByName", "ceoAt", "ceoByName", "approvedAt",
	}
}

// Measure is what this row moves: RevisionOrderMeasureFob or
// RevisionOrderMeasureSmv.
func (r *RevisionLogUpdateOrder) Measure() string {
	switch r.ChangeType {
	case RevisionOrderFobUpcharge, RevisionOrderFobDeduction:
		return RevisionOrderMeasureFob
	default:
		return RevisionOrderMeasureSmv
	}
}

// IsFob reports whether this row moves the order's FOB rather than its SMV.
func (r *RevisionLogUpdateOrder) IsFob() bool {
	return r.Measure() == RevisionOrderMeasureFob
}

// upward reports whether the row may only be entered above what the order
// carries today: an upcharge or an increase.
func (r *RevisionLogUpdateOrder) upward() bool {
	return r.ChangeType == RevisionOrderFobUpcharge ||
		r.ChangeType == RevisionOrderSmvIncrease
}

// RevisionOrderItemName is what the popup shows in the row's "Item Name"
// cell: the change type itself on an FOB row, "SMV Change" on an SMV one —
// an SMV row is named the same whichever way it goes.
func RevisionOrderItemName(changeType string) string {
	switch changeType {
	case RevisionOrderFobUpcharge:
		return "FOB Upcharge"
	case RevisionOrderFobDeduction:
		return "FOB Deduction"
	case RevisionOrderSmvIncrease, RevisionOrderSmvDecrease:
		return "SMV Change"
	default:
		return ""
	}
}

// Recalculate fills in everything the row derives rather than is sent: the
// item name, and — on an FOB row — the new order value and the change
// against the current one. The columns the other measure owns are zeroed,
// so an SMV row can never carry a stale FOB figure, or the reverse.
func (r *RevisionLogUpdateOrder) Recalculate() {
	r.ItemName = RevisionOrderItemName(r.ChangeType)
	if r.IsFob() {
		r.CurrentSmv, r.LatestSmv = 0, 0
		r.Value = r.TotalQty * r.LatestFob
		r.DeltaValue = (r.LatestFob - r.CurrentFob) * r.TotalQty
		return
	}
	// An SMV change moves no money: price, value and delta stay empty.
	r.CurrentFob, r.LatestFob = 0, 0
	r.Value, r.DeltaValue = 0, 0
}

// Validate is the struct tags plus the one rule they cannot express: the
// figure asked for has to run the way the change type says. An upcharge
// below the current FOB — or a deduction above it — is a typo rather than
// a revision, and is rejected instead of stored for an approver to catch.
func (r *RevisionLogUpdateOrder) Validate() error {
	if err := validateStruct(r); err != nil {
		return err
	}
	current, latest, measure := r.CurrentSmv, r.LatestSmv, "SMV"
	if r.IsFob() {
		current, latest, measure = r.CurrentFob, r.LatestFob, "FOB"
	}
	if r.upward() && latest <= current {
		return fmt.Errorf("%s: latest %s (%v) must be above the current one (%v)",
			r.ChangeType, measure, latest, current)
	}
	if !r.upward() && latest >= current {
		return fmt.Errorf("%s: latest %s (%v) must be below the current one (%v)",
			r.ChangeType, measure, latest, current)
	}
	return nil
}

func (r *RevisionLogUpdateOrder) BeforeCreate(tx *gorm.DB) error {
	// New rows start visible; "deleting" one sets this false, the way the
	// other Revision Log rows are dropped.
	r.Visibility = true
	// Created with the merchant, and counts for nothing until it has
	// been through both checks.
	if r.Status == "" {
		r.Status = RevisionOrderStatusDraft
	}
	r.Recalculate()
	if r.Usn == "" {
		number, err := usnNumber(tx, r.CostSheetID)
		if err != nil {
			return err
		}
		r.Usn = fmt.Sprintf("%s%s-%s", RevisionOrderUsnPrefix, number, usnSuffix())
	}
	return r.Validate()
}

func (r *RevisionLogUpdateOrder) BeforeUpdate(_ *gorm.DB) error {
	r.Recalculate()
	return r.Validate()
}

// --- The flow -------------------------------------------------------------

// RevisionLogUpdateOrder.Status values. Unlike the item Revision Log,
// which Audit settles on its own (RevisionStatus*), an order-level change
// moves the order's own FOB or SMV, so it is checked twice: Audit first,
// then the CEO. The codes carry on from the cost sheet's own 100–400 flow
// and the item revision's 500s (see texora360/lib/model/status/
// statusmap.dart, which holds the same list).
//
//	510  created, with the merchant        — the only point it may be deleted
//	511  submitted, with Audit             — Audit check
//	530  Audit sent it back, with the merchant
//	531  merchant resubmitted, with Audit
//	540  Audit passed it on, with the CEO  — CEO check
//	550  the CEO sent it back, with the merchant
//	551  merchant resubmitted, with the CEO
//	610  the CEO approved it               — final
//
// A send-back returns the row to the merchant to edit and resubmit, and a
// resubmission goes back to the stage that sent it back rather than
// restarting the chain. Nothing the row says counts towards the order
// until it reaches 610.
const (
	RevisionOrderStatusDraft         = "510_cs_rev_order_draft"
	RevisionOrderStatusAudit         = "511_cs_rev_order_audit"
	RevisionOrderStatusAuditSentBack = "530_cs_rev_order_audit_snd_back"
	RevisionOrderStatusResendAudit   = "531_cs_rev_order_snd_merToAud"
	RevisionOrderStatusCeo           = "540_cs_rev_order_ceo"
	RevisionOrderStatusCeoSentBack   = "550_cs_rev_order_ceo_snd_back"
	RevisionOrderStatusResendCeo     = "551_cs_rev_order_snd_merToCeo"
	RevisionOrderStatusApproved      = "610_cs_rev_order_approved"
)

// RevisionOrderStatuses is every status, for the validate:"oneof" tag and
// for anything that needs to check one is real.
var RevisionOrderStatuses = []string{
	RevisionOrderStatusDraft,
	RevisionOrderStatusAudit,
	RevisionOrderStatusAuditSentBack,
	RevisionOrderStatusResendAudit,
	RevisionOrderStatusCeo,
	RevisionOrderStatusCeoSentBack,
	RevisionOrderStatusResendCeo,
	RevisionOrderStatusApproved,
}

// RevisionOrderTransitions is every move a row may make, by the status it
// is in. A status with no moves left is final.
var RevisionOrderTransitions = map[string][]string{
	// The merchant submits; before that the row is theirs alone.
	RevisionOrderStatusDraft: {RevisionOrderStatusAudit},
	// Audit passes it to the CEO, or sends it back.
	RevisionOrderStatusAudit: {
		RevisionOrderStatusCeo,
		RevisionOrderStatusAuditSentBack,
	},
	// Sent back by Audit: the merchant edits and resubmits to Audit.
	RevisionOrderStatusAuditSentBack: {RevisionOrderStatusResendAudit},
	RevisionOrderStatusResendAudit: {
		RevisionOrderStatusCeo,
		RevisionOrderStatusAuditSentBack,
	},
	// The CEO approves, or sends it back.
	RevisionOrderStatusCeo: {
		RevisionOrderStatusApproved,
		RevisionOrderStatusCeoSentBack,
	},
	// Sent back by the CEO: the merchant edits and resubmits to the CEO,
	// not back through Audit — the CEO raised the point, the CEO closes it.
	RevisionOrderStatusCeoSentBack: {RevisionOrderStatusResendCeo},
	RevisionOrderStatusResendCeo: {
		RevisionOrderStatusApproved,
		RevisionOrderStatusCeoSentBack,
	},
	RevisionOrderStatusApproved: {},
}

// CanTransitionRevisionOrder reports whether a row may move from one
// status to another. An empty "from" is read as a row still in draft, so a
// row stored before the flow existed can still be submitted.
func CanTransitionRevisionOrder(from, to string) bool {
	if from == to {
		return false
	}
	if from == "" {
		from = RevisionOrderStatusDraft
	}
	for _, allowed := range RevisionOrderTransitions[from] {
		if allowed == to {
			return true
		}
	}
	return false
}

// RevisionOrderStage is which approver a status is sitting with:
// RevisionOrderStageAudit, RevisionOrderStageCeo, or "" when the row is
// with the merchant or finished. It is what puts the row — and the sheet
// carrying it — on an approver's list.
const (
	RevisionOrderStageAudit = "audit"
	RevisionOrderStageCeo   = "ceo"
)

func RevisionOrderStageOf(status string) string {
	switch status {
	case RevisionOrderStatusAudit, RevisionOrderStatusResendAudit:
		return RevisionOrderStageAudit
	case RevisionOrderStatusCeo, RevisionOrderStatusResendCeo:
		return RevisionOrderStageCeo
	default:
		return ""
	}
}

// RevisionOrderWithAudit / RevisionOrderWithCeo are the statuses each
// approver's list goes by.
var (
	RevisionOrderWithAudit = []string{
		RevisionOrderStatusAudit, RevisionOrderStatusResendAudit,
	}
	RevisionOrderWithCeo = []string{
		RevisionOrderStatusCeo, RevisionOrderStatusResendCeo,
	}
)

// Stage is which approver this row is sitting with, or "".
func (r *RevisionLogUpdateOrder) Stage() string {
	return RevisionOrderStageOf(r.Status)
}

// Approved reports whether the change has been through both checks, which
// is the only point its figures count towards the order.
func (r *RevisionLogUpdateOrder) Approved() bool {
	return r.Status == RevisionOrderStatusApproved
}

// Deletable reports whether the row may still be removed. Submitting is
// one-way: once it has been sent for checking it stays on the record,
// whatever is decided — a sent-back row is edited and resubmitted, never
// dropped. Only a row the merchant has not submitted yet can go.
func (r *RevisionLogUpdateOrder) Deletable() bool {
	return r.Status == "" || r.Status == RevisionOrderStatusDraft
}

// Editable reports whether the merchant may still change the row's
// figures: before it is submitted, and again whenever an approver sends it
// back for exactly that.
func (r *RevisionLogUpdateOrder) Editable() bool {
	switch r.Status {
	case "", RevisionOrderStatusDraft,
		RevisionOrderStatusAuditSentBack, RevisionOrderStatusCeoSentBack:
		return true
	default:
		return false
	}
}
