package controllers_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// setupOrderBookRouter mirrors setupItemsRouter (registry_test.go) but also
// migrates models.Buyer, since OrderBook.BeforeCreate/BeforeUpdate look up
// BuyerName from the buyers table (see models/orderbook.go).
func setupOrderBookRouter(t *testing.T) (router *gin.Engine, issuer *authn.TokenIssuer, db *gorm.DB) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t, append(models.BuyerModels(),
		&models.OrderBook{}, &models.PoOrderBook{}, &models.CostSheet{}, &models.FeasibilityModel{}, &rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{})...)
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))

	issuer = authn.NewTokenIssuer("test-secret", time.Hour)
	gc := controllers.NewGenericControllers(gdb)

	router = gin.New()
	protected := router.Group("/api")
	protected.Use(authz.AuthMiddleware(issuer))
	gc.RegisterRoutes(protected)

	return router, issuer, gdb
}

// TestOrderBook_PostGetPatch exercises POST/GET/PATCH on /api/orderbook —
// including the one thing that isn't generic-CRUD-for-free: OrderBook's
// BuyerName always tracks the buyers table (see models/orderbook.go's
// applyBuyer), never whatever a client sends.

func TestOrderBook_PostGetPatch(t *testing.T) {
	router, issuer, db := setupOrderBookRouter(t)

	buyer := newReadyBuyer("Acme Apparel", "Denim Co", "Other Co")
	require.NoError(t, db.Create(buyer).Error)

	// POST /api/orderbook.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/api/orderbook", map[string]any{
		"buyerId":    buyer.ID,
		"buyerName":  "this must be ignored / overwritten by the server",
		"brand":      "Denim Co",
		"styleNum":   "STY-001",
		"factory":    "Factory A",
		"planedLine": 4,
		"fob":        12.5,
		"smv":        18.2,
		"cm":         3.1,
		"department": "Knits",
		"size":       []string{"M", "L"},
		"colour":     []string{"Navy"},
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	var created models.OrderBook
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	require.NotZero(t, created.ID)
	require.Equal(t, buyer.ID, created.BuyerID)
	require.Equal(t, "Acme Apparel", created.BuyerName, "BuyerName must come from the buyers table, not the request body")
	require.Equal(t, "STY-001", created.StyleNum)

	// POST with a non-existent buyerId must fail validation, not silently
	// create a row with an empty BuyerName.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/api/orderbook", map[string]any{
		"buyerId": 99999, "styleNum": "STY-002",
	}))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())

	// GET /api/orderbook/:id.
	getPath := "/api/orderbook/1"
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, getPath, nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var fetched models.OrderBook
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &fetched))
	require.Equal(t, created.ID, fetched.ID)
	require.Equal(t, "Acme Apparel", fetched.BuyerName)
	require.Equal(t, "Denim Co", fetched.Brand)

	// PATCH /api/orderbook/:id — fields not in the payload (Brand, Factory,
	// ...) must survive.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPatch, getPath, map[string]any{
		"colour": []string{"Black"},
		"fob":    15.0,
	}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var patched models.OrderBook
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &patched))
	require.JSONEq(t, `["Black"]`, string(patched.Colour))
	require.Equal(t, 15.0, patched.Fob)
	require.Equal(t, "Denim Co", patched.Brand, "PATCH must not wipe fields the payload omitted")
	require.Equal(t, "Acme Apparel", patched.BuyerName, "BuyerName must still reflect the buyers table after PATCH")

	// Re-pointing buyerId via PATCH must refresh BuyerName from the buyers
	// table again, not keep the stale name.
	buyer2 := newReadyBuyer("Second Buyer Co", "Denim Co")
	require.NoError(t, db.Create(buyer2).Error)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPatch, getPath, map[string]any{
		"buyerId": buyer2.ID,
	}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var repointed models.OrderBook
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &repointed))
	require.Equal(t, buyer2.ID, repointed.BuyerID)
	require.Equal(t, "Second Buyer Co", repointed.BuyerName)
}

// TestOrderBook_RBACScoping is the per-caller half of the lifecycle test
// above: origin stamping, role-gated Create, ownership-scoped Get.
func TestOrderBook_RBACScoping(t *testing.T) {
	router, issuer, db := setupOrderBookRouter(t)

	buyer := newReadyBuyer("Acme Apparel", "Denim Co", "Other Co")
	require.NoError(t, db.Create(buyer).Error)

	// Owner is stamped as the row's origin on Create.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/api/orderbook", map[string]any{
		"buyerId": buyer.ID, "styleNum": "STY-001", "smv": 18.0, "fob": 10.0, "cm": 2.0,
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	var created models.OrderBook
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	require.Equal(t, uint(7), created.OUId, "GenericService.Create must stamp the caller as origin")

	// A role with no costsheet:write grant is forbidden from creating.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 9, "Unprivileged", http.MethodPost, "/api/orderbook", map[string]any{
		"buyerId": buyer.ID, "styleNum": "STY-999",
	}))
	require.Equal(t, http.StatusForbidden, w.Code)

	getPath := "/api/orderbook/1"

	// A different, non-privileged user can't GET it (not "mine") ...
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 42, "Merchandiser", http.MethodGet, getPath, nil))
	require.Equal(t, http.StatusForbidden, w.Code)

	// ... but ADMIN (full costsheet:read/write) can.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 42, "ADMIN", http.MethodGet, getPath, nil))
	require.Equal(t, http.StatusOK, w.Code)
}

