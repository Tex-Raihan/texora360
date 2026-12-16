package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/models"
)

// #1918: a change to a buyer's nominated items is kept in a history (who,
// when, from where, old and new supplier, scope and brand), and the open
// bids and issued PIs on lines the old nomination gave its supplier to are
// flagged until someone reviews them. Lines themselves keep their supplier.
func TestBuyer_NominationChangeHistoryAndReviews(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	r.GET("/buyers/:id/nomination-changes", controllers.GetBuyerNominationChanges)
	r.GET("/buyers/:id/nomination-reviews", controllers.GetBuyerNominationReviews)
	r.POST("/buyers/:id/nomination-reviews/:flagId/review", controllers.ReviewBuyerNominationFlag)

	noHooks := config.DB.Session(&gorm.Session{SkipHooks: true})
	supplier := func(name string) uint {
		s := models.Supplier{SupplierName: name, Status: models.SupplierStatusActive, SupplierType: models.SupplierTypeExternal}
		require.NoError(t, noHooks.Create(&s).Error)
		return s.ID
	}
	zipCo, anyCo, otherZip := supplier("Zip Co"), supplier("Any Co"), supplier("Other Zip")

	body := identityBody("Nordic", "G", "")
	body["nominatedItems"] = []map[string]any{
		{"itemCategory": "Zipper", "nominatedSupplierId": zipCo},
		{"itemCategory": "Button", "nominatedSupplierId": otherZip},
	}
	buyer := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, body), http.StatusCreated))
	require.Len(t, buyer.NominatedItems, 2)
	zipperRow, buttonRow := buyer.NominatedItems[0], buyer.NominatedItems[1]
	path := fmt.Sprintf("/buyers/%d", buyer.ID)

	type change struct {
		Action          string `json:"action"`
		Via             string `json:"via"`
		NominationID    uint   `json:"nominationId"`
		OldSupplierName string `json:"oldSupplierName"`
		NewSupplierName string `json:"newSupplierName"`
		OldItemCategory string `json:"oldItemCategory"`
		NewItemCategory string `json:"newItemCategory"`
		ChangedByName   string `json:"changedByName"`
		EffectiveDate   string `json:"effectiveDate"`
	}
	changes := func() []change {
		var out []change
		require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodGet, path+"/nomination-changes", 0, nil),
			http.StatusOK).Body.Bytes(), &out))
		return out
	}
	// Creating the buyer added both rows.
	created := changes()
	require.Len(t, created, 2)
	for _, c := range created {
		require.Equal(t, models.NominationChangeAdded, c.Action)
		require.Equal(t, models.NominationViaBuyer, c.Via)
		require.Equal(t, "Mina", c.ChangedByName)
		require.NotEmpty(t, c.EffectiveDate)
	}

	// A cost sheet of the buyer's: lines that took the Zipper nomination,
	// one that took Button's, and one sourced openly.
	require.NoError(t, config.DB.Exec(
		`INSERT INTO cost_sheets (id, order_no, buyer, buyer_id, style, status, ou_id, version) VALUES (1, 'G26-1', 'Nordic', ?, 'S', 'x', 1, 1)`,
		buyer.ID).Error)
	line := func(usn, source, supplier, extra string) uint {
		require.NoError(t, config.DB.Exec(
			`INSERT INTO items (cost_sheet_id, category, usn, item_name, source, develop_supplier, extra, version)
			 VALUES (1, 'trim', ?, 'Zip', ?, ?, ?, 1)`, usn, source, supplier, extra).Error)
		var id uint
		require.NoError(t, config.DB.Raw(`SELECT id FROM items WHERE usn = ?`, usn).Scan(&id).Error)
		return id
	}
	byID := line("T-1", "Nominated", "Zip Co",
		fmt.Sprintf(`{"trimCategory":"Zipper","nominationId":%d,"nominatedSupplierIds":[%d]}`, zipperRow.ID, zipCo))
	byName := line("T-2", "Nominated", "zip co", `{"trimCategory":"Zipper"}`)
	button := line("T-3", "Nominated", "Other Zip", `{"trimCategory":"Button"}`)
	open := line("T-4", "Non-Nominated", "Zip Co", `{"trimCategory":"Zipper"}`)
	closedOnly := line("T-5", "Nominated", "Zip Co", `{"trimCategory":"Zipper"}`)
	// Multiple nominated: no supplier picked yet (Zip Co is a candidate),
	// and one where Other Zip was picked.
	candidates := fmt.Sprintf(`{"trimCategory":"Zipper","nominationType":"multiple","nominatedSupplierIds":[%d,%d]}`, zipCo, otherZip)
	unpicked := line("T-6", "Nominated", "", candidates)
	pickedOther := line("T-7", "Nominated", "Other Zip", candidates)

	bid := func(id uint, status string, items ...uint) {
		require.NoError(t, config.DB.Exec(
			`INSERT INTO bidding_events (id, code, source, status, target_price, currency, bidding_days, version)
			 VALUES (?, ?, 'uns_pool', ?, 0, 'USD', 3, 1)`, id, fmt.Sprintf("BID-%d", id), status).Error)
		for _, it := range items {
			require.NoError(t, config.DB.Exec(
				`INSERT INTO bidding_event_items (bidding_event_id, item_id, version) VALUES (?, ?, 1)`, id, it).Error)
		}
	}
	bid(1, models.BiddingStatusLive, byID, button, open, unpicked, pickedOther)
	bid(2, models.BiddingStatusDraft, byName)
	bid(3, models.BiddingStatusClosed, closedOnly)
	require.NoError(t, config.DB.Exec(
		`INSERT INTO pi (item_id, pi_number, usn_value, supplier_name, version) VALUES (?, 'PI-9', 'T-1', 'Zip Co', 1)`, byID).Error)

	// Zipper moves from Zip Co to Any Co; Button only gets a validity.
	edit := []map[string]any{
		{"id": zipperRow.ID, "itemCategory": "Zipper", "nominatedSupplierId": anyCo},
		{"id": buttonRow.ID, "itemCategory": "Button", "nominatedSupplierId": otherZip, "validityDate": "2099-12-31"},
	}
	saved := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPut, path+"/sections/compliance_quality", buyer.Version,
		map[string]any{"nominatedItems": edit}), http.StatusOK))

	got := changes()
	require.Len(t, got, 4)
	require.Equal(t, models.NominationChangeChanged, got[0].Action)
	require.Equal(t, buttonRow.ID, got[0].NominationID)
	require.Equal(t, zipperRow.ID, got[1].NominationID)
	require.Equal(t, "Zip Co", got[1].OldSupplierName)
	require.Equal(t, "Any Co", got[1].NewSupplierName)

	type review struct {
		ID         uint   `json:"id"`
		Kind       string `json:"kind"`
		ItemID     uint   `json:"itemId"`
		USN        string `json:"usn"`
		BidCode    string `json:"bidCode"`
		PINumber   string `json:"piNumber"`
		CSNumber   string `json:"csNumber"`
		ReviewedAt any    `json:"reviewedAt"`
		ReviewNote string `json:"reviewNote"`
		Change     struct {
			OldSupplierName string `json:"oldSupplierName"`
			NewSupplierName string `json:"newSupplierName"`
		} `json:"change"`
	}
	reviews := func(query string) []review {
		var out []review
		require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodGet, path+"/nomination-reviews"+query, 0, nil),
			http.StatusOK).Body.Bytes(), &out))
		return out
	}
	// The open bids and the PI on the lines that took Zip Co for Zipper: not
	// Button's line, not the openly sourced one, not a closed bid.
	flags := reviews("")
	require.Len(t, flags, 4)
	seen := map[string]bool{}
	for _, f := range flags {
		seen[fmt.Sprintf("%s %s %s%s", f.Kind, f.USN, f.BidCode, f.PINumber)] = true
		require.Equal(t, "G26-1", f.CSNumber)
		require.Equal(t, "Zip Co", f.Change.OldSupplierName)
		require.Equal(t, "Any Co", f.Change.NewSupplierName)
		require.Nil(t, f.ReviewedAt)
	}
	require.Equal(t, map[string]bool{"bid T-1 BID-1": true, "bid T-2 BID-2": true, "bid T-6 BID-1": true, "pi T-1 PI-9": true}, seen)

	// The lines keep their supplier: the change is for new lines only.
	var supplierNow string
	require.NoError(t, config.DB.Raw(`SELECT develop_supplier FROM items WHERE id = ?`, byID).Scan(&supplierNow).Error)
	require.Equal(t, "Zip Co", supplierNow)

	// Reviewing clears a flag, once; an unknown flag is a 404.
	reviewPath := func(id uint) string { return fmt.Sprintf("%s/nomination-reviews/%d/review", path, id) }
	var done review
	require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodPost, reviewPath(flags[0].ID), 0,
		map[string]any{"note": " moved to Any Co "}), http.StatusOK).Body.Bytes(), &done))
	require.NotNil(t, done.ReviewedAt)
	require.Equal(t, "moved to Any Co", done.ReviewNote)
	do(t, r, asMerchant(issuer, http.MethodPost, reviewPath(flags[0].ID), 0, nil), http.StatusConflict)
	do(t, r, asMerchant(issuer, http.MethodPost, reviewPath(999), 0, nil), http.StatusNotFound)
	require.Len(t, reviews("?open=true"), 3)
	all := reviews("")
	require.Len(t, all, 4)
	require.NotNil(t, all[3].ReviewedAt, "reviewed flags come last")

	// Removing the Zipper row again flags nothing twice: the same bids and
	// PI are still waiting (Any Co took no line); its removal is recorded.
	do(t, r, asMerchant(issuer, http.MethodPut, path+"/sections/compliance_quality", saved.Version,
		map[string]any{"nominatedItems": edit[1:]}), http.StatusOK)
	require.Equal(t, models.NominationChangeRemoved, changes()[0].Action)
	require.Len(t, reviews("?open=true"), 3)
}
