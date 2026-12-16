package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/controllers"
	"backend2/internal/platform/authz"
	"backend2/internal/rbac"
	"backend2/internal/sourcing"
	"backend2/models"
)

// The supplier portal's Approved Price List shows every CEO-approved bid, with
// its awards' price and quantity and the lines' buyer, category, item and factory.
func TestSupplierPortalApprovedPrices_AllApprovedBids(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	portal := router.Group("/supplier-portal")
	portal.Use(authz.AuthMiddleware(issuer), authz.RequireRole(rbac.RoleSupplier))
	portal.GET("/approved-prices", controllers.GetMyApprovedPrices)

	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	itemID := seedLine(t, 1, "fabric", "F1-APPR", "Cotton", 10, 2, true)
	seedSupplierWith(t, 1, "Supplier One", models.SupplierStatusActive)
	seedSupplierWith(t, 2, "Supplier Two", models.SupplierStatusActive)
	linkPortalUser(t, 1, 101, "Bangladesh")
	linkPortalUser(t, 2, 102, "Bangladesh")

	list := func(user uint, query string) sourcing.SupplierApprovedList {
		t.Helper()
		w := sapDo(t, router, authedRequest(issuer, user, rbac.RoleSupplier, http.MethodGet,
			"/supplier-portal/approved-prices"+query, nil), http.StatusOK)
		var out sourcing.SupplierApprovedList
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
		return out
	}

	path, _ := launchAndClose(t, router, issuer, []uint{itemID},
		map[string]any{"itemId": itemID, "supplierId": 1, "offerPrice": 1.5},
		map[string]any{"itemId": itemID, "supplierId": 2, "offerPrice": 1.8},
	)
	// Nothing is approved yet.
	require.EqualValues(t, 0, list(101, "").TotalCount)

	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/quotation/submit", map[string]any{
		"awards": []map[string]any{{"itemId": itemID, "supplierId": 1, "qty": 10, "approvedPrice": 1.5}},
	}), http.StatusOK)
	qPath := fmt.Sprintf("/bid-quotations/%d", decodeQuotation(t, w.Body.Bytes()).Quotation.ID)
	sapDo(t, router, authedRequest(issuer, 5, "Audit", http.MethodPost, qPath+"/audit/approve", nil), http.StatusOK)
	sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodPost, qPath+"/ceo/approve", map[string]any{
		"supplierIds": []uint{1},
	}), http.StatusOK)

	one := list(101, "")
	require.EqualValues(t, 1, one.TotalCount)
	require.Len(t, one.Items, 1)
	row := one.Items[0]
	require.NotEmpty(t, row.BidID)
	require.Equal(t, "Factory 1", row.Factory)
	require.Equal(t, "Cotton", row.ItemName)
	require.NotEmpty(t, row.Buyer)
	require.NotEmpty(t, row.Category)
	require.InDelta(t, 1.5, row.UnitPrice, 1e-9)
	require.InDelta(t, 10, row.TotalQty, 1e-9)
	require.NotNil(t, row.ApprovedDate)
	require.Equal(t, sourcing.SupplierApprovedStatusAwaitingBooking, row.Status)

	// Search narrows; every supplier sees the same approved bids as the Awarded List.
	require.EqualValues(t, 1, list(101, "?search=cotton").TotalCount)
	require.EqualValues(t, 0, list(101, "?search=zzz").TotalCount)
	require.EqualValues(t, 1, list(102, "").TotalCount)
}