// TestOrderBook_FobHistoryAppendOnly covers OrderBook.appendFob
// (models/orderbook.go): the order's FOB is append-only, so every value it
// has been booked at stays in fobHistory, oldest first, with `fob` as the
// latest entry. A client only ever sends `fob` — fobHistory is read-only,
// so a body naming it is rejected rather than allowed to rewrite the trail.
func TestOrderBook_FobHistoryAppendOnly(t *testing.T) {
	router, issuer, db := setupOrderBookRouter(t)

	buyer := newReadyBuyer("Acme Apparel", "Denim Co", "Other Co")
	require.NoError(t, db.Create(buyer).Error)

	post := func(body map[string]any) models.OrderBook {
		t.Helper()
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/api/orderbook", body))
		require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
		var created models.OrderBook
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
		return created
	}
	patch := func(path string, body map[string]any) models.OrderBook {
		t.Helper()
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPatch, path, body))
		require.Equal(t, http.StatusOK, w.Code, w.Body.String())
		var patched models.OrderBook
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &patched))
		return patched
	}

	// Create seeds the history with the FOB it was booked at.
	created := post(map[string]any{
		"buyerId": buyer.ID, "styleNum": "STY-100", "smv": 18.0, "fob": 10.0, "cm": 2.0,
	})
	path := "/api/orderbook/" + strconv.FormatUint(uint64(created.ID), 10)
	require.Equal(t, []float64{10}, []float64(created.FobHistory))

	// Each change appends, keeping everything before it.
	require.Equal(t, []float64{10, 12.5}, []float64(patch(path, map[string]any{"fob": 12.5}).FobHistory))
	require.Equal(t, []float64{10, 12.5, 11}, []float64(patch(path, map[string]any{"fob": 11.0}).FobHistory))

	// Re-sending the same FOB is not a change, so it adds no entry — and
	// neither does a save that doesn't touch the FOB at all.
	require.Equal(t, []float64{10, 12.5, 11}, []float64(patch(path, map[string]any{"fob": 11.0}).FobHistory))
	noFobChange := patch(path, map[string]any{"factory": "Factory B"})
	require.Equal(t, []float64{10, 12.5, 11}, []float64(noFobChange.FobHistory))
	require.Equal(t, "Factory B", noFobChange.Factory)

	// `fob` always mirrors the latest entry, which is what every reader uses.
	latest := patch(path, map[string]any{"fob": 13.25})
	require.Equal(t, 13.25, latest.Fob)
	require.Equal(t, 13.25, latest.LatestFob())
	require.Equal(t, []float64{10, 12.5, 11, 13.25}, []float64(latest.FobHistory))

	// A PUT merges onto the stored row the same way, and must not reset the
	// trail even though its body carries no fobHistory.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPut, path, map[string]any{
		"buyerId": buyer.ID, "styleNum": "STY-100", "fob": 14.0,
	}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var replaced models.OrderBook
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &replaced))
	require.Equal(t, []float64{10, 12.5, 11, 13.25, 14}, []float64(replaced.FobHistory))

	// fobHistory is read-only: a client can't shorten or rewrite the trail.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPatch, path, map[string]any{
		"fobHistory": []float64{99},
	}))
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())

	var stored models.OrderBook
	require.NoError(t, db.First(&stored, created.ID).Error)
	require.Equal(t, []float64{10, 12.5, 11, 13.25, 14}, []float64(stored.FobHistory))

	// An order saved before a FOB was entered starts with an empty history
	// rather than a 0 entry, and gets its first entry when one is set.
	draft := post(map[string]any{"buyerId": buyer.ID, "styleNum": "STY-200", "status": "20_order_draft"})
	require.Empty(t, []float64(draft.FobHistory))
	require.Zero(t, draft.LatestFob())

	draftPath := "/api/orderbook/" + strconv.FormatUint(uint64(draft.ID), 10)
	require.Equal(t, []float64{9.75}, []float64(patch(draftPath, map[string]any{"fob": 9.75}).FobHistory))
}

// TestOrderBook_PatchStyleImagesAndProductCategory covers the New Order
// form's edit save: it PATCHes productCategory and both style-image arrays
// along with the rest of the form. Those are client-writable, so they have
// to be in dto.OrderBookSummaryDTO — that DTO doubles as the patchable-field
// allowlist for a "patch.less"-tier caller (dbmodel.AllowedJSONFields), and
// a field missing from it fails the whole PATCH with 422 field_not_allowed
// rather than just dropping that one key.
func TestOrderBook_PatchStyleImagesAndProductCategory(t *testing.T) {
	router, issuer, db := setupOrderBookRouter(t)

	buyer := newReadyBuyer("Acme Apparel", "Denim Co", "Other Co")
	require.NoError(t, db.Create(buyer).Error)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/api/orderbook", map[string]any{
		"buyerId": buyer.ID, "styleNum": "STY-100", "department": "Knits",
		"smv": 18.0, "fob": 10.0, "cm": 2.0,
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	var created models.OrderBook
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	path := "/api/orderbook/" + strconv.Itoa(int(created.ID))

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPatch, path, map[string]any{
		"productCategory":      "T-Shirt",
		"styleImages":          []string{"https://cdn/a.webp"},
		"styleImageThumbnails": []string{"https://cdn/a-thumb.webp"},
	}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var patched models.OrderBook
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &patched))
	require.Equal(t, "T-Shirt", patched.ProductCategory)
	require.JSONEq(t, `["https://cdn/a.webp"]`, string(patched.StyleImages))
	require.JSONEq(t, `["https://cdn/a-thumb.webp"]`, string(patched.StyleImageThumbnails))

	// The same row must still come back with those fields on a re-read, so
	// the details page shows the edit rather than the pre-patch values.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodGet, path, nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "T-Shirt")
	require.Contains(t, w.Body.String(), "a-thumb.webp")
}
