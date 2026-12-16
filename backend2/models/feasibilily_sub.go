package models

import "gorm.io/gorm"

type FeasibilitySubModel struct {
	CostSheetID        uint    `json:"costSheetId" gorm:"uniqueIndex:ux_feasibilitysub_cs_day" validate:"required"`
	Days               int     `json:"days"      gorm:"uniqueIndex:ux_feasibilitysub_prod_day" validate:"gte=0"`
	ProductionDay      int     `json:"productionDay" validate:"gte=0"` // production Day
	TargetEff          float64 `json:"TargetEff"`
	SetupLossHr        float64 `json:"setupLosshr" validate:"gte=0"` // Set-up Loss hour
	UtilizedHr         float64 `json:"utilizedhr" validate:"gte=0"`  // Utilized hour
	TotalTargetEff     float64 `json:"totalTargetEff"`
	TotalProductionDay float64 `json:"totalproductionDay" validate:"gte=0"`
	TotalSetupLossHr   float64 `json:"totalsetupLosshr" validate:"gte=0"`
	TotalUtilizedHr    float64 `json:"totalutilizedhr" validate:"gte=0"`
	BaseModel
}

// ImmutableFields: costSheetId is chosen once at creation and never
// changed afterward — see registry.go's CheckCreate wiring for the
// parent-exists check.
func (f *FeasibilitySubModel) ImmutableFields() []string { return []string{"costSheetId"} }

func (f *FeasibilitySubModel) Validate() error               { return validateStruct(f) }
func (f *FeasibilitySubModel) BeforeCreate(_ *gorm.DB) error { return f.Validate() }
func (f *FeasibilitySubModel) BeforeUpdate(_ *gorm.DB) error { return f.Validate() }
