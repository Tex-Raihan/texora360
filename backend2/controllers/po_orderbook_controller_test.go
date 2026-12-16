package controllers_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/dto"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// setupPoOrderBookRouter wires the same routes routes.go does for
// /orderbook and /po-orderbook (including the bespoke ?orderBookId= and
// /po-orderbook/summary handling — see po_orderbook_controller.go), over
// an isolated DB.
func setupPoOrderBookRouter(t *testing.T) (router *gin.Engine, issuer *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	db := testutil.SetupDB(t, append(models.BuyerModels(),
		&models.OrderBook{}, &models.PoOrderBook{}, &models.Factory{}, &models.CostSheet{}, &models.Item{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{},
	)...)
	config.DB = db
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.InitCache(ctx, db))

	issuer = authn.NewTokenIssuer("test-secret", time.Hour)
	gc := controllers.NewGenericControllers(db)

	router = gin.New()
	protected := router.Group("/api")
	protected.Use(authz.AuthMiddleware(issuer))
	protected.GET("/orderbook/pending-breakdown", controllers.GetOrderBookPendingBreakdown)
	gc.OrderBooks.RegisterRoutes(protected, "/orderbook")
	protected.GET("/po-orderbook", controllers.GetPoOrderBookSummaries)
	protected.GET("/po-orderbook/summary", controllers.GetPoOrderBookOrderSummaries)
	protected.GET("/po-orderbook/:id", controllers.GetPoOrderBook)
	protected.POST("/po-orderbook", controllers.CreatePoOrderBook)
	protected.PATCH("/po-orderbook/:id", controllers.PatchPoOrderBook)
	protected.DELETE("/po-orderbook/:id", controllers.DeletePoOrderBook)

	return router, issuer
}

func poBuyer(t *testing.T, name string) uint {
	t.Helper()
	return seedReadyBuyer(t, name)
}

