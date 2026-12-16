package models

import (
	"time"

	"gorm.io/gorm"
)

// bidding_offer.go holds the supplier offers Launch Bidding's Add Supplier
// popup records against a bidding event: who offered, at what price, the
// price negotiated down to, and the supplier's papers. An offer is for one
// USN of the event (ItemID), or for all of its USNs at one unit price
// (ItemID nil). One supplier has at most one offer per USN (or per event)
// at a time; the controller checks it, and migration 0051's partial unique
// index backs it on Postgres.

// BiddingOffer is one supplier's offer in a bidding event. SupplierName is
// the supplier's name when the offer was added, so the offer still reads
// right if the supplier is renamed or removed later.
type BiddingOffer struct {
	BaseModel
	BiddingEventID  uint       `json:"biddingEventId" gorm:"not null;index"`
	ItemID          *uint      `json:"itemId" gorm:"index"`
	SupplierID      uint       `json:"supplierId" gorm:"not null;index" validate:"required"`
	SupplierName    string     `json:"supplierName" gorm:"size:150"`
	OfferDate       *time.Time `json:"offerDate"`
	OfferPrice      float64    `json:"offerPrice" gorm:"type:numeric(18,6);not null" validate:"gt=0"`
	NegotiatedPrice float64    `json:"negotiatedPrice" gorm:"type:numeric(18,6);not null;default:0" validate:"gte=0"`
	Capacity        string     `json:"capacity" gorm:"size:60" validate:"max=60"`
	DeliveryDate    *time.Time `json:"deliveryDate"`
	MaterialFileURL string     `json:"materialFileUrl" gorm:"column:material_file_url" validate:"max=1000"`
	DataSheetURL    string     `json:"dataSheetUrl" gorm:"column:data_sheet_url" validate:"max=1000"`
	QuotationURL    string     `json:"quotationProofUrl" gorm:"column:quotation_proof_url" validate:"max=1000"`
	Comment         string     `json:"comment" validate:"max=2000"`
}

func (BiddingOffer) TableName() string { return "bidding_offers" }

func (o *BiddingOffer) Validate() error               { return validateStruct(o) }
func (o *BiddingOffer) BeforeCreate(_ *gorm.DB) error { return o.Validate() }
func (o *BiddingOffer) BeforeUpdate(_ *gorm.DB) error { return o.Validate() }

// UnitPrice is the price the offer is judged on: the negotiated price once
// there is one, else the supplier's own offer.
func (o *BiddingOffer) UnitPrice() float64 {
	if o.NegotiatedPrice > 0 {
		return o.NegotiatedPrice
	}
	return o.OfferPrice
}

// BiddingOfferPrice is an immutable snapshot of an offer as of RecordedAt.
// A row is written when an offer is added and whenever its price changes.
// Besides powering the price trend, it preserves the complete offer data
// that existed at every supplier bid/revision.
type BiddingOfferPrice struct {
	BaseModel
	BiddingEventID  uint       `json:"biddingEventId" gorm:"not null;index"`
	OfferID         uint       `json:"offerId" gorm:"not null;index"`
	SupplierID      uint       `json:"supplierId" gorm:"not null"`
	SupplierName    string     `json:"supplierName" gorm:"size:150"`
	ItemID          *uint      `json:"itemId"`
	OfferPrice      float64    `json:"offerPrice" gorm:"type:numeric(18,6);not null"`
	NegotiatedPrice float64    `json:"negotiatedPrice" gorm:"type:numeric(18,6);not null;default:0"`
	Capacity        string     `json:"capacity" gorm:"size:60"`
	DeliveryDate    *time.Time `json:"deliveryDate"`
	MaterialFileURL string     `json:"materialFileUrl" gorm:"column:material_file_url"`
	DataSheetURL    string     `json:"dataSheetUrl" gorm:"column:data_sheet_url"`
	QuotationURL    string     `json:"quotationProofUrl" gorm:"column:quotation_proof_url"`
	Comment         string     `json:"comment" gorm:"type:text"`
	RecordedAt      time.Time  `json:"recordedAt" gorm:"not null;index"`
}

func (BiddingOfferPrice) TableName() string { return "bidding_offer_prices" }

// UnitPrice is the price this point is judged on, as BiddingOffer.UnitPrice.
func (p *BiddingOfferPrice) UnitPrice() float64 {
	if p.NegotiatedPrice > 0 {
		return p.NegotiatedPrice
	}
	return p.OfferPrice
}
