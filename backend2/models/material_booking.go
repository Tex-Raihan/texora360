package models

import (
	"crypto/rand"
	"errors"
	"fmt"
	"math/big"
	"time"

	"gorm.io/gorm"
)

// material_booking.go is the Materials Booking page's booking: Qty of one
// cost sheet line (ItemID) booked with one of the suppliers its approved
// quotation awarded it to, at that supplier's approved price. A line may be
// booked with several suppliers, or several times with one, until its
// Required Qty is covered (see controllers/materials_booking_controller.go).
//
// The table is created by AutoMigrate (config/database.go): a new table
// with nothing to back-fill and no down path.

// MaterialBooking.Status values, in the system's number_prefix_name style.
// A booking waits on the supplier to confirm it, who books or rejects it.
const (
	MaterialBookingStatusWaitingSupplier  = "7100_mb_waiting_supplier"
	MaterialBookingStatusBooked           = "7110_mb_booked"
	MaterialBookingStatusSupplierRejected = "7120_mb_supplier_rejected"
)

// MaterialBooking is one booking of a line with one supplier. BookingNo is
// its human id, BKN-<random number> (NewMaterialBookingNo), unique among
// live bookings.
type MaterialBooking struct {
	BaseModel
	BookingNo   string `json:"bookingNo" gorm:"size:20;not null;uniqueIndex:ux_material_bookings_no,where:deleted_at IS NULL"`
	ItemID      uint   `json:"itemId" gorm:"not null;index"`
	CostSheetID uint   `json:"costSheetId" gorm:"not null;index"`
	// BidQuotationAwardID is the approved award the supplier and price
	// were taken from.
	BidQuotationAwardID uint   `json:"bidQuotationAwardId" gorm:"not null;index"`
	SupplierID          uint   `json:"supplierId" gorm:"not null;index"`
	SupplierName        string `json:"supplierName" gorm:"size:150"`
	Status              string `json:"status" gorm:"size:40;not null;index" validate:"required,oneof=7100_mb_waiting_supplier 7110_mb_booked 7120_mb_supplier_rejected"`

	Qty       float64 `json:"qty" gorm:"type:numeric(18,4);not null" validate:"gt=0"`
	UnitPrice float64 `json:"unitPrice" gorm:"type:numeric(18,4);not null" validate:"gte=0"`
	Value     float64 `json:"value" gorm:"type:numeric(18,4);not null"`
	Currency  string  `json:"currency" gorm:"size:3"`
	Unit      string  `json:"unit" gorm:"size:20"`

	PaymentTerm      string `json:"paymentTerm" validate:"max=100"`
	DeliveryLocation string `json:"deliveryLocation" validate:"max=150"`
	PartialDelivery  string `json:"partialDelivery" validate:"max=20"`
	TransportMode    string `json:"transportMode" validate:"max=50"`
	// DeliveryDate is YYYY-MM-DD, or "" when not given.
	DeliveryDate string `json:"deliveryDate" gorm:"size:10"`
	Remarks      string `json:"remarks" gorm:"type:text" validate:"max=2000"`

	// RespondedAt is when the supplier confirmed or rejected the booking,
	// RejectReason why it rejected it.
	RespondedAt  *time.Time `json:"respondedAt"`
	RejectReason string     `json:"rejectReason" gorm:"type:text"`
}

func (MaterialBooking) TableName() string { return "material_bookings" }

func (b *MaterialBooking) Validate() error               { return validateStruct(b) }
func (b *MaterialBooking) BeforeCreate(_ *gorm.DB) error { return b.Validate() }
func (b *MaterialBooking) BeforeUpdate(_ *gorm.DB) error { return b.Validate() }

// CountsTowardsBooked is whether the booking's Qty is taken off the line's
// balance: everything but a booking the supplier rejected.
func (b *MaterialBooking) CountsTowardsBooked() bool {
	return b.Status != MaterialBookingStatusSupplierRejected
}

// NewMaterialBookingNo issues an unused booking number, BKN-<random
// number> such as BKN-4512. It tries 4-digit numbers first and widens to
// 6 and then 8 digits should the shorter ones keep colliding. The unique
// index is the final guard against two requests drawing the same number.
func NewMaterialBookingNo(tx *gorm.DB) (string, error) {
	for _, digits := range []int{4, 6, 8} {
		low := pow10(digits - 1)
		for range 20 {
			n, err := rand.Int(rand.Reader, big.NewInt(9*low))
			if err != nil {
				return "", err
			}
			no := fmt.Sprintf("BKN-%d", n.Int64()+low)
			var count int64
			if err := tx.Model(&MaterialBooking{}).Where("booking_no = ?", no).Count(&count).Error; err != nil {
				return "", err
			}
			if count == 0 {
				return no, nil
			}
		}
	}
	return "", errors.New("could not issue a free booking number")
}

func pow10(n int) int64 {
	v := int64(1)
	for range n {
		v *= 10
	}
	return v
}

// MaterialBookingIDLabel is what a line's Booking ID column shows: "" with
// no booking, the booking's own number with one, and Booked-<count> (two
// digits at least, e.g. Booked-04) with several.
func MaterialBookingIDLabel(bookingNos []string) string {
	switch len(bookingNos) {
	case 0:
		return ""
	case 1:
		return bookingNos[0]
	default:
		return fmt.Sprintf("Booked-%02d", len(bookingNos))
	}
}
