package controllers

// GetMonthlyCapacityConfigurations handles GET /factory-configurations —
// the Factory Configuration list page's data source: every (factory,
// year) that has at least one monthly_capacity row, across every
// factory, each with its 12 months of raw capacity fields (gap-filled
// with zero for months not yet saved). The frontend computes Total/
// Average/Highest/Lowest Monthly Capacity itself from those raw fields —
// nothing is aggregated here, same contract as the single-factory
// capacity endpoints (monthly_capacity_controller.go).
//
// There is no per-factory/per-year discovery endpoint elsewhere — the
// existing GET /factories/:id/capacity/:year needs the year up front.
// This is the one place that answers "which (factory, year) pairs exist
// at all," so the list page doesn't have to probe every factory across a
// guessed year range.

import (
	"net/http"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/httpx"
	"backend2/models"
)

// factoryYearPair is one distinct (factory_id, year) combination found in
// monthly_capacity.
type factoryYearPair struct {
	FactoryID uint
	Year      int
}

func GetMonthlyCapacityConfigurations(c *gin.Context) {
	var pairs []factoryYearPair
	// Only factories that still exist — a deleted factory's configurations
	// are not listed.
	if err := config.DB.Model(&models.MonthlyCapacity{}).
		Where("factory_id IN (SELECT id FROM factories WHERE deleted_at IS NULL)").
		Distinct("factory_id", "year").
		Order("year DESC, factory_id ASC").
		Scan(&pairs).Error; err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "configurations_query_failed", "failed to load factory configurations")
		return
	}

	if len(pairs) == 0 {
		httpx.OK(c, []dto.MonthlyCapacityConfigurationDTO{})
		return
	}

	factoryIDs := make([]uint, 0, len(pairs))
	seenFactory := make(map[uint]bool, len(pairs))
	for _, p := range pairs {
		if !seenFactory[p.FactoryID] {
			seenFactory[p.FactoryID] = true
			factoryIDs = append(factoryIDs, p.FactoryID)
		}
	}

	var factories []models.Factory
	if err := config.DB.Select("id, full_name, short_name").Where("id IN ?", factoryIDs).Find(&factories).Error; err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "configurations_query_failed", "failed to load factory configurations")
		return
	}
	factoryNames := make(map[uint]string, len(factories))
	for _, f := range factories {
		name := f.ShortName
		if name == "" {
			name = f.FullName
		}
		factoryNames[f.ID] = name
	}

	var rows []models.MonthlyCapacity
	if err := config.DB.
		Where("(factory_id, year) IN (?)", pairKeys(pairs)).
		Order("factory_id ASC, year ASC, month ASC").
		Find(&rows).Error; err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "configurations_query_failed", "failed to load factory configurations")
		return
	}

	type key struct {
		FactoryID uint
		Year      int
	}
	rowsByKey := make(map[key][]models.MonthlyCapacity, len(pairs))
	for _, r := range rows {
		k := key{FactoryID: r.FactoryID, Year: r.Year}
		rowsByKey[k] = append(rowsByKey[k], r)
	}

	out := make([]dto.MonthlyCapacityConfigurationDTO, 0, len(pairs))
	for _, p := range pairs {
		months := make([]dto.MonthlyCapacityMonthDTO, 12)
		for i := range months {
			months[i] = dto.MonthlyCapacityMonthDTO{Month: int16(i + 1)}
		}
		for _, r := range rowsByKey[key{FactoryID: p.FactoryID, Year: p.Year}] {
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

		out = append(out, dto.MonthlyCapacityConfigurationDTO{
			FactoryID:   p.FactoryID,
			FactoryName: factoryNames[p.FactoryID],
			Year:        p.Year,
			Months:      months,
		})
	}

	httpx.OK(c, out)
}

// pairKeys converts the (factory_id, year) pairs already discovered into
// the [][]any shape GORM's "(cols...) IN (?)" placeholder expects.
func pairKeys(pairs []factoryYearPair) [][]any {
	keys := make([][]any, len(pairs))
	for i, p := range pairs {
		keys[i] = []any{p.FactoryID, p.Year}
	}
	return keys
}
