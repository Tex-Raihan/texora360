package controllers_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"gorm.io/datatypes"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/models"
)

func listCostSheets(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer) []map[string]any {
	t.Helper()
	w := httptest.NewRecorder()
	router.ServeHTTP(w, authedCostSheetRequest(issuer, 1, "ADMIN", http.MethodGet, "/cost-sheets/list", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var list []map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &list))
	return list
}

// The CEO's cost sheet lists show the figures the Cost Details page shows for
// the same sheet: the FOB the order is booked at now, and CM, EPM and
// Revenue/MC/Day costed against it, and the breakdown's SMV. The sheet saved
// them when its FOB was 150; the order was re-booked at 130 since.
func TestCostSheetList_FiguresFollowTheOrdersFob(t *testing.T) {
	router, issuer := setupOrderCostSheetRouter(t)
	seedOrder(t) // order 7

	commercial := 80.0
	orderID := uint(7)
	sheet := models.CostSheet{OrderBookID: &orderID}
	sheet.Buyer, sheet.Style = "Redtape", "RFS6383"
	sheet.OUId, sheet.Visibility = 1, true
	sheet.Status = models.CostSheetStatusCeoReview
	sheet.Financials = datatypes.NewJSONType(models.Financials{
		Fob: 150, Cm: -43696, McEarningPerDay: -63344867712,
		CommercialPercent: &commercial,
	})
	require.NoError(t, config.DB.Create(&sheet).Error)

	row := models.ItemSets{CostSheetID: sheet.ID, ItemName: "Jacket", SetSMV: 10, EPM: -4369.6}
	row.Visibility = true
	require.NoError(t, config.DB.Create(&row).Error)

	// The order is booked at 130 now.
	require.NoError(t, config.DB.Exec(`UPDATE orderbook SET fob = 130 WHERE id = 7`).Error)

	list := listCostSheets(t, router, issuer)
	require.Len(t, list, 1)
	require.Equal(t, 130.0, list[0]["fob"], "the order's current FOB, not the sheet's 150")
	// cm' = cm + (1 - 80/100) x (130 - 150) = -43696 - 4 = -43700; the details
	// page costs 130 - 43726 - 104 = -43700.
	require.InDelta(t, -43700.0, list[0]["cm"], 0.001)
	require.InDelta(t, -4370.0, list[0]["epm"], 0.001)
	require.InDelta(t, -63350666400.0, list[0]["mcEarningPerDay"], 100)
	require.Equal(t, 10.0, list[0]["smv"], "the breakdown's SMV, not the sheet's own")

	// An order with no FOB yet (a draft): the sheet's own figures stay.
	require.NoError(t, config.DB.Exec(`UPDATE orderbook SET fob = 0 WHERE id = 7`).Error)
	list = listCostSheets(t, router, issuer)
	require.Equal(t, 150.0, list[0]["fob"])
	require.InDelta(t, -43696.0, list[0]["cm"], 0.001)
	require.InDelta(t, -4369.6, list[0]["epm"], 0.001)
}
