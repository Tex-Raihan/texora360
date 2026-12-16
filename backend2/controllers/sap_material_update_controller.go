package controllers

import (
	"errors"
	"net/http"
	"strconv"
	"strings"
	"unicode/utf8"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/httpx"
	"backend2/models"
	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// UpdateSapMaterialMasterList updates editable fields, preserving ownership.
func UpdateSapMaterialMasterList(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "id must be a positive integer")
		return
	}
	var in struct {
		MaterialCode string `json:"materialCode"`
		Section      string `json:"section"`
		GroupName    string `json:"groupName"`
		Category     string `json:"category"`
		Type         string `json:"type"`
		Construction string `json:"construction"`
		Uom          string `json:"uom"`
		MergedCodes  string `json:"mergedCodes"`
	}
	if err := c.ShouldBindJSON(&in); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "invalid material data")
		return
	}
	in.MaterialCode = strings.TrimSpace(in.MaterialCode)
	in.Section = strings.TrimSpace(in.Section)
	in.GroupName = strings.TrimSpace(in.GroupName)
	in.Category = strings.TrimSpace(in.Category)
	in.Type = strings.TrimSpace(in.Type)
	in.Construction = strings.TrimSpace(in.Construction)
	in.Uom = strings.TrimSpace(in.Uom)
	in.MergedCodes = strings.TrimSpace(in.MergedCodes)
	if in.MaterialCode == "" || in.Category == "" ||
		(in.Section != "trim" && in.Section != "packing" && in.Section != "mis") {
		httpx.Fail(c, http.StatusBadRequest, "invalid_material", "material code, category and a valid section are required")
		return
	}
	for _, field := range []struct {
		value string
		limit int
	}{
		{in.MaterialCode, 40}, {in.GroupName, 150}, {in.Category, 150},
		{in.Type, 255}, {in.Construction, 255}, {in.Uom, 20},
	} {
		if utf8.RuneCountInString(field.value) > field.limit {
			httpx.Fail(c, http.StatusBadRequest, "invalid_material", "material field exceeds maximum length")
			return
		}
	}
	db := config.DB.WithContext(c.Request.Context())
	var row models.MaterialMasterList
	if err := db.First(&row, id).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			httpx.Fail(c, http.StatusNotFound, "not_found", "material not found")
		} else {
			writeServiceError(c, err)
		}
		return
	}
	before := activity.Snapshot(&row)
	row.MaterialCode, row.Section, row.GroupName = in.MaterialCode, in.Section, in.GroupName
	row.Category, row.Type, row.Construction = in.Category, in.Type, in.Construction
	row.Uom, row.MergedCodes = in.Uom, in.MergedCodes
	row.UpdatedByName, row.UpdatedByRole = claims.Name, claims.Role
	// Select includes empty values so users can clear optional fields.
	if err := db.Model(&row).Select("MaterialCode", "Section", "GroupName", "Category", "Type", "Construction", "Uom", "MergedCodes", "UpdatedByName", "UpdatedByRole", "UpdatedAt").Updates(&row).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	publishResourceChange("sap", row.ID, 0, "update", &row)
	logRequestActivity(c, activityEntry{
		EntityType: materialMasterListResource, EntityID: row.ID,
		EntityLabel: row.MaterialCode, Action: activity.ActionUpdate,
		BeforeJSON: before, After: &row,
		OwnerID: row.OUId, OwnerGroupID: row.OUGid, RecordVersion: row.Version,
	})
	c.JSON(http.StatusOK, row)
}
