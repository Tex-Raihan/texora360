package controllers_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

func setupOrderCostSheetRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t,
		&models.User{}, &models.CostSheetMessage{}, &models.Activity{},
		&models.CostSheet{}, &models.FeasibilityModel{}, &models.Item{}, &models.ItemSets{},
		&models.RevisionLogUpdateOrder{}, &models.ItemQuery{},
		&models.BiddingEventItem{}, &models.BidQuotation{},
		&models.PriceQuotation{}, &models.PI{}, &models.ReviewInformation{}, &models.FileApproval{},
		&models.OrderBook{}, &models.PoOrderBook{}, &models.BuyerNominatedItem{}, &models.Supplier{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{}, &rbac.Assignment{})
	config.DB = gdb
	actor := models.User{Name: "Cost Sheet Merchant", Email: "merchant@example.test", Role: "ADMIN"}
	require.NoError(t, gdb.Create(&actor).Error)
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	router := gin.New()
	router.Use(authz.AuthMiddleware(issuer))
	router.GET("/cost-sheets/list", controllers.GetCostSheetList)
	router.GET("/cost-sheets/order-book/:id", controllers.GetOrderCostSheet)
	router.PUT("/cost-sheets/order-book/:id", controllers.SaveOrderCostSheet)
	router.POST("/cost-sheets/order-book/:id/rows", controllers.AddOrderCostSheetRows)
	router.DELETE("/cost-sheets/order-book/:id/rows", controllers.DeleteOrderCostSheetRows)
	router.PUT("/cost-sheets/order-book/:id/rows", controllers.UpdateOrderCostSheetRows)
	router.PATCH("/cost-sheets/:id", controllers.PatchCostSheet)
	return router, issuer
}

// seedOrder inserts an order-book row and one PO with two colours (the
// Red colour's orderQty repeats on both of its sizes and counts once).
// Raw inserts skip OrderBook's buyer lookup hook, which needs a buyers row.
func seedOrder(t *testing.T) {
	t.Helper()
	require.NoError(t, config.DB.Exec(
		`INSERT INTO orderbook (id, buyer_id, buyer_name, brand, style_num, planed_line, fob, smv, department, colour, ou_id)
		 VALUES (7, 1, 'Redtape', 'RTS', 'RFS6383', 2, 4.6, 18, 'Mens', '["Red","Blue"]', 1)`,
	).Error)
	require.NoError(t, config.DB.Exec(
		`INSERT INTO po_orderbook (order_book_id, buyer_id, buyer_name, po_number, pcd, ship_date, sales_contract_number, matrix, ou_id)
		 VALUES (7, 1, 'Redtape', 'PO-1', '2026-10-01', '2026-11-15', 'SC-99',
		 '[{"colour":"Red","size":"M","qty":50,"orderQty":100},{"colour":"Red","size":"L","qty":50,"orderQty":100},{"colour":"Blue","size":"M","qty":40,"orderQty":40}]', 1)`,
	).Error)
}

type orderCostSheetResponse struct {
	OrderBook struct {
		ID uint `json:"id"`
	} `json:"orderBook"`
	CostSheet *struct {
		ID          uint              `json:"id"`
		OrderNo     string            `json:"orderNo"`
		OrderBookID *uint             `json:"orderBookId"`
		BuyerID     *uint             `json:"buyerId"`
		Buyer       string            `json:"buyer"`
		Qty         int               `json:"qty"`
		Status      string            `json:"status"`
		Shipment    string            `json:"shipment"`
		Items       []models.Item     `json:"items"`
		ItemSets    []models.ItemSets `json:"itemSets"`
	} `json:"costSheet"`
}

func decodeOrderCostSheet(t *testing.T, w *httptest.ResponseRecorder) orderCostSheetResponse {
	t.Helper()
	var out orderCostSheetResponse
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
	return out
}

