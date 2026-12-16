package dto

// MonthlyCapacityConfigurationDTO is one row of the Factory Configuration
// list page — one (factory, year) that has at least one monthly_capacity
// row, with the factory's display name plus all 12 months' raw capacity
// fields (gap-filled with zero for any month not yet saved), so the
// frontend can compute Total/Average/Highest/Lowest Monthly Capacity
// itself — nothing is aggregated server-side, same raw-fields-only
// contract as the single-factory endpoints.
type MonthlyCapacityConfigurationDTO struct {
	FactoryID   uint   `json:"factoryId"`
	FactoryName string `json:"factoryName"`
	Year        int    `json:"year"`

	Months []MonthlyCapacityMonthDTO `json:"months"`
}
