package dto

// MonthlyPerformanceMonthDTO is one month's row on the "Performance
// Overview" grid — raw fields only, matching monthly_performance's
// columns 1:1. No PnlMusd — that's computed on the frontend as
// sales - cogs - expense - others.
type MonthlyPerformanceMonthDTO struct {
	Month int16 `json:"month"`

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

// MonthlyPerformanceUpsertRequest is the PUT
// /factories/:factoryId/performance/:year body — up to 12 month rows.
// Only the months present are upserted; any month omitted is left
// untouched (see controllers/monthly_performance_controller.go).
type MonthlyPerformanceUpsertRequest struct {
	Months []MonthlyPerformanceMonthDTO `json:"months"`
}
