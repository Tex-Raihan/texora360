package dto

// CapacityBoardDTO is the whole GET /capacity-board payload — every
// section of the Capacity Board page in one response, so the page makes a
// single request. Every booked figure carries all its measures (minutes,
// qty, FOB, CM, machine earning) at once, so the page's MIN/QTY/FOB/CM/
// MC Earning toggles switch client-side without another round trip.
//
// Values are raw numbers (no formatting, no "K"/"M" suffixes); percentages
// are 0-100. Year/month pairs are calendar values; the board year is a
// fiscal year starting in April (models.FiscalYearStartMonth), so Months
// runs Apr … Mar and Quarters are Q1 Apr–Jun … Q4 Jan–Mar. Every formula
// is documented in models/capacity_formulas.go.
type CapacityBoardDTO struct {
	Filters CapacityBoardFiltersDTO `json:"filters"`
	// UnmatchedBookings: order lines in the board year whose factory name
	// matches no factory, so they're left out of every figure.
	UnmatchedBookings int                         `json:"unmatchedBookings"`
	Kpis              CapacityBoardKpisDTO        `json:"kpis"`
	Months            []CapacityBoardMonthDTO     `json:"months"`
	Quarters          []CapacityBoardQuarterDTO   `json:"quarters"`
	Heatmap           CapacityBoardHeatmapDTO     `json:"heatmap"`
	Performance       CapacityBoardPerformanceDTO `json:"performance"`
	BuyerWise         CapacityBoardBreakdownDTO   `json:"buyerWise"`
	CategoryWise      CapacityBoardBreakdownDTO   `json:"categoryWise"`
	// The same two tables for one booking status only (the status toggle's
	// Confirmed / Projection; BuyerWise / CategoryWise are its "All").
	BuyerWiseConfirmed     CapacityBoardBreakdownDTO `json:"buyerWiseConfirmed"`
	BuyerWiseProjection    CapacityBoardBreakdownDTO `json:"buyerWiseProjection"`
	CategoryWiseConfirmed  CapacityBoardBreakdownDTO `json:"categoryWiseConfirmed"`
	CategoryWiseProjection CapacityBoardBreakdownDTO `json:"categoryWiseProjection"`
	// Factories / Buyers: the factory and buyer filters' options. Buyers
	// are every buyer with a booking in the board year (any factory), so
	// the list doesn't shrink as the filters narrow the board.
	Factories []CapacityBoardFactoryDTO `json:"factories"`
	Buyers    []CapacityBoardBuyerDTO   `json:"buyers"`
}

// YearMonthDTO is one calendar month.
type YearMonthDTO struct {
	Year  int   `json:"year"`
	Month int16 `json:"month"`
}

// CapacityBoardFiltersDTO echoes back the filters the response was built
// for, with defaults resolved. PeriodMonths are the months the KPI cards,
// Performance Overview and breakdown period totals cover: the chosen
// months, else every month of the chosen quarters, else the whole year
// (sorted; not necessarily contiguous). PeriodFrom/PeriodTo are its first
// and last month.
//
// FactoryID / Quarter / Month are the single-value forms, set only when
// exactly one factory / quarter (and no month) / month is chosen.
type CapacityBoardFiltersDTO struct {
	FactoryID    *uint          `json:"factoryId"`
	FactoryIDs   []uint         `json:"factoryIds"`
	BuyerIDs     []uint         `json:"buyerIds"`
	Year         int            `json:"year"`
	Quarter      int            `json:"quarter,omitempty"`
	Month        int16          `json:"month,omitempty"`
	Quarters     []int          `json:"quarters"`
	Months       []int16        `json:"months"`
	PeriodMonths []YearMonthDTO `json:"periodMonths"`
	PeriodFrom   YearMonthDTO   `json:"periodFrom"`
	PeriodTo     YearMonthDTO   `json:"periodTo"`
}

