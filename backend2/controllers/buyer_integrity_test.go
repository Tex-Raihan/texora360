package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/models"
)

// raw writes rows as they are, without the model hooks (which would look
// the buyer up and validate a whole order), so a test can set the copies
// up exactly.
func raw() *gorm.DB { return config.DB.Session(&gorm.Session{SkipHooks: true}) }

func TestDeleteBuyer_RefusedWhileInUse(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	created := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, identityBody("Acme", "G", "")), http.StatusCreated))
	path := fmt.Sprintf("/buyers/%d", created.ID)

	order := models.OrderBook{BuyerID: created.ID, BuyerName: "Acme", StyleNum: "S1"}
	require.NoError(t, raw().Create(&order).Error)
	po := models.PoOrderBook{OrderBookID: order.ID, BuyerID: created.ID, BuyerName: "Acme", PoNumber: "PO-1"}
	require.NoError(t, raw().Create(&po).Error)

	// A Draft buyer, but an order and its PO use it.
	w := do(t, r, asMerchant(issuer, http.MethodDelete, path, 0, nil), http.StatusConflict)
	var body struct {
		Error struct {
			Code    string `json:"code"`
			Message string `json:"message"`
		} `json:"error"`
		Details struct {
			References []models.BuyerReference `json:"references"`
		} `json:"details"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &body), w.Body.String())
	require.Equal(t, "buyer_in_use", body.Error.Code)
	require.Contains(t, body.Error.Message, "while 1 order, 1 PO still use it")
	kinds := map[string]int64{}
	for _, ref := range body.Details.References {
		kinds[ref.Kind] = ref.Count
	}
	require.Equal(t, map[string]int64{"orders": 1, "pos": 1}, kinds)

	// Deleted records don't count, but another buyer paying through it does.
	require.NoError(t, config.DB.Delete(&po).Error)
	require.NoError(t, config.DB.Delete(&order).Error)
	other := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, identityBody("Brio", "G", "")), http.StatusCreated))
	require.NoError(t, raw().Model(&models.Buyer{}).Where("id = ?", other.ID).UpdateColumn("payer_buyer_id", created.ID).Error)
	w = do(t, r, asMerchant(issuer, http.MethodDelete, path, 0, nil), http.StatusConflict)
	require.Contains(t, w.Body.String(), `"kind":"buyers"`)

	require.NoError(t, raw().Model(&models.Buyer{}).Where("id = ?", other.ID).UpdateColumn("payer_buyer_id", nil).Error)
	do(t, r, asMerchant(issuer, http.MethodDelete, path, 0, nil), http.StatusNoContent)
}

func TestBuyerRename_UpdatesTheCopies(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	created := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, identityBody("Acme", "G", "")), http.StatusCreated))
	path := fmt.Sprintf("/buyers/%d", created.ID)
	id := created.ID

	order := models.OrderBook{BuyerID: id, BuyerName: "Acme", StyleNum: "S1"}
	require.NoError(t, raw().Create(&order).Error)
	require.NoError(t, raw().Create(&models.PoOrderBook{OrderBookID: order.ID, BuyerID: id, BuyerName: "Acme", PoNumber: "PO-1"}).Error)
	require.NoError(t, raw().Create(&models.OrderProjection{BuyerID: id, BuyerName: "Acme"}).Error)
	sheet := models.CostSheet{BuyerID: &id, Order: models.Order{Buyer: "Acme", Style: "S1"}}
	require.NoError(t, raw().Create(&sheet).Error)
	require.NoError(t, raw().Create(&models.FeasibilityModel{CostSheetID: sheet.ID, BuyerID: &id, Buyer: "Acme", Style: "S1"}).Error)
	// Another buyer's order that happens to carry the same name.
	stranger := models.OrderBook{BuyerID: id + 100, BuyerName: "Acme", StyleNum: "S2"}
	require.NoError(t, raw().Create(&stranger).Error)
	var before models.OrderBook
	require.NoError(t, config.DB.First(&before, order.ID).Error)

	renamed := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPatch, path, created.Version,
		map[string]any{"buyerName": "Acme Global"}), http.StatusOK))
	require.Equal(t, "Acme Global", renamed.BuyerName)

	names := func(table, column string) []string {
		var out []string
		require.NoError(t, config.DB.Table(table).Where("buyer_id = ?", id).Pluck(column, &out).Error)
		return out
	}
	require.Equal(t, []string{"Acme Global"}, names("orderbook", "buyer_name"))
	require.Equal(t, []string{"Acme Global"}, names("po_orderbook", "buyer_name"))
	require.Equal(t, []string{"Acme Global"}, names("order_projections", "buyer_name"))
	require.Equal(t, []string{"Acme Global"}, names("cost_sheets", "buyer"))
	require.Equal(t, []string{"Acme Global"}, names("feasibility_models", "buyer"))

	var after, untouched models.OrderBook
	require.NoError(t, config.DB.First(&after, order.ID).Error)
	require.Equal(t, before.Version, after.Version, "the copy is written without a version bump")
	require.NoError(t, config.DB.First(&untouched, stranger.ID).Error)
	require.Equal(t, "Acme", untouched.BuyerName, "only this buyer's records")

	// A save that keeps the name leaves the copies alone.
	require.NoError(t, raw().Model(&models.OrderBook{}).Where("id = ?", order.ID).UpdateColumn("buyer_name", "stale").Error)
	do(t, r, asMerchant(issuer, http.MethodPatch, path, renamed.Version, map[string]any{"region": "EU"}), http.StatusOK)
	require.NoError(t, config.DB.First(&after, order.ID).Error)
	require.Equal(t, "stale", after.BuyerName)
}

func TestBuyerExposure_FromOpenPOs(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	payer := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, identityBody("Acme", "G", "")), http.StatusCreated))
	child := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, identityBody("Brio", "G", "")), http.StatusCreated))
	other := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, identityBody("Cora", "G", "")), http.StatusCreated))
	require.NoError(t, raw().Model(&models.Buyer{}).Where("id = ?", child.ID).UpdateColumn("payer_buyer_id", payer.ID).Error)

	do(t, r, asMerchant(issuer, http.MethodPut, fmt.Sprintf("/buyers/%d/sections/commercial_finance", payer.ID), 0,
		map[string]any{"exposures": []map[string]any{
			{"factory": "F1", "exposureCap": 10000, "currency": "USD", "currentExposure": 999},
			{"exposureCap": 50000},
		}}), http.StatusOK)

	pid := payer.ID
	order := func(buyer uint, payerID *uint, factory, currency string, pos map[string]float64) {
		ob := models.OrderBook{BuyerID: buyer, PayerBuyerID: payerID, StyleNum: "S", Factory: factory, FobCurrency: currency}
		require.NoError(t, raw().Create(&ob).Error)
		n := 0
		for status, value := range pos {
			n++
			po := models.PoOrderBook{OrderBookID: ob.ID, BuyerID: buyer,
				PoNumber: fmt.Sprintf("PO-%d-%d", ob.ID, n), Status: status, PoValue: value}
			require.NoError(t, raw().Create(&po).Error)
			// A PO from before PO statuses: the column default would make
			// it a draft.
			require.NoError(t, raw().Model(&po).UpdateColumn("status", status).Error)
		}
	}
	order(payer.ID, &pid, "f1 ", "USD", map[string]float64{
		models.PoStatusApproved: 3000, models.PoStatusPendingApproval: 1000,
		models.PoStatusDraft: 500, models.PoStatusCancelled: 700, models.PoStatusRejected: 800, models.PoStatusSuperseded: 900,
	})
	order(payer.ID, nil, "F2", "", map[string]float64{"": 2000}) // before payers were kept
	order(payer.ID, &pid, "F1", "EUR", map[string]float64{models.PoStatusApproved: 400})
	order(child.ID, &pid, "F2", "USD", map[string]float64{models.PoStatusApproved: 100})
	order(other.ID, nil, "F1", "USD", map[string]float64{models.PoStatusApproved: 9999})

	got := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodGet, fmt.Sprintf("/buyers/%d", payer.ID), 0, nil), http.StatusOK))
	require.Len(t, got.Exposures, 2)
	require.Equal(t, 4000.0, got.Exposures[0].CurrentExposure, "F1 in USD: approved + pending")
	require.Equal(t, 6000.0, got.Exposures[0].Headroom)
	require.Equal(t, 6100.0, got.Exposures[1].CurrentExposure, "every factory, USD")
	require.Equal(t, 43900.0, got.Exposures[1].Headroom)

	// The child's order context shows its payer's exposure.
	w := do(t, r, asMerchant(issuer, http.MethodGet, fmt.Sprintf("/buyers/%d/order-context", child.ID), 0, nil), http.StatusOK)
	var ctx struct {
		Exposures []models.BuyerExposure `json:"exposures"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &ctx))
	require.Len(t, ctx.Exposures, 2)
	require.Equal(t, 4000.0, ctx.Exposures[0].CurrentExposure)
}
