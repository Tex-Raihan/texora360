package controllers

// MonthlyPerformance: the "Performance Overview" 12-month (Jan-Dec)
// data-entry grid for a given factory + year — same shape/conventions as
// MonthlyCapacity (see monthly_capacity_controller.go's package doc);
// shared helpers (parseFactoryAndYear, validateMonthRow, failBody) live
// there.

import (
	"log/slog"
	"net/http"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/httpx"
	"backend2/models"
)

// monthlyPerformanceDefaults returns the 12 zero-value rows (month 1-12)
// a gap-filled GET starts from before overlaying whatever rows exist.
func monthlyPerformanceDefaults() []dto.MonthlyPerformanceMonthDTO {
	rows := make([]dto.MonthlyPerformanceMonthDTO, 12)
	for i := range rows {
		rows[i] = dto.MonthlyPerformanceMonthDTO{Month: int16(i + 1)}
	}
	return rows
}

// GetMonthlyPerformance handles GET /factories/:id/performance/:year
// — returns all 12 months, filling any month with no stored row with
// zero-value defaults rather than erroring.
func GetMonthlyPerformance(c *gin.Context) {
	factoryID, year, ok := parseFactoryAndYear(c)
	if !ok {
		return
	}

	var rows []models.MonthlyPerformance
	if err := config.DB.
		Where("factory_id = ? AND year = ?", factoryID, year).
		Order("month ASC").
		Find(&rows).Error; err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "performance_query_failed", "failed to load monthly performance")
		return
	}

	months := monthlyPerformanceDefaults()
	for _, r := range rows {
		if r.Month < 1 || r.Month > 12 {
			continue
		}
		months[r.Month-1] = dto.MonthlyPerformanceMonthDTO{
			Month:             r.Month,
			UtilizationPct:    r.UtilizationPct,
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

// PutMonthlyPerformance handles PUT /factories/:id/performance/:year
// — same upsert-in-one-transaction pattern as PutMonthlyCapacity, raw
// fields only, no pnl_musd in request or response.
func PutMonthlyPerformance(c *gin.Context) {
	factoryID, year, ok := parseFactoryAndYear(c)
	if !ok {
		return
	}

	claims, ok := requireClaims(c)
	if !ok {
		return
	}

	var req dto.MonthlyPerformanceUpsertRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	seen := make(map[int16]bool, len(req.Months))
	rows := make([]models.MonthlyPerformance, 0, len(req.Months))
	for _, m := range req.Months {
		if errBody := validateMonthRow(m.Month,
			map[string]float64{
				"workingHours":      m.WorkingHours,
				"epmUsd":            m.EpmUsd,
				"smv":               m.Smv,
				"machineEarningUsd": m.MachineEarningUsd,
				"salesMusd":         m.SalesMusd,
				"cogsMusd":          m.CogsMusd,
				"expenseMusd":       m.ExpenseMusd,
				"othersMusd":        m.OthersMusd,
			},
			map[string]float64{"utilizationPct": m.UtilizationPct},
		); errBody != nil {
			failBody(c, http.StatusBadRequest, errBody)
			return
		}
		if seen[m.Month] {
			httpx.Fail(c, http.StatusBadRequest, "duplicate_month", "duplicate month in request body")
			return
		}
		seen[m.Month] = true

		rows = append(rows, models.MonthlyPerformance{
			FactoryID:         factoryID,
			Year:              year,
			Month:             m.Month,
			UtilizationPct:    m.UtilizationPct,
			WorkingHours:      m.WorkingHours,
			EpmUsd:            m.EpmUsd,
			Smv:               m.Smv,
			MachineEarningUsd: m.MachineEarningUsd,
			SalesMusd:         m.SalesMusd,
			CogsMusd:          m.CogsMusd,
			ExpenseMusd:       m.ExpenseMusd,
			OthersMusd:        m.OthersMusd,
			UpdatedBy:         &claims.UserID,
		})
	}

	// The stored month set before the upsert, for the audit diff.
	var beforeRows []models.MonthlyPerformance
	config.DB.Where("factory_id = ? AND year = ?", factoryID, year).Order("month ASC").Find(&beforeRows)

	if len(rows) > 0 {
		err := config.DB.Transaction(func(tx *gorm.DB) error {
			return tx.Clauses(clause.OnConflict{
				Columns: []clause.Column{{Name: "factory_id"}, {Name: "year"}, {Name: "month"}},
				// ux_monthly_performance_factory_year_month is a PARTIAL
				// unique index (WHERE deleted_at IS NULL — see migration
				// 0020, needed once MonthlyPerformance embeds BaseModel's
				// soft delete). Postgres requires ON CONFLICT's target to
				// name the same predicate as the index it's matching, or
				// it fails with "no unique or exclusion constraint
				// matching the ON CONFLICT specification" — TargetWhere
				// adds that.
				TargetWhere: clause.Where{Exprs: []clause.Expression{clause.Expr{SQL: "deleted_at IS NULL"}}},
				DoUpdates: clause.AssignmentColumns([]string{
					"utilization_pct", "working_hours", "epm_usd", "smv", "machine_earning_usd",
					"sales_musd", "cogs_musd", "expense_musd", "others_musd", "updated_by", "updated_at",
				}),
			}).Create(&rows).Error
		})
		if err != nil {
			httpx.Fail(c, http.StatusInternalServerError, "performance_save_failed", "failed to save monthly performance")
			return
		}
	}

	slog.Info("monthly_performance.put",
		"factory_id", factoryID, "year", year, "updated_by", claims.UserID, "months", len(rows))

	var afterRows []models.MonthlyPerformance
	config.DB.Where("factory_id = ? AND year = ?", factoryID, year).Order("month ASC").Find(&afterRows)
	logMonthGridActivity(c, "monthlyperformance", factoryID, year, beforeRows, afterRows)

	GetMonthlyPerformance(c)
}