func TestOrderCostSheet_SaveDraftThenSubmit(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t)

	// Before the first save the order has no cost sheet.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodGet, "/cost-sheets/order-book/7", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.Nil(t, decodeOrderCostSheet(t, w).CostSheet)

	// Save as draft creates it with the order's figures and the rows sent.
	draft := map[string]any{
		"status":  models.CostSheetStatusCreated,
		"summary": map[string]any{"fob": 4.6, "cm": 2.1, "mcEarningPerDay": 41.4},
		"itemSets": []map[string]any{
			{"department": "Mens", "productType": "Woven", "itemName": "Long Sleeve Shirt", "setSMV": 18, "setMC": 48, "targetPercent": 60},
		},
		"items": []map[string]any{
			{"category": "fabric", "itemName": "Twill 100% Cotton", "yy": 1.2, "wastage": 3, "price": 2.5},
			{"category": "trim", "itemName": "Button", "yy": 8, "price": 0.01},
		},
	}

	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPut, "/cost-sheets/order-book/7", draft))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	saved := decodeOrderCostSheet(t, w).CostSheet
	require.NotNil(t, saved)
	require.Equal(t, models.CostSheetStatusCreated, saved.Status)
	require.Equal(t, uint(7), *saved.OrderBookID)
	require.NotNil(t, saved.BuyerID) // #1852: the order's buyer, by id
	require.Equal(t, uint(1), *saved.BuyerID)
	require.Equal(t, "Redtape", saved.Buyer)
	require.Equal(t, 140, saved.Qty) // Red 100 once + Blue 40
	require.Equal(t, "2026-11-15", saved.Shipment)
	require.NotEmpty(t, saved.OrderNo)
	require.Len(t, saved.ItemSets, 1)
	require.Len(t, saved.Items, 2)
	require.NotEmpty(t, saved.Items[0].Usn)

	// It shows on the list.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodGet, "/cost-sheets/list", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var list []map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &list))
	require.Len(t, list, 1)
	require.EqualValues(t, 1, list[0]["buyerId"])
	require.Equal(t, 4.6, list[0]["fob"])
	// Created from an order book: Phase 1 (costing) has data, 2-4 don't yet.
	require.Equal(t, []any{1.0}, list[0]["phases"])

	// Submit keeps the fabric line (by id), drops the trim, renames the
	// breakdown row.
	submit := map[string]any{
		"status": models.CostSheetStatusSubmitted,
		"itemSets": []map[string]any{
			{"id": saved.ItemSets[0].ID, "itemName": "Shirt", "setSMV": 18, "setMC": 48},
		},
		"items": []map[string]any{
			{"id": saved.Items[0].ID, "category": "fabric", "itemName": "Twill 100% Cotton", "price": 2.7},
		},
	}
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPut, "/cost-sheets/order-book/7", submit))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	submitted := decodeOrderCostSheet(t, w).CostSheet
	require.Equal(t, models.CostSheetStatusSubmitted, submitted.Status)
	require.Equal(t, saved.ID, submitted.ID)
	require.Len(t, submitted.Items, 1)
	require.Equal(t, saved.Items[0].Usn, submitted.Items[0].Usn)
	require.Equal(t, 2.7, submitted.Items[0].Price)
	require.Len(t, submitted.ItemSets, 1)
	require.Equal(t, "Shirt", submitted.ItemSets[0].ItemName)

	// A submitted sheet is no longer editable.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPut, "/cost-sheets/order-book/7", draft))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
}

