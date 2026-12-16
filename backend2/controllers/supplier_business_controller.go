package controllers

import (
	"net/http"
	"sort"
	"strings"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/models"
)

// businessItemNamesLimit caps GET /business-item-names.
const businessItemNamesLimit = 500

// businessItemSections are the cost sheet sections whose item names the
// supplier forms offer: the two whose names are typed on the cost sheet,
// and so are the family a Business Configuration row picks.
var businessItemSections = map[string]bool{
	string(models.ItemCategoryMis):   true,
	string(models.ItemCategoryOther): true,
}

// GetBusinessItemNames handles GET /api/v0.1/business-item-names?category=
// (staff) and GET /api/v0.1/supplier-portal/business-item-names?category=
// (the supplier portal) — the item names cost sheets already use in
// section category ("mis" Value Addition, "other" Other Charge): the
// suggestions behind Business Configuration's sub-category for those
// sections. Each name once (ignoring case and spacing), alphabetical, at
// most businessItemNamesLimit.
func GetBusinessItemNames(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	category := strings.ToLower(strings.TrimSpace(c.Query("category")))
	if !businessItemSections[category] {
		httpx.Fail(c, http.StatusBadRequest, "invalid_category", "category must be mis or other")
		return
	}
	var names []string
	if err := config.DB.Table("items AS i").
		Joins("JOIN cost_sheets AS cs ON cs.id = i.cost_sheet_id AND cs.deleted_at IS NULL").
		Where("i.deleted_at IS NULL AND i.visibility = ? AND i.category = ? AND TRIM(i.item_name) <> ''", true, category).
		Distinct("TRIM(i.item_name)").
		// Ordered, so of names differing only in case the same one is
		// kept every time.
		Order("TRIM(i.item_name)").
		Pluck("TRIM(i.item_name)", &names).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	seen := map[string]bool{}
	out := []string{}
	for _, n := range names {
		key := strings.ToLower(strings.Join(strings.Fields(n), " "))
		if seen[key] {
			continue
		}
		seen[key] = true
		out = append(out, strings.Join(strings.Fields(n), " "))
	}
	sort.Slice(out, func(i, j int) bool { return strings.ToLower(out[i]) < strings.ToLower(out[j]) })
	if len(out) > businessItemNamesLimit {
		out = out[:businessItemNamesLimit]
	}
	c.JSON(http.StatusOK, out)
}
