package models

import "gorm.io/datatypes"

// BookingSubmissionRequest represents the request for booking submission
type BookingSubmissionRequest struct {
	ItemsData       []BookingItemData      `json:"items_data" binding:"required"`
	OrderNos        []string               `json:"order_nos"`
	NewStatus       string                 `json:"new_status"`
	ProductStatus   string                 `json:"product_status"`
	BookingData     BookingData            `json:"booking_data" binding:"required"`
	SubmitDate      string                 `json:"submit_date"`
	AssociatedItems []BookingAssociateItem `json:"associated_items"`
}

// BookingItemData represents individual item in a booking
type BookingItemData struct {
	ProductID int    `json:"product_id" binding:"required"`
	Category  string `json:"category" binding:"required"`
	ItemName  string `json:"item_name" binding:"required"`
	StyleNo   string `json:"style_no"`
	USN       string `json:"usn"`
	BuyerPO   string `json:"buyer_po"`
	Color     string `json:"color"`

	// Size-wise New Mat Booking Qty (JSON: [{"size":"S","qty":1000}])
	SizeWiseBookingQty string  `json:"size_wise_booking_qty"` // JSON string
	TotalBookingQty    float64 `json:"total_booking_qty"`
	TotalBookingValue  float64 `json:"total_booking_value"`
	ExtraFields        string  `json:"extraFields"`
}

// BookingAssociateItem represents one PO+Color row in the booking sheet
type BookingAssociateItem struct {
	// ── Static item info ──────────────────────────────────────────
	StyleNo  string `json:"styleNo"`
	CSNumber string `json:"csNumber"`
	ItemName string `json:"itemName"`
	USN      string `json:"usn"`
	BuyerPO  string `json:"buyerPo"`
	Color    string `json:"color"`

	// ── Size Wise Garments Qty ────────────────────────────────────
	SizeWiseGarmentsQty string  `json:"sizeWiseGarmentsQty"` // JSON [{"size":"S","qty":2000}]
	GarmentsOrderQty    float64 `json:"garmentsOrderQty"`

	// ── Item derived fields ───────────────────────────────────────
	ApprovedConsumptionWithAllowance float64 `json:"approvedConsumptionWithAllowance"`
	TotalMaterialsReqQty             float64 `json:"totalMaterialsReqQty"`
	UM                               string  `json:"um"`
	GSM                              string  `json:"gsm"`

	// ── Earlier Booked Qty ────────────────────────────────────────
	SizeWiseEarlierBookedQty string  `json:"sizeWiseEarlierBookedQty"` // JSON
	TotalEarlierBookedQty    float64 `json:"totalEarlierBookedQty"`

	// ── Calculated ────────────────────────────────────────────────
	BalanceToBook float64 `json:"balanceToBook"`

	// ── New Mat Booking Qty ───────────────────────────────────────
	SizeWiseNewMatBookingQty string  `json:"sizeWiseNewMatBookingQty"` // JSON
	TotalMatQty              float64 `json:"totalMatQty"`
	ExtraFields              string  `json:"extraFields"`
}

// BookingExtraField stores a dynamic column name + value pair
type BookingExtraField struct {
	Column string `json:"column"`
	Value  string `json:"value"`
}

// BookingData is the main booking record stored in DB
type BookingData struct {
	BookingID uint   `json:"bookingId" gorm:"index"`
	USNValue  string `json:"usnValue"  gorm:"column:usn_value"`

	// Foreign keys
	FabricID  *uint `json:"fabricId,omitempty"  gorm:"default:null;uniqueIndex:idx_booking_fabric,priority:2"`
	TrimID    *uint `json:"trimId,omitempty"    gorm:"default:null;uniqueIndex:idx_booking_trim,priority:2"`
	PackingID *uint `json:"packingId,omitempty" gorm:"default:null;uniqueIndex:idx_booking_packing,priority:2"`
	MisID     *uint `json:"misId,omitempty"     gorm:"default:null;uniqueIndex:idx_booking_mis,priority:2"`
	OtherID   *uint `json:"otherId,omitempty"   gorm:"default:null;uniqueIndex:idx_booking_other,priority:2"`

	//BookingNumber unique index to match per-item pattern:
	BookingNumber string `json:"bookingNumber" gorm:"uniqueIndex:idx_booking_fabric,priority:1;uniqueIndex:idx_booking_trim,priority:1;uniqueIndex:idx_booking_packing,priority:1;uniqueIndex:idx_booking_mis,priority:1;uniqueIndex:idx_booking_other,priority:1"`
	// ── Form fields from POInputPage ─────────────────────────────
	BookingType string `json:"bookingType"`
	BookingDate string `json:"bookingDate"`

	Supplier               string `json:"supplier"`
	SupplierContractNumber string `json:"supplierContractNumber"`
	PrintDate              string `json:"printDate"`
	Buyer                  string `json:"buyer"`
	BookingPlacedBy        string `json:"bookingPlacedBy"`
	ShippingMode           string `json:"shippingMode"`
	ShippingTolerance      string `json:"shippingTolerance"`
	Terms                  string `json:"terms"`

	// ── File upload ───────────────────────────────────────────────
	FilePaths datatypes.JSON `json:"filePaths" gorm:"type:jsonb"`

	// ── Totals ────────────────────────────────────────────────────
	TotalBookingQty   float64 `json:"totalBookingQty"`
	TotalBookingValue float64 `json:"totalBookingValue"`

	// ── References ───────────────────────────────────────────────
	OrderNo datatypes.JSON `json:"orderNo" gorm:"type:jsonb"` // []string
	USN     datatypes.JSON `json:"usn"     gorm:"type:jsonb"` // []string

	// ── Status & audit ───────────────────────────────────────────
	Status     string `json:"status"`
	UserName   string `json:"userName"`
	UserRole   string `json:"userRole"`
	SubmitDate string `json:"submitDate"`

	BookingComment  string
	BookingEditDate string
	ApproveDate     string
	AuditSubmitDate string

	ExtraFields datatypes.JSON `json:"extraFields" gorm:"type:jsonb;default:'[]'"`

	// ── Associated rows (full sheet snapshot) ────────────────────
	AssociatedItems datatypes.JSON `json:"associatedItems" gorm:"type:jsonb"`

	BaseModel
}

func (BookingData) TableName() string {
	return "booking_data"
}
