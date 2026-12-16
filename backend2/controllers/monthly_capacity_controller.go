package controllers

// MonthlyCapacity: the "Monthly Capacity Overview" 12-month (Jan-Dec)
// data-entry grid for a given factory + year. Bespoke handlers (not
// BaseController/GenericService) since the shape here — a whole-year
// array PUT that upserts per-month rows in one transaction, plus a
// gap-filled GET — doesn't fit generic single-row CRUD.
//
// Only RAW input fields are read from the request body (see
// dto.MonthlyCapacityMonthDTO). TotalMonthlyCapacity is returned but never
// taken from the client — models.MonthlyCapacity.BeforeSave computes it
// from the raw fields on every save (formula in
// models/capacity_formulas.go). If a
// caller sends extra/unknown JSON fields the backend doesn't declare,
// Go's encoding/json silently ignores them when decoding, so no extra
// stripping logic is needed.

import (
	"errors"
	"log/slog"
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/httpx"
	"backend2/models"
)

// parseFactoryAndYear reads/validates the :id (factory id) and :year path
// params shared by every capacity/performance/overview route, and
// confirms the factory exists (404 otherwise). Returns ok=false after
// already writing the error response.
//
// The route param is :id rather than :factoryId — gin's router rejects
// two different wildcard names at the same tree position, and
// /factories/:id is already registered (see routes/routes.go).
func parseFactoryAndYear(c *gin.Context) (factoryID uint, year int, ok bool) {
	factoryID, year, ok = parseFactoryIDAndYearParams(c)
	if !ok {
		return 0, 0, false
	}

	var factory models.Factory
	if err := config.DB.Select("id").First(&factory, factoryID).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			httpx.Fail(c, http.StatusNotFound, "factory_not_found", "factory not found")
			return 0, 0, false
		}
		httpx.Fail(c, http.StatusInternalServerError, "factory_lookup_failed", "failed to look up factory")
		return 0, 0, false
	}

	return factoryID, year, true
}

// parseFactoryIDAndYearParams is parseFactoryAndYear's path-param half
// only — it doesn't require the factory to still exist. Used where a
// soft-deleted factory's leftover rows must still be reachable (deleting
// its configuration).
func parseFactoryIDAndYearParams(c *gin.Context) (factoryID uint, year int, ok bool) {
	fid, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_factory_id", "factory id must be a positive integer")
		return 0, 0, false
	}

	year, err = strconv.Atoi(c.Param("year"))
	if err != nil || year < 2000 || year > 2100 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_year", "year must be between 2000 and 2100")
		return 0, 0, false
	}

	return uint(fid), year, true
}

// validateMonthRow checks the shared range rules (month 1-12, percentages
// 0-100, every numeric field >= 0) common to both capacity and
// performance month rows.
func validateMonthRow(month int16, fields map[string]float64, percentFields map[string]float64) *httpx.ErrorBody {
	if month < 1 || month > 12 {
		return newErrorBody("invalid_month", "month must be between 1 and 12")
	}
	for name, v := range fields {
		if v < 0 {
			return newErrorBody("invalid_field", name+" must be >= 0")
		}
	}
	for name, v := range percentFields {
		if v < 0 || v > 100 {
			return newErrorBody("invalid_percentage", name+" must be between 0 and 100")
		}
	}
	return nil
}

func newErrorBody(code, message string) *httpx.ErrorBody {
	body := &httpx.ErrorBody{}
	body.Error.Code = code
	body.Error.Message = message
	return body
}

func failBody(c *gin.Context, status int, body *httpx.ErrorBody) {
	c.JSON(status, body)
}

// monthlyCapacityDefaults returns the 12 zero-value rows (month 1-12) a
// gap-filled GET starts from before overlaying whatever rows exist.
func monthlyCapacityDefaults() []dto.MonthlyCapacityMonthDTO {
	rows := make([]dto.MonthlyCapacityMonthDTO, 12)
	for i := range rows {
		rows[i] = dto.MonthlyCapacityMonthDTO{Month: int16(i + 1)}
	}
	return rows
}

// GetMonthlyCapacity handles GET /factories/:id/capacity/:year —
// returns all 12 months, filling any month with no stored row with
// zero-value defaults rather than erroring.
func GetMonthlyCapacity(c *gin.Context) {
	factoryID, year, ok := parseFactoryAndYear(c)
	if !ok {
		return
	}

	var rows []models.MonthlyCapacity
	if err := config.DB.
		Where("factory_id = ? AND year = ?", factoryID, year).
		Order("month ASC").
		Find(&rows).Error; err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "capacity_query_failed", "failed to load monthly capacity")
		return
	}

	months := monthlyCapacityDefaults()
	for _, r := range rows {
		if r.Month < 1 || r.Month > 12 {
			continue
		}
		months[r.Month-1] = dto.MonthlyCapacityMonthDTO{
			Month:                r.Month,
			WorkingDays:          r.WorkingDays,
			SewingLines:          r.SewingLines,
			MachinesPerLine:      r.MachinesPerLine,
			ManpowerPerLine:      r.ManpowerPerLine,
			WorkingHoursDay:      r.WorkingHoursDay,
			LineEfficiencyPct:    r.LineEfficiencyPct,
			TotalMonthlyCapacity: r.TotalMonthlyCapacity,
		}
	}

	httpx.OK(c, months)
}

