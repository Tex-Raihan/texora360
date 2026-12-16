package models

type FeasibilitySubModel struct {
	ProductID          uint    `json:"productId" gorm:"uniqueIndex:ux_feasibilitysub_prod_day"`
	Days               int     `json:"days"      gorm:"uniqueIndex:ux_feasibilitysub_prod_day"`
	ProductionDay      int     `json:"productionDay"` // production Day
	TargetEff          float64 `json:"TargetEff"`
	SetupLossHr        float64 `json:"setupLosshr"` // Set-up Loss hour
	UtilizedHr         float64 `json:"utilizedhr"`  // Utilized hour
	TotalTargetEff     float64 `json:"totalTargetEff"`
	TotalProductionDay float64 `json:"totalproductionDay"`
	TotalSetupLossHr   float64 `json:"totalsetupLosshr"`
	TotalUtilizedHr    float64 `json:"totalutilizedhr"`
	BaseModel
}
