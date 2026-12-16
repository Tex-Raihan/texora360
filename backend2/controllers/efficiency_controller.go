package controllers

import (
	"net/http"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/httpx"
	"backend2/models"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

func GetEfficiencies(c *gin.Context) {
	var rows []models.Efficiency
	if err := config.DB.Order("min_smv ASC, id ASC").Find(&rows).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	c.JSON(http.StatusOK, rows)
}

func CreateEfficiency(c *gin.Context) {
	var row models.Efficiency
	if err := c.ShouldBindJSON(&row); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	// A client-supplied id/CreatedAt/Version/etc. must not be trusted on
	// create — reset BaseModel so the DB assigns these, not the request.
	row.BaseModel = models.BaseModel{Visibility: true, Version: 1}

	if err := config.DB.Create(&row).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("efficiency", row.ID, 0, "create", row)
	logRequestActivity(c, activityEntry{
		EntityType: "efficiency", EntityID: row.ID,
		Action: activity.ActionCreate, After: &row, RecordVersion: row.Version,
	})

	c.JSON(http.StatusCreated, row)
}

func UpdateEfficiency(c *gin.Context) {
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	var row models.Efficiency
	if err := config.DB.First(&row, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	var req models.Efficiency
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	req.BaseModel = row.BaseModel
	req.Version++

	if err := config.DB.Omit(clause.Associations).Save(&req).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("efficiency", req.ID, 0, "update", req)
	// row is the stored state loaded above; req is what was saved over it.
	logRequestActivity(c, activityEntry{
		EntityType: "efficiency", EntityID: req.ID,
		Action: activity.ActionUpdate, BeforeJSON: activity.Snapshot(&row), After: &req,
		RecordVersion: req.Version,
	})

	c.JSON(http.StatusOK, req)
}

func DeleteEfficiency(c *gin.Context) {
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	var deleted models.Efficiency
	deletedFound := config.DB.First(&deleted, id).Error == nil

	res := config.DB.Delete(&models.Efficiency{}, id)
	if res.Error != nil {
		writeServiceError(c, res.Error)
		return
	}
	if res.RowsAffected == 0 {
		writeServiceError(c, gorm.ErrRecordNotFound)
		return
	}
	publishResourceChange("efficiency", id, 0, "delete", nil)
	if deletedFound {
		logRequestActivity(c, activityEntry{
			EntityType: "efficiency", EntityID: id,
			Action: activity.ActionDelete, BeforeJSON: activity.Snapshot(&deleted),
			RecordVersion: deleted.Version,
		})
	}

	c.Status(http.StatusNoContent)
}
