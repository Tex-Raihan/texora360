package controllers_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"testing"

	"backend2/config"
	"backend2/models"
	"github.com/stretchr/testify/require"
)

func TestRevisionOrder_ApprovalStoresPhaseTwoWithoutChangingPhaseOne(t *testing.T) {
	router, issuer := setupRevisionOrderRouter(t)
	seedRevisionOrderSheet(t)
	original := models.Financials{Fob: 5.15, Cm: 2, TotalCost: 3150, TotalCmValue: 2000}
	raw, err := json.Marshal(original)
	require.NoError(t, err)
	require.NoError(t, config.DB.Exec("UPDATE cost_sheets SET buyer = ?, style = ?, financials = ? WHERE id = ?", "Redtape", "RFS6383", string(raw), 3).Error)
	require.NoError(t, config.DB.Exec("UPDATE orderbook SET cm = ? WHERE id = ?", 2, 7).Error)
	row := createRevisionOrder(t, router, issuer, map[string]any{
		"changeType": models.RevisionOrderFobUpcharge, "source": "buyer email",
		"reason": "Price increase", "image": "https://example.test/evidence.png",
		"totalQty": 1000, "currentFob": 5.15, "latestFob": 6.0,
	})
	require.Equal(t, http.StatusOK, moveRevisionOrder(t, router, issuer, row.ID, "ADMIN", models.RevisionOrderStatusAudit).Code)
	require.Equal(t, http.StatusOK, moveRevisionOrder(t, router, issuer, row.ID, "Audit", models.RevisionOrderStatusCeo).Code)
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "CEO", http.MethodPatch,
		"/cost-sheets/order-book/7/order-revisions/"+strconv.FormatUint(uint64(row.ID), 10)+"/status",
		map[string]any{"status": models.RevisionOrderStatusApproved, "summary": map[string]any{
			"fob": 6.0, "cm": 2.85, "totalCmValue": 2850,
			"phaseTwoComparison": map[string]any{"orderValue": 6000, "cm": 2850, "cogs": nil},
		}}))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var sheet models.CostSheet
	require.NoError(t, config.DB.First(&sheet, 3).Error)
	f := sheet.Financials.Data()
	require.NotNil(t, f.PhaseTwo)
	require.Equal(t, 6.0, f.PhaseTwo.Fob)
	require.Equal(t, 2850.0, f.PhaseTwo.TotalCmValue)
	require.Equal(t, 6000.0, f.PhaseTwo.Comparison.OrderValue)
	f.PhaseTwo = nil
	require.Equal(t, original, f)
	require.Equal(t, 6.0, loadOrderBook(t).Fob)
}
