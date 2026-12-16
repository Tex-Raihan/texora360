package controllers

import (
	"backend2/config"
	"backend2/models"
	"github.com/gin-gonic/gin"
	"sort"
	"strconv"
	"strings"
)

// The supplier count is computed using the caller's visibility rules. Apply
// its filter and numeric ordering before pagination (and during export).
func filteredMaterialSupplierRows(c *gin.Context) ([]sapMaterialSupplierRow, error) {
	items := []models.MaterialMasterList{}
	if err := materialMasterListQuery(c).Order(materialMasterListOrder(c)).Find(&items).Error; err != nil {
		return nil, err
	}
	rows, err := materialRowsWithSupplierCounts(c, items)
	if err != nil {
		return nil, err
	}
	selected := map[string]bool{}
	for _, value := range c.QueryArray("supplierCount") {
		if value = strings.TrimSpace(value); value != "" {
			selected[value] = true
		}
	}
	if len(selected) > 0 {
		filtered := make([]sapMaterialSupplierRow, 0, len(rows))
		for _, row := range rows {
			if selected[strconv.Itoa(row.SupplierCount)] {
				filtered = append(filtered, row)
			}
		}
		rows = filtered
	}
	if c.Query("sort") == "supplierCount" {
		desc := strings.EqualFold(c.Query("order"), "desc")
		sort.SliceStable(rows, func(i, j int) bool {
			if desc {
				return rows[i].SupplierCount > rows[j].SupplierCount
			}
			return rows[i].SupplierCount < rows[j].SupplierCount
		})
	}
	return rows, nil
}

// Counts are computed on read; no stored count can become stale.
type sapMaterialSupplierRow struct {
	models.MaterialMasterList
	SupplierCount int                   `json:"supplierCount"`
	Suppliers     []sapMaterialSupplier `json:"suppliers"`
}

type sapMaterialSupplier struct {
	ID   uint   `json:"id"`
	Name string `json:"name"`
}

func materialRowsWithSupplierCounts(c *gin.Context, items []models.MaterialMasterList) ([]sapMaterialSupplierRow, error) {
	rows := make([]sapMaterialSupplierRow, len(items))
	if len(items) == 0 {
		return rows, nil
	}
	claims, ok := requireClaims(c)
	if !ok {
		return rows, nil
	}
	// Reuse supplier visibility rules and GORM's soft-delete scopes for both
	// suppliers and their configurations. One query per list, not per material.
	supplierIDs := scopeVisibleSuppliers(c, claims, config.DB.Model(&models.Supplier{})).Select("id")
	var suppliers []models.Supplier
	if err := scopeVisibleSuppliers(c, claims, config.DB.Model(&models.Supplier{})).Select("id", "supplier_name").Order("supplier_name, id").Find(&suppliers).Error; err != nil {
		return nil, err
	}
	var configs []models.SupplierBusinessConfig
	if err := config.DB.Where("supplier_id IN (?)", supplierIDs).Find(&configs).Error; err != nil {
		return nil, err
	}
	for i, item := range items {
		rows[i].MaterialMasterList = item
		seen := map[uint]bool{}
		material := models.SupplierBusinessConfig{ItemCategory: item.Section, ItemSubCategory: item.Category, ItemType: item.Type, ItemName: item.Category}
		for _, cfg := range configs {
			candidate := cfg
			// Legacy business rows use item name instead of sub-category.
			if candidate.ItemSubCategory == "" {
				candidate.ItemSubCategory = candidate.ItemName
			}
			if models.BusinessConfigsOverlap(&material, &candidate) {
				seen[cfg.SupplierID] = true
			}
		}
		rows[i].Suppliers = []sapMaterialSupplier{}
		for _, supplier := range suppliers {
			if seen[supplier.ID] {
				rows[i].Suppliers = append(rows[i].Suppliers, sapMaterialSupplier{ID: supplier.ID, Name: supplier.SupplierName})
			}
		}
		rows[i].SupplierCount = len(rows[i].Suppliers)
	}
	return rows, nil
}
