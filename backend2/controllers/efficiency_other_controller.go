package controllers

import (
	"net/http"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/httpx"
	"backend2/models"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm/clause"
)

// GetEfficiencyOther returns every "Other Data" row, oldest first; the frontend
// uses the last one.
func GetEfficiencyOther(c *gin.Context) {
	var rows []models.EfficiencyOther
	if err := config.DB.Order("id ASC").Find(&rows).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	c.JSON(http.StatusOK, rows)
}

func CreateEfficiencyOther(c *gin.Context) {
	var row models.EfficiencyOther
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
	publishResourceChange("efficiency_other", row.ID, 0, "create", row)
	logRequestActivity(c, activityEntry{
		EntityType: "efficiency_other", EntityID: row.ID,
		Action: activity.ActionCreate, After: &row, RecordVersion: row.Version,
	})

	c.JSON(http.StatusCreated, row)
}

func UpdateEfficiencyOther(c *gin.Context) {
	id, ok := parseIDParam(c)
	if !ok {
		return
	}

	var row models.EfficiencyOther
	if err := config.DB.First(&row, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	var req models.EfficiencyOther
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
	publishResourceChange("efficiency_other", req.ID, 0, "update", req)
	logRequestActivity(c, activityEntry{
		EntityType: "efficiency_other", EntityID: req.ID,
		Action: activity.ActionUpdate, BeforeJSON: activity.Snapshot(&row), After: &req,
		RecordVersion: req.Version,
	})

	c.JSON(http.StatusOK, req)
}
