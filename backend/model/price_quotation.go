package models

import "gorm.io/datatypes"

type PriceQuotation struct {
	PQId        int    `json:"pqId"        gorm:"index"`
	CSId        int    `json:"csId"        gorm:"uniqueIndex:uq_pq"`
	CSOrderId   string    `json:"csOrderId"   gorm:"uniqueIndex:uq_pq"`
	GroupId     int    `json:"groupId"     gorm:"uniqueIndex:uq_pq"`
	ItemId      int    `json:"itemId"      gorm:"uniqueIndex:uq_pq"`
	Category    string `json:"category"    gorm:"type:text;uniqueIndex:uq_pq"`
	Item        string `json:"item"        gorm:"uniqueIndex:uq_pq"`
	Description string `json:"description" gorm:"uniqueIndex:uq_pq"`
	SupplierId  int    `json:"supplierid"  gorm:"uniqueIndex:uq_pq"`

	Supplier         string  `json:"supplier"`
	Usn              string  `json:"usn"`
	CSStyle          string  `json:"csStyle"`
	Qty              string  `json:"qty"`
	Uom              string  `json:"uom"`
	SupOfferPrice    string  `json:"supOfferPrice"`
	OfferPrice       string  `json:"offerPrice"`
	TotalValue       string  `json:"totalValue"`
	Remarks          string  `json:"remarks"`
	PriceReceiveDate string  `json:"priceReceiveDate"`
	Comment          string  `json:"comment"`
	Role             string  `json:"role"`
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
	ApprovedPrice    float64 `json:"approvedPrice"`
	Status           string  `json:"status"`

	OrderNo           datatypes.JSON `json:"orderNo"   gorm:"type:jsonb"`
	UnorderNo         datatypes.JSON `json:"unorderNo" gorm:"type:jsonb"`
	SubmittedOrderNos datatypes.JSON `json:"submittedOrderNos" gorm:"type:jsonb"`

	UploadMaterialPhoto     *string `json:"uploadMaterialPhoto,omitempty"`
	UploadBuyerCom          *string `json:"uploadBuyerCom,omitempty"`
	UploadDataSheet         *string `json:"uploadDataSheet,omitempty"`
	UploadDevBooking        *string `json:"uploadDevBooking,omitempty"`
	UploadItemsRef          *string `json:"uploadItemsRef,omitempty"`
	UploadQuotationImageUrl *string `json:"uploadQuotationImageUrl,omitempty"`

	SubmitDate        string `json:"submitDate"`
	AuditSubmitDate   string `json:"auditsubmitDate"`
	CeoApproveDate    string `json:"ceoapproveDate"`
	AuditSendBackDate string `json:"auditsendBackDate"`
	CeoSendBackDate   string `json:"ceosendBackDate"`
	BaseModel
}

// UPDATE suppliers
// SET name = TRIM(name)
// WHERE name != TRIM(name);
