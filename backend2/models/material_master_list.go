package models

import "gorm.io/gorm"

// MaterialMasterList is one row of the Trims Material Master — the shared
// sheet that says which Type and Construction / Count a trim Category is
// bought in. The Cost Details page suggests Add Stitching Trim's Type and
// Construction from it (GET /material-master-list?section=trim).
//
// The list is managed on SAP Data's Material List tab: shown there and
// replaced by an Excel upload (sap.ImportMaterialMasterList); it can also
// be (re)seeded by hand from backend2/sql/material_master_list_seed.sql.
// MaterialCode is the sheet's code, which the sheet itself does not keep
// unique, so it is not a key.
type MaterialMasterList struct {
	BaseModel
	MaterialCode string `json:"materialCode" gorm:"size:40;index"`
	// Section is the cost sheet category the row belongs to: "trim"
	// (Stitching Trims), "packing" (Finishing & Packing Trims) or "mis"
	// (Value Addition).
	Section      string `json:"section" gorm:"size:20;not null;index:idx_material_master_list_section_category,priority:1"`
	GroupName    string `json:"groupName" gorm:"size:150"`
	Category     string `json:"category" gorm:"size:150;not null;index:idx_material_master_list_section_category,priority:2"`
	Type         string `json:"type" gorm:"size:255"`
	Construction string `json:"construction" gorm:"size:255"`
	Uom          string `json:"uom" gorm:"size:20"`
	MergedCodes  string `json:"mergedCodes"`
}

func (MaterialMasterList) TableName() string { return "material_master_list" }

func (m *MaterialMasterList) Validate() error               { return validateStruct(m) }
func (m *MaterialMasterList) BeforeCreate(_ *gorm.DB) error { return m.Validate() }
func (m *MaterialMasterList) BeforeUpdate(_ *gorm.DB) error { return m.Validate() }
