package controllers

import (
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/models"
)

// material_master_list_controller.go reads the Trims Material Master
// (models.MaterialMasterList). It is company-wide reference data: any staff
// token reads it. It is browsed, uploaded and edited on SAP Data's
// Material List tab (GetSapMaterialMasterList and friends in
// sap_controller.go); this endpoint is the whole-list read the Cost
// Details page and the supplier forms use.

// materialMasterRow is one master row as the Cost Details page reads it.
type materialMasterRow struct {
	MaterialCode string `json:"materialCode"`
	Section      string `json:"section"`
	GroupName    string `json:"groupName"`
	Category     string `json:"category"`
	Type         string `json:"type"`
	Construction string `json:"construction"`
	Uom          string `json:"uom"`
}

// GetMaterialMasterList handles GET /api/v0.1/material-master-list?section=
// — every row of one cost sheet section ("trim", "packing", "mis"), or of all of
// them without ?section, in the sheet's order (by material code).
func GetMaterialMasterList(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	query := config.DB.Model(&models.MaterialMasterList{})
	if section := strings.TrimSpace(c.Query("section")); section != "" {
		query = query.Where("section = ?", section)
	}
	rows := []materialMasterRow{}
	if err := query.Select("material_code, section, group_name, category, type, construction, uom").
		Order("material_code ASC, id ASC").Scan(&rows).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, rows)
}
