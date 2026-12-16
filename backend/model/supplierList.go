package models

type SupplierDataModel struct {
	FabricID         *uint   `gorm:"default:null" json:"fabricId,omitempty"`
	TrimID           *uint   `gorm:"default:null" json:"trimId,omitempty"`
	PackingID        *uint   `gorm:"default:null" json:"packingId,omitempty"`
	MisID            *uint   `gorm:"default:null" json:"misId,omitempty"`
	OtherID          *uint   `gorm:"default:null" json:"otherId,omitempty"`
	Name             string  `json:"name"`
	Qty              string  `json:"qty"`
	Uom              string  `json:"uom"`
	SupOfferPrice    string `json:"supOfferPrice"`
	OfferPrice       string  `json:"offerPrice"`
	TotalValue       string  `json:"totalValue"`
	Remarks          string  `json:"remarks"`
	PriceReceiveDate string  `json:"priceReceiveDate"`
	Comment          string  `json:"comment"`
	Role             string  `json:"role"`
	Usn              string  `json:"usn"`
	Target           string  `json:"target"`
	CeoComment       string  `json:"ceoComment"`
	QualityRequi     string  `json:"qualityRequi"`
	TestRequi        string  `json:"testRequi"`
	CertificateRequi string  `json:"certificateRequi"`
	NominatedStatus  string  `json:"nominatedStatus"`
	BuyerReqDocs     string  `json:"buyerReqDocs"`
	TraceabilityDocs string  `json:"traceabilityDocs"`
	RepeatedItems    string  `json:"repeatedItems"`
	RepeatedStyle    string  `json:"repeatedStyle"`
	UserRole         string  `json:"userrole"`
	UserName         string  `json:"username"`
	DeliveryDate     string  `json:"deliveryDate"`
	Rating           string  `json:"rating"`
	AuditPrice       string  `json:"auditprice"`
	AuditComment     string  `json:"auditcomment"`
	Status           string  `json:"status"`
	ApprovedPrice    float64 `json:"approvedPrice"`

	// Optional file upload fields
	UploadMaterialPhoto     *string `json:"uploadMaterialPhoto,omitempty"`
	UploadBuyerCom          *string `json:"uploadBuyerCom,omitempty"`
	UploadDataSheet         *string `json:"uploadDataSheet,omitempty"`
	UploadDevBooking        *string `json:"uploadDevBooking,omitempty"`
	UploadItemsRef          *string `json:"uploadItemsRef,omitempty"`
	UploadQuotationImageUrl *string `json:"uploadQuotationImageUrl,omitempty"`

	BaseModel
}

func (SupplierDataModel) TableName() string {
    return "supplier_data_models"
}