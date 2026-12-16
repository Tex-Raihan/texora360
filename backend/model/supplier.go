package models

type Supplier struct {
	//SupplierID string `gorm:"primaryKey;size:8" json:"id"`
	Name                 string `json:"name"`
	Qty                  string `json:"qty"`
	Uom                  string `json:"uom"`

	OfferPrice           string `json:"offerPrice"`
	TotalValue           string `json:"totalValue"`
	Remarks              string `json:"remarks"`
	PriceReceiveDate     string `json:"priceReceiveDate"`
	Comment              string `json:"comment"`
	Target               string `json:"target"`
	Amount               string `json:"amount"`
	Status               string `json:"status"`
	CertificationAchieve string `json:"certificationAchieve"`
	OfficeAddress        string `json:"officeAddress"`
	FactoryAddress       string `json:"factoryAddress"`
	NominationBuyerName  string `json:"nominationBuyerName"`
	PaymentMethod        string `json:"paymentMethod"`
	CreditLimited        string `json:"creditLimited"`
	MarketingHeadNumber  string `json:"marketingHeadNumber"`
	OwnerMobileNumber    string `json:"ownerMobileNumber"`
	OwnerMail            string `json:"ownerMail"`
	EarlierWorkRecord    string `json:"earlierWorkRecord"`
	UploadProfile *string `json:"uploadProfile,omitempty"`
	BaseModel
}