// PutMonthlyCapacity handles PUT /factories/:id/capacity/:year —
// upserts each month row given in the body inside one transaction (all
// months succeed or none do), using ON CONFLICT (factory_id, year, month)
// DO UPDATE. Months not present in the body are left untouched. Responds
// with the full, freshly-reloaded 12-month set.
func PutMonthlyCapacity(c *gin.Context) {
	factoryID, year, ok := parseFactoryAndYear(c)
	if !ok {
		return
	}

	claims, ok := requireClaims(c)
	if !ok {
		return
	}

	var req dto.MonthlyCapacityUpsertRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	seen := make(map[int16]bool, len(req.Months))
	rows := make([]models.MonthlyCapacity, 0, len(req.Months))
	for _, m := range req.Months {
		if errBody := validateMonthRow(m.Month,
			map[string]float64{
				"workingDays":     float64(m.WorkingDays),
				"sewingLines":     float64(m.SewingLines),
				"machinesPerLine": float64(m.MachinesPerLine),
				"manpowerPerLine": float64(m.ManpowerPerLine),
				"workingHoursDay": m.WorkingHoursDay,
			},
			map[string]float64{"lineEfficiencyPct": m.LineEfficiencyPct},
		); errBody != nil {
			failBody(c, http.StatusBadRequest, errBody)
			return
		}
		if seen[m.Month] {
			httpx.Fail(c, http.StatusBadRequest, "duplicate_month", "duplicate month in request body")
			return
		}
		seen[m.Month] = true

		rows = append(rows, models.MonthlyCapacity{
			FactoryID:         factoryID,
			Year:              year,
			Month:             m.Month,
			WorkingDays:       m.WorkingDays,
			SewingLines:       m.SewingLines,
			MachinesPerLine:   m.MachinesPerLine,
			ManpowerPerLine:   m.ManpowerPerLine,
			WorkingHoursDay:   m.WorkingHoursDay,
			LineEfficiencyPct: m.LineEfficiencyPct,
			// TotalMonthlyCapacity: computed in MonthlyCapacity.BeforeSave.
			UpdatedBy: &claims.UserID,
		})
	}

	// The stored month set before the upsert, for the audit diff.
	var beforeRows []models.MonthlyCapacity
	config.DB.Where("factory_id = ? AND year = ?", factoryID, year).Order("month ASC").Find(&beforeRows)

	if len(rows) > 0 {
		err := config.DB.Transaction(func(tx *gorm.DB) error {
			return tx.Clauses(clause.OnConflict{
				Columns: []clause.Column{{Name: "factory_id"}, {Name: "year"}, {Name: "month"}},
				// ux_monthly_capacity_factory_year_month is a PARTIAL unique
				// index (WHERE deleted_at IS NULL — see migration 0020,
				// needed once MonthlyCapacity embeds BaseModel's soft
				// delete). Postgres requires ON CONFLICT's target to name
				// the same predicate as the index it's matching, or it
				// fails with "no unique or exclusion constraint matching
				// the ON CONFLICT specification" — TargetWhere adds that.
				TargetWhere: clause.Where{Exprs: []clause.Expression{clause.Expr{SQL: "deleted_at IS NULL"}}},
				DoUpdates: clause.AssignmentColumns([]string{
					"working_days", "sewing_lines", "machines_per_line", "manpower_per_line",
					"working_hours_day", "line_efficiency_pct", "total_monthly_capacity",
					"updated_by", "updated_at",
				}),
			}).Create(&rows).Error
		})
		if err != nil {
			httpx.Fail(c, http.StatusInternalServerError, "capacity_save_failed", "failed to save monthly capacity")
			return
		}
	}

	slog.Info("monthly_capacity.put",
		"factory_id", factoryID, "year", year, "updated_by", claims.UserID, "months", len(rows))

	var afterRows []models.MonthlyCapacity
	config.DB.Where("factory_id = ? AND year = ?", factoryID, year).Order("month ASC").Find(&afterRows)
	logMonthGridActivity(c, "monthlycapacity", factoryID, year, beforeRows, afterRows)

	GetMonthlyCapacity(c)
}
