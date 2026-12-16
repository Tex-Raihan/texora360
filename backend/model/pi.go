package models

type PI struct {
	FabricID     *uint   `gorm:"default:null" json:"fabricId,omitempty"`
	TrimID       *uint   `gorm:"default:null" json:"trimId,omitempty"`
	PackingID    *uint   `gorm:"default:null" json:"packingId,omitempty"`
	MisID        *uint   `gorm:"default:null" json:"misId,omitempty"`
	OtherID      *uint   `gorm:"default:null" json:"otherId,omitempty"`
	PINumber     string  `json:"piNumber"`
	SupplierName string  `json:"supplierName"`
	Item         string  `json:"item"`
	PIQty        float64 `json:"piQty"`
	Price        float64 `json:"price"`
	Currency     string  `json:"currency"`
	Value        float64 `json:"value"`
	ReceiveDate  string  `json:"receiveDate"`
	SubmitDate   string  `json:"submitDate"`
	ImagePath    string  `json:"imagePath"`
	UM           string  `json:"um"`
	Term         string  `json:"term"`
	Status       string  `json:"status"`
	PIComment    string  `json:"picomment"`
	PIItem       string  `json:"piItem"`
	UserName     string  `json:"userName"`
	UserRole     string  `json:"userRole"`
	PIEditDate   string  `json:"piEditDate"`
	ApproveDate  string  `json:"approveDate"`
	AuditSubmitDate string  `json:"auditsubmitDate"`
	BaseModel
}
