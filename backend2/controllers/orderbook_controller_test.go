package controllers_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/dto"
	"backend2/internal/platform/authn"
)

// createSizeLaterOrder POSTs an order booked with "Add size later" (no
// sizes, one colour) under status, as userID, and returns its id.
func createSizeLaterOrder(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, userID, buyerID uint, styleNum, status string) uint {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, userID, "Merchandiser", http.MethodPost, "/api/orderbook", map[string]any{
		"buyerId": buyerID, "styleNum": styleNum, "status": status,
		"sizeLater": true, "colour": []string{"Navy"},
		"smv": 10.0, "fob": 5.0, "cm": 1.0,
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var created struct {
		ID uint `json:"id"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	return created.ID
}

func getPendingBreakdown(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, userID uint, role, query string) []dto.OrderBookPendingBreakdownDTO {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, userID, role, http.MethodGet, "/api/orderbook/pending-breakdown"+query, nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var out []dto.OrderBookPendingBreakdownDTO
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
	return out
}

// TestOrderBookPendingBreakdown_ListsOnlyBookedSizeLaterOrders: a booked
// order saved with "Add size later" is listed with its colour-wise PO qty;
// an ordinary order and a size-later draft are not.
func TestOrderBookPendingBreakdown_ListsOnlyBookedSizeLaterOrders(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	buyer := poBuyer(t, "RedTape")
	pending := createSizeLaterOrder(t, router, issuer, 7, buyer, "STY-PENDING", "21_order_create")
	createSizeLaterOrder(t, router, issuer, 7, buyer, "STY-DRAFT", "24_new_order")
	createOrderBook(t, router, issuer, 7, buyer, "STY-NORMAL")

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPost, "/api/po-orderbook", map[string]any{
		"orderBookId": pending, "buyerId": buyer, "poNumber": "PO-P-1", "pcd": "2026-11-10",
		"matrix": []map[string]any{{"colour": "Navy", "size": "", "qty": 500, "orderQty": 500}},
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())

	out := getPendingBreakdown(t, router, issuer, 7, "Merchandiser", "")
	require.Len(t, out, 1)
	require.Equal(t, pending, out[0].OrderBookID)
	require.Equal(t, "STY-PENDING", out[0].StyleNum)
	require.Equal(t, 500, out[0].OrderQty)
	require.Equal(t, []string{"PO-P-1"}, out[0].PoNumbers)
	require.Equal(t, []string{"Navy"}, out[0].Colour)
	require.Equal(t, "2026-11-10", out[0].Pcd)
}

// TestOrderBookPendingBreakdown_ClearedOnceSizesGiven: saving the order
// with sizes and sizeLater false fulfils the task.
func TestOrderBookPendingBreakdown_ClearedOnceSizesGiven(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	buyer := poBuyer(t, "RedTape")
	id := createSizeLaterOrder(t, router, issuer, 7, buyer, "STY-1", "21_order_create")
	require.Len(t, getPendingBreakdown(t, router, issuer, 7, "Merchandiser", ""), 1)

	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedRequest(issuer, 7, "Merchandiser", http.MethodPatch, "/api/orderbook/"+itoa(id), map[string]any{
		"sizeLater": false, "size": []string{"S", "M"},
	}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	require.Empty(t, getPendingBreakdown(t, router, issuer, 7, "Merchandiser", ""))
}

// TestOrderBookPendingBreakdown_ScopedByDefault: own orders by default,
// everyone's with ?scope=all for a view.all role.
func TestOrderBookPendingBreakdown_ScopedByDefault(t *testing.T) {
	router, issuer := setupPoOrderBookRouter(t)
	buyer := poBuyer(t, "RedTape")
	mine := createSizeLaterOrder(t, router, issuer, 7, buyer, "STY-MINE", "21_order_create")
	theirs := createSizeLaterOrder(t, router, issuer, 8, buyer, "STY-THEIRS", "21_order_create")

	mineOnly := getPendingBreakdown(t, router, issuer, 7, "Merchandiser", "")
	require.Len(t, mineOnly, 1)
	require.Equal(t, mine, mineOnly[0].OrderBookID)

	all := getPendingBreakdown(t, router, issuer, 1, "ADMIN", "?scope=all")
	ids := make([]uint, len(all))
	for i, r := range all {
		ids[i] = r.OrderBookID
	}
	require.ElementsMatch(t, []uint{mine, theirs}, ids)
}
