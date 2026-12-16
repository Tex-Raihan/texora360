package models

import "time"

// supplier_pi.go is a supplier's proforma invoice. It comes in one of two
// ways:
//
//   - The supplier issues it in the Supplier Portal for bookings it confirmed
//     (models/material_booking.go): one PI for one booking, or a bulk PI for
//     several. It starts as a draft only the supplier sees.
//   - A merchandiser enters a PI received outside the portal (by email, from
//     the supplier's own ERP), with or without a booking here. ReceivedVia
//     says how it came; it is submitted at once.
//
// Submitting locks it and writes one models.PI record per item, which is
// what PI Management and the other staff pages read; those carry this PI's
// id in PIID and the supplier's in SupplierID.
//
// Audit, then the CEO, approve a submitted PI or return it with a reason
// (controllers/supplier_pi_approval_controller.go). A returned one is
// corrected and submitted again by whoever made it, the supplier or a
// merchandiser, and starts over at Audit.
//
// The tables are created by AutoMigrate (config/database.go): new tables
// with nothing to back-fill and no down path.

// SupplierPI.Status values, in the system's number_prefix_name style.
const (
	SupplierPIStatusDraft      = "7200_spi_draft"
	SupplierPIStatusSubmitted  = "7210_spi_submitted" // waiting for Audit
	SupplierPIStatusPendingCEO = "7220_spi_pending_ceo"
	SupplierPIStatusApproved   = "7230_spi_approved"
	SupplierPIStatusReturned   = "7240_spi_returned"
)

// SupplierPIStep.Action values.
const (
	SupplierPIActionSubmit       = "submit"
	SupplierPIActionAuditApprove = "audit_approve"
	SupplierPIActionAuditReturn  = "audit_return"
	SupplierPIActionCeoApprove   = "ceo_approve"
	SupplierPIActionCeoReturn    = "ceo_return"
)

// SupplierPI.ReceivedVia values: how a PI a merchandiser entered came in.
const (
	SupplierPIViaEmail       = "email"
	SupplierPIViaSupplierERP = "supplier_erp"
	SupplierPIViaOther       = "other"
)

// SupplierPICharge is an additional charge (freight, handling, ...).
type SupplierPICharge struct {
	Name   string  `json:"name"`
	Amount float64 `json:"amount"`
}

// SupplierPIDocument is a file the supplier uploaded with the PI.
type SupplierPIDocument struct {
	Name string `json:"name"`
	URL  string `json:"url"`
}

// SupplierPI is the PI itself. Its dates are YYYY-MM-DD, or "" while a
// draft has none. PINumber is the supplier's own number, unique among its
// live PIs whatever the letter case.
type SupplierPI struct {
	BaseModel
	SupplierID   uint   `json:"supplierId" gorm:"not null;index;uniqueIndex:ux_supplier_pis_number,priority:1,where:deleted_at IS NULL AND pi_number <> ''"`
	SupplierName string `json:"supplierName" gorm:"size:150"`
	PINumber     string `json:"piNumber" gorm:"column:pi_number;size:50;uniqueIndex:ux_supplier_pis_number,priority:2,expression:lower(pi_number)"`
	Status       string `json:"status" gorm:"size:40;not null;index"`

	PIDate       string `json:"piDate" gorm:"column:pi_date;size:10"`
	ValidUntil   string `json:"validUntil" gorm:"size:10"`
	DeliveryDate string `json:"deliveryDate" gorm:"size:10"`
	PaymentTerm  string `json:"paymentTerm" gorm:"size:100"`
	Currency     string `json:"currency" gorm:"size:3"`

	// LinesValue is the lines' total, TotalValue that plus the charges.
	LinesValue   float64 `json:"linesValue" gorm:"type:numeric(18,4);not null"`
	ChargesValue float64 `json:"chargesValue" gorm:"type:numeric(18,4);not null"`
	TotalValue   float64 `json:"totalValue" gorm:"type:numeric(18,4);not null"`

	Charges   []SupplierPICharge   `json:"charges" gorm:"serializer:json;type:jsonb"`
	Documents []SupplierPIDocument `json:"documents" gorm:"serializer:json;type:jsonb"`
	Terms     string               `json:"terms" gorm:"type:text"`
	Remarks   string               `json:"remarks" gorm:"type:text"`

	SubmittedAt *time.Time `json:"submittedAt"`
	// Revision counts the submissions, so that a decision is only taken on
	// the one its maker was looking at.
	Revision int `json:"revision" gorm:"not null;default:0"`

	// Only on a PI a merchandiser entered; both "" on one from the portal.
	ReceivedVia  string `json:"receivedVia" gorm:"size:20;not null;default:''"`
	ReceivedDate string `json:"receivedDate" gorm:"size:10;not null;default:''"`
}

func (SupplierPI) TableName() string { return "supplier_pis" }

// SupplierPILine is one item on a PI. MaterialBookingID is the booking it is
// for, nil when the goods were ordered outside this system; a booking is on
// one PI at most. From the portal UnitPrice is the approved price; on a PI a
// merchandiser entered it is the PI's own, which may differ. Lines are
// replaced whenever the draft is saved, so they are hard-deleted.
type SupplierPILine struct {
	ID                uint  `json:"id" gorm:"primaryKey"`
	SupplierPIID      uint  `json:"supplierPiId" gorm:"column:supplier_pi_id;not null;index"`
	ItemID            uint  `json:"itemId" gorm:"not null;default:0;index"`
	MaterialBookingID *uint `json:"materialBookingId" gorm:"uniqueIndex"`
	// PIItemName is what the PI calls the item, when that was noted.
	PIItemName    string  `json:"piItemName" gorm:"column:pi_item_name;size:200;not null;default:''"`
	ApprovedPrice float64 `json:"approvedPrice" gorm:"type:numeric(18,4);not null;default:0"`
	Qty           float64 `json:"qty" gorm:"type:numeric(18,4);not null"`
	UnitPrice     float64 `json:"unitPrice" gorm:"type:numeric(18,4);not null"`
	Value         float64 `json:"value" gorm:"type:numeric(18,4);not null"`
}

func (SupplierPILine) TableName() string { return "supplier_pi_lines" }

// SupplierPIStep is one thing that happened to a PI: a submission, or an
// approval or return with its comment. Rows are only ever added.
type SupplierPIStep struct {
	ID           uint      `json:"id" gorm:"primaryKey"`
	SupplierPIID uint      `json:"supplierPiId" gorm:"column:supplier_pi_id;not null;index"`
	Action       string    `json:"action" gorm:"size:30;not null"`
	Comment      string    `json:"comment" gorm:"type:text;not null;default:''"`
	ByName       string    `json:"byName" gorm:"size:150"`
	ByRole       string    `json:"byRole" gorm:"size:100"`
	At           time.Time `json:"at" gorm:"not null"`
}

func (SupplierPIStep) TableName() string { return "supplier_pi_steps" }
