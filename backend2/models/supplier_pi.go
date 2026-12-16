package models

import "time"

// supplier_pi.go is the proforma invoice a supplier issues in the Supplier
// Portal for bookings it confirmed (models/material_booking.go): one PI for
// one booking, or a bulk PI for several. It starts as a draft only the
// supplier sees. Submitting it locks it and writes one models.PI record per
// item, which is what PI Management and the other staff pages read; those
// carry this PI's id in PIID and the supplier's in SupplierID.
//
// Both tables are created by AutoMigrate (config/database.go): new tables
// with nothing to back-fill and no down path.

// SupplierPI.Status values, in the system's number_prefix_name style.
const (
	SupplierPIStatusDraft     = "7200_spi_draft"
	SupplierPIStatusSubmitted = "7210_spi_submitted"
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
}

func (SupplierPI) TableName() string { return "supplier_pis" }

// SupplierPILine is one booking on a PI, at the booking's approved price.
// A booking is on one PI at most. Lines are replaced whenever the draft is
// saved, so they are hard-deleted.
type SupplierPILine struct {
	ID                uint    `json:"id" gorm:"primaryKey"`
	SupplierPIID      uint    `json:"supplierPiId" gorm:"column:supplier_pi_id;not null;index"`
	MaterialBookingID uint    `json:"materialBookingId" gorm:"not null;uniqueIndex"`
	Qty               float64 `json:"qty" gorm:"type:numeric(18,4);not null"`
	UnitPrice         float64 `json:"unitPrice" gorm:"type:numeric(18,4);not null"`
	Value             float64 `json:"value" gorm:"type:numeric(18,4);not null"`
}

func (SupplierPILine) TableName() string { return "supplier_pi_lines" }