// CapacityBookedDTO is one booked amount in every unit the board can show.
// Minutes/Qty/FobValue/CmValue are sums; McEarning is the simple average of
// the bookings' entered machine earning.
type CapacityBookedDTO struct {
	Minutes   float64 `json:"minutes"`
	Qty       float64 `json:"qty"`
	FobValue  float64 `json:"fobValue"`
	CmValue   float64 `json:"cmValue"`
	McEarning float64 `json:"mcEarning"`
}

// CapacityBoardKpisDTO is the top row of stat cards, for the filtered period.
type CapacityBoardKpisDTO struct {
	CapacityMinutes float64           `json:"capacityMinutes"`
	CapacityQty     float64           `json:"capacityQty"`
	Confirmed       CapacityBookedDTO `json:"confirmed"`
	Projection      CapacityBookedDTO `json:"projection"`
	OpenMinutes     float64           `json:"openMinutes"`
	OpenQty         float64           `json:"openQty"`

	UtilizationPct             float64 `json:"utilizationPct"`
	UtilizationVsLastYearPp    float64 `json:"utilizationVsLastYearPp"`
	LineEfficiencyPct          float64 `json:"lineEfficiencyPct"`
	LineEfficiencyVsLastYearPp float64 `json:"lineEfficiencyVsLastYearPp"`
}

// CapacityBoardMonthDTO is one row of the Capacity Summary (Monthly) table
// and one bar group of the Monthly Projection & Open Capacity chart.
type CapacityBoardMonthDTO struct {
	YearMonthDTO
	WorkingDays int `json:"workingDays"`

	CapacityMinutes float64           `json:"capacityMinutes"`
	CapacityQty     float64           `json:"capacityQty"`
	CapacityFob     float64           `json:"capacityFob"`
	CapacityCm      float64           `json:"capacityCm"`
	Confirmed       CapacityBookedDTO `json:"confirmed"`
	Projection      CapacityBookedDTO `json:"projection"`
	OpenMinutes     float64           `json:"openMinutes"`
	OpenQty         float64           `json:"openQty"`
	OpenFob         float64           `json:"openFob"`
	OpenCm          float64           `json:"openCm"`

	ConfirmedPct   float64 `json:"confirmedPct"`
	ProjectionPct  float64 `json:"projectionPct"`
	OpenPct        float64 `json:"openPct"`
	UtilizationPct float64 `json:"utilizationPct"`

	LastYearUtilizationPct float64 `json:"lastYearUtilizationPct"`
	VsLastYearPp           float64 `json:"vsLastYearPp"`

	// The same Confirmed / Projection / Open shares, but of the month's
	// capacity in pieces, FOB and CM (the fields above are in minutes).
	QtyShare CapacityShareDTO `json:"qtyShare"`
	FobShare CapacityShareDTO `json:"fobShare"`
	CmShare  CapacityShareDTO `json:"cmShare"`
}

// CapacityShareDTO: Confirmed / Projection / Open as a % of capacity in one
// unit, plus that unit's utilization — (Confirmed + Projection) ÷ Capacity
// — against the same month last fiscal year, for the "vs last FY" column.
type CapacityShareDTO struct {
	ConfirmedPct  float64 `json:"confirmedPct"`
	ProjectionPct float64 `json:"projectionPct"`
	OpenPct       float64 `json:"openPct"`

	UtilizationPct         float64 `json:"utilizationPct"`
	LastYearUtilizationPct float64 `json:"lastYearUtilizationPct"`
	VsLastYearPp           float64 `json:"vsLastYearPp"` // percentage points
}

