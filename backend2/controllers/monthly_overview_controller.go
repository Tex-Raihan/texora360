package controllers

// GetMonthlyOverview handles GET /factories/:id/overview/:year — a
// LEFT JOIN of monthly_capacity and monthly_performance on
// (factory_id, year, month), returned as 12 months with both tables' raw
// fields side by side. The frontend computes both derived totals
// (Total Monthly Capacity (Min) and P&L ($M)) from this combined payload;
// nothing is calculated here.

import (
	"net/http"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/httpx"
)

// monthlyOverviewRow mirrors one JOIN result row — sql.NullXxx isn't
// needed since every numeric column defaults to 0 in the DB and a LEFT
// JOIN miss just leaves Go zero values via COALESCE below.
type monthlyOverviewRow struct {
	Month int16

	WorkingDays          int
	SewingLines          int
	MachinesPerLine      int
	ManpowerPerLine      int
	WorkingHoursDay      float64
	LineEfficiencyPct    float64
	TotalMonthlyCapacity float64

	UtilizationPct    float64
	WorkingHours      float64
	EpmUsd            float64
	Smv               float64
	MachineEarningUsd float64
	SalesMusd         float64
	CogsMusd          float64
	ExpenseMusd       float64
	OthersMusd        float64
}

func GetMonthlyOverview(c *gin.Context) {
	factoryID, year, ok := parseFactoryAndYear(c)
	if !ok {
		return
	}

	// Query both directions (capacity LEFT JOIN performance, and
	// performance LEFT JOIN capacity restricted to months with no
	// capacity row) so a month with only a performance row still shows
	// up — a plain one-way LEFT JOIN would silently drop it.
	var results []monthlyOverviewRow
	const selectCols = `
		COALESCE(mc.month, mp.month) AS month,
		COALESCE(mc.working_days, 0) AS working_days,
		COALESCE(mc.sewing_lines, 0) AS sewing_lines,
		COALESCE(mc.machines_per_line, 0) AS machines_per_line,
		COALESCE(mc.manpower_per_line, 0) AS manpower_per_line,
		COALESCE(mc.working_hours_day, 0) AS working_hours_day,
		COALESCE(mc.line_efficiency_pct, 0) AS line_efficiency_pct,
		COALESCE(mc.total_monthly_capacity, 0) AS total_monthly_capacity,
		COALESCE(mp.utilization_pct, 0) AS utilization_pct,
		COALESCE(mp.working_hours, 0) AS working_hours,
		COALESCE(mp.epm_usd, 0) AS epm_usd,
		COALESCE(mp.smv, 0) AS smv,
		COALESCE(mp.machine_earning_usd, 0) AS machine_earning_usd,
		COALESCE(mp.sales_musd, 0) AS sales_musd,
		COALESCE(mp.cogs_musd, 0) AS cogs_musd,
		COALESCE(mp.expense_musd, 0) AS expense_musd,
		COALESCE(mp.others_musd, 0) AS others_musd
	`

	err := config.DB.Table("monthly_capacity AS mc").
		Select(selectCols).
		Joins(`LEFT JOIN monthly_performance AS mp
			ON mp.factory_id = mc.factory_id AND mp.year = mc.year AND mp.month = mc.month`).
		Where("mc.factory_id = ? AND mc.year = ?", factoryID, year).
		Scan(&results).Error
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "overview_query_failed", "failed to load monthly overview")
		return
	}

	var perfOnly []monthlyOverviewRow
	err = config.DB.Table("monthly_performance AS mp").
		Select(selectCols).
		Joins(`LEFT JOIN monthly_capacity AS mc
			ON mc.factory_id = mp.factory_id AND mc.year = mp.year AND mc.month = mp.month`).
		Where("mp.factory_id = ? AND mp.year = ? AND mc.id IS NULL", factoryID, year).
		Scan(&perfOnly).Error
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "overview_query_failed", "failed to load monthly overview")
		return
	}
	results = append(results, perfOnly...)

	months := make([]dto.MonthlyOverviewMonthDTO, 12)
	for i := range months {
		months[i] = dto.MonthlyOverviewMonthDTO{Month: int16(i + 1)}
	}
	for _, r := range results {
		if r.Month < 1 || r.Month > 12 {
			continue
		}
		months[r.Month-1] = dto.MonthlyOverviewMonthDTO{
			Month:                r.Month,
			WorkingDays:          r.WorkingDays,
			SewingLines:          r.SewingLines,
			MachinesPerLine:      r.MachinesPerLine,
			ManpowerPerLine:      r.ManpowerPerLine,
			WorkingHoursDay:      r.WorkingHoursDay,
			LineEfficiencyPct:    r.LineEfficiencyPct,
			TotalMonthlyCapacity: r.TotalMonthlyCapacity,
			UtilizationPct:       r.UtilizationPct,
			WorkingHours:      r.WorkingHours,
			EpmUsd:            r.EpmUsd,
			Smv:               r.Smv,
			MachineEarningUsd: r.MachineEarningUsd,
			SalesMusd:         r.SalesMusd,
			CogsMusd:          r.CogsMusd,
			ExpenseMusd:       r.ExpenseMusd,
			OthersMusd:        r.OthersMusd,
		}
	}

	httpx.OK(c, months)
}
