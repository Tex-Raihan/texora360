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
	"backend2/internal/rbac"
	"backend2/models"
)

// #1853: the buyer's Nominated items pick a line's supplier (Cost Details
// pre-fills from the picks), and a supplier's page lists the buyers that
// nominate it.
func TestBuyer_NominationPicksAndSupplierNominations(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	r.GET("/buyers/:id/nomination-picks", controllers.GetBuyerNominationPicks)
	r.GET("/suppliers/:id/buyer-nominations", controllers.GetSupplierBuyerNominations)

	noHooks := config.DB.Session(&gorm.Session{SkipHooks: true})
	supplier := func(name string) uint {
		s := models.Supplier{SupplierName: name, Status: models.SupplierStatusActive, SupplierType: models.SupplierTypeExternal}
		require.NoError(t, noHooks.Create(&s).Error)
		return s.ID
	}
	zipCo, anyCo, otherZip := supplier("Zip Co"), supplier("Any Co"), supplier("Other Zip")

	body := identityBody("Nordic", "G", "")
	body["brands"] = []map[string]any{{"brandName": "Kids"}, {"brandName": "Men"}}
	body["nominatedItems"] = []map[string]any{
		{"itemCategory": "ALL", "nominatedSupplierId": anyCo},
		{"itemCategory": "Zipper", "brand": "Kids", "nominatedSupplierId": zipCo, "validityDate": "2099-12-31"},
		{"itemCategory": "Button", "nominatedSupplierId": zipCo},
		{"itemCategory": "Button", "nominatedSupplierId": otherZip},
		{"itemCategory": "Zipper", "brand": "Men", "nominatedSupplierId": zipCo, "validityDate": "2020-01-31"},
	}
	buyer := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, body), http.StatusCreated))

	type pick struct {
		Section      string   `json:"section"`
		Category     string   `json:"category"`
		SupplierID   uint     `json:"supplierId"`
		SupplierName string   `json:"supplierName"`
		Type         string   `json:"type"`
		Suppliers    []string `json:"-"`
	}
	picks := func(query string) []pick {
		var out struct {
			Picks []struct {
				pick
				Suppliers []struct {
					SupplierName string `json:"supplierName"`
				} `json:"suppliers"`
			} `json:"picks"`
		}
		require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodGet,
			fmt.Sprintf("/buyers/%d/nomination-picks%s", buyer.ID, query), 0, nil), http.StatusOK).Body.Bytes(), &out))
		picks := make([]pick, 0, len(out.Picks))
		for _, p := range out.Picks {
			got := p.pick
			got.Suppliers = []string{}
			for _, s := range p.Suppliers {
				got.Suppliers = append(got.Suppliers, s.SupplierName)
			}
			picks = append(picks, got)
		}
		return picks
	}
	got := picks("?brand=Kids&item=trim:Zipper&item=trim:Button&item=fabric:Woven%20Fabric&item=other:&item=packing:")
	require.Len(t, got, 5)
	require.Equal(t, pick{Section: "trim", Category: "Zipper", SupplierID: zipCo, SupplierName: "Zip Co",
		Type: "single", Suppliers: []string{"Zip Co"}}, got[0])
	require.Zero(t, got[1].SupplierID, "two Button rows: multiple nominated")
	require.Equal(t, "multiple", got[1].Type)
	require.Equal(t, []string{"Zip Co", "Other Zip"}, got[1].Suppliers)
	require.Equal(t, anyCo, got[2].SupplierID, "ALL covers any material")
	require.Zero(t, got[3].SupplierID, "an Other Charge takes no nomination")
	require.Empty(t, got[3].Type)
	require.Empty(t, got[3].Suppliers)
	require.Equal(t, anyCo, got[4].SupplierID)

	// Men's zipper nomination has expired; ALL applies.
	require.Equal(t, anyCo, picks("?brand=Men&item=trim:Zipper")[0].SupplierID)
	require.Empty(t, picks(""))
	do(t, r, asMerchant(issuer, http.MethodGet, fmt.Sprintf("/buyers/%d/nomination-picks?item=sewing:Zipper", buyer.ID), 0, nil), http.StatusBadRequest)
	do(t, r, asMerchant(issuer, http.MethodGet, fmt.Sprintf("/buyers/%d/nomination-picks?date=1/1/2026", buyer.ID), 0, nil), http.StatusBadRequest)
	do(t, r, asMerchant(issuer, http.MethodGet, "/buyers/999/nomination-picks", 0, nil), http.StatusNotFound)

	// Zip Co's page: Nordic nominates it three times, one of them expired.
	var listed struct {
		Nominations []struct {
			BuyerID        uint   `json:"buyerId"`
			BuyerName      string `json:"buyerName"`
			ItemCategory   string `json:"itemCategory"`
			Brand          string `json:"brand"`
			Expired        bool   `json:"expired"`
			NominationType string `json:"nominationType"`
			SupplierCount  int    `json:"supplierCount"`
		} `json:"nominations"`
	}
	require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodGet,
		fmt.Sprintf("/suppliers/%d/buyer-nominations", zipCo), 0, nil), http.StatusOK).Body.Bytes(), &listed))
	require.Len(t, listed.Nominations, 3)
	for _, n := range listed.Nominations {
		require.Equal(t, buyer.ID, n.BuyerID)
		require.Equal(t, "Nordic", n.BuyerName)
		require.Equal(t, n.Brand == "Men", n.Expired)
		switch {
		case n.Expired:
			require.Empty(t, n.NominationType, "an expired row nominates no one")
		case n.ItemCategory == "Button":
			require.Equal(t, "multiple", n.NominationType, "Other Zip is nominated for Button too")
			require.Equal(t, 2, n.SupplierCount)
		default:
			require.Equal(t, "single", n.NominationType)
			require.Equal(t, 1, n.SupplierCount)
		}
	}
	do(t, r, asMerchant(issuer, http.MethodGet, fmt.Sprintf("/suppliers/%d/buyer-nominations", otherZip+100), 0, nil), http.StatusNotFound)
}