// CapacityBoardQuarterDTO is one donut card of Capacity Trend (Quarterly).
type CapacityBoardQuarterDTO struct {
	Quarter int          `json:"quarter"`
	From    YearMonthDTO `json:"from"`
	To      YearMonthDTO `json:"to"`

	CapacityMinutes   float64 `json:"capacityMinutes"`
	ConfirmedMinutes  float64 `json:"confirmedMinutes"`
	ProjectionMinutes float64 `json:"projectionMinutes"`
	OpenMinutes       float64 `json:"openMinutes"`

	ConfirmedPct   float64 `json:"confirmedPct"`
	ProjectionPct  float64 `json:"projectionPct"`
	OpenPct        float64 `json:"openPct"`
	UtilizationPct float64 `json:"utilizationPct"`

	LastYearCapacityMinutes float64 `json:"lastYearCapacityMinutes"`
	LastYearBookedMinutes   float64 `json:"lastYearBookedMinutes"`
	LastYearUtilizationPct  float64 `json:"lastYearUtilizationPct"`
	VsLastYearPp            float64 `json:"vsLastYearPp"`

	// The same donut in pieces, for the QTY toggle.
	CapacityQty         float64          `json:"capacityQty"`
	ConfirmedQty        float64          `json:"confirmedQty"`
	ProjectionQty       float64          `json:"projectionQty"`
	OpenQty             float64          `json:"openQty"`
	LastYearCapacityQty float64          `json:"lastYearCapacityQty"`
	LastYearBookedQty   float64          `json:"lastYearBookedQty"`
	QtyShare            CapacityShareDTO `json:"qtyShare"`
}

// CapacityBoardHeatmapDTO is Capacity Summary (Next 6 Months): one row per
// factory, one utilization % per month in Months (same order).
type CapacityBoardHeatmapDTO struct {
	Months []YearMonthDTO               `json:"months"`
	Rows   []CapacityBoardHeatmapRowDTO `json:"rows"`
}

type CapacityBoardHeatmapRowDTO struct {
	FactoryID      uint      `json:"factoryId"`
	FactoryName    string    `json:"factoryName"`
	UtilizationPct []float64 `json:"utilizationPct"`
}

// CapacityBoardPerformanceDTO is Performance Overview: each metric's value
// from the monthly performance entries for PeriodFrom..PeriodTo (the
// board's KPI period — whole fiscal year by default, or the selected
// quarter/month) against the same months last year.
type CapacityBoardPerformanceDTO struct {
	PeriodFrom YearMonthDTO             `json:"periodFrom"`
	PeriodTo   YearMonthDTO             `json:"periodTo"`
	Metrics    []CapacityBoardMetricDTO `json:"metrics"`
}

type CapacityBoardMetricDTO struct {
	Key           string  `json:"key"`
	Label         string  `json:"label"`
	Value         float64 `json:"value"`
	LastYearValue float64 `json:"lastYearValue"`
	ChangePct     float64 `json:"changePct"`
}

// CapacityBoardBreakdownDTO is the Buyer Wise / Product Category wise
// Status table: one row per buyer/category with 12 month cells (Months[0]
// is the board year's first month) plus a row total, and a grand-total row.
// BuyerWise / CategoryWise include both confirmed and projection bookings;
// the *Confirmed / *Projection variants hold only that status's bookings
// (Block Capacity counts as Projection).
type CapacityBoardBreakdownDTO struct {
	Rows       []CapacityBoardBreakdownRowDTO `json:"rows"`
	GrandTotal CapacityBoardBreakdownRowDTO   `json:"grandTotal"`
}

type CapacityBoardBreakdownRowDTO struct {
	// ID is the buyer id for buyer rows; 0 for category rows and the grand total.
	ID     uint                `json:"id,omitempty"`
	Label  string              `json:"label"`
	Months []CapacityBookedDTO `json:"months"`
	Total  CapacityBookedDTO   `json:"total"`
	// QuarterTotals: the row's totals per fiscal quarter (QuarterTotals[0]
	// = Q1, the board year's first 3 months), for a quarter-filtered table
	// — MC Earning is an average, so it can't be added up from Months.
	QuarterTotals []CapacityBookedDTO `json:"quarterTotals"`
	// PeriodTotal: the row's total over the board's period months
	// (CapacityBoardFiltersDTO.PeriodMonths) — the whole year by default.
	PeriodTotal CapacityBookedDTO `json:"periodTotal"`
}