func TestOrderCostSheet_ResubmitRequiresAndStoresChangeNote(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t)

	orderBookID := uint(7)
	sheet := models.CostSheet{Order: models.Order{
		OrderNo: "CS-CEO-1",
		Buyer:   "Redtape",
		Style:   "RFS6383",
		Status:  models.CostSheetStatusCeoSentBack,
	}}
	sheet.OrderBookID = &orderBookID
	sheet.OUId = 1
	require.NoError(t, config.DB.Create(&sheet).Error)

	requestBody := map[string]any{
		"status":   models.CostSheetStatusCeoResend,
		"items":    []map[string]any{},
		"itemSets": []map[string]any{},
	}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(
		issuer, 1, "ADMIN", http.MethodPut, "/cost-sheets/order-book/7", requestBody,
	))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())

	requestBody["resubmitNote"] = "Updated the FOB breakdown as requested."
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(
		issuer, 1, "ADMIN", http.MethodPut, "/cost-sheets/order-book/7", requestBody,
	))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var reloaded models.CostSheet
	require.NoError(t, config.DB.First(&reloaded, sheet.ID).Error)
	require.Equal(t, models.CostSheetStatusCeoResend, reloaded.Status)
	require.NotEmpty(t, reloaded.CeoSubmittedAt)

	var messages []models.CostSheetMessage
	require.NoError(t, config.DB.Where("cost_sheet_id = ?", sheet.ID).Find(&messages).Error)
	require.Len(t, messages, 1)
	require.Equal(t, "Updated the FOB breakdown as requested.", messages[0].Body)
}

func TestOrderCostSheet_RejectsDuplicateBreakdownNames(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t)

	body := map[string]any{
		"itemSets": []map[string]any{{"itemName": "Shirt"}, {"itemName": "shirt"}},
	}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPut, "/cost-sheets/order-book/7", body))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
}

func TestOrderCostSheet_UnknownOrderIs404(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodGet, "/cost-sheets/order-book/999", nil))
	require.Equal(t, http.StatusNotFound, w.Code, w.Body.String())
}

func TestOrderCostSheet_LabelAndPack(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t)

	// Saved with the sheet...
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPut, "/cost-sheets/order-book/7",
		map[string]any{"label": "RTD-D", "pack": 2}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var saved struct {
		CostSheet struct {
			ID    uint   `json:"id"`
			Label string `json:"label"`
			Pack  int    `json:"pack"`
		} `json:"costSheet"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &saved))
	require.Equal(t, "RTD-D", saved.CostSheet.Label)
	require.Equal(t, 2, saved.CostSheet.Pack)

	// ...and changed on their own with PATCH.
	path := "/cost-sheets/" + strconv.FormatUint(uint64(saved.CostSheet.ID), 10)
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPatch, path,
		map[string]any{"label": "RTS-X", "pack": 4}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var stored models.CostSheet
	require.NoError(t, config.DB.First(&stored, saved.CostSheet.ID).Error)
	require.Equal(t, "RTS-X", stored.Label)
	require.Equal(t, 4, stored.Pack)

	// Pack is 1-4 (0 = not chosen).
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPatch, path, map[string]any{"pack": 5}))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPut, "/cost-sheets/order-book/7", map[string]any{"pack": 5}))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
}

func TestOrderCostSheet_AddRows(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t)

	type rowsResponse struct {
		CostSheet struct {
			ID      uint   `json:"id"`
			OrderNo string `json:"orderNo"`
			Status  string `json:"status"`
			Label   string `json:"label"`
		} `json:"costSheet"`
		ItemSets []models.ItemSets `json:"itemSets"`
		Items    []models.Item     `json:"items"`
	}
	add := func(body map[string]any) (*httptest.ResponseRecorder, rowsResponse) {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPost, "/cost-sheets/order-book/7/rows", body))
		var out rowsResponse
		_ = json.Unmarshal(w.Body.Bytes(), &out)
		return w, out
	}

	// The first add creates the draft sheet, taking label from the body.
	w, first := add(map[string]any{
		"label":    "RTD-D",
		"summary":  map[string]any{"fob": 4.6},
		"itemSets": []map[string]any{{"itemName": "Shirt", "setSMV": 18, "setMC": 48, "targetPercent": 60}},
	})
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	require.NotZero(t, first.CostSheet.ID)
	require.NotEmpty(t, first.CostSheet.OrderNo)
	var created models.ItemSets
	require.NoError(t, config.DB.First(&created, first.ItemSets[0].ID).Error)
	require.True(t, created.Visibility) // new rows are stored visible
	require.Equal(t, models.CostSheetStatusCreated, first.CostSheet.Status)
	require.Equal(t, "RTD-D", first.CostSheet.Label)
	var sheet models.CostSheet // #1852: the order's buyer, by id
	require.NoError(t, config.DB.First(&sheet, first.CostSheet.ID).Error)
	require.NotNil(t, sheet.BuyerID)
	require.Equal(t, uint(1), *sheet.BuyerID)
	require.Equal(t, "Redtape", sheet.Buyer)
	require.Len(t, first.ItemSets, 1)
	require.NotZero(t, first.ItemSets[0].ID)
	// The usn carries the sheet's CS number (G26-7 -> O7-…), not its id.
	csNumber := first.CostSheet.OrderNo[strings.LastIndex(first.CostSheet.OrderNo, "-")+1:]
	require.Regexp(t, fmt.Sprintf(`^O%s-[A-Z2-9]{8}$`, csNumber), first.ItemSets[0].Usn)

	// The next add appends to the same sheet; stored rows stay.
	w, second := add(map[string]any{
		"items": []map[string]any{{"category": "fabric", "itemName": "Twill", "yy": 1.2, "price": 2.5}},
	})
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	require.Equal(t, first.CostSheet.ID, second.CostSheet.ID)
	require.Len(t, second.Items, 1)
	require.NotEmpty(t, second.Items[0].Usn)
	var setCount, itemCount int64
	config.DB.Model(&models.ItemSets{}).Where("cost_sheet_id = ?", first.CostSheet.ID).Count(&setCount)
	config.DB.Model(&models.Item{}).Where("cost_sheet_id = ?", first.CostSheet.ID).Count(&itemCount)
	require.EqualValues(t, 1, setCount)
	require.EqualValues(t, 1, itemCount)

	// A breakdown name already stored is refused.
	w, _ = add(map[string]any{"itemSets": []map[string]any{{"itemName": "shirt"}}})
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())

	// Nothing can be added once the sheet is submitted.
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET status = ? WHERE id = ?`,
		models.CostSheetStatusSubmitted, first.CostSheet.ID).Error)
	w, _ = add(map[string]any{"items": []map[string]any{{"category": "fabric", "itemName": "Plain"}}})
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
}

