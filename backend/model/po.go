package models

import "gorm.io/datatypes"

// POSubmissionRequest represents the full PO submission payload
type POSubmissionRequest struct {
	ItemsData       []POItemData      `json:"items_data" binding:"required"`
	OrderNos        []string          `json:"order_nos"`
	NewStatus       string            `json:"new_status"`
	ProductStatus   string            `json:"product_status"`
	POData          POData            `json:"po_data" binding:"required"`
	SubmitDate      string            `json:"submit_date"`
	AssociatedItems []POAssociateItem `json:"associated_items"`
}

// POItemData represents one item row being submitted in the PO
type POItemData struct {
	ProductID int    `json:"product_id" binding:"required"`
	Category  string `json:"category"   binding:"required"`
	ItemName  string `json:"item_name"  binding:"required"`
	StyleNo   string `json:"style_no"`
	USN       string `json:"usn"`

	// Row-level data (from table)
	Nomination      string  `json:"nomination"` // Nominated / Non-Nominated
	UM              string  `json:"um"`
	ItemNameAsPerPI string  `json:"item_name_as_per_pi"`
	OrderQty        float64 `json:"order_qty"`
	Price           float64 `json:"price"`
	GrossValue      float64 `json:"gross_value"` // OrderQty * Price
	VATPercent      float64 `json:"vat_percent"` // VAT%
	VAT             float64 `json:"vat"`         // GrossValue * VATPercent / 100
	NetValue        float64 `json:"net_value"`   // GrossValue + VAT
	DeliveryDate    string  `json:"delivery_date"`
}

// POAssociateItem represents one row in the PO table (mirrors the image columns)
type POAssociateItem struct {
	SLNo            int     `json:"slNo"`
	StyleNumber     string  `json:"styleNumber"`
	CostingNumber   string  `json:"costingNumber"`
	ItemName        string  `json:"itemName"`
	ItemDescription string  `json:"itemDescription"`
	USN             string  `json:"usn"`
	Nomination      string  `json:"nomination"` // Nominated / Non-Nominated
	UM              string  `json:"um"`
	ItemNameAsPerPI string  `json:"itemNameAsPerPI"`
	OrderQty        float64 `json:"orderQty"`
	Price           float64 `json:"price"`
	GrossValue      float64 `json:"grossValue"`
	VATPercent      float64 `json:"vatPercent"`
	VAT             float64 `json:"vat"`
	NetValue        float64 `json:"netValue"`
	DeliveryDate    string  `json:"deliveryDate"`
}

// POSummary holds the bottom summary block visible in the image
type POSummary struct {
	FreightCharge   float64 `json:"freightCharge"`
	InsuranceCharge float64 `json:"insuranceCharge"`
	UnplannedCost   float64 `json:"unplannedCost"`
	OthersCharge    float64 `json:"othersCharge"`
	Discount        float64 `json:"discount"`
	NetValue        float64 `json:"netValue"` // Final net after all charges
	AmountInWords   string  `json:"amountInWords"`
	TermsConditions string  `json:"termsConditions"`
}

// POData is the main PO record stored in the database
type POData struct {
	// ── PI Info (top-left of image) ───────────────────────────────
	PINumber        string `json:"piNumber"`
	InvoiceTo       string `json:"invoiceTo"`
	ShippingAddress string `json:"shippingAddress"`

	// ── Vendor Info (top-center of image) ─────────────────────────
	VendorNo     string `json:"vendorNo"`
	SupplierName string `json:"supplierName"`
	Address      string `json:"address"`

	// ── PO Info (top-right of image) ──────────────────────────────
	SAPPONumber    string `json:"sapPoNumber"`
	PONumber       string `json:"poNumber"    gorm:"uniqueIndex:idx_po_fabric,priority:1;uniqueIndex:idx_po_trim,priority:1;uniqueIndex:idx_po_packing,priority:1;uniqueIndex:idx_po_mis,priority:1;uniqueIndex:idx_po_other,priority:1"`
	PODate         string `json:"poDate"`
	POEntryDate    string `json:"poEntryDate"`
	Currency       string `json:"currency"`
	TermsOfPayment string `json:"termsOfPayment"`
	ModeOfPayment  string `json:"modeOfPayment"`
	DeliveryTerm   string `json:"deliveryTerm"`

	// ── Summary block (bottom of image) ───────────────────────────
	FreightCharge   float64 `json:"freightCharge"`
	InsuranceCharge float64 `json:"insuranceCharge"`
	UnplannedCost   float64 `json:"unplannedCost"`
	OthersCharge    float64 `json:"othersCharge"`
	Discount        float64 `json:"discount"`
	FinalNetValue   float64 `json:"finalNetValue"` // net after charges/discount
	AmountInWords   string  `json:"amountInWords"`
	TermsConditions string  `json:"termsConditions"`

	// ── Aggregates ────────────────────────────────────────────────
	TotalOrderQty   float64 `json:"totalOrderQty"`
	TotalGrossValue float64 `json:"totalGrossValue"`
	TotalVAT        float64 `json:"totalVat"`
	TotalNetValue   float64 `json:"totalNetValue"`

	// ── Foreign keys (one row per item, mirrors PIData pattern) ───
	FabricID  *uint `json:"fabricId,omitempty"  gorm:"default:null;uniqueIndex:idx_po_fabric,priority:2"`
	TrimID    *uint `json:"trimId,omitempty"    gorm:"default:null;uniqueIndex:idx_po_trim,priority:2"`
	PackingID *uint `json:"packingId,omitempty" gorm:"default:null;uniqueIndex:idx_po_packing,priority:2"`
	MisID     *uint `json:"misId,omitempty"     gorm:"default:null;uniqueIndex:idx_po_mis,priority:2"`
	OtherID   *uint `json:"otherId,omitempty"   gorm:"default:null;uniqueIndex:idx_po_other,priority:2"`

	// ── Tracking ──────────────────────────────────────────────────
	POID     uint   `json:"poId"    gorm:"index"` // groups all rows of one PO
	USNValue string `json:"usnValue" gorm:"column:usn_value;uniqueIndex:idx_po_fabric,priority:3;uniqueIndex:idx_po_trim,priority:3;uniqueIndex:idx_po_packing,priority:3;uniqueIndex:idx_po_mis,priority:3;uniqueIndex:idx_po_other,priority:3"`

	// ── References ────────────────────────────────────────────────
	OrderNo datatypes.JSON `json:"orderNo" gorm:"type:jsonb"` // []string
	USN     datatypes.JSON `json:"usn"     gorm:"type:jsonb"` // []string

	// ── Status & audit ────────────────────────────────────────────
	Status     string `json:"status"`
	UserName   string `json:"userName"`
	UserRole   string `json:"userRole"`
	SubmitDate string `json:"submitDate"`

	POComment       string
	POEditDate      string
	ApproveDate     string
	AuditSubmitDate string

	// ── Full table snapshot ───────────────────────────────────────
	AssociatedItems datatypes.JSON `json:"associatedItems" gorm:"type:jsonb"`

	BaseModel
}

func (POData) TableName() string {
	return "po_data"
}
