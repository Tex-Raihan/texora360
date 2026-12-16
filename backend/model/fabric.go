package models

import (
	"gorm.io/datatypes"
)

// Fabric represents fabric details and related attributes.
type Fabric struct {
	ProductID             uint           `json:"productId" gorm:"index"`
	Usn                   string         `json:"usn" gorm:"uniqueIndex"`
	FabricName            string         `json:"fabricName"`
	PerPcsValue           float64        `json:"perPcsValue"`
	Source                string         `json:"source"`
	Gsm                   string         `json:"gsm"`
	FabricTypeOption      string         `json:"fabricTypeOption"`
	Count                 string         `json:"count"`
	Construction          string         `json:"construction"`
	SolidAop              string         `json:"solidAop"`
	Yy                    float64        `json:"yy"`
	Um                    string         `json:"um"`
	Wastage               float64        `json:"wastage"`
	Price                 float64        `json:"price"`
	Total                 float64        `json:"total"`
	TotalReq              float64        `json:"totalReq"`
	TotalProjectedAmount  float64        `json:"totalProjectedAmount"`
	Cost                  float64        `json:"cost"`
	SumTotalReq           float64        `json:"sumTotalReq"`
	ApprovedYy            string         `json:"approvedYy"`
	Action                string         `json:"action"`
	FinalizedSupplier     string         `json:"finalizedSupplier"`
	Financial             string         `json:"financial"`
	Approval              string         `json:"approval"`
	PoDownload            string         `json:"poDownload"`
	LcNumber              string         `json:"lcNumber"`
	InHouse               string         `json:"inHouse"`
	ImagePath             string         `json:"imagePath"`
	ItemThumbnailPath     string         `json:"itemThumbnailPath"`
	ItemThumbnailName     string         `json:"itemThumbnailName"`
	Target                string         `json:"target"`
	CeoComment            string         `json:"ceoComment"`
	Status                string         `json:"status"`
	Comment               string         `json:"comment"`
	ApprovedPrices        *float64       `json:"approvedPrice"`
	TotalMaterialValue    string         `json:"totalMaterialValue"`
	TotalPiPrice          float64        `json:"totalPiPrice"`
	TotalPiQty            float64        `json:"totalPiQty"`
	TotalPiValue          float64        `json:"totalPiValue"`
	TotalPiPriceArr       datatypes.JSON `json:"totalPiPriceArr" gorm:"type:jsonb"` // []float64
	TotalPiQtyArr         datatypes.JSON `json:"totalPiQtyArr" gorm:"type:jsonb"`   // []float64
	TotalPiValueArr       datatypes.JSON `json:"totalPiValueArr" gorm:"type:jsonb"` // []float64
	PiItem                string         `json:"piItem"`
	PIUm                  string         `json:"piUM"`
	TotalMultiPiValue     float64        `json:"totalMultiPiValue"`
	Itemsubmitdate        string         `json:"itemsubmitdate"`
	EarlierPiQty          float64        `json:"earlierPiQty"`
	EarlierPiValue        float64        `json:"earlierPiValue"`
	EarlierSizeBreakdown  string         `json:"earlierSizeBreakdown" gorm:"type:text"` // JSON same format as OrderBreak.SizeBreakdown
	TotalEarlierBookedQty float64        `json:"totalEarlierBookedQty"`
	ExcessShort           float64        `json:"excessShort"`
	ExcessShortValue      float64        `json:"excessShortvalue"`
	TotalAllowedQty       float64        `json:"totalAllowedQty"`
	AuditSubmitDate       string         `json:"auditsubmitDate"`
	CeoApproveDate        string         `json:"ceoapproveDate"`
	AuditSendBackDate     string         `json:"auditsendBackDate"`
	CeoSendBackDate       string         `json:"ceosendBackDate"`
	CeoUserName           string         `json:"ceoUserName"`

	// Relations
	SupplierDataModel   []PriceQuotation `json:"supplierDataModel" gorm:"foreignKey:ItemId;references:ID;-:migration"`
	PIList              []PI             `json:"piList" gorm:"foreignKey:FabricID"`
	PIData              []PIData         `json:"piData" gorm:"foreignKey:FabricID"`
	CadInformationModel []CADInformation `json:"cadInformationModel" gorm:"foreignKey:FabricID"`
	IeInformationModel  []IEInformation  `json:"ieInformationModel" gorm:"foreignKey:FabricID"`

	// Nested JSON fields for simple arrays
	OrderNo           datatypes.JSON `json:"orderNo" gorm:"type:jsonb"`   // [][]string
	UnorderNo         datatypes.JSON `json:"unorderNo" gorm:"type:jsonb"` // [][]string
	SubmittedOrderNos datatypes.JSON `json:"submittedOrderNos" gorm:"type:jsonb"`

	// Audit
	SourceUserName        string `json:"ownerUserName"`
	SourceUserRole        string `json:"ownerUserRole"`
	SourceAt              string `json:"ownerAt"`
	AuditByName           string `json:"auditByName"`
	AuditByRole           string `json:"auditByRole"`
	AuditAt               string `json:"auditAt"`
	PriceApprovedByName   string `json:"priceApprovedByName"`
	PriceApprovedByRole   string `json:"priceApprovedByRole"`
	PriceApprovedAt       string `json:"priceApprovedAt"`
	PIUserName            string `json:"piUserName"`
	PIUserRole            string `json:"piUserRole"`
	PIAt                  string `json:"piAt"`
	PiAuditByName         string `json:"piAuditByName"`
	PiAuditByRole         string `json:"piAuditByRole"`
	PiAuditAt             string `json:"piAuditAt"`
	PiApprovedByName      string `json:"piApprovedByName"`
	PiApprovedByRole      string `json:"piApprovedByRole"`
	PiApprovedAt          string `json:"piApprovedAt"`
	SupplierAuditUserName string `json:"supplierUserName"`
	SupplierAuditUserRole string `json:"supplierUserRole"`
	SupplierAuditAt       string `json:"supplierAt"`

	BaseModel
}
