package controllers_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// setupBuyerWriteRouter wires the buyer write handlers behind real auth, the
// way routes.go does (minus the buyer:write permission gate, which is not
// what these tests are about).
func setupBuyerWriteRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t, append(models.BuyerModels(),
		// A rename and a delete read the records that use the buyer (#1856).
		&models.OrderBook{}, &models.PoOrderBook{}, &models.OrderProjection{}, &models.CostSheet{}, &models.FeasibilityModel{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{},
		&rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{})...)
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	router := gin.New()
	router.Use(authz.AuthMiddleware(issuer))
	router.PUT("/buyers/:id", controllers.UpdateBuyer)
	router.PATCH("/buyers/:id", controllers.PatchBuyer)
	router.DELETE("/buyers/:id", controllers.DeleteBuyer)
	return router, issuer
}

func TestBuyer_VersionedPatchMergeConflictAndDelete(t *testing.T) {
	router, issuer := setupBuyerWriteRouter(t)
	// A draft can be saved with only its display name filled in.
	seed := models.Buyer{BuyerName: "Acme Apparel", Country: "Bangladesh", Status: models.BuyerStatusDraft}
	seed.OUId = 7
	require.NoError(t, config.DB.Create(&seed).Error)
	require.Equal(t, 1, seed.Version)
	path := "/buyers/1"

	// Alice (v1) renames the buyer -> v2.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Alice", "ADMIN", http.MethodPatch, path, 1, map[string]any{"buyerName": "Acme Global"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// Bob (still v1) changes a different field: merged -> v3, both survive.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Bob", "ADMIN", http.MethodPatch, path, 1, map[string]any{"region": "South Asia"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Equal(t, "1", w.Header().Get("X-Merged-From"))
	var merged models.Buyer
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &merged))
	require.Equal(t, "Acme Global", merged.BuyerName)
	require.Equal(t, "South Asia", merged.Region)
	require.Equal(t, 3, merged.Version)

	// Bob (v1) now also renames it: Alice already did -> conflict.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Bob", "ADMIN", http.MethodPatch, path, 1,
		map[string]any{"buyerName": "Acme Intl", "country": "India"}))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	c := decodeConflict(t, w)
	require.Equal(t, []string{"buyerName"}, c.Details.Fields)
	require.Equal(t, "Alice", c.Details.UpdatedBy)
	require.Equal(t, "Acme Global", c.Details.Record["buyerName"])
	var stored models.Buyer
	require.NoError(t, config.DB.First(&stored, 1).Error)
	require.Equal(t, "Bangladesh", stored.Country, "a conflicting patch must not apply its other fields")

	// A stale full replace and a stale delete both conflict...
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Bob", "ADMIN", http.MethodPut, path, 1, map[string]any{"buyerName": "Acme Intl", "status": "10_buyer_draft"}))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Bob", "ADMIN", http.MethodDelete, path, 1, nil))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	require.NoError(t, config.DB.First(&stored, 1).Error, "a stale delete must leave the buyer in place")

	// ...a current PUT bumps the version (the old PUT never did)...
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Bob", "ADMIN", http.MethodPut, path, 3,
		map[string]any{"buyerName": "Acme Intl", "country": "India", "status": "10_buyer_draft"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var replaced models.Buyer
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &replaced))
	require.Equal(t, 4, replaced.Version)
	require.Equal(t, "India", replaced.Country)

	// ...and a current delete goes through.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 7, "Bob", "ADMIN", http.MethodDelete, path, 4, nil))
	require.Equal(t, http.StatusNoContent, w.Code, w.Body.String())
}

