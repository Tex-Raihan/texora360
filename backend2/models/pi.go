package models

import (
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// PISubmissionRequest represents the request for PI submission
type PISubmissionRequest struct {
	ItemsData       []ItemData      `json:"items_data" binding:"required"`
	OrderNos        []string        `json:"order_nos"`
	NewStatus       string          `json:"new_status"`
	ProductStatus   string          `json:"product_status"`
	PI              PI              `json:"pi" binding:"required"`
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

	// Individual PI row data
	PIItemName string  `json:"pi_item_name"`
	PIQty      float64 `json:"pi_qty"`
	PIUM       string  `json:"pi_um"`
	PIPrice    float64 `json:"pi_price"`
	PIValue    float64 `json:"pi_value"`

	// Cumulative totals (for validation/reference)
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

// PI represents a proforma invoice entry against an Item. One Item can have
// many PI rows (partial/multiple shipments), each identified per-item by
// (PINumber, ItemID, USNValue).
//
// VALIDATION: only this struct gets model-level Validate()/hooks — the
// request DTOs above (PISubmissionRequest, ItemData, AssociateItem) are
// bound and validated by Gin's `binding` tag at ShouldBindJSON time, which
// is a separate, already-working mechanism; duplicating `validate` tags
// on them would just be two validators disagreeing with each other.
type PI struct {
	// SupplierID links portal-submitted PI records to the supplier account
	// that owns them. Legacy staff-created records remain unlinked until
	// their ownership is explicitly reconciled.
	SupplierID *uint `gorm:"index" json:"supplierId,omitempty"`

	// ItemID replaces the five nullable FabricID/TrimID/PackingID/MisID/
	// OtherID columns — Item.Category (on the related row) now carries
	// what those separate columns used to encode. The five per-category
	// unique indexes (idx_pi_fabric, idx_pi_trim, idx_pi_packing,
	// idx_pi_mis, idx_pi_other) collapse into one, since there's only one
	// target column to be unique against.
	ItemID uint `gorm:"index;uniqueIndex:idx_pi_item,priority:2" json:"itemId" validate:"required"`

	PIID         uint    `json:"piId"`
	PINumber     string  `gorm:"uniqueIndex:idx_pi_item,priority:1" json:"piNumber" validate:"required"`
	USNValue     string  `gorm:"uniqueIndex:idx_pi_item,priority:3;column:usn_value" json:"usnValue" validate:"required"`
	PIType       string  `json:"piType"`
	PISimilarity string  `json:"piSimilarity"`
	SupplierName string  `json:"supplierName" validate:"required"`
	UM           string  `json:"um"`
	AllPIQty     float64 `json:"allPiQty" validate:"gte=0"`
	Currency     string  `json:"currency" validate:"omitempty,len=3,alpha"`
	AllPiValue   float64 `json:"allPiValue" validate:"gte=0"`

	ReceiveDate   string         `json:"receiveDate"`
	SubmitDate    string         `json:"submitDate"`
	ImagePaths    datatypes.JSON `json:"imagePaths" gorm:"type:jsonb" validate:"-"`
	PiSubComment  string         `json:"pisubComment"`
	SubImagePaths datatypes.JSON `json:"subimagePaths" gorm:"type:jsonb" validate:"-"`

	MerchantUserName string `gorm:"column:merchant_user_name" json:"merchantUserName"`
	AuditUserName    string `gorm:"column:audit_user_name" json:"auditUserName"`
	CEOUserName      string `gorm:"column:ceo_user_name" json:"ceoUserName"`
	CEOUserRole      string `gorm:"column:ceo_user_role" json:"ceoUserRole"`

	Term            string         `json:"term"`
	Status          string         `json:"status"`
	UserName        string         `json:"userName"`
	UserRole        string         `json:"userRole"`
	OrderNo         datatypes.JSON `json:"orderNo" gorm:"type:jsonb" validate:"-"`
	USN             datatypes.JSON `json:"usn" gorm:"type:jsonb" validate:"-"`
	ApprovedPrice   float64        `json:"approvedPrice" validate:"gte=0"`
	PIComment       string         `json:"piComment"`
	PICEOComment    string         `gorm:"column:pi_ceo_comment" json:"piCeoComment"`
	PIEditDate      string         `json:"piEditDate"`
	ApproveDate     string         `json:"approveDate"`
	AuditSubmitDate string         `json:"auditsubmitDate"`
	AssociatedItems datatypes.JSON `json:"associatedItems" gorm:"type:jsonb" validate:"-"`

	BaseModel
}

func (PI) TableName() string {
	return "pi"
}

// ImmutableFields: itemId is chosen once at creation and never changed
// afterward — see registry.go's CheckCreate wiring for the parent-exists
// check.
func (p *PI) ImmutableFields() []string { return []string{"itemId", "supplierId"} }

// Validate runs PI's own tags, then checks the jsonb array fields tags
// can't reach. AssociatedItems is intentionally not decoded here — it's a
// snapshot of AssociateItem rows already validated via Gin's `binding` tag
// at submission time (see PISubmissionRequest), not new data.
func (p *PI) Validate() error {
	structErr := validateStruct(p)
	orderNoErr := validateJSONStringArray(p.OrderNo, "orderNo")
	usnErr := validateJSONStringArray(p.USN, "usn")
	return mergeValidationErrors(structErr, orderNoErr, usnErr)
}

func (p *PI) BeforeCreate(_ *gorm.DB) error { return p.Validate() }
func (p *PI) BeforeUpdate(_ *gorm.DB) error { return p.Validate() }
