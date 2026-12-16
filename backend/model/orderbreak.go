package models

type SizeQtyPair struct {
	Size string `json:"size"`
	Qty  int    `json:"qty"`
}

type OrderBreak struct {
	ProductID uint   `json:"productId" gorm:"uniqueIndex:ux_orderbreak_prod_po_color,where:deleted_at IS NULL"`
	Po        string `json:"po"        gorm:"uniqueIndex:ux_orderbreak_prod_po_color,where:deleted_at IS NULL"`
	Color     string `json:"color"     gorm:"uniqueIndex:ux_orderbreak_prod_po_color,where:deleted_at IS NULL"`
	// Remove Size and Qty from unique index since they'll be in the array now
	Size string `json:"size"      gorm:"-"` // Deprecated, kept for backward compatibility
	Qty  int    `json:"qty"`                // Total quantity

	SizeBreakdown string `json:"sizeBreakdown" gorm:"type:text"` // Store as JSON string

	PCDDate      string `json:"pcdDate"`
	ShipmentDate string `json:"shipmentDate"`
	ImagePO      string `json:"imagePO"`
	UploadeSales string `json:"uploadeSales"`

	// Status freezes whatever the CS status (Product.Status, from the cost
	// sheet) is the first time it becomes non-empty. Once set it is never
	// overwritten again, no matter how the CS status later changes.
	Status string `json:"status"`

	BaseModel
}
