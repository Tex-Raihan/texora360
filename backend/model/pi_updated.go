package models

import "gorm.io/datatypes"

// PISubmissionRequest represents the request for PI submission
type PISubmissionRequest struct {
	ItemsData       []ItemData      `json:"items_data" binding:"required"`
	OrderNos        []string        `json:"order_nos"`
	NewStatus       string          `json:"new_status"`
	ProductStatus   string          `json:"product_status"`
	PIData          PIData          `json:"pi_data" binding:"required"`
	SubmitDate      string          `json:"submit_date"`
	AssociatedItems []AssociateItem `json:"associated_items"`
}
type PIValueEntry struct {
    PINumber string  `json:"piNumber"`
    Value    float64 `json:"value"`
}

// ItemData represents individual item information
type ItemData struct {
	ProductID int    `json:"product_id" binding:"required"`
	Category  string `json:"category" binding:"required"`
	ItemName  string `json:"item_name" binding:"required"`
	StyleNo   string `json:"style_no"`
	USN       string `json:"usn"`

	//ADD individual PI row data
	PIItemName string  `json:"pi_item_name"`
	PIQty      float64 `json:"pi_qty"`
	PIUM       string  `json:"pi_um"`
	PIPrice    float64 `json:"pi_price"`
	PIValue    float64 `json:"pi_value"`

	//ADD cumulative totals (for validation/reference)
	TotalPIValue float64 `json:"total_pi_value"`
	TotalPIQty   float64 `json:"total_pi_qty"`
}

// AssociateItem represents associated item details
type AssociateItem struct {
	StyleNo                                 string  `json:"styleNo"`
	CSNumber                                string  `json:"csNumber"`
	ItemName                                string  `json:"itemName"`
	ItemDescription                         string  `json:"itemDescription"`
	USN                                     string  `json:"usn"`
	UM                                      string  `json:"um"`
	GarmentsOrderQty                        float64 `json:"garmentsOrderQty"`
	CostingConsumption                      float64 `json:"costingConsumption"`
	CostingPrice                            float64 `json:"costingPrice"`
	Wastage                                 float64 `json:"wastage"`
	TotalQtyAsPerInitialCS                  float64 `json:"totalQtyAsPerInitialCS"`
	CostingValue                            float64 `json:"costingValue"`
	ApprovedPrice                           float64 `json:"approvedPrice"`
	ApprovedSupplier                        string  `json:"approvedSupplier"`
	ApprovedBookingConsumptionWithAllowance float64 `json:"approvedBookingConsumptionWithAllowance"`
	EarlierPIQty                            float64 `json:"earlierPIQty"`
	EarlierPIValue                          float64 `json:"earlierPIValue"`
	TotalAllowedQtyWithUM                   float64 `json:"totalAllowedQtyWithUM"`
	ItemNameAsPerPI                         string  `json:"itemNameAsPerPI"`
	PIQty                                   float64 `json:"piQty"`
	PIUM                                    string  `json:"piUM"`
	PIPrice                                 float64 `json:"piPrice"`
	PIValue                                 float64 `json:"piValue"`
	TotalPIValue                            float64 `json:"totalPIValue"`
	TotalPIQtyAsOfNow                       float64 `json:"totalPIQtyAsOfNow"`
	ExcessShort                             float64 `json:"excessShort"`
	ExcessShortvalue                        float64 `json:"excessShortvalue"`
	PiItemComment                           string  `json:"piItemComment"`
}

// PIData represents the PI information to be stored
type PIData struct {
	FabricID     *uint   `gorm:"default:null;uniqueIndex:idx_pi_fabric,priority:2" json:"fabricId,omitempty"`
	TrimID       *uint   `gorm:"default:null;uniqueIndex:idx_pi_trim,priority:2" json:"trimId,omitempty"`
	PackingID    *uint   `gorm:"default:null;uniqueIndex:idx_pi_packing,priority:2" json:"packingId,omitempty"`
	MisID        *uint   `gorm:"default:null;uniqueIndex:idx_pi_mis,priority:2" json:"misId,omitempty"`
	OtherID      *uint   `gorm:"default:null;uniqueIndex:idx_pi_other,priority:2" json:"otherId,omitempty"`
	PIID         uint    `json:"piId"`
	PINumber     string  `gorm:"uniqueIndex:idx_pi_fabric,priority:1;uniqueIndex:idx_pi_trim,priority:1;uniqueIndex:idx_pi_packing,priority:1;uniqueIndex:idx_pi_mis,priority:1;uniqueIndex:idx_pi_other,priority:1" json:"piNumber"`
	USNValue     string  `gorm:"uniqueIndex:idx_pi_fabric,priority:3;uniqueIndex:idx_pi_trim,priority:3;uniqueIndex:idx_pi_packing,priority:3;uniqueIndex:idx_pi_mis,priority:3;uniqueIndex:idx_pi_other,priority:3;column:usn_value" json:"usnValue"`
	PIType       string  `json:"piType"`
	PISimilarity string  `json:"piSimilarity"`
	SupplierName string  `json:"supplierName"`
	UM           string  `json:"um"`
	AllPIQty     float64 `json:"allPiQty"`
	// PIQty           float64        `json:"piQty"`
	// PIItem          string         `json:"piItem"`
	// Item            string         `json:"item"`
	// Price           float64        `json:"price"`
	Currency   string  `json:"currency"`
	AllPiValue float64 `json:"allPiValue"`
	// Value           float64        `json:"value"`
	ReceiveDate   string         `json:"receiveDate"`
	SubmitDate    string         `json:"submitDate"`
	ImagePaths    datatypes.JSON `json:"imagePaths" gorm:"type:jsonb"`
	PiSubComment  string         `json:"pisubComment"`
	SubImagePaths datatypes.JSON `json:"subimagePaths" gorm:"type:jsonb"`
	MerchantUserName string `gorm:"column:merchant_user_name" json:"merchantUserName"`
	AuditUserName    string `gorm:"column:audit_user_name" json:"auditUserName"`
	CEOUserName      string `gorm:"column:ceo_user_name" json:"ceoUserName"`
	CEOUserRole      string `gorm:"column:ceo_user_role" json:"ceoUserRole"`

	Term            string         `json:"term"`
	Status          string         `json:"status"`
	UserName        string         `json:"userName"`
	UserRole        string         `json:"userRole"`
	OrderNo         datatypes.JSON `json:"orderNo" gorm:"type:jsonb"`
	USN             datatypes.JSON `json:"usn" gorm:"type:jsonb"`
	ApprovedPrice   float64        `json:"approvedPrice"`
	PIComment       string         `json:"piComment"`
	PICEOComment    string    `gorm:"column:pi_ceo_comment" json:"piCeoComment"`
	PIEditDate      string         `json:"piEditDate"`
	ApproveDate     string         `json:"approveDate"`
	AuditSubmitDate string         `json:"auditsubmitDate"`
	AssociatedItems datatypes.JSON `json:"associatedItems" gorm:"type:jsonb"` //Added associated items
	BaseModel
}

func (PIData) TableName() string {
	return "pi_data"
}
