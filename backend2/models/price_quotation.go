package models

import (
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// PriceQuotation: several numeric-looking fields (Qty, SupOfferPrice,
// OfferPrice, TotalValue) are stored as strings in the existing schema —
// left that way here rather than changing the column type, but tagged
// `numeric` so a non-numeric string still gets caught before it hits the
// costing calculations downstream.
type PriceQuotation struct {
	PQId        int    `json:"pqId"        gorm:"index"`
	CSId        int    `json:"csId"        gorm:"uniqueIndex:uq_pq" validate:"required"`
	CSOrderId   string `json:"csOrderId"   gorm:"uniqueIndex:uq_pq" validate:"required"`
	GroupId     int    `json:"groupId"     gorm:"uniqueIndex:uq_pq"`
	ItemID      uint   `json:"itemId"      gorm:"uniqueIndex:uq_pq" validate:"required,gt=0"`
	Category    string `json:"category"    gorm:"type:text;uniqueIndex:uq_pq" validate:"required"`
	Item        string `json:"item"        gorm:"uniqueIndex:uq_pq" validate:"required"`
	Description string `json:"description" gorm:"uniqueIndex:uq_pq"`
	SupplierId  int    `json:"supplierid"  gorm:"uniqueIndex:uq_pq" validate:"required,gt=0"`

	Supplier         string  `json:"supplier" validate:"required"`
	Usn              string  `json:"usn"`
	CSStyle          string  `json:"csStyle"`
	Qty              string  `json:"qty" validate:"omitempty,numeric"`
	Uom              string  `json:"uom"`
	SupOfferPrice    string  `json:"supOfferPrice" validate:"omitempty,numeric"`
	OfferPrice       string  `json:"offerPrice" validate:"omitempty,numeric"`
	TotalValue       string  `json:"totalValue" validate:"omitempty,numeric"`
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
	ApprovedPrice    float64 `json:"approvedPrice" validate:"gte=0"`
	Status           string  `json:"status"`

	OrderNo           datatypes.JSON `json:"orderNo"   gorm:"type:jsonb" validate:"-"`
	UnorderNo         datatypes.JSON `json:"unorderNo" gorm:"type:jsonb" validate:"-"`
	SubmittedOrderNos datatypes.JSON `json:"submittedOrderNos" gorm:"type:jsonb" validate:"-"`

	UploadMaterialPhoto     *string `json:"uploadMaterialPhoto,omitempty" validate:"omitempty,url"`
	UploadBuyerCom          *string `json:"uploadBuyerCom,omitempty" validate:"omitempty,url"`
	UploadDataSheet         *string `json:"uploadDataSheet,omitempty" validate:"omitempty,url"`
	UploadDevBooking        *string `json:"uploadDevBooking,omitempty" validate:"omitempty,url"`
	UploadItemsRef          *string `json:"uploadItemsRef,omitempty" validate:"omitempty,url"`
	UploadQuotationImageUrl *string `json:"uploadQuotationImageUrl,omitempty" validate:"omitempty,url"`

	SubmitDate        string `json:"submitDate"`
	AuditSubmitDate   string `json:"auditsubmitDate"`
	CeoApproveDate    string `json:"ceoapproveDate"`
	AuditSendBackDate string `json:"auditsendBackDate"`
	CeoSendBackDate   string `json:"ceosendBackDate"`
	BaseModel
}

// Validate runs PriceQuotation's own tags, then checks the jsonb array
// fields tags can't reach.
// ImmutableFields: itemId is chosen once at creation and never changed
// afterward — see registry.go's CheckCreate wiring for the parent-exists
// check.
func (p *PriceQuotation) ImmutableFields() []string { return []string{"itemId"} }

func (p *PriceQuotation) Validate() error {
	structErr := validateStruct(p)
	orderNoErr := validateJSONStringArray(p.OrderNo, "orderNo")
	unorderNoErr := validateJSONStringArray(p.UnorderNo, "unorderNo")
	submittedErr := validateJSONStringArray(p.SubmittedOrderNos, "submittedOrderNos")
	return mergeValidationErrors(structErr, orderNoErr, unorderNoErr, submittedErr)
}

func (p *PriceQuotation) BeforeCreate(_ *gorm.DB) error { return p.Validate() }
func (p *PriceQuotation) BeforeUpdate(_ *gorm.DB) error { return p.Validate() }

// UPDATE suppliers
// SET name = TRIM(name)
// WHERE name != TRIM(name);