func TestOrderCostSheet_FullSaveIsCheckedAgainstSheetVersion(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t)

	// First save creates the sheet at version 1.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPut, "/cost-sheets/order-book/7", map[string]any{
		"items": []map[string]any{{"category": "fabric", "itemName": "Twill", "price": 2.5}},
	}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	saved := decodeOrderCostSheet(t, w).CostSheet
	require.NotNil(t, saved)
	require.Len(t, saved.Items, 1)
	var sheet models.CostSheet
	require.NoError(t, config.DB.First(&sheet, saved.ID).Error)
	require.Equal(t, 1, sheet.Version)

	// Someone adds a line item: the sheet moves to version 2.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 2, "ADMIN", http.MethodPost, "/cost-sheets/order-book/7/rows", map[string]any{
		"items": []map[string]any{{"category": "trim", "itemName": "Button", "price": 0.01}},
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	require.NoError(t, config.DB.First(&sheet, saved.ID).Error)
	require.Equal(t, 2, sheet.Version, "adding rows must advance the sheet's version")

	// A full save from a client that still holds version 1 would delete the
	// new row it never saw: it must be refused, with the latest sheet back.
	stale := map[string]any{
		"version": 1,
		"items":   []map[string]any{{"id": saved.Items[0].ID, "version": 1, "category": "fabric", "itemName": "Twill", "price": 9.9}},
	}
	w = httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 1, "Alice", "ADMIN", http.MethodPut, "/cost-sheets/order-book/7", 0, stale))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	c := decodeConflict(t, w)
	require.Equal(t, "version_conflict", c.Error.Code)
	require.Equal(t, 2, c.Details.CurrentVersion)
	require.NotEmpty(t, c.Details.Record["costSheet"], "the 409 carries the latest sheet for the page to reload from")
	var items int64
	require.NoError(t, config.DB.Model(&models.Item{}).Where("cost_sheet_id = ?", saved.ID).Count(&items).Error)
	require.EqualValues(t, 2, items, "the refused save must not have deleted or changed anything")

	// The same save with the current version (header form) succeeds.
	req := versionedRequest(issuer, 1, "Alice", "ADMIN", http.MethodPut, "/cost-sheets/order-book/7", 2, map[string]any{
		"items": []map[string]any{{"id": saved.Items[0].ID, "version": 1, "category": "fabric", "itemName": "Twill", "price": 9.9}},
	})
	w = httptest.NewRecorder()
	router.ServeHTTP(w, req)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
}

func TestOrderCostSheet_DeleteRowsReportsSheetVersion(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPost, "/cost-sheets/order-book/7/rows", map[string]any{
		"items": []map[string]any{{"category": "fabric", "itemName": "Twill", "price": 2.5}},
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var added struct {
		Items []models.Item `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &added))
	require.Len(t, added.Items, 1)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodDelete, "/cost-sheets/order-book/7/rows", map[string]any{
		"itemIds": []uint{added.Items[0].ID},
		"summary": map[string]any{"fob": 1.0},
	}))
	require.Equal(t, http.StatusNoContent, w.Code, w.Body.String())

	var sheet models.CostSheet
	require.NoError(t, config.DB.First(&sheet).Error)
	require.Equal(t, 2, sheet.Version, "the delete (with figures) advances the sheet")
	require.Equal(t, "2", w.Header().Get("X-Record-Version"), "a 204 has no body, so the version rides in a header")
}

func TestCostSheetPatch_VersionIsNotAWritableField(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)
	seed := models.CostSheet{}
	seed.OUId = 7
	seed.Order.Buyer, seed.Order.Style = "Acme", "Style-1"
	seed.Order.Status = models.CostSheetStatusDraft
	require.NoError(t, config.DB.Create(&seed).Error)

	for _, role := range []string{"ADMIN", "Merchandiser"} {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, role, http.MethodPatch, "/cost-sheets/1", map[string]any{"version": 99}))
		require.Equal(t, http.StatusBadRequest, w.Code, role+": "+w.Body.String())
	}
	var stored models.CostSheet
	require.NoError(t, config.DB.First(&stored, 1).Error)
	require.Equal(t, 1, stored.Version)
}
