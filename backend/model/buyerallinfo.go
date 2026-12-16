package models

import (
	"github.com/google/uuid"
)

type BuyerAllInfo struct {
	Buyerinfo
	ContactInfo
	PaymentInfo
	OrderInfo
	ComplianceInfo
	LogisticInfo
	AfterSaleInfo
	BaseModel

	// Fabrics []Fabric `json:"fabrics" gorm:"foreignKey:FabID;constraint:OnUpdate:CASCADE,OnDelete:CASCADE;"`
	// Trims []Trim `json:"trims" gorm:"foreignKey:TrimID;constraint:OnUpdate:CASCADE,OnDelete:CASCADE;"`
	// Packing []Packing `json:"packing" gorm:"foreignKey:PackingID;constraint:OnUpdate:CASCADE,OnDelete:CASCADE;"`
	// Suppliers []Supplier `json:"supplier" gorm:"foreignKey:SupplierID;constraint:OnUpdate:CASCADE,OnDelete:CASCADE;"`
}

func (b *BuyerAllInfo) SetUserId(id uuid.UUID) {
	b.UserId = id
}
