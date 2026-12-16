package models

import (
	"time"

	"gorm.io/datatypes"
)

// PoChangeRequest is a merchant's request to change an Approved PO in a way
// that moves money or capacity: its qty (matrix), its PO FOB, its PO
// number, or cancelling it. It needs Audit's approval before anything
// changes on the PO — the PO stays Approved (as Edit Requested) with its
// current figures until then. Ship date, PCD, destination and attachment
// changes never make one: they apply straight to the PO with a log entry
// (see IsPoAutoApplyField).
//
// Written only by controllers/po_workflow_controller.go — not a generic
// CRUD resource.
type PoChangeRequest struct {
	BaseModel

	PoID        uint `json:"poId" gorm:"column:po_id;index;not null"`
	OrderBookID uint `json:"orderBookId" gorm:"column:order_book_id;index"`
	BuyerID     uint `json:"buyerId" gorm:"column:buyer_id;index"`

	// ChangeTypes: one or more of PoChangeType* — derived by the server
	// from what the request actually changes.
	ChangeTypes datatypes.JSON `json:"changeTypes" gorm:"column:change_types;type:jsonb"`

	// Proposed values. Only the ones listed in ChangeTypes apply; the
	// others are left at the PO's current values for reference.
	NewPoNumber string         `json:"newPoNumber" gorm:"column:new_po_number"`
	NewPoFob    float64        `json:"newPoFob" gorm:"column:new_po_fob;type:numeric"`
	NewMatrix   datatypes.JSON `json:"newMatrix" gorm:"column:new_matrix;type:jsonb"`
	NewPoQty    int            `json:"newPoQty" gorm:"column:new_po_qty"`
	NewPoValue  float64        `json:"newPoValue" gorm:"column:new_po_value;type:numeric"`
	Cancel      bool           `json:"cancel" gorm:"column:cancel"`

	// FieldDiffs: {field: {old, new}} for every change asked for — what the
	// approval screen shows.
	FieldDiffs datatypes.JSON `json:"fieldDiffs" gorm:"column:field_diffs;type:jsonb"`
	Reason     string         `json:"reason" gorm:"column:reason"`
	// Warnings raised when the request was made, e.g. a qty reduction.
	Warnings datatypes.JSON `json:"warnings" gorm:"column:warnings;type:jsonb"`

	Status          string     `json:"status" gorm:"column:status;size:50;index;default:'2980_po_cr_pending'"`
	RequestedByID   uint       `json:"requestedById" gorm:"column:requested_by_id"`
	RequestedByName string     `json:"requestedByName" gorm:"column:requested_by_name"`
	RequestedAt     time.Time  `json:"requestedAt" gorm:"column:requested_at"`
	DecidedByID     uint       `json:"decidedById" gorm:"column:decided_by_id"`
	DecidedByName   string     `json:"decidedByName" gorm:"column:decided_by_name"`
	DecidedAt       *time.Time `json:"decidedAt" gorm:"column:decided_at"`
	DecisionComment string     `json:"decisionComment" gorm:"column:decision_comment"`

	// ResultPoID is the PO the approved request produced: the new PO of a
	// PO number change, otherwise the same PO.
	ResultPoID *uint `json:"resultPoId" gorm:"column:result_po_id"`
}

func (PoChangeRequest) TableName() string { return "po_change_requests" }

// PO change request types. Every one needs Audit's approval.
const (
	PoChangeTypeQtyIncrease = "qty_increase"
	PoChangeTypeQtyDecrease = "qty_decrease"
	// PoChangeTypeQtyChange: the breakdown changes but the total qty stays.
	PoChangeTypeQtyChange = "qty_change"
	PoChangeTypePoNumber  = "po_number"
	PoChangeTypeFob       = "fob"
	PoChangeTypeCancel    = "cancel"
)