func TestOrderCostSheet_DeleteRows(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPost, "/cost-sheets/order-book/7/rows", map[string]any{
		"itemSets": []map[string]any{{"itemName": "Shirt"}, {"itemName": "Trouser"}},
		"items":    []map[string]any{{"category": "fabric", "itemName": "Twill"}},
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var added struct {
		CostSheet struct {
			ID uint `json:"id"`
		} `json:"costSheet"`
		ItemSets []models.ItemSets `json:"itemSets"`
		Items    []models.Item     `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &added))
	del := func(body map[string]any) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodDelete, "/cost-sheets/order-book/7/rows", body))
		return w
	}

	// An id from another sheet (or made up) deletes nothing.
	w = del(map[string]any{"itemSetIds": []uint{added.ItemSets[0].ID, 9999}})
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())

	w = del(map[string]any{
		"itemSetIds": []uint{added.ItemSets[0].ID},
		"itemIds":    []uint{added.Items[0].ID},
		"summary":    map[string]any{"fob": 4.6, "cm": 4.6},
	})
	require.Equal(t, http.StatusNoContent, w.Code, w.Body.String())
	// A deleted row is soft-deleted: gone from an ordinary query, still in
	// the table with a deleted_at stamp, and its visibility untouched.
	var shirt models.ItemSets
	require.ErrorIs(t, config.DB.First(&shirt, added.ItemSets[0].ID).Error, gorm.ErrRecordNotFound)
	require.NoError(t, config.DB.Unscoped().First(&shirt, added.ItemSets[0].ID).Error)
	require.True(t, shirt.DeletedAt.Valid)
	require.True(t, shirt.Visibility)
	var twill models.Item
	require.ErrorIs(t, config.DB.First(&twill, added.Items[0].ID).Error, gorm.ErrRecordNotFound)
	require.NoError(t, config.DB.Unscoped().First(&twill, added.Items[0].ID).Error)
	require.True(t, twill.DeletedAt.Valid)
	var trouser models.ItemSets
	require.NoError(t, config.DB.First(&trouser, added.ItemSets[1].ID).Error)
	require.True(t, trouser.Visibility)

	// The page only gets the rows that are left.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodGet, "/cost-sheets/order-book/7", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	loaded := decodeOrderCostSheet(t, w).CostSheet
	require.Len(t, loaded.ItemSets, 1)
	require.Equal(t, "Trouser", loaded.ItemSets[0].ItemName)
	require.Len(t, loaded.Items, 0)

	// A deleted row can't be deleted again.
	w = del(map[string]any{"itemIds": []uint{added.Items[0].ID}})
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	var sheet models.CostSheet
	require.NoError(t, config.DB.First(&sheet, added.CostSheet.ID).Error)
	require.Equal(t, 4.6, sheet.Financials.Data().Cm)

	// The deleted breakdown name can be added again.
	w = httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPost, "/cost-sheets/order-book/7/rows",
		map[string]any{"itemSets": []map[string]any{{"itemName": "Shirt"}}}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	// Locked once submitted.
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET status = ? WHERE id = ?`,
		models.CostSheetStatusSubmitted, added.CostSheet.ID).Error)
	w = del(map[string]any{"itemSetIds": []uint{added.ItemSets[1].ID}})
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
}

