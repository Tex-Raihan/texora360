package dto

// MonthlyCapacityMonthDTO is one month's row on the "Monthly Capacity
// Overview" grid — raw fields, matching monthly_capacity's columns 1:1.
// TotalMonthlyCapacity is computed by the backend on save
// (models.MonthlyCapacity.BeforeSave); a value sent in a PUT is ignored.
type MonthlyCapacityMonthDTO struct {
	Month int16 `json:"month"`

	WorkingDays          int     `json:"workingDays"`
	SewingLines          int     `json:"sewingLines"`
	MachinesPerLine      int     `json:"machinesPerLine"`
	ManpowerPerLine      int     `json:"manpowerPerLine"`
	WorkingHoursDay      float64 `json:"workingHoursDay"`
	LineEfficiencyPct    float64 `json:"lineEfficiencyPct"`
	TotalMonthlyCapacity float64 `json:"totalMonthlyCapacity"`
}

// MonthlyCapacityUpsertRequest is the PUT /factories/:factoryId/capacity/:year
// body — up to 12 month rows. Only the months present are upserted; any
// month omitted is left untouched (see controllers/monthly_capacity_controller.go).
type MonthlyCapacityUpsertRequest struct {
	Months []MonthlyCapacityMonthDTO `json:"months"`
}
