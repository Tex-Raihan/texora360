package dto

// MonthlyOverviewMonthDTO is one month's row of the combined
// capacity+performance view (GET /factories/:factoryId/overview/:year) —
// a LEFT JOIN of monthly_capacity and monthly_performance on
// (factory_id, year, month), raw fields from both tables side by side.
// Missing months, and months where only one side has a row, are filled
// with zero-value defaults, same as the individual capacity/performance
// GETs — see controllers/monthly_overview_controller.go.
type MonthlyOverviewMonthDTO struct {
	Month int16 `json:"month"`

	WorkingDays          int     `json:"workingDays"`
	SewingLines          int     `json:"sewingLines"`
	MachinesPerLine      int     `json:"machinesPerLine"`
	ManpowerPerLine      int     `json:"manpowerPerLine"`
	WorkingHoursDay      float64 `json:"workingHoursDay"`
	LineEfficiencyPct    float64 `json:"lineEfficiencyPct"`
	TotalMonthlyCapacity float64 `json:"totalMonthlyCapacity"`

	UtilizationPct    float64 `json:"utilizationPct"`
	WorkingHours      float64 `json:"workingHours"`
	EpmUsd            float64 `json:"epmUsd"`
	Smv               float64 `json:"smv"`
	MachineEarningUsd float64 `json:"machineEarningUsd"`
	SalesMusd         float64 `json:"salesMusd"`
	CogsMusd          float64 `json:"cogsMusd"`
	ExpenseMusd       float64 `json:"expenseMusd"`
	OthersMusd        float64 `json:"othersMusd"`
}
