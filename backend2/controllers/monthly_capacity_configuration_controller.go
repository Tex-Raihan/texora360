package controllers

// CreateFactoryConfiguration: POST /factories/:id/configuration/:year —
// the Add Factory Configuration page's create action. Unlike
// PutMonthlyCapacity/PutMonthlyPerformance (which upsert and are used by
// the details/edit page), this only ever creates: it seeds 12 zero-valued
// rows in both monthly_capacity and monthly_performance for the given
// factory+year, in one transaction, and fails with 409 if that factory
// already has a configuration for that year — so "Add" can never silently
// overwrite an existing row.

import (
	"errors"
	"net/http"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/httpx"
	"backend2/models"
)

func CreateFactoryConfiguration(c *gin.Context) {
	factoryID, year, ok := parseFactoryAndYear(c)
	if !ok {
		return
	}

	claims, ok := requireClaims(c)
	if !ok {
		return
	}

	var existing int64
	if err := config.DB.Model(&models.MonthlyCapacity{}).
		Where("factory_id = ? AND year = ?", factoryID, year).
		Count(&existing).Error; err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "configuration_lookup_failed", "failed to check for an existing configuration")
		return
	}
	if existing > 0 {
		httpx.Fail(c, http.StatusConflict, "configuration_exists", "this factory already has a configuration for that year")
		return
	}

	capacityRows := make([]models.MonthlyCapacity, 12)
	performanceRows := make([]models.MonthlyPerformance, 12)
	for i := 0; i < 12; i++ {
		month := int16(i + 1)
		capacityRows[i] = models.MonthlyCapacity{
			FactoryID: factoryID,
			Year:      year,
			Month:     month,
			UpdatedBy: &claims.UserID,
		}
		performanceRows[i] = models.MonthlyPerformance{
			FactoryID: factoryID,
			Year:      year,
			Month:     month,
			UpdatedBy: &claims.UserID,
		}
	}

	err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&capacityRows).Error; err != nil {
			return err
		}
		return tx.Create(&performanceRows).Error
	})
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "configuration_create_failed", "failed to create the factory configuration")
		return
	}

	// A configuration isn't one row, so the activity row is keyed on the
	// factory with the year in its metadata — same shape as the month-grid
	// saves (see logMonthGridActivity).
	logRequestActivity(c, activityEntry{
		EntityType: "factoryconfiguration", EntityID: factoryID,
		Action: activity.ActionCreate,
		After:  gin.H{"factoryId": factoryID, "year": year, "months": 12},
		Metadata: map[string]any{
			"year": year, "capacityRows": len(capacityRows), "performanceRows": len(performanceRows),
		},
	})

	httpx.Created(c, gin.H{"factoryId": factoryID, "year": year})
}

// DeleteFactoryConfiguration handles DELETE
// /factories/:id/configuration/:year — the Factory Configuration list
// page's row Delete action. A configuration isn't a single row, so this
// soft-deletes every monthly_capacity AND monthly_performance row for the
// given factory+year in one transaction (GORM's Delete on a model
// embedding BaseModel sets deleted_at; nothing is removed physically, and
// the partial unique indexes ignore soft-deleted rows so the same
// factory+year can be added again afterwards).
//
// 404s when that factory+year has no capacity rows, so deleting something
// already gone is reported rather than silently succeeding. The factory
// itself isn't required to still exist, so a configuration left behind by
// a deleted factory can still be removed.
func DeleteFactoryConfiguration(c *gin.Context) {
	factoryID, year, ok := parseFactoryIDAndYearParams(c)
	if !ok {
		return
	}

	if _, ok := requireClaims(c); !ok {
		return
	}

	err := config.DB.Transaction(func(tx *gorm.DB) error {
		res := tx.Where("factory_id = ? AND year = ?", factoryID, year).
			Delete(&models.MonthlyCapacity{})
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return gorm.ErrRecordNotFound
		}
		return tx.Where("factory_id = ? AND year = ?", factoryID, year).
			Delete(&models.MonthlyPerformance{}).Error
	})
	if err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			httpx.Fail(c, http.StatusNotFound, "configuration_not_found", "no configuration found for that factory and year")
			return
		}
		httpx.Fail(c, http.StatusInternalServerError, "configuration_delete_failed", "failed to delete the factory configuration")
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: "factoryconfiguration", EntityID: factoryID,
		Action:     activity.ActionDelete,
		BeforeJSON: activity.Snapshot(gin.H{"factoryId": factoryID, "year": year}),
		Metadata:   map[string]any{"year": year},
	})

	c.Status(http.StatusNoContent)
}
