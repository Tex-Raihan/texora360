package controllers_test

import (
	"encoding/json"
	"net/http"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authz"
	"backend2/models"
)

// A supplier lists each item it supplies once: the same category, family
// and type twice is refused, from the portal and from staff; the same
// family with another type is a different item.
func TestSupplierBusinessConfig_DuplicateRowsRefused(t *testing.T) {
	router, issuer := setupPortalRouter(t)
	s := signUpSupplier(t, router, "Delta Trims", "sales@deltatrims.test")
	row := func(category, sub, itemType, name string) map[string]any {
		return map[string]any{"itemCategory": category, "itemSubCategory": sub, "itemType": itemType, "itemName": name}
	}
	put := func(rows ...map[string]any) (int, string) {
		body := commercialBody()
		body["businessConfigs"] = rows
		w := serve(router, portalRequest(s, http.MethodPut, "/supplier-portal/me/commercial", body))
		return w.Code, w.Body.String()
	}

	code, body := put(row("trim", "Main Label", "Woven", "Woven Main Label"), row("trim", " main  LABEL ", "woven", "x"))
	require.Equal(t, http.StatusBadRequest, code, body)
	require.Contains(t, body, "duplicate_business_config")

	// A row from before the families (no sub-category) by its name.
	code, body = put(row("mis", "", "", "WASH"), row("mis", "", "", " wash "))
	require.Equal(t, http.StatusBadRequest, code, body)

	// "Any" covers every type of the family (#1795), so it can't sit beside a
	// specific type; the message names the rows.
	code, body = put(
		row("trim", "Main Label", "Woven", "Woven Main Label"),
		row("fabric", "Knit Fabric", "", "Knit Fabric"),
		row("trim", "Main Label", "", "Main Label"),
	)
	require.Equal(t, http.StatusBadRequest, code, body)
	require.Contains(t, body, "row 3 repeats row 1")

	// Another type, another category: all fine, and many of them.
	code, body = put(
		row("trim", "Main Label", "Woven", "Woven Main Label"),
		row("trim", "Main Label", "Printed", "Printed Main Label"),
		row("trim", "Zipper", "", "Zipper"),
		row("fabric", "Knit Fabric", "", "Knit Fabric"),
		row("mis", "WASH", "", "WASH"),
	)
	require.Equal(t, http.StatusOK, code, body)
	var configs int64
	config.DB.Model(&models.SupplierBusinessConfig{}).Where("supplier_id = ?", s.supplierID).Count(&configs)
	require.EqualValues(t, 5, configs)

	// Staff Add Supplier refuses it the same way.
	full := fullSupplierBody()
	full["businessConfigs"] = []map[string]any{row("fabric", "Denim", "", "Denim"), row("fabric", "denim", "", "Denim")}
	w := serve(router, authedRequest(issuer, 7, "ADMIN", http.MethodPost, "/suppliers", full))
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "duplicate_business_config")
}

// GET /business-item-names lists the item names cost sheets already use in
// Value Addition / Other Charge, once each, for those sections'
// sub-category picker.
func TestSupplierBusinessConfig_ItemNames(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer))
	staff.GET("/business-item-names", controllers.GetBusinessItemNames)

	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	seedSheet(t, 2, models.CostSheetStatusCreated, "Factory 1", "")
	seedLine(t, 1, "mis", "M1-AAAA", "WASH", 10, 1, true)
	seedLine(t, 2, "mis", "M2-BBBB", " wash ", 10, 1, true)
	seedLine(t, 2, "mis", "M2-CCCC", "Embroidery", 10, 1, true)
	seedLine(t, 1, "mis", "M1-DDDD", "Hidden", 10, 1, false)
	seedLine(t, 1, "other", "O1-AAAA", "Drawcord 6mm", 10, 1, true)

	names := func(category string) []string {
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, "/business-item-names?category="+category, nil), http.StatusOK)
		var out []string
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
		return out
	}
	require.Equal(t, []string{"Embroidery", "WASH"}, names("mis"))
	require.Equal(t, []string{"Drawcord 6mm"}, names("other"))
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, "/business-item-names?category=fabric", nil), http.StatusBadRequest)
}
