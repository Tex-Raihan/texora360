package models

import (
	"fmt"
	"time"

	"gorm.io/gorm"
)

// bid_quotation.go is what happens to a bidding event once it closes: the
// Complete Bid List's quotation. Sourcing splits each USN line between one
// or more of the suppliers that bid on it (BidQuotationAward — a quantity
// and an approved price each), saves it as a draft and sends it for
// approval; Audit approves or sends it back, then the CEO approves or sends
// it back, optionally with a target price ("CEO set Target"). A send-back
// returns it to Sourcing, and a resubmission goes through Audit and the CEO
// again. Approved quotations are the Approved Quotation List. Each step is
// kept in BidQuotationStep, the approval timeline. See
// internal/sourcing/quotation.go and controllers/bid_quotation_controller.go.

// BidQuotation.Status values, in the cost sheet style (number_prefix_name).
const (
	BidQuotationStatusDraft       = "6310_bq_draft"
	BidQuotationStatusSentBack    = "6315_bq_sent_back"
	BidQuotationStatusAuditReview = "6320_bq_audit_review"
	BidQuotationStatusCeoReview   = "6330_bq_ceo_review"
	BidQuotationStatusApproved    = "6340_bq_approved"
)

// BidQuotationStatusNone is the status the lists show for a closed event
// with no quotation saved yet.
const BidQuotationStatusNone = "6300_bq_bid_completed"

// Approval stages, for BidQuotation.SentBackByStage and the steps.
const (
	BidQuotationStageAudit = "audit"
	BidQuotationStageCeo   = "ceo"
)

// BidQuotationStep.Action values.
const (
	BidQuotationActionSave          = "save"
	BidQuotationActionSubmit        = "submit"
	BidQuotationActionAuditApprove  = "audit_approve"
	BidQuotationActionAuditSendBack = "audit_send_back"
	BidQuotationActionCeoApprove    = "ceo_approve"
	BidQuotationActionCeoSendBack   = "ceo_send_back"
)

// BidQuotation is the quotation of one closed bidding event (at most one;
// the partial unique index). TargetPrice is the CEO's, set when sending it
// back. The submitted / audit / CEO fields record the latest pass through
// each step; BidQuotationStep keeps every one.
type BidQuotation struct {
	BaseModel
	BiddingEventID uint   `json:"biddingEventId" gorm:"not null;uniqueIndex:ux_bid_quotations_event,where:deleted_at IS NULL"`
	Code           string `json:"code" gorm:"size:20;index"`
	Status         string `json:"status" gorm:"size:40;not null;index" validate:"required,oneof=6310_bq_draft 6315_bq_sent_back 6320_bq_audit_review 6330_bq_ceo_review 6340_bq_approved"`
	Currency       string `json:"currency" gorm:"size:3"`

	TargetPrice     float64 `json:"targetPrice" gorm:"type:numeric(18,4);not null;default:0" validate:"gte=0"`
	SentBackByStage string  `json:"sentBackByStage" gorm:"size:10"`
	SentBackReason  string  `json:"sentBackReason" validate:"max=2000"`

	SubmittedAt     *time.Time `json:"submittedAt"`
	SubmittedByName string     `json:"submittedByName"`
	AuditAt         *time.Time `json:"auditAt"`
	AuditByName     string     `json:"auditByName"`
	CeoAt           *time.Time `json:"ceoAt"`
	CeoByName       string     `json:"ceoByName"`
	ApprovedAt      *time.Time `json:"approvedAt" gorm:"index"`
}

func (BidQuotation) TableName() string { return "bid_quotations" }

func (q *BidQuotation) Validate() error               { return validateStruct(q) }
func (q *BidQuotation) BeforeCreate(_ *gorm.DB) error { return q.Validate() }
func (q *BidQuotation) BeforeUpdate(_ *gorm.DB) error { return q.Validate() }

// Editable is whether Sourcing may still change the awards and submit:
// a draft, or one sent back.
func (q *BidQuotation) Editable() bool {
	return q.Status == BidQuotationStatusDraft || q.Status == BidQuotationStatusSentBack
}

// BidQuotationCode is a quotation's human code: PQ-<id, at least 4 digits>.
func BidQuotationCode(id uint) string { return fmt.Sprintf("PQ-%04d", id) }

// BidQuotationStatusLabel is how the lists name status. A quotation the
// CEO sent back with a target price is "CEO set Target".
func BidQuotationStatusLabel(status, sentBackByStage string, targetPrice float64) string {
	switch status {
	case BidQuotationStatusDraft:
		return "Draft"
	case BidQuotationStatusSentBack:
		if sentBackByStage == BidQuotationStageCeo {
			if targetPrice > 0 {
				return "CEO set Target"
			}
			return "Sent back by CEO"
		}
		return "Sent back by Audit"
	case BidQuotationStatusAuditReview:
		return "Wait for CAV Review"
	case BidQuotationStatusCeoReview:
		return "Wait for CEO approve"
	case BidQuotationStatusApproved:
		return "Approved"
	default:
		return "Bid Completed"
	}
}

// BidQuotationAward gives Qty of one USN line (ItemID) to one supplier at
// ApprovedPrice; Value is Qty × ApprovedPrice. A line may be split between
// several suppliers, at most one award per supplier per line. OfferID is
// the offer it was based on, when there was one.
type BidQuotationAward struct {
	BaseModel
	BidQuotationID uint    `json:"bidQuotationId" gorm:"not null;index"`
	ItemID         uint    `json:"itemId" gorm:"not null;index"`
	SupplierID     uint    `json:"supplierId" gorm:"not null;index"`
	SupplierName   string  `json:"supplierName" gorm:"size:150"`
	OfferID        *uint   `json:"offerId"`
	Qty            float64 `json:"qty" gorm:"type:numeric(18,4);not null" validate:"gte=0"`
	ApprovedPrice  float64 `json:"approvedPrice" gorm:"type:numeric(18,4);not null" validate:"gt=0"`
	Value          float64 `json:"value" gorm:"type:numeric(18,4);not null"`
}

func (BidQuotationAward) TableName() string { return "bid_quotation_awards" }

func (a *BidQuotationAward) Validate() error               { return validateStruct(a) }
func (a *BidQuotationAward) BeforeCreate(_ *gorm.DB) error { return a.Validate() }
func (a *BidQuotationAward) BeforeUpdate(_ *gorm.DB) error { return a.Validate() }

// BidQuotationStep is one step of a quotation's approval timeline.
type BidQuotationStep struct {
	BaseModel
	BidQuotationID uint      `json:"bidQuotationId" gorm:"not null;index"`
	Action         string    `json:"action" gorm:"size:30;not null"`
	FromStatus     string    `json:"fromStatus" gorm:"size:40"`
	ToStatus       string    `json:"toStatus" gorm:"size:40"`
	Comment        string    `json:"comment"`
	TargetPrice    float64   `json:"targetPrice" gorm:"type:numeric(18,4);not null;default:0"`
	ByName         string    `json:"byName"`
	ByRole         string    `json:"byRole"`
	At             time.Time `json:"at" gorm:"not null"`
}

func (BidQuotationStep) TableName() string { return "bid_quotation_steps" }
