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

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// setupCostSheetRouter mirrors registry_test.go's setupItemsRouter for
// CostSheet's bespoke (non-GenericService) controller: real auth
// middleware, a real seeded+loaded PermissionCache, and every CostSheet
// route wired exactly as routes/routes.go wires them (minus the "/api/v0.1"
// version prefix, which is irrelevant here).
func setupCostSheetRouter(t *testing.T) (router *gin.Engine, issuer *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t,
		&models.User{}, &models.CostSheet{}, &models.CostSheetMessage{}, &models.Activity{},
		&models.Item{}, &models.ItemSets{}, &models.OrderBreak{}, &models.OrderBook{},
		&models.FeasibilityModel{}, &models.FeasibilitySubModel{},
		&models.PriceQuotation{}, &models.PI{}, &models.ReviewInformation{}, &models.FileApproval{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{}, &rbac.Assignment{})
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))

	issuer = authn.NewTokenIssuer("test-secret", time.Hour)

	router = gin.New()
	router.Use(authz.AuthMiddleware(issuer))
	router.GET("/cost-sheets/summary", controllers.GetCostSheetSummaries)
	router.GET("/cost-sheets/order-numbers", controllers.GetCostSheetOrderNumbers)
	router.GET("/cost-sheets/:id", controllers.GetCostSheet)
	router.GET("/cost-sheets/:id/messages", controllers.GetCostSheetMessages)
	router.POST("/cost-sheets", controllers.CreateCostSheet)
	router.PUT("/cost-sheets/:id", controllers.UpdateCostSheet)
	router.PATCH("/cost-sheets/:id", controllers.PatchCostSheet)
	router.DELETE("/cost-sheets/:id", controllers.DeleteCostSheet)

	return router, issuer
}

func authedCostSheetRequest(issuer *authn.TokenIssuer, userID uint, role, method, path string, body any) *http.Request {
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

// TestGetCostSheetSummaries_IncludesOwnerID is the Phase 6 regression test:
// GetCostSheetSummaries' Select list must include ou_id, or
// dto.CostSheetSummaryDTO.OwnerID silently comes back zero for every row
// (exactly what happened here after Phase 2 renamed the field but this
// handler's raw column list was never updated to match).
func TestGetCostSheetSummaries_IncludesOwnerID(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	require.NoError(t, config.DB.Exec(
		`INSERT INTO cost_sheets (order_no, buyer, style, dev_type, status, ou_id) VALUES (?, ?, ?, ?, ?, ?)`,
		"ORD-1", "Acme", "Style-1", "dev", "draft", 42,
	).Error)

	// Owner (ADMIN, so view.all is available, but plain "mine" scope
	// already covers a row you own) requests their own summaries.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 42, "ADMIN", http.MethodGet, "/cost-sheets/summary", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var rows []struct {
		OwnerID uint   `json:"ownerId"`
		Buyer   string `json:"buyer"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 1)
	require.Equal(t, uint(42), rows[0].OwnerID, "ou_id must round-trip through GetCostSheetSummaries into OwnerID")
}

func TestGetCostSheetSummaries_MineScopeExcludesOthers(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	require.NoError(t, config.DB.Exec(
		`INSERT INTO cost_sheets (order_no, buyer, style, dev_type, status, ou_id) VALUES (?, ?, ?, ?, ?, ?)`,
		"ORD-1", "Acme", "Style-1", "dev", "draft", 42,
	).Error)
	require.NoError(t, config.DB.Exec(
		`INSERT INTO cost_sheets (order_no, buyer, style, dev_type, status, ou_id) VALUES (?, ?, ?, ?, ?, ?)`,
		"ORD-2", "Other", "Style-2", "dev", "draft", 99,
	).Error)

	// Merchandiser (view.less only, not view.all) requesting default scope
	// sees only its own row.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 42, "Merchandiser", http.MethodGet, "/cost-sheets/summary", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var rows []struct {
		Buyer string `json:"buyer"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 1)
	require.Equal(t, "Acme", rows[0].Buyer)

	// Same role asking for ?scope=all (which it isn't granted) is forbidden.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 42, "Merchandiser", http.MethodGet, "/cost-sheets/summary?scope=all", nil))
	require.Equal(t, http.StatusForbidden, w.Code)

	// ADMIN (view.all) asking for ?scope=all sees both.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodGet, "/cost-sheets/summary?scope=all", nil))
	require.Equal(t, http.StatusOK, w.Code)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 2)
}

