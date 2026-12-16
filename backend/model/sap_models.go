package models

import (
	"gorm.io/gorm"
	"time"
)

// SapBomModel represents the Bill of Materials
type SapBomModel struct {
	ID             uint           `gorm:"primaryKey" json:"id"`
	FgSfgMaterial  *string        `gorm:"size:100" json:"fg_sfg_material"`
	Plant          *string        `gorm:"size:50" json:"plant"`
	BomUsage       *string        `gorm:"size:50" json:"bom_usage"`
	ValidFrom      *string        `gorm:"size:50" json:"valid_from"`
	Component      *string        `gorm:"size:100" json:"component"`
	ConsumptionQty *float64       `json:"consumption_qty"`
	WastagePercent *float64       `json:"wastage_percent"`
	CreatedAt      time.Time      `json:"created_at"`
	UpdatedAt      time.Time      `json:"updated_at"`
	DeletedAt      gorm.DeletedAt `gorm:"index" json:"-"`
}

// TableName overrides the table name
func (SapBomModel) TableName() string {
	return "sap_bom"
}

// SapMaterialMasterModel represents the Material Master List
type SapMaterialMasterModel struct {
	ID                  uint           `gorm:"primaryKey" json:"id"`
	Plant               *string        `gorm:"size:50" json:"plant"`
	PurchasingGroup     *string        `gorm:"size:50" json:"purchasing_group"`
	MrpType             *string        `gorm:"size:50" json:"mrp_type"`
	MaterialGroup       *string        `gorm:"size:100" json:"material_group"`
	Material            *string        `gorm:"size:100;index" json:"material"`
	MaterialDescription *string        `gorm:"size:255" json:"material_description"`
	Price               *float64       `json:"price"`
	MaterialType        *string        `gorm:"size:50" json:"material_type"`
	ValuationClass      *string        `gorm:"size:50" json:"valuation_class"`
	PriceControl        *string        `gorm:"size:50" json:"price_control"`
	PriceUnit           *string        `gorm:"size:50" json:"price_unit"`
	BaseUnitOfMeasure   *string        `gorm:"size:50" json:"base_unit_of_measure"`
	Currency            *string        `gorm:"size:10" json:"currency"`
	ValuationType       *string        `gorm:"size:50" json:"valuation_type"`
	AbcIndicator        *string        `gorm:"size:10" json:"abc_indicator"`
	CreatedBy           *string        `gorm:"size:100" json:"created_by"`
	LastChange          *string        `gorm:"size:50" json:"last_change"`
	CreatedAt           time.Time      `json:"created_at"`
	UpdatedAt           time.Time      `json:"updated_at"`
	DeletedAt           gorm.DeletedAt `gorm:"index" json:"-"`
}

// TableName overrides the table name
func (SapMaterialMasterModel) TableName() string {
	return "sap_material_master"
}

// BulkUploadResponse represents the response after bulk upload
type BulkUploadResponse struct {
	Success      bool     `json:"success"`
	TotalRecords int      `json:"total_records"`
	Inserted     int      `json:"inserted"`
	Updated      int      `json:"updated"`
	Skipped      int      `json:"skipped"`
	Failed       int      `json:"failed"`
	Message      string   `json:"message"`
	FileName     string   `json:"name"`
	Errors       []string `json:"errors,omitempty"`
}
