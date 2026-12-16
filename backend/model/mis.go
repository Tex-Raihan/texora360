package models

import "gorm.io/datatypes"

type Mis struct {
	ProductID             uint     `json:"productId" gorm:"index"`
	Usn                   string   `json:"usn" gorm:"uniqueIndex"`
	ItemType              string   `json:"itemType"`
	ImagePath             string   `json:"imagePath"`
	ItemThumbnailPath     string   `json:"itemThumbnailPath"`
	ItemThumbnailName     string   `json:"itemThumbnailName"`
	Description           string   `json:"description"`
	PerPcsValue           float64  `json:"perPcsValue"`
	Source                string   `json:"source"`
	Um                    string   `json:"um"`
	Wastage               float64  `json:"wastage"`
	Yy                    float64  `json:"yy"`
	Price                 float64  `json:"price"`
	Total                 float64  `json:"total"`
	Field7                string   `json:"field7"`
	Field8                string   `json:"field8"`
	Field9                string   `json:"field9"`
	Field10               string   `json:"field10"`
	Field11               string   `json:"field11"`
	Field12               string   `json:"field12"`
	Field13               string   `json:"field13"`
	Field14               string   `json:"field14"`
	TotalReq              float64  `json:"totalReq"`
	TotalProjectedAmount  float64  `json:"totalProjectedAmount"`
	Cost                  float64  `json:"cost"`
	Status                string   `json:"status"`
	Target                string   `json:"target"`
	CeoComment            string   `json:"ceoComment"`
	TotalMaterialValue    string   `json:"totalMaterialValue"`
	TotalPiPrice          float64  `json:"totalPiPrice"`
	TotalPiQty            float64  `json:"totalPiQty"`
	TotalPiValue          float64  `json:"totalPiValue"`
	TotalPiPriceArr       datatypes.JSON `json:"totalPiPriceArr" gorm:"type:jsonb"` // []float64
	TotalPiQtyArr         datatypes.JSON `json:"totalPiQtyArr" gorm:"type:jsonb"`   // []float64
	TotalPiValueArr       datatypes.JSON `json:"totalPiValueArr" gorm:"type:jsonb"` // []float64
	PiItem                string   `json:"piItem"`
	PIUm                  string   `json:"piUM"`
	TotalMultiPiValue     float64  `json:"totalMultiPiValue"`
	Itemsubmitdate        string   `json:"itemsubmitdate"`
	ApprovedPrice         *float64 `json:"approvedPrice"`
	EarlierPiQty          float64  `json:"earlierPiQty"`
	EarlierPiValue        float64  `json:"earlierPiValue"`
	EarlierSizeBreakdown  string   `json:"earlierSizeBreakdown" gorm:"type:text"` // JSON same format as OrderBreak.SizeBreakdown
	TotalEarlierBookedQty float64  `json:"totalEarlierBookedQty"`
	ExcessShort           float64  `json:"excessShort"`
	ExcessShortValue      float64  `json:"excessShortvalue"`
	TotalAllowedQty       float64  `json:"totalAllowedQty"`
	AuditSubmitDate       string   `json:"auditsubmitDate"`
	CeoApproveDate        string   `json:"ceoapproveDate"`
	AuditSendBackDate     string   `json:"auditsendBackDate"`
	CeoSendBackDate       string   `json:"ceosendBackDate"`
	CeoUserName               string   `json:"ceoUserName"`

	// Relations
	SupplierDataModel []PriceQuotation `json:"supplierDataModel" gorm:"foreignKey:ItemId;references:ID;-:migration"`
	PIList              []PI                `json:"piList" gorm:"foreignKey:MisID"`
	PIData              []PIData            `json:"piData" gorm:"foreignKey:MisID"`
	CadInformationModel []CADInformation    `json:"cadInformationModel" gorm:"foreignKey:MisID"`
	IeInformationModel  []IEInformation     `json:"ieInformationModel" gorm:"foreignKey:MisID"`

	// Nested JSON fields for arrays
	OrderNo   datatypes.JSON `json:"orderNo" gorm:"type:jsonb"`   // [][]string
	UnorderNo datatypes.JSON `json:"unorderNo" gorm:"type:jsonb"` // [][]string
	SubmittedOrderNos datatypes.JSON `json:"submittedOrderNos" gorm:"type:jsonb"`

	BaseModel
}