func TestOrderCostSheet_UpdateRows(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPost, "/cost-sheets/order-book/7/rows", map[string]any{
		"itemSets": []map[string]any{{"itemName": "Shirt", "setSMV": 18}, {"itemName": "Trouser"}},
		"items":    []map[string]any{{"category": "fabric", "itemName": "Twill", "price": 2.5}},
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var added struct {
		CostSheet struct {
			ID uint `json:"id"`
		} `json:"costSheet"`
		ItemSets []models.ItemSets `json:"itemSets"`
		Items    []models.Item     `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &added))
	update := func(body map[string]any) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodPut, "/cost-sheets/order-book/7/rows", body))
		return w
	}

	w = update(map[string]any{
		"itemSets": []map[string]any{{"id": added.ItemSets[0].ID, "itemName": "Polo", "setSMV": 20}},
		"items":    []map[string]any{{"id": added.Items[0].ID, "category": "fabric", "itemName": "Denim", "price": 3.5}},
		"summary":  map[string]any{"fob": 4.6, "cm": 2.1},
	})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var updated struct {
		ItemSets []models.ItemSets `json:"itemSets"`
		Items    []models.Item     `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &updated))
	require.Len(t, updated.ItemSets, 1)
	require.Equal(t, "Polo", updated.ItemSets[0].ItemName)
	require.Equal(t, added.ItemSets[0].Usn, updated.ItemSets[0].Usn) // usn kept
	require.Len(t, updated.Items, 1)
	require.Equal(t, "Denim", updated.Items[0].ItemName)
	require.Equal(t, added.Items[0].Usn, updated.Items[0].Usn)

	var polo models.ItemSets
	require.NoError(t, config.DB.First(&polo, added.ItemSets[0].ID).Error)
	require.Equal(t, 20.0, polo.SetSMV)
	var denim models.Item
	require.NoError(t, config.DB.First(&denim, added.Items[0].ID).Error)
	require.Equal(t, 3.5, denim.Price)
	var sheet models.CostSheet
	require.NoError(t, config.DB.First(&sheet, added.CostSheet.ID).Error)
	require.Equal(t, 2.1, sheet.Financials.Data().Cm)

	// Keeping its own name is fine; taking another row's name is not.
	w = update(map[string]any{"itemSets": []map[string]any{{"id": added.ItemSets[0].ID, "itemName": "Polo"}}})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	w = update(map[string]any{"itemSets": []map[string]any{{"id": added.ItemSets[0].ID, "itemName": "trouser"}}})
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())

	// Unknown ids, new rows (id 0) and category changes are refused.
	w = update(map[string]any{"items": []map[string]any{{"id": 9999, "category": "fabric", "itemName": "X"}}})
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	w = update(map[string]any{"items": []map[string]any{{"category": "fabric", "itemName": "X"}}})
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())
	w = update(map[string]any{"items": []map[string]any{{"id": added.Items[0].ID, "category": "trim", "itemName": "X"}}})
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())

	// Locked once submitted.
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET status = ? WHERE id = ?`,
		models.CostSheetStatusSubmitted, added.CostSheet.ID).Error)
	w = update(map[string]any{"itemSets": []map[string]any{{"id": added.ItemSets[1].ID, "itemName": "Pant"}}})
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())

	// A UNS query narrowly re-opens that item on an approved sheet. Other
	// rows remain locked, but the queried row can use the normal editor.
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET status = ? WHERE id = ?`,
		models.CostSheetStatusCeoApproved, added.CostSheet.ID).Error)
	require.NoError(t, config.DB.Exec("UPDATE items SET status = ? WHERE id = ?",
		models.ItemStatusUnsQuery, added.Items[0].ID).Error)
	w = update(map[string]any{"items": []map[string]any{{
		"id": added.Items[0].ID, "category": "fabric", "itemName": "Denim", "gsm": "240",
	}}})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.NoError(t, config.DB.First(&denim, added.Items[0].ID).Error)
	require.Equal(t, "240", denim.Gsm)
	require.Equal(t, models.ItemStatusUnsQuery, denim.Status)
}

