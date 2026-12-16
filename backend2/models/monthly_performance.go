package models

// MonthlyPerformance is one (factory, year, month) row of the
// "Performance Overview" 12-month grid — raw productivity/financial
// inputs only (utilization, working hours, EPM, SMV, machine earning,
// sales/COGS/expense/others). Embeds BaseModel like every other backend2
// domain model (id/created_at/updated_at/soft-delete/OU-ownership/version
// — see models/base.go), plus its own explicit UpdatedBy FK for "which
// user last saved this row," distinct from BaseModel's OUId ("who created
// it").
//
// There is deliberately no PnlMusd field/column — P&L ($M) is computed on
// the frontend as sales - cogs - expense - others; the API only stores
// and returns the raw inputs above.
type MonthlyPerformance struct {
	BaseModel

	FactoryID uint  `json:"factoryId" gorm:"column:factory_id;not null;index:idx_monthly_performance_factory_year;uniqueIndex:ux_monthly_performance_factory_year_month,where:deleted_at IS NULL"`
	Year      int   `json:"year" gorm:"not null;index:idx_monthly_performance_factory_year;uniqueIndex:ux_monthly_performance_factory_year_month,where:deleted_at IS NULL"`
	Month     int16 `json:"month" gorm:"not null;uniqueIndex:ux_monthly_performance_factory_year_month,where:deleted_at IS NULL"`

	UtilizationPct    float64 `json:"utilizationPct" gorm:"column:utilization_pct;not null;default:0"`
	WorkingHours      float64 `json:"workingHours" gorm:"column:working_hours;not null;default:0"`
	EpmUsd            float64 `json:"epmUsd" gorm:"column:epm_usd;not null;default:0"`
	Smv               float64 `json:"smv" gorm:"column:smv;not null;default:0"`
	MachineEarningUsd float64 `json:"machineEarningUsd" gorm:"column:machine_earning_usd;not null;default:0"`
	SalesMusd         float64 `json:"salesMusd" gorm:"column:sales_musd;not null;default:0"`
	CogsMusd          float64 `json:"cogsMusd" gorm:"column:cogs_musd;not null;default:0"`
	ExpenseMusd       float64 `json:"expenseMusd" gorm:"column:expense_musd;not null;default:0"`
	OthersMusd        float64 `json:"othersMusd" gorm:"column:others_musd;not null;default:0"`

	UpdatedBy *uint `json:"updatedBy" gorm:"column:updated_by"`
}

func (MonthlyPerformance) TableName() string { return "monthly_performance" }