// CapacityBoardYearDTO is the GET /capacity-board/year payload — one
// fiscal year of the board already calculated for every factory scope
// (all factories, and each factory on its own) and every period (the
// year, each quarter, each month), so the page switches factory /
// quarter / month client-side by picking a slice, with no further
// requests and no formulas of its own.
type CapacityBoardYearDTO struct {
	Year int `json:"year"`
	// UnmatchedBookings: order lines in the board year whose factory name
	// matches no factory (the same for every scope).
	UnmatchedBookings int `json:"unmatchedBookings"`
	// Factories: every factory, sorted by name — the factory filter's options.
	Factories []CapacityBoardFactoryDTO `json:"factories"`
	// Heatmap: every factory with capacity or bookings in the next 6 months
	// (the all-factories heatmap); a factory filter shows just its row.
	Heatmap CapacityBoardHeatmapDTO `json:"heatmap"`
	// Scopes: all factories first (FactoryID null), then one per factory in
	// Factories order.
	Scopes []CapacityBoardScopeDTO `json:"scopes"`
}

type CapacityBoardFactoryDTO struct {
	ID   uint   `json:"id"`
	Name string `json:"name"` // short name, else full name
}

// CapacityBoardBuyerDTO is one buyer filter option.
type CapacityBoardBuyerDTO struct {
	ID   uint   `json:"id"`
	Name string `json:"name"`
}

// CapacityBoardScopeDTO is the board for one factory scope. Months,
// Quarters and the breakdowns always cover the whole fiscal year, exactly
// as on CapacityBoardDTO; Kpis and Performance are given for every period
// the filter can select.
type CapacityBoardScopeDTO struct {
	FactoryID    *uint                               `json:"factoryId"`
	Months       []CapacityBoardMonthDTO             `json:"months"`
	Quarters     []CapacityBoardQuarterDTO           `json:"quarters"`
	Kpis         CapacityBoardKpisByPeriodDTO        `json:"kpis"`
	Performance  CapacityBoardPerformanceByPeriodDTO `json:"performance"`
	BuyerWise    CapacityBoardBreakdownDTO           `json:"buyerWise"`
	CategoryWise CapacityBoardBreakdownDTO           `json:"categoryWise"`
	// One booking status only, as on CapacityBoardDTO.
	BuyerWiseConfirmed     CapacityBoardBreakdownDTO `json:"buyerWiseConfirmed"`
	BuyerWiseProjection    CapacityBoardBreakdownDTO `json:"buyerWiseProjection"`
	CategoryWiseConfirmed  CapacityBoardBreakdownDTO `json:"categoryWiseConfirmed"`
	CategoryWiseProjection CapacityBoardBreakdownDTO `json:"categoryWiseProjection"`
}

// CapacityBoardKpisByPeriodDTO: the stat cards for the whole year, each
// fiscal quarter (Quarters[0] = Q1) and each month (Months[0] = the
// year's first month, April).
type CapacityBoardKpisByPeriodDTO struct {
	Year     CapacityBoardKpisDTO   `json:"year"`
	Quarters []CapacityBoardKpisDTO `json:"quarters"`
	Months   []CapacityBoardKpisDTO `json:"months"`
}

// CapacityBoardPerformanceByPeriodDTO: Performance Overview for the same
// periods as CapacityBoardKpisByPeriodDTO.
type CapacityBoardPerformanceByPeriodDTO struct {
	Year     CapacityBoardPerformanceDTO   `json:"year"`
	Quarters []CapacityBoardPerformanceDTO `json:"quarters"`
	Months   []CapacityBoardPerformanceDTO `json:"months"`
}