// #1853d: the supplier page edits the buyers' Nominated items from the
// supplier's side, with a buyer picked from the buyer list, and links the
// nominations the supplier declared itself to a buyer.
func TestSupplier_BuyerNominationsFromSupplierPage(t *testing.T) {
	r, issuer := setupBuyerRouter(t)
	r.GET("/suppliers/:id/buyer-nominations", controllers.GetSupplierBuyerNominations)
	r.PUT("/suppliers/:id/buyer-nominations", rbac.RequirePermission(rbac.Cache, rbac.PermBuyerWrite),
		controllers.ReplaceSupplierBuyerNominations)

	noHooks := config.DB.Session(&gorm.Session{SkipHooks: true})
	supplier := func(name, status string) uint {
		s := models.Supplier{SupplierName: name, Status: status, SupplierType: models.SupplierTypeExternal}
		require.NoError(t, noHooks.Create(&s).Error)
		return s.ID
	}
	zipCo, otherZip := supplier("Zip Co", models.SupplierStatusActive), supplier("Other Zip", models.SupplierStatusActive)
	draft := supplier("Draft Co", models.SupplierStatusDraft)

	nordic := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, identityBody("Nordic", "G", "")), http.StatusCreated))
	acme := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodPost, "/buyers", 0, identityBody("Acme", "G", "")), http.StatusCreated))

	declared := models.SupplierNomination{SupplierID: zipCo, ProductCategory: "Zipper", BuyerName: "nordic", NominationLetterURL: "https://files.example/letter.pdf"}
	require.NoError(t, config.DB.Create(&declared).Error)

	type row struct {
		NominationID   uint   `json:"nominationId"`
		BuyerID        uint   `json:"buyerId"`
		BuyerName      string `json:"buyerName"`
		ItemCategory   string `json:"itemCategory"`
		Brand          string `json:"brand"`
		EvidenceURL    string `json:"evidenceUrl"`
		NominationType string `json:"nominationType"`
		SupplierCount  int    `json:"supplierCount"`
	}
	type list struct {
		Nominations []row `json:"nominations"`
		Declared    []struct {
			ID        uint   `json:"id"`
			BuyerName string `json:"buyerName"`
		} `json:"declared"`
	}
	put := func(supplierID uint, want int, rows ...map[string]any) list {
		var out list
		w := do(t, r, asMerchant(issuer, http.MethodPut, fmt.Sprintf("/suppliers/%d/buyer-nominations", supplierID), 0,
			map[string]any{"nominations": rows}), want)
		if want == http.StatusOK {
			require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
		}
		return out
	}
	get := func(supplierID uint) list {
		var out list
		require.NoError(t, json.Unmarshal(do(t, r, asMerchant(issuer, http.MethodGet,
			fmt.Sprintf("/suppliers/%d/buyer-nominations", supplierID), 0, nil), http.StatusOK).Body.Bytes(), &out))
		return out
	}

	require.Len(t, get(zipCo).Declared, 1)

	// Zip Co: Nordic's zippers (linking the declared row, brand written
	// in any case) and Acme's buttons.
	got := put(zipCo, http.StatusOK,
		map[string]any{"buyerId": nordic.ID, "itemCategory": "Zipper", "brand": "nordic kids",
			"evidenceUrl": "https://files.example/letter.pdf", "declaredId": declared.ID},
		map[string]any{"buyerId": acme.ID, "itemCategory": "Button"})
	require.Len(t, got.Nominations, 2)
	require.Empty(t, got.Declared, "the declared row is now Nordic's nomination")
	require.Equal(t, "Acme", got.Nominations[0].BuyerName)
	zipper := got.Nominations[1]
	require.Equal(t, "Nordic Kids", zipper.Brand, "the buyer's own spelling")
	require.Equal(t, "https://files.example/letter.pdf", zipper.EvidenceURL)
	require.Equal(t, "single", zipper.NominationType)

	// Nordic's profile lists the row, and its version moved on.
	reloaded := decodeBuyer(t, do(t, r, asMerchant(issuer, http.MethodGet, fmt.Sprintf("/buyers/%d", nordic.ID), 0, nil), http.StatusOK))
	require.Greater(t, reloaded.Version, nordic.Version)
	require.Len(t, reloaded.NominatedItems, 1)
	require.Equal(t, zipCo, *reloaded.NominatedItems[0].NominatedSupplierID)
	require.Equal(t, "Zip Co", reloaded.NominatedItems[0].SupplierName)

	// Other Zip is nominated for Nordic Kids' zippers too: multiple.
	put(otherZip, http.StatusOK, map[string]any{"buyerId": nordic.ID, "itemCategory": " zipper ", "brand": "Nordic Kids"})
	for _, n := range get(zipCo).Nominations {
		if n.ItemCategory == "Zipper" {
			require.Equal(t, "multiple", n.NominationType)
			require.Equal(t, 2, n.SupplierCount)
		} else {
			require.Equal(t, "single", n.NominationType)
		}
	}

	// Zip Co keeps the zipper row (by id) and drops the buttons; Other Zip
	// is again Nordic's single zipper supplier once Zip Co's row goes.
	kept := put(zipCo, http.StatusOK, map[string]any{"nominationId": zipper.NominationID, "buyerId": nordic.ID,
		"itemCategory": "Zipper", "brand": "Nordic Kids", "validityDate": "2099-01-31"})
	require.Len(t, kept.Nominations, 1)
	require.Equal(t, zipper.NominationID, kept.Nominations[0].NominationID)
	put(zipCo, http.StatusOK)
	require.Empty(t, get(zipCo).Nominations)
	require.Equal(t, "single", get(otherZip).Nominations[0].NominationType)

	// #1918: each of those saves is in Nordic's change history, made from
	// the supplier page: Zip Co's zipper row added, its validity changed,
	// then the row removed.
	var history []models.BuyerNominationChange
	require.NoError(t, config.DB.Where("buyer_id = ? AND (old_supplier_id = ? OR new_supplier_id = ?)", nordic.ID, zipCo, zipCo).
		Order("id ASC").Find(&history).Error)
	actions := []string{}
	for _, h := range history {
		require.Equal(t, models.NominationViaSupplier, h.Via)
		actions = append(actions, h.Action)
	}
	require.Equal(t, []string{"added", "changed", "removed"}, actions)

	// Refused: a brand the buyer doesn't have, an unknown buyer, the same
	// buyer + item + brand twice, another supplier's row, a supplier not
	// on the approved list.
	put(zipCo, http.StatusUnprocessableEntity, map[string]any{"buyerId": nordic.ID, "itemCategory": "Zipper", "brand": "Acme Kids"})
	put(zipCo, http.StatusUnprocessableEntity, map[string]any{"buyerId": 999, "itemCategory": "Zipper"})
	put(zipCo, http.StatusUnprocessableEntity,
		map[string]any{"buyerId": nordic.ID, "itemCategory": "All Fabric"},
		map[string]any{"buyerId": nordic.ID, "itemCategory": "all fabrics"})
	theirs := get(otherZip).Nominations[0].NominationID
	put(zipCo, http.StatusUnprocessableEntity, map[string]any{"nominationId": theirs, "buyerId": nordic.ID, "itemCategory": "Zipper"})
	put(draft, http.StatusConflict, map[string]any{"buyerId": nordic.ID, "itemCategory": "Zipper"})
	require.Len(t, get(otherZip).Nominations, 1, "a refused save changes nothing")
	do(t, r, asMerchant(issuer, http.MethodPut, "/suppliers/999/buyer-nominations", 0, map[string]any{}), http.StatusNotFound)
}