// TestCostSheet_CreateStampsOriginAndRequiresPermission is the regression
// test for the bug this pass found and fixed: CreateCostSheet used to leave
// OUId at its zero value forever (a stale TODO predating authz.Claims), so
// no ownership check could ever work for CostSheet.
func TestCostSheet_CreateStampsOriginAndRequiresPermission(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	body := map[string]any{"orderNo": "ORD-1", "buyerId": acmeBuyerID(t), "style": "Style-1"}

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPost, "/cost-sheets", body))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	var created struct {
		OUId uint `json:"ouId"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	require.Equal(t, uint(7), created.OUId, "CreateCostSheet must stamp the caller as origin")

	// A role with no costsheet:create grant is forbidden.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 9, "Unprivileged", http.MethodPost, "/cost-sheets", body))
	require.Equal(t, http.StatusForbidden, w.Code)
}

// TestCostSheet_OwnershipGatesGetUpdateDelete proves Get/Update/Delete now
// actually check ownership for CostSheet — previously nothing did (see
// TestCostSheet_CreateStampsOriginAndRequiresPermission's doc: OUId was
// never even stamped in the first place).
func TestCostSheet_OwnershipGatesGetUpdateDelete(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPost, "/cost-sheets",
		map[string]any{"orderNo": "ORD-1", "buyerId": acmeBuyerID(t), "style": "Style-1"}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	// A different Merchandiser (no view.all) can't see it...
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 42, "Merchandiser", http.MethodGet, "/cost-sheets/1", nil))
	require.Equal(t, http.StatusForbidden, w.Code)

	// ...but ADMIN (view.all) can, and gets the full detail shape.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 42, "ADMIN", http.MethodGet, "/cost-sheets/1", nil))
	require.Equal(t, http.StatusOK, w.Code)

	// The owner (view.less) gets the lighter summary shape instead of the
	// full detail — no "items"/"financials"/etc keys.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodGet, "/cost-sheets/1", nil))
	require.Equal(t, http.StatusOK, w.Code)
	var body map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &body))
	_, hasItems := body["items"]
	require.False(t, hasItems, "view.less caller should get CostSheetSummaryDTO, not the full detail")
	require.Equal(t, "Acme", body["buyer"])

	// A different Merchandiser can't delete it (no delete.any, doesn't own it).
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 42, "Merchandiser", http.MethodDelete, "/cost-sheets/1", nil))
	require.Equal(t, http.StatusForbidden, w.Code)

	// The owner can delete their own.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodDelete, "/cost-sheets/1", nil))
	require.Equal(t, http.StatusNoContent, w.Code)
}

// TestCostSheet_AssignmentGrantsAccess is the end-to-end proof for "assign
// multiple roles on one cost sheet": a Merchandiser who neither owns the
// row nor holds view.all can still reach it once assigned a role (here,
// ADMIN) on that one specific CostSheet.
func TestCostSheet_AssignmentGrantsAccess(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPost, "/cost-sheets",
		map[string]any{"orderNo": "ORD-1", "buyerId": acmeBuyerID(t), "style": "Style-1"}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 55, "Merchandiser", http.MethodGet, "/cost-sheets/1", nil))
	require.Equal(t, http.StatusForbidden, w.Code)

	require.NoError(t, config.DB.Create(&rbac.Assignment{
		ResourceType: "costsheet", ResourceID: 1, AssigneeUserID: 55, Role: "ADMIN",
	}).Error)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 55, "Merchandiser", http.MethodGet, "/cost-sheets/1", nil))
	require.Equal(t, http.StatusOK, w.Code, "assigned ADMIN role should grant view.all on this one resource")
}

// TestCreateCostSheet_GeneratesOrderNoAndIgnoresClientValue is Phase D's
// regression test for bug row 14: orderNo is now server-generated
// (G<yy>-<id>, see AfterCreateCostSheet) and a client-supplied value is
// silently ignored rather than accepted, since dto.CostSheetUpsertRequest
// no longer has an orderNo field at all.
func TestCreateCostSheet_GeneratesOrderNoAndIgnoresClientValue(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 7, "Merchandiser", http.MethodPost, "/cost-sheets",
		map[string]any{"orderNo": "SPOOFED", "buyerId": acmeBuyerID(t), "style": "Style-1"}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	var created models.CostSheet
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	require.Regexp(t, `^G\d{2}-1$`, created.OrderNo, "orderNo must be server-generated as G<yy>-<id>")
	require.Equal(t, models.CostSheetStatusCreated, created.Status, "an omitted status must default to created")
}

// TestPatchCostSheet_OrderNoRejected is Phase D's regression test for the
// other half of bug row 14: PATCH can't set orderNo either, now that it's
// not a field of costSheetPatchRequest at all (an unknown key, decoded
// with DisallowUnknownFields — see PatchCostSheet).
func TestPatchCostSheet_OrderNoRejected(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPost, "/cost-sheets",
		map[string]any{"buyerId": acmeBuyerID(t), "style": "Style-1"}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPatch, "/cost-sheets/1",
		map[string]any{"orderNo": "HIJACKED"}))
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())
}

// TestDeleteCostSheet_CascadesToChildren is Phase D's regression test for
// bug row 12: deleting a cost sheet used to orphan its items (and each
// item's price quotations/PI/review-information rows) — see
// cascadeDeleteCostSheetChildren.
func TestDeleteCostSheet_CascadesToChildren(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPost, "/cost-sheets",
		map[string]any{"buyerId": acmeBuyerID(t), "style": "Style-1"}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	item := models.Item{CostSheetID: 1, Category: models.ItemCategoryFabric, ItemName: "Cotton"}
	require.NoError(t, config.DB.Create(&item).Error)
	require.NoError(t, config.DB.Create(&models.ItemSets{CostSheetID: 1, ItemName: "Set A"}).Error)
	require.NoError(t, config.DB.Create(&models.PriceQuotation{
		ItemID: item.ID, CSId: 1, CSOrderId: "ORD-1", Category: "fabric", Item: "Cotton",
		SupplierId: 1, Supplier: "Acme Mills",
	}).Error)
	require.NoError(t, config.DB.Create(&models.PI{
		ItemID: item.ID, PINumber: "PI-1", USNValue: "USN-1", SupplierName: "Acme Mills",
	}).Error)
	require.NoError(t, config.DB.Create(&models.ReviewInformation{ItemID: item.ID, Stage: models.ReviewStageCAD}).Error)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodDelete, "/cost-sheets/1", nil))
	require.Equal(t, http.StatusNoContent, w.Code)

	require.Equal(t, int64(0), countUndeleted(t, &models.Item{}))
	require.Equal(t, int64(0), countUndeleted(t, &models.ItemSets{}))
	require.Equal(t, int64(0), countUndeleted(t, &models.PriceQuotation{}))
	require.Equal(t, int64(0), countUndeleted(t, &models.PI{}))
	require.Equal(t, int64(0), countUndeleted(t, &models.ReviewInformation{}))
}

func countUndeleted(t *testing.T, model any) int64 {
	t.Helper()
	var n int64
	require.NoError(t, config.DB.Model(model).Count(&n).Error)
	return n
}

// TestGetCostSheetOrderNumbers covers what the Order Book's OAN column
// depends on: the number belongs to the ORDER (G<yy>-<order id>), an order
// has it before any cost sheet exists, a sheet that does exist is the
// authority on its own stored number, ?orderBookId= narrows, and another
// user's orders stay out of the default scope.
func TestGetCostSheetOrderNumbers(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)

	// Two orders booked in 2026; only the first has had its cost sheet
	// saved. The sheet's own id (deliberately not 11) is what the old
	// scheme numbered it by.
	require.NoError(t, config.DB.Exec(
		`INSERT INTO orderbook (id, created_at, buyer_id, style_num, ou_id) VALUES (?, ?, ?, ?, ?)`,
		11, time.Date(2026, 3, 1, 0, 0, 0, 0, time.UTC), 1, "Style-1", 42,
	).Error)
	require.NoError(t, config.DB.Exec(
		`INSERT INTO orderbook (id, created_at, buyer_id, style_num, ou_id) VALUES (?, ?, ?, ?, ?)`,
		22, time.Date(2026, 4, 1, 0, 0, 0, 0, time.UTC), 1, "Style-2", 42,
	).Error)
	require.NoError(t, config.DB.Exec(
		`INSERT INTO cost_sheets (id, order_no, order_book_id, buyer, style, status, ou_id) VALUES (?, ?, ?, ?, ?, ?, ?)`,
		585, "G26-11", 11, "Acme", "Style-1", "draft", 42,
	).Error)
	// A development sheet with no order must not show up at all.
	require.NoError(t, config.DB.Exec(
		`INSERT INTO cost_sheets (order_no, buyer, style, status, ou_id) VALUES (?, ?, ?, ?, ?)`,
		"G26-900", "Acme", "Style-3", "draft", 42,
	).Error)

	type row struct {
		OrderBookID uint   `json:"orderBookId"`
		CostSheetID uint   `json:"costSheetId"`
		OrderNo     string `json:"orderNo"`
	}

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 42, "Merchandiser", http.MethodGet, "/cost-sheets/order-numbers", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var rows []row
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 2, "one row per order; the sheet with no order must not appear")
	byOrder := map[uint]row{}
	for _, r := range rows {
		byOrder[r.OrderBookID] = r
	}

	// The order with a sheet: its stored number, which is the order's own
	// — never G26-585, the sheet's id.
	require.Equal(t, "G26-11", byOrder[11].OrderNo)
	require.Equal(t, uint(585), byOrder[11].CostSheetID)

	// The order with no sheet yet still has its OAN, derived from the
	// order's id and the year it was booked in.
	require.Equal(t, "G26-22", byOrder[22].OrderNo)
	require.Zero(t, byOrder[22].CostSheetID, "no cost sheet saved for this order yet")

	// ?orderBookId= narrows to that one order.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 42, "Merchandiser", http.MethodGet, "/cost-sheets/order-numbers?orderBookId=22", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 1)
	require.Equal(t, "G26-22", rows[0].OrderNo)

	// Another user's orders stay out of the default ("mine") scope.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 99, "Merchandiser", http.MethodGet, "/cost-sheets/order-numbers", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Empty(t, rows)
}

// TestCostSheetOrderNo_NumbersFromTheOrder is the other half of the same
// rule, on the write side: the number AfterCreateCostSheet stamps on a new
// sheet comes from its order (id and year), so the OAN the Order Book
// already showed doesn't change when the sheet is finally saved. A sheet
// with no order keeps being numbered by its own id.
func TestCostSheetOrderNo_NumbersFromTheOrder(t *testing.T) {
	setupCostSheetRouter(t)

	require.NoError(t, config.DB.Exec(
		`INSERT INTO orderbook (id, created_at, buyer_id, style_num, ou_id) VALUES (?, ?, ?, ?, ?)`,
		11, time.Date(2026, 3, 1, 0, 0, 0, 0, time.UTC), 1, "Style-1", 42,
	).Error)

	orderID := uint(11)
	linked := &models.CostSheet{OrderBookID: &orderID}
	linked.ID = 585
	no, err := controllers.CostSheetOrderNo(config.DB, linked)
	require.NoError(t, err)
	require.Equal(t, "G26-11", no, "an order-linked sheet is numbered from its order, not from its own id")

	// The order's year, not today's — a sheet saved the following January
	// still carries the number the order was booked under.
	require.Equal(t, "G26-11", controllers.OrderBookOAN(11, time.Date(2026, 3, 1, 0, 0, 0, 0, time.UTC)))

	development := &models.CostSheet{}
	development.ID = 900
	development.CreatedAt = time.Date(2027, 1, 2, 0, 0, 0, 0, time.UTC)
	no, err = controllers.CostSheetOrderNo(config.DB, development)
	require.NoError(t, err)
	require.Equal(t, "G27-900", no, "a sheet with no order is still numbered by its own id")
}

// #1852: a standalone cost sheet names a selectable buyer from the master;
// a typed buyer name alone is refused, and the name is the master's.
func TestCreateCostSheet_RequiresSelectableBuyer(t *testing.T) {
	router, issuer := setupCostSheetRouter(t)
	post := func(body map[string]any) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPost, "/cost-sheets", body))
		return w
	}

	w := post(map[string]any{"buyer": "Acme", "style": "S"})
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), `"field":"buyerId"`)
	require.Contains(t, w.Body.String(), `"tag":"required"`)

	acme := acmeBuyerID(t)
	draft := seedReadyBuyer(t, "Draft Co")
	setBuyerStatus(t, draft, models.BuyerStatusDraft)
	w = post(map[string]any{"buyerId": draft, "style": "S"})
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), models.BuyerNotSelectableTag)

	w = post(map[string]any{"buyerId": acme, "buyer": "typed", "style": "S"})
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var created struct {
		BuyerID *uint  `json:"buyerId"`
		Buyer   string `json:"buyer"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	require.NotNil(t, created.BuyerID)
	require.Equal(t, acme, *created.BuyerID)
	require.Equal(t, "Acme", created.Buyer)
}