// createOrderBook POSTs an Order Book row as userID and returns its id.
func createOrderBook(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, userID uint, buyerID uint, styleNum string) uint {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, userID, "Merchandiser", http.MethodPost, "/api/orderbook", map[string]any{
		"buyerId": buyerID, "styleNum": styleNum, "smv": 10.0, "fob": 5.0, "cm": 1.0,
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var created models.OrderBook
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	return created.ID
}

// createPo POSTs a PO with a 2-colour matrix (Navy over 2 sizes sharing one
// OrderQty, White over 1 size) onto orderBookID, as userID.
func createPo(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, userID, buyerID, orderBookID uint, poNumber, pcd, shipDate string) {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, userID, "Merchandiser", http.MethodPost, "/api/po-orderbook", map[string]any{
		"orderBookId": orderBookID, "buyerId": buyerID, "poNumber": poNumber,
		"pcd": pcd, "shipDate": shipDate, "poFob": 2,
		"matrix": []map[string]any{
			{"colour": "Navy", "size": "S", "qty": 20, "orderQty": 40},
			{"colour": "Navy", "size": "M", "qty": 20, "orderQty": 40},
			{"colour": "White", "size": "S", "qty": 20, "orderQty": 20},
		},
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
}

func getOrderSummaries(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, userID uint, role, query string) []dto.PoOrderBookOrderSummaryDTO {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, userID, role, http.MethodGet, "/api/po-orderbook/summary"+query, nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var out []dto.PoOrderBookOrderSummaryDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
	return out
}

// TestPoOrderBookOrderSummaries_AggregatesPerOrder: qty is summed per PO
// with each colour counted once (OrderQty is repeated per size row, not
// per-size additive — see PoOrderBookMatrixEntry), then across every PO of
// the same order; PO numbers and the earliest PCD/ship date come along too.
func TestPoOrderBookOrderSummaries_AggregatesPerOrder(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	buyer := poBuyer(t, "RedTape")
	orderA := createOrderBook(t, router, issuer, 7, buyer, "STY-A")
	orderB := createOrderBook(t, router, issuer, 7, buyer, "STY-B")

	// Two POs on order A: 60 each (Navy 40 once + White 20), later PCD first.
	createPo(t, router, issuer, 7, buyer, orderA, "PO-A-2", "2025-02-10", "2025-02-25")
	createPo(t, router, issuer, 7, buyer, orderA, "PO-A-1", "2025-01-10", "2025-01-25")
	// One PO on order B.
	createPo(t, router, issuer, 7, buyer, orderB, "PO-B-1", "2025-03-10", "2025-03-25")

	out := getOrderSummaries(t, router, issuer, 7, "Merchandiser", "")
	byOrder := map[uint]dto.PoOrderBookOrderSummaryDTO{}
	for _, r := range out {
		byOrder[r.OrderBookID] = r
	}
	require.Len(t, out, 2)

	a := byOrder[orderA]
	require.Equal(t, 120, a.OrderQty, "2 POs × (40 Navy once + 20 White)")
	require.ElementsMatch(t, []string{"PO-A-1", "PO-A-2"}, a.PoNumbers)
	require.Equal(t, "2025-01-10", a.Pcd, "earliest of the two POs")
	require.Equal(t, "2025-01-25", a.ShipDate)

	b := byOrder[orderB]
	require.Equal(t, 60, b.OrderQty)
	require.Equal(t, []string{"PO-B-1"}, b.PoNumbers)
	require.Equal(t, "2025-03-10", b.Pcd)
}

// TestPoOrderBookOrderSummaries_NotBoundedByPageSize: this is the fix
// itself — an order with more POs than the paginated GET /po-orderbook
// would ever return in one page (DefaultPageSize=20) still gets counted in
// full, because the summary endpoint isn't paginated.
func TestPoOrderBookOrderSummaries_NotBoundedByPageSize(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	buyer := poBuyer(t, "RedTape")
	order := createOrderBook(t, router, issuer, 7, buyer, "STY-MANY")
	const n = 25 // > DefaultPageSize (20)
	for i := 0; i < n; i++ {
		createPo(t, router, issuer, 7, buyer, order,
			"PO-MANY-"+string(rune('A'+i)), "2025-01-10", "2025-01-25")
	}

	out := getOrderSummaries(t, router, issuer, 7, "Merchandiser", "")
	require.Len(t, out, 1)
	require.Equal(t, n*60, out[0].OrderQty)
	require.Len(t, out[0].PoNumbers, n)
}

// TestPoOrderBookOrderSummaries_ScopedByDefault: the default (no
// ?scope=all) view only aggregates the caller's own POs; ?scope=all (with
// a role holding view.all) sees everyone's.
func TestPoOrderBookOrderSummaries_ScopedByDefault(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	buyer := poBuyer(t, "RedTape")
	mine := createOrderBook(t, router, issuer, 7, buyer, "STY-MINE")
	theirs := createOrderBook(t, router, issuer, 8, buyer, "STY-THEIRS")
	createPo(t, router, issuer, 7, buyer, mine, "PO-MINE", "2025-01-10", "2025-01-25")
	createPo(t, router, issuer, 8, buyer, theirs, "PO-THEIRS", "2025-01-10", "2025-01-25")

	mineOnly := getOrderSummaries(t, router, issuer, 7, "Merchandiser", "")
	require.Len(t, mineOnly, 1)
	require.Equal(t, mine, mineOnly[0].OrderBookID)

	all := getOrderSummaries(t, router, issuer, 1, "ADMIN", "?scope=all")
	ids := make([]uint, len(all))
	for i, r := range all {
		ids[i] = r.OrderBookID
	}
	require.ElementsMatch(t, []uint{mine, theirs}, ids)
}

// TestPoOrderBook_WritesKeepCostSheetQuantitiesCurrent: a PO write
// recomputes the order's cost sheet qty and each line's Total Required
// Quantity / cost / per-pc value (internal/costing), so the Sourcing pages
// agree with Cost Details without the sheet being saved again. Only the
// POs that count do: one booked with the order (Approved), not one added
// once the sheet exists (Pending Approval until Audit approves it).
func TestPoOrderBook_WritesKeepCostSheetQuantitiesCurrent(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	buyerID := poBuyer(t, "Acme")
	orderID := createOrderBook(t, router, issuer, 1, buyerID, "ST-1")

	// Booked with the order: Approved. Navy 40 (counted once) + White 20 = 60.
	createPo(t, router, issuer, 1, buyerID, orderID, "PO-1", "2026-12-01", "2027-01-15")

	require.NoError(t, config.DB.Exec(
		`INSERT INTO cost_sheets (id, order_no, order_book_id, qty, ou_id, version) VALUES (5, 'G26-1', ?, 0, 1, 1)`, orderID).Error)
	require.NoError(t, config.DB.Exec(
		`INSERT INTO items (id, cost_sheet_id, category, usn, item_name, yy, wastage, price, total, visibility, version)
		 VALUES (7, 5, 'fabric', 'F1-AAAA', 'Cotton', 1.5, 10, 2, 0, true, 1)`).Error)
	read := func() (qty int, total, cost, perPcs float64) {
		t.Helper()
		require.NoError(t, config.DB.Raw(`SELECT qty FROM cost_sheets WHERE id = 5`).Scan(&qty).Error)
		var r struct{ Total, Cost, PerPcsValue float64 }
		require.NoError(t, config.DB.Raw(`SELECT total, cost, per_pcs_value FROM items WHERE id = 7`).Scan(&r).Error)
		return qty, r.Total, r.Cost, r.PerPcsValue
	}

	var poID uint
	require.NoError(t, config.DB.Raw(`SELECT id FROM po_orderbook WHERE po_number = 'PO-1'`).Scan(&poID).Error)

	// Any write to the PO recomputes: 1.5 × 60 × 1.1 = 99.
	w := httptest.NewRecorder()
	router.ServeHTTP(w, versionedRequest(issuer, 1, "Alice", "Merchandiser", http.MethodPatch,
		fmt.Sprintf("/api/po-orderbook/%d", poID), 1, map[string]any{"destination": "Hamburg"}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	qty, total, cost, perPcs := read()
	require.Equal(t, 60, qty)
	require.InDelta(t, 99.0, total, 1e-9)
	require.InDelta(t, 198.0, cost, 1e-9)
	require.InDelta(t, 3.3, perPcs, 1e-9)

	// Added once the sheet exists: Pending Approval, not counted yet.
	createPo(t, router, issuer, 1, buyerID, orderID, "PO-2", "2026-12-01", "2027-01-15")
	var status string
	require.NoError(t, config.DB.Raw(`SELECT status FROM po_orderbook WHERE po_number = 'PO-2'`).Scan(&status).Error)
	require.Equal(t, models.PoStatusPendingApproval, status)
	qty, total, _, _ = read()
	require.Equal(t, 60, qty)
	require.InDelta(t, 99.0, total, 1e-9)
}

// TestPoOrderBook_SummaryCostedQtyAndRejected: the order summary's OrderQty
// is every PO on the order but a rejected one, and CostedQty the part the
// cost sheet is costed on — so a PO waiting for approval shows as the gap
// between the two instead of the list and Cost Details disagreeing.
func TestPoOrderBook_SummaryCostedQtyAndRejected(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	buyerID := poBuyer(t, "Acme")
	orderID := createOrderBook(t, router, issuer, 1, buyerID, "ST-1")

	// Booked with the order: Approved, counted (60 pieces).
	createPo(t, router, issuer, 1, buyerID, orderID, "PO-1", "2026-12-01", "2027-01-15")
	require.NoError(t, config.DB.Exec(
		`INSERT INTO cost_sheets (id, order_no, order_book_id, qty, ou_id, version) VALUES (5, 'G26-1', ?, 0, 1, 1)`, orderID).Error)
	// Added once the sheet exists: Pending Approval, not counted yet.
	createPo(t, router, issuer, 1, buyerID, orderID, "PO-2", "2026-12-01", "2027-01-15")

	summary := func() dto.PoOrderBookOrderSummaryDTO {
		t.Helper()
		for _, s := range getOrderSummaries(t, router, issuer, 1, "Merchandiser", "") {
			if s.OrderBookID == orderID {
				return s
			}
		}
		t.Fatalf("no summary for order %d", orderID)
		return dto.PoOrderBookOrderSummaryDTO{}
	}
	s := summary()
	require.Equal(t, 120, s.OrderQty)
	require.Equal(t, 60, s.CostedQty)

	require.NoError(t, config.DB.Exec(
		`UPDATE po_orderbook SET status = ? WHERE po_number = 'PO-2'`, models.PoStatusRejected).Error)
	s = summary()
	require.Equal(t, 60, s.OrderQty, "a rejected PO is not part of the order")
	require.Equal(t, 60, s.CostedQty)
	require.InDelta(t, 120.0, s.TotalPoValue, 1e-9, "60 pcs × $2, the rejected PO's value left out")
}
