package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/internal/sourcing"
	"backend2/models"
)

type offersJSON struct {
	Items []sourcing.OfferView `json:"items"`
}

func decodeOffers(t *testing.T, body []byte) []sourcing.OfferView {
	t.Helper()
	var o offersJSON
	require.NoError(t, json.Unmarshal(body, &o))
	return o.Items
}

// seedSupplier adds a supplier named name with id id.
func seedSupplier(t *testing.T, id uint, name string) {
	t.Helper()
	require.NoError(t, config.DB.Exec(
		`INSERT INTO suppliers (id, supplier_name, ou_id, version) VALUES (?, ?, 1, 1)`, id, name).Error)
}

func TestBiddingOffers_AddRankEditDelete(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true) // CS value 20
	b := seedLine(t, 1, "fabric", "F1-BBBB", "Denim", 5, 4, true)        // CS value 20
	seedSupplier(t, 1, "Etasia Interlinings Ltd.")
	seedSupplier(t, 2, "Tropical Fabrics Inc.")

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{a, b}, "currency": "USD", "biddingDays": 3, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d/offers", e.ID)

	add := map[string]any{"offers": []map[string]any{
		{"itemId": a, "supplierId": 1, "offerPrice": 1.5, "negotiatedPrice": 1.2, "capacity": "5,000 MTR",
			"offerDate": "2026-08-01T00:00:00Z", "deliveryDate": "2026-09-01T00:00:00Z",
			"materialFileUrl": "https://files/m.pdf", "comment": "Can ship in 3 weeks"},
		{"itemId": a, "supplierId": 2, "offerPrice": 1.1},
		{"itemId": b, "supplierId": 2, "offerPrice": 5},
	}}
	// Adding offers needs sourcing:bid.write.
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, path, add), http.StatusForbidden)

	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path, add), http.StatusCreated)
	offers := decodeOffers(t, w.Body.Bytes())
	require.Len(t, offers, 3)

	// USN a first, cheapest first: supplier 2 at 1.1, then supplier 1 at
	// its negotiated 1.2.
	require.Equal(t, "F1-AAAA", offers[0].Usn)
	require.Equal(t, uint(2), offers[0].SupplierID)
	require.Equal(t, 1, offers[0].Rank)
	require.InDelta(t, 11.0, offers[0].TotalValue, 1e-9)
	require.InDelta(t, 9.0, offers[0].PnL, 1e-9)
	require.Equal(t, "Etasia Interlinings Ltd.", offers[1].SupplierName)
	require.Equal(t, 2, offers[1].Rank)
	require.InDelta(t, 1.2, offers[1].UnitPrice, 1e-9)
	require.InDelta(t, 12.0, offers[1].TotalValue, 1e-9)
	require.Equal(t, "5,000 MTR", offers[1].Capacity)
	require.NotNil(t, offers[1].DeliveryDate)
	// USN b: one offer, over budget.
	require.Equal(t, "F1-BBBB", offers[2].Usn)
	require.Equal(t, 1, offers[2].Rank)
	require.InDelta(t, -5.0, offers[2].PnL, 1e-9)

	// offerCount is the suppliers who accepted the invite in the portal
	// (sourcing.ResponseCounts): offers recorded by staff don't add to it.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/bidding-events/%d", e.ID), nil), http.StatusOK)
	var withCount struct {
		OfferCount int `json:"offerCount"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &withCount))
	require.Zero(t, withCount.OfferCount)

	// Any staff token reads them.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path, nil), http.StatusOK)
	require.Len(t, decodeOffers(t, w.Body.Bytes()), 3)

	// One offer per supplier and USN — also within one Add Now.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path,
		map[string]any{"offers": []map[string]any{{"itemId": a, "supplierId": 1, "offerPrice": 2}}}), http.StatusConflict)
	require.Contains(t, w.Body.String(), "duplicate_offer")
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path,
		map[string]any{"offers": []map[string]any{
			{"supplierId": 1, "offerPrice": 2}, {"supplierId": 1, "offerPrice": 3},
		}}), http.StatusConflict)

	// Bad rows: unknown supplier, a USN outside the event, no price.
	other := seedLine(t, 1, "trim", "T1-CCCC", "Zipper", 5, 1, true)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path,
		map[string]any{"offers": []map[string]any{{"supplierId": 99, "offerPrice": 2}}}), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "invalid_supplier")
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path,
		map[string]any{"offers": []map[string]any{{"itemId": other, "supplierId": 1, "offerPrice": 2}}}), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "invalid_item")
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path,
		map[string]any{"offers": []map[string]any{{"supplierId": 1}}}), http.StatusUnprocessableEntity)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path, map[string]any{"offers": []any{}}), http.StatusBadRequest)

	// An offer for the whole event is priced on all its USNs (15 units,
	// CS value 40).
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path,
		map[string]any{"offers": []map[string]any{{"supplierId": 1, "offerPrice": 2}}}), http.StatusCreated)
	offers = decodeOffers(t, w.Body.Bytes())
	require.Len(t, offers, 4)
	require.Empty(t, offers[0].Usn)
	require.InDelta(t, 30.0, offers[0].TotalValue, 1e-9)
	require.InDelta(t, 10.0, offers[0].PnL, 1e-9)

	// Editing re-ranks: supplier 1 negotiates USN a down to 1.0.
	etasia := offers[2]
	require.Equal(t, uint(1), etasia.SupplierID)
	edit := map[string]any{"itemId": a, "supplierId": 1, "offerPrice": 1.5, "negotiatedPrice": 1.0}
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, fmt.Sprintf("%s/%d", path, etasia.ID), edit), http.StatusOK)
	offers = decodeOffers(t, w.Body.Bytes())
	require.Equal(t, uint(1), offers[1].SupplierID)
	require.Equal(t, 1, offers[1].Rank)

	// Removing a USN from the draft drops its offers.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, fmt.Sprintf("/bidding-events/%d", e.ID),
		map[string]any{"removeItemIds": []uint{b}}), http.StatusOK)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path, nil), http.StatusOK)
	offers = decodeOffers(t, w.Body.Bytes())
	require.Len(t, offers, 3)

	// Delete one.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, fmt.Sprintf("%s/%d", path, offers[0].ID), nil), http.StatusOK)
	require.Len(t, decodeOffers(t, w.Body.Bytes()), 2)

	// Deleting the draft removes its offers too.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, fmt.Sprintf("/bidding-events/%d", e.ID), nil), http.StatusOK)
	var left int64
	require.NoError(t, config.DB.Model(&models.BiddingOffer{}).Where("bidding_event_id = ?", e.ID).Count(&left).Error)
	require.Zero(t, left)
}

func TestBiddingOffers_ClosedEventRefusesChanges(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	seedSupplier(t, 1, "Etasia Interlinings Ltd.")

	live := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 3, "action": "launch"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", live), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d/offers", e.ID)
	row := map[string]any{"offers": []map[string]any{{"itemId": a, "supplierId": 1, "offerPrice": 1.5}}}

	// A live event still takes offers (offline quotes).
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path, row), http.StatusCreated)

	// A cancelled one doesn't.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/cancel", e.ID), nil), http.StatusOK)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path, row), http.StatusConflict)
	require.Contains(t, w.Body.String(), "illegal_transition")

	// Its offers stay readable.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path, nil), http.StatusOK)
	require.Len(t, decodeOffers(t, w.Body.Bytes()), 1)

	// An unknown event is a 404.
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/bidding-events/999/offers", nil), http.StatusNotFound)
}

// A pool USN keeps the suppliers of a cancelled bid until they are deleted, and
// the next bid made with it takes them over.
func TestHeldOffers_PoolUsnKeepsSuppliersAfterCancel(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	seedSupplier(t, 1, "Coastal Denim Mills")
	seedSupplier(t, 2, "Golden Thread Sweaters")

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 3, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	first := decodeEvent(t, w.Body.Bytes())
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/offers", first.ID), map[string]any{"offers": []map[string]any{
		{"itemId": a, "supplierId": 1, "offerPrice": 100},
		{"itemId": a, "supplierId": 2, "offerPrice": 200},
	}}), http.StatusCreated)

	held := func() []sourcing.OfferView {
		w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/item-held-offers?ids=%d", a), nil), http.StatusOK)
		var out struct {
			Items []sourcing.OfferView `json:"items"`
		}
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
		return out.Items
	}
	// Nothing is held while the bid is alive.
	require.Empty(t, held())

	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/cancel", first.ID), nil), http.StatusOK)

	// The USN is back in the pool with both suppliers still on it.
	offers := held()
	require.Len(t, offers, 2)
	require.Equal(t, "Coastal Denim Mills", offers[0].SupplierName)
	require.Equal(t, 100.0, offers[0].OfferPrice)

	// One is deleted for good.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, fmt.Sprintf("/item-held-offers/%d", offers[1].ID), nil), http.StatusOK)
	require.Len(t, held(), 1)
	// An offer of a live bid is not a held one.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, "/item-held-offers/99999", nil), http.StatusNotFound)

	// The next bid takes the remaining supplier over, invited, with its price.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	next := decodeEvent(t, w.Body.Bytes())
	// offerCount is suppliers who accepted the invite in the portal, not recorded offers.
	require.Zero(t, next.OfferCount)
	require.Equal(t, 1, next.InviteCount)
	require.Empty(t, held())
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/bidding-events/%d/offers", next.ID), nil), http.StatusOK)
	require.Contains(t, w.Body.String(), "Coastal Denim Mills")
	require.NotContains(t, w.Body.String(), "Golden Thread Sweaters")
}

func TestGroupOffers_HeldOnTheGroupUntilItIsBid(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	first := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	second := seedLine(t, 1, "fabric", "F1-BBBB", "100% cotton", 5, 2, true)
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive)
	seedSupplierWith(t, 2, "Delta", models.SupplierStatusActive)
	add := func(id uint) groupedResultJSON {
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", id), nil), http.StatusOK)
		var res groupedResultJSON
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
		return res
	}
	group := add(first).Group
	add(second)
	events := func() int64 {
		var n int64
		require.NoError(t, config.DB.Model(&models.BiddingEvent{}).Count(&n).Error)
		return n
	}
	path := fmt.Sprintf("/item-groups/%d/offers", group.ID)

	// Add Supplier on a group saves the offer against the group: no bid is
	// made, and the group stays open.
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path, map[string]any{
		"offers": []map[string]any{{"supplierId": 1, "offerPrice": 3, "negotiatedPrice": 2.5}},
	}), http.StatusCreated)
	var resp struct {
		Items []sourcing.OfferView `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &resp))
	require.Len(t, resp.Items, 1)
	require.Equal(t, "Etasia", resp.Items[0].SupplierName)
	require.Equal(t, 2.5, resp.Items[0].UnitPrice)
	require.Equal(t, 15.0, resp.Items[0].Qty) // all the group's USNs
	require.EqualValues(t, 0, events())
	require.Equal(t, models.ItemGroupStatusOpen, groupStatus(t, group.ID))
	// The same supplier twice is a duplicate.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path, map[string]any{
		"offers": []map[string]any{{"supplierId": 1, "offerPrice": 3}},
	}), http.StatusConflict)

	// They are read back by group, and a second supplier is added to the same group.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path, map[string]any{
		"offers": []map[string]any{{"supplierId": 2, "offerPrice": 4}},
	}), http.StatusCreated)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/item-group-offers?ids=%d", group.ID), nil), http.StatusOK)
	var byGroup struct {
		Groups map[string][]sourcing.OfferView `json:"groups"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &byGroup))
	held := byGroup.Groups[fmt.Sprint(group.ID)]
	require.Len(t, held, 2)
	require.Equal(t, "Etasia", held[0].SupplierName) // cheapest first
	require.Equal(t, 1, held[0].Rank)

	// Deleting one leaves the other.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, fmt.Sprintf("%s/%d", path, held[1].ID), nil), http.StatusOK)

	// Saving the group as a draft makes the bid (one bid number) and the
	// held supplier moves onto it.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", map[string]any{
		"source": "item_groups", "groupIds": []uint{group.ID}, "currency": "USD", "biddingDays": 3, "action": "draft",
	}), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	require.EqualValues(t, 1, events())
	var onEvent int64
	require.NoError(t, config.DB.Model(&models.BiddingOffer{}).Where("bidding_event_id = ?", e.ID).Count(&onEvent).Error)
	require.EqualValues(t, 1, onEvent)
	var left int64
	require.NoError(t, config.DB.Model(&models.GroupOffer{}).Where("item_group_id = ?", group.ID).Count(&left).Error)
	require.EqualValues(t, 0, left)
}
