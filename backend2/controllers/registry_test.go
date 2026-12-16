package controllers_test

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// This is the end-to-end proof for Phase 5's core claim: a model that
// previously had zero controller/route surface (Item — see
// controllers/registry.go) now gets real, permission-gated CRUD purely by
// being wired into GenericControllers, with no bespoke controller code.
func setupItemsRouter(t *testing.T) (router *gin.Engine, issuer *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	// models.CostSheet is migrated (and, below, seeded with id 1) because
	// Item.CheckCreate (registry.go's checkCostSheetExists) now requires
	// the parent cost sheet to actually exist — see this plan's Phase D.
	db := testutil.SetupDB(t, &models.Item{}, &models.CostSheet{}, &rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{}, &rbac.RolePermissionTemplate{})
	require.NoError(t, db.Create(&models.CostSheet{Order: models.Order{Buyer: "Acme", Style: "Style-1"}}).Error)
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.InitCache(ctx, db))

	issuer = authn.NewTokenIssuer("test-secret", time.Hour)
	gc := controllers.NewGenericControllers(db)

	router = gin.New()
	protected := router.Group("/api")
	protected.Use(authz.AuthMiddleware(issuer))
	gc.RegisterRoutes(protected)

	return router, issuer
}

func authedRequest(issuer *authn.TokenIssuer, userID uint, role string, method, path string, body any) *http.Request {
	token, _ := issuer.IssueAccessToken(authn.IssueClaims{UserID: userID, Role: role})
	var reader *bytes.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		reader = bytes.NewReader(b)
	} else {
		reader = bytes.NewReader(nil)
	}
	req := httptest.NewRequest(method, path, reader)
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Content-Type", "application/json")
	return req
}

func TestGenericRoutes_Item_FullLifecycle(t *testing.T) {
	router, issuer := setupItemsRouter(t)

	// Merchandiser has costsheet:write — can create.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/api/items", map[string]any{
		"costSheetId": 1, "category": "fabric", "itemName": "Cotton Twill",
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	var created models.Item
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	require.NotZero(t, created.ID)
	require.Equal(t, uint(7), created.OUId, "GenericService.Create must stamp the caller as origin")

	// A role with no costsheet:write grant is forbidden from creating.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 9, "Unprivileged", http.MethodPost, "/api/items", map[string]any{
		"costSheetId": 1, "category": "fabric", "itemName": "x",
	}))
	require.Equal(t, http.StatusForbidden, w.Code)

	// Owner can PATCH a single field — the rest must survive (the Phase 1
	// regression this whole controller layer depends on).
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/api/items/1", map[string]any{
		"status": "approved",
	}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var patched models.Item
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &patched))
	require.Equal(t, "approved", patched.Status)
	require.Equal(t, "Cotton Twill", patched.ItemName, "PATCH must not wipe fields the payload omitted")

	// A different, non-privileged user can't see it via "mine" (they don't
	// own it) ...
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 42, "Merchandiser", http.MethodGet, "/api/items/1", nil))
	require.Equal(t, http.StatusForbidden, w.Code)

	// ... but ADMIN (full costsheet:read/write) can.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 42, "ADMIN", http.MethodGet, "/api/items/1", nil))
	require.Equal(t, http.StatusOK, w.Code)

	// Unauthenticated requests never even reach the handler.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "/api/items", nil))
	require.Equal(t, http.StatusUnauthorized, w.Code)
}

func TestGenericRoutes_RBAC_RequiresManagePermission(t *testing.T) {
	router, issuer := setupItemsRouter(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 1, "Merchandiser", http.MethodPost, "/api/rbac/roles", map[string]any{"name": "NewRole"}))
	require.Equal(t, http.StatusForbidden, w.Code, "Merchandiser has no rbac:manage grant")

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 1, "ADMIN", http.MethodPost, "/api/rbac/roles", map[string]any{"name": "NewRole"}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
}

// TestGenericRoutes_Item_UsnGeneratedUniqueAndCategoryPrefixed is Phase D's
// regression test for models.Item.BeforeCreate: usn is always
// server-generated (never client-supplied, since it's a ReadOnly field —
// see dbmodel.GenericService.Create's ResetForCreate), unique per row, and
// prefixed by the item's category (fabric -> F, trim -> T).
func TestGenericRoutes_Item_UsnGeneratedUniqueAndCategoryPrefixed(t *testing.T) {
	router, issuer := setupItemsRouter(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/api/items", map[string]any{
		"costSheetId": 1, "category": "fabric", "itemName": "Cotton Twill", "usn": "client-supplied-must-be-ignored",
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var fabric models.Item
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &fabric))
	require.Regexp(t, `^F1-[A-Z2-9]{8}$`, fabric.Usn, "fabric usn on cost sheet 1 must be F1-<8 chars>")
	require.NotEqual(t, "client-supplied-must-be-ignored", fabric.Usn)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/api/items", map[string]any{
		"costSheetId": 1, "category": "trim", "itemName": "Zipper",
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var trim models.Item
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &trim))
	require.Regexp(t, `^T1-[A-Z2-9]{8}$`, trim.Usn, "trim usn on cost sheet 1 must be T1-<8 chars>")
	require.NotEqual(t, fabric.Usn, trim.Usn, "usn must be unique per row")
}

// TestGenericRoutes_Item_MissingCostSheetIsRejected is Phase D's regression
// test for registry.go's checkCostSheetExists CheckCreate hook: an Item
// for a cost sheet that doesn't exist must be a 422, not a raw FK-violation
// 500 (see this plan's write-safety table, row 13).
func TestGenericRoutes_Item_MissingCostSheetIsRejected(t *testing.T) {
	router, issuer := setupItemsRouter(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/api/items", map[string]any{
		"costSheetId": 999, "category": "fabric", "itemName": "Cotton Twill",
	}))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
}

// TestGenericRoutes_Item_PatchImmutableCategoryRejected is Phase D's
// regression test for models.Item.ImmutableFields: category decides which
// other fields apply and can't be changed after creation — see the struct
// doc in models/item.go.
func TestGenericRoutes_Item_PatchImmutableCategoryRejected(t *testing.T) {
	router, issuer := setupItemsRouter(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/api/items", map[string]any{
		"costSheetId": 1, "category": "fabric", "itemName": "Cotton Twill",
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/api/items/1", map[string]any{
		"category": "trim",
	}))
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())
}
