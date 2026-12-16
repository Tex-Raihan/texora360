package models

import (
	"time"

	"gorm.io/gorm"
)

// sap.go holds the SAP team's master data, brought over from the old
// backend's texora_accsap app (backend/model/sap_models.go,
// material_request.go): the Bill of Materials and the Material Master,
// both imported from the SAP Excel exports (internal/sap), and the material
// requests the SAP team approves into the Material Master.
//
// SAP data is company-wide reference data, not owned by a group: every
// signed-in staff user can read all of it (controllers/sap_controller.go);
// BaseModel still records who imported or changed each row.

// SapBom is one Bill of Materials line: how much of a component goes into a
// finished or semi-finished material at a plant.
type SapBom struct {
	BaseModel
	FgSfgMaterial  string   `json:"fgSfgMaterial" gorm:"size:100;index" validate:"max=100"`
	Plant          string   `json:"plant" gorm:"size:50" validate:"max=50"`
	BomUsage       string   `json:"bomUsage" gorm:"size:50" validate:"max=50"`
	ValidFrom      string   `json:"validFrom" gorm:"size:50" validate:"max=50"`
	Component      string   `json:"component" gorm:"size:100;index" validate:"max=100"`
	ConsumptionQty *float64 `json:"consumptionQty"`
	WastagePercent *float64 `json:"wastagePercent"`
}

func (SapBom) TableName() string { return "sap_bom" }

func (b *SapBom) Validate() error               { return validateStruct(b) }
func (b *SapBom) BeforeCreate(_ *gorm.DB) error { return b.Validate() }
func (b *SapBom) BeforeUpdate(_ *gorm.DB) error { return b.Validate() }

// SapMaterial is one Material Master row, keyed by its SAP material code.
type SapMaterial struct {
	BaseModel
	Plant               string   `json:"plant" gorm:"size:50" validate:"max=50"`
	PurchasingGroup     string   `json:"purchasingGroup" gorm:"size:50" validate:"max=50"`
	MrpType             string   `json:"mrpType" gorm:"size:50" validate:"max=50"`
	MaterialGroup       string   `json:"materialGroup" gorm:"size:100" validate:"max=100"`
	Material            string   `json:"material" gorm:"size:100;index" validate:"required,max=100"`
	MaterialDescription string   `json:"materialDescription" gorm:"size:255" validate:"max=255"`
	Price               *float64 `json:"price" validate:"omitempty,gte=0"`
	MaterialType        string   `json:"materialType" gorm:"size:50" validate:"max=50"`
	ValuationClass      string   `json:"valuationClass" gorm:"size:50" validate:"max=50"`
	PriceControl        string   `json:"priceControl" gorm:"size:50" validate:"max=50"`
	PriceUnit           string   `json:"priceUnit" gorm:"size:50" validate:"max=50"`
	BaseUnitOfMeasure   string   `json:"baseUnitOfMeasure" gorm:"size:50" validate:"max=50"`
	Currency            string   `json:"currency" gorm:"size:10" validate:"max=10"`
	ValuationType       string   `json:"valuationType" gorm:"size:50" validate:"max=50"`
	AbcIndicator        string   `json:"abcIndicator" gorm:"size:10" validate:"max=10"`
	SapCreatedBy        string   `json:"sapCreatedBy" gorm:"size:100" validate:"max=100"`
	LastChange          string   `json:"lastChange" gorm:"size:50" validate:"max=50"`
}

func (SapMaterial) TableName() string { return "sap_material_master" }

func (m *SapMaterial) Validate() error               { return validateStruct(m) }
func (m *SapMaterial) BeforeCreate(_ *gorm.DB) error { return m.Validate() }
func (m *SapMaterial) BeforeUpdate(_ *gorm.DB) error { return m.Validate() }

// Material request statuses, numbered like Supplier's 30_supplier_*.
const (
	MaterialRequestPending  = "40_matreq_pending"
	MaterialRequestApproved = "41_matreq_approved"
	MaterialRequestRejected = "42_matreq_rejected"
)

// Material request kinds: what approving one adds.
const (
	// MaterialRequestKindSapMaterial adds a SAP Material Master row (the
	// SAP team's own requests; every request made before kinds existed).
	MaterialRequestKindSapMaterial = "sap_material"
	// MaterialRequestKindTrimCategory adds a material master list row
	// (MaterialMasterList, section "trim", "packing" or "mis") — asked for from the Cost
	// Details page's Add Stitching / Finishing & Packing Trim / Value Addition when a
	// Category is missing.
	MaterialRequestKindTrimCategory = "trim_category"
)

// MaterialRequest asks the SAP team to add something. A sap_material
// request adds a material to the Material Master (SapMaterialID); a
// trim_category one adds Category / Type / Construction to the Trims
// Material Master (MasterListID). Rejecting either records why
// (DecisionNote).
type MaterialRequest struct {
	BaseModel
	Kind                string     `json:"kind" gorm:"size:20;not null;default:sap_material;index" validate:"omitempty,oneof=sap_material trim_category"`
	Material            string     `json:"material" gorm:"size:100;index" validate:"required,max=100"`
	MaterialDescription string     `json:"materialDescription" validate:"max=2000"`
	Quantity            int        `json:"quantity" validate:"gte=0"`
	RequestedBy         string     `json:"requestedBy" gorm:"size:150" validate:"max=150"`
	RequestDate         string     `json:"requestDate" gorm:"size:20" validate:"omitempty,isodate"`
	Status              string     `json:"status" gorm:"size:40;index;default:40_matreq_pending" validate:"omitempty,oneof=40_matreq_pending 41_matreq_approved 42_matreq_rejected"`
	DecisionNote        string     `json:"decisionNote" validate:"max=2000"`
	DecidedByName       string     `json:"decidedByName" gorm:"size:150"`
	DecidedAt           *time.Time `json:"decidedAt"`
	SapMaterialID       *uint      `json:"sapMaterialId,omitempty" gorm:"index"`

	// A trim_category request's master-list row; Material repeats Category
	// so the request list reads the same for both kinds.
	Section      string `json:"section,omitempty" gorm:"size:20"`
	Category     string `json:"category,omitempty" gorm:"size:150" validate:"max=150"`
	Type         string `json:"type,omitempty" gorm:"size:255" validate:"max=255"`
	Construction string `json:"construction,omitempty" gorm:"size:255" validate:"max=255"`
	MasterListID *uint  `json:"masterListId,omitempty" gorm:"index"`
}

func (MaterialRequest) TableName() string { return "material_requests" }

func (r *MaterialRequest) Validate() error               { return validateStruct(r) }
func (r *MaterialRequest) BeforeCreate(_ *gorm.DB) error { return r.Validate() }
func (r *MaterialRequest) BeforeUpdate(_ *gorm.DB) error { return r.Validate() }
