package models

import "gorm.io/datatypes"

type Packing struct {
	ProductID             uint           `json:"productId" gorm:"index"`
	Usn                   string         `json:"usn" gorm:"uniqueIndex"`
	ImagePath             string         `json:"imagePath"`
	ItemThumbnailPath     string         `json:"itemThumbnailPath"`
	ItemThumbnailName     string         `json:"itemThumbnailName"`
	Item                  string         `json:"item"`
	PerPcsValue           float64        `json:"perPcsValue"`
	Description           string         `json:"description"`
	Source                string         `json:"source"`
	Gsm                   string         `json:"gsm"`
	Yy                    float64        `json:"yy"`
	Um                    string         `json:"um"`
	Wastage               float64        `json:"wastage"`
	Price                 float64        `json:"price"`
	Total                 float64        `json:"total"`
	TotalReq              float64        `json:"totalReq"`
	TotalProjectedAmount  float64        `json:"totalProjectedAmount"`
	Cost                  float64        `json:"cost"`
	UniqueMaterialId      string         `json:"uniqueMaterialId"`
	EmptyColumn           string         `json:"emptyColumn"`
	Date1                 string         `json:"date1"`
	Date2                 string         `json:"date2"`
	Date3                 string         `json:"date3"`
	Total2                string         `json:"total2"`
	PiNumber              string         `json:"piNumber"`
	PiReceivedData        string         `json:"piReceivedData"`
	PiQty                 string         `json:"piQty"`
	DelDate               string         `json:"delDate"`
	PoIssue               string         `json:"poIssue"`
	LcNumber              string         `json:"lcNumber"`
	MatInhouse            string         `json:"matInhouse"`
	InhouseQty            string         `json:"inhouseQty"`
	InhouseDate           string         `json:"inhouseDate"`
	IssueToCutting        string         `json:"issueToCutting"`
	RcvFromCutting        string         `json:"rcvFromCutting"`
	Status                string         `json:"status"`
	Comment               string         `json:"comment"`
	CeoUserName           string         `json:"ceoUserName"`
	Target                string         `json:"target"`
	CeoComment            string         `json:"ceoComment"`
	TotalMaterialValue    string         `json:"totalMaterialValue"`
	Itemsubmitdate        string         `json:"itemsubmitdate"`
	ApprovedPrice         *float64       `json:"approvedPrice"`
	TotalPiPrice          float64        `json:"totalPiPrice"`
	TotalPiQty            float64        `json:"totalPiQty"`
	TotalPiValue          float64        `json:"totalPiValue"`
	TotalPiPriceArr       datatypes.JSON `json:"totalPiPriceArr" gorm:"type:jsonb"` // []float64
	TotalPiQtyArr         datatypes.JSON `json:"totalPiQtyArr" gorm:"type:jsonb"`   // []float64
	TotalPiValueArr       datatypes.JSON `json:"totalPiValueArr" gorm:"type:jsonb"` // []float64
	PiItem                string         `json:"piItem"`
	PIUm                  string         `json:"piUM"`
	TotalMultiPiValue     float64        `json:"totalMultiPiValue"`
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

	// Relations
	SupplierDataModel []PriceQuotation `json:"supplierDataModel" gorm:"foreignKey:ItemId;references:ID;-:migration"`
	PIList              []PI             `json:"piList" gorm:"foreignKey:PackingID"`
	PIData              []PIData         `json:"piData" gorm:"foreignKey:PackingID"`
	CadInformationModel []CADInformation `json:"cadInformationModel" gorm:"foreignKey:PackingID"`
	IeInformationModel  []IEInformation  `json:"ieInformationModel" gorm:"foreignKey:PackingID"`

	// Nested JSON fields for arrays
	OrderNo   datatypes.JSON `json:"orderNo" gorm:"type:jsonb"`   // [][]string
	UnorderNo datatypes.JSON `json:"unorderNo" gorm:"type:jsonb"` // [][]string
	SubmittedOrderNos datatypes.JSON `json:"submittedOrderNos" gorm:"type:jsonb"`

	BaseModel
}