// A query CAD raised (item_queries) re-opens just that row on an approved
// sheet, like a UNS query: the sheet read names it in openCadQuery and the
// row save is allowed until the merchandiser answers.
func TestOrderCostSheet_CadQueryReopensRow(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t)

	send := func(method string, body any) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", method, "/cost-sheets/order-book/7"+map[bool]string{true: "/rows", false: ""}[method != http.MethodGet], body))
		return w
	}
	w := send(http.MethodPost, map[string]any{
		"items": []map[string]any{{"category": "trim", "itemName": "Button", "price": 1}, {"category": "trim", "itemName": "Zip", "price": 2}},
	})
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var added struct {
		CostSheet struct {
			ID uint `json:"id"`
		} `json:"costSheet"`
		Items []models.Item `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &added))
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET status = ? WHERE id = ?`,
		models.CostSheetStatusCeoApproved, added.CostSheet.ID).Error)
	button, zip := added.Items[0], added.Items[1]
	edit := func(item models.Item) *httptest.ResponseRecorder {
		return send(http.MethodPut, map[string]any{"items": []map[string]any{{
			"id": item.ID, "category": "trim", "itemName": item.ItemName, "gsm": "99",
		}}})
	}
	openQuery := func(item models.Item) {
		require.NoError(t, config.DB.Create(&models.ItemQuery{
			ItemID: item.ID, CostSheetID: added.CostSheet.ID, Title: "Height",
			Description: "check", AskedByID: 2, AskedByName: "CAD", AskedAt: time.Now(),
		}).Error)
	}
	openCad := func() map[uint]string {
		w := send(http.MethodGet, nil)
		require.Equal(t, http.StatusOK, w.Code, w.Body.String())
		var got struct {
			CostSheet struct {
				Items []models.Item `json:"items"`
			} `json:"costSheet"`
		}
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &got))
		out := map[uint]string{}
		for _, it := range got.CostSheet.Items {
			out[it.ID] = it.OpenCadQuery
		}
		return out
	}

	// No query: the approved sheet's rows stay locked.
	require.NotEqual(t, http.StatusOK, edit(button).Code)
	require.Empty(t, openCad()[button.ID])

	// An unanswered CAD query names its title and re-opens only that row.
	openQuery(button)
	got := openCad()
	require.Equal(t, "Height", got[button.ID])
	require.Empty(t, got[zip.ID])
	w = edit(button)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	require.NotEqual(t, http.StatusOK, edit(zip).Code)

	// Answered: locked again and the flag clears.
	require.NoError(t, config.DB.Exec(`UPDATE item_queries SET answered_at = ? WHERE item_id = ?`, time.Now(), button.ID).Error)
	require.Empty(t, openCad()[button.ID])
	require.NotEqual(t, http.StatusOK, edit(button).Code)
}
