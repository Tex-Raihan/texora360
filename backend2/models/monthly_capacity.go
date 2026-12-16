package models

import "gorm.io/gorm"

// MonthlyCapacity is one (factory, year, month) row of the "Monthly
// Capacity Overview" 12-month grid — raw capacity inputs (working days,
// sewing lines, machines/manpower per line, working hours per day, line
// efficiency), plus TotalMonthlyCapacity. Embeds BaseModel like every
// other backend2 domain model (id/created_at/updated_at/soft-delete/
// OU-ownership/version — see models/base.go), plus its own explicit
// UpdatedBy FK for "which user last saved this row," distinct from
// BaseModel's OUId ("who created it").
//
// TotalMonthlyCapacity is computed server-side in BeforeSave below (the
// available minutes the Capacity Board uses as "capacity") — any value a
// client sends for it is overwritten:
//
//	manpowerPerLine × sewingLines × workingHoursDay × 60 × workingDays
//	  × lineEfficiencyPct ÷ 100
//
// See models/capacity_formulas.go (MonthlyCapacityMinutes/AvailableMinutes)
// for the formula and its Excel source.
type MonthlyCapacity struct {
	BaseModel

	FactoryID uint  `json:"factoryId" gorm:"column:factory_id;not null;index:idx_monthly_capacity_factory_year;uniqueIndex:ux_monthly_capacity_factory_year_month,where:deleted_at IS NULL"`
	Year      int   `json:"year" gorm:"not null;index:idx_monthly_capacity_factory_year;uniqueIndex:ux_monthly_capacity_factory_year_month,where:deleted_at IS NULL"`
	Month     int16 `json:"month" gorm:"not null;uniqueIndex:ux_monthly_capacity_factory_year_month,where:deleted_at IS NULL"`

	WorkingDays          int     `json:"workingDays" gorm:"column:working_days;not null;default:0"`
	SewingLines          int     `json:"sewingLines" gorm:"column:sewing_lines;not null;default:0"`
	MachinesPerLine      int     `json:"machinesPerLine" gorm:"column:machines_per_line;not null;default:0"`
	ManpowerPerLine      int     `json:"manpowerPerLine" gorm:"column:manpower_per_line;not null;default:0"`
	WorkingHoursDay      float64 `json:"workingHoursDay" gorm:"column:working_hours_day;not null;default:0"`
	LineEfficiencyPct    float64 `json:"lineEfficiencyPct" gorm:"column:line_efficiency_pct;not null;default:0"`
	TotalMonthlyCapacity float64 `json:"totalMonthlyCapacity" gorm:"column:total_monthly_capacity;not null;default:0"`

	UpdatedBy *uint `json:"updatedBy" gorm:"column:updated_by"`
}

func (MonthlyCapacity) TableName() string { return "monthly_capacity" }

// BeforeSave recomputes TotalMonthlyCapacity from the raw inputs on every
// create/update/upsert, so it can never drift from them.
func (m *MonthlyCapacity) BeforeSave(_ *gorm.DB) error {
	m.TotalMonthlyCapacity = AvailableMinutes(
		MonthlyCapacityMinutes(m.ManpowerPerLine, m.SewingLines, m.WorkingHoursDay, m.WorkingDays),
		m.LineEfficiencyPct,
	)
	return nil
}
