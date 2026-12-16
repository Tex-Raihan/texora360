package models

import (
	"time"

	"gorm.io/gorm"
)

// group_offer.go holds the supplier offers added to an Item's Groups group
// before it goes out to bid. Add Supplier on a group saves them here, against
// the group and not against a bidding event, so no bid is made and no bid
// number is used until the user saves the group as a draft, schedules it or
// launches it; the offers then move onto that event (sourcing.MoveGroupOffers).

// GroupOffer is one supplier's offer for a group (ItemID: one of its USNs; nil:
// all of them). It carries what a BiddingOffer does.
type GroupOffer struct {
	BaseModel
	ItemGroupID     uint       `json:"itemGroupId" gorm:"not null;index"`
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

func (GroupOffer) TableName() string { return "item_group_offers" }

func (o *GroupOffer) Validate() error               { return validateStruct(o) }
func (o *GroupOffer) BeforeCreate(_ *gorm.DB) error { return o.Validate() }
func (o *GroupOffer) BeforeUpdate(_ *gorm.DB) error { return o.Validate() }

// AsOffer is the offer as a BiddingOffer with no event (its ID is the group
// offer's), so it can be priced and ranked like one.
func (o *GroupOffer) AsOffer() BiddingOffer {
	return BiddingOffer{
		BaseModel: o.BaseModel, ItemID: o.ItemID, SupplierID: o.SupplierID, SupplierName: o.SupplierName,
		OfferDate: o.OfferDate, OfferPrice: o.OfferPrice, NegotiatedPrice: o.NegotiatedPrice,
		Capacity: o.Capacity, DeliveryDate: o.DeliveryDate, MaterialFileURL: o.MaterialFileURL,
		DataSheetURL: o.DataSheetURL, QuotationURL: o.QuotationURL, Comment: o.Comment,
	}
}
