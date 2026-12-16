package models

import "gorm.io/gorm"

type EfficiencyOther struct {
	BaseModel
	DollarRate              float64 `json:"dollarRate"              gorm:"column:dollar_rate"                 validate:"min=0"`
	ProdCostMachinePerMonth float64 `json:"prodCostMachinePerMonth" gorm:"column:prod_cost_machine_per_month" validate:"min=0"`
	WorkDayMonth            float64 `json:"workDayMonth"            gorm:"column:work_day_month"              validate:"min=0"`
	WorkHrsDay              float64 `json:"workHrsDay"              gorm:"column:work_hrs_day"                validate:"min=0"`
}

func (EfficiencyOther) TableName() string { return "efficiency_other" }

func (m *EfficiencyOther) Validate() error { return validateStruct(m) }

func (m *EfficiencyOther) BeforeCreate(_ *gorm.DB) error { return m.Validate() }
func (m *EfficiencyOther) BeforeUpdate(_ *gorm.DB) error { return m.Validate() }
