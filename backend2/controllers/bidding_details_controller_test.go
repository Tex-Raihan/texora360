package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"
	"time"

	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/sourcing"
	"backend2/models"
)

type inviteJSON struct {
	models.BiddingInvite
	HasBid         bool `json:"hasBid"`
	CommentCount   int  `json:"commentCount"`
	UnreadComments int  `json:"unreadComments"`
}

type detailsJSON struct {
	Event     biddingEventJSON    `json:"event"`
	Summary   sourcing.BidSummary `json:"summary"`
	Suppliers []struct {
		sourcing.SupplierBid
		InviteID       uint `json:"inviteId"`
		CommentCount   int  `json:"commentCount"`
		UnreadComments int  `json:"unreadComments"`
	} `json:"suppliers"`
	Invites []inviteJSON           `json:"invites"`
	Matrix  sourcing.BidMatrix     `json:"matrix"`
	Trend   sourcing.BidTrend      `json:"trend"`
	Log     []sourcing.BidLogEntry `json:"log"`
}

// seedSupplierWith adds external supplier id in status with Business
// Configuration rows {category, item name}.
func seedSupplierWith(t *testing.T, id uint, name, status string, configs ...[2]string) {
	t.Helper()
	seedSupplierOfType(t, id, name, status, models.SupplierTypeExternal, configs...)
}

// seedSupplierOfType is seedSupplierWith for a supplier of supplierType
// (models.SupplierType*).
func seedSupplierOfType(t *testing.T, id uint, name, status, supplierType string, configs ...[2]string) {
	t.Helper()
	require.NoError(t, config.DB.Exec(
		`INSERT INTO suppliers (id, supplier_name, status, supplier_type, ou_id, version) VALUES (?, ?, ?, ?, 1, 1)`,
		id, name, status, supplierType).Error)
	for _, c := range configs {
		require.NoError(t, config.DB.Create(&models.SupplierBusinessConfig{
			SupplierID: id, ItemCategory: c[0], ItemName: c[1],
		}).Error)
	}
}

// pinClock pins the bidding clock to *now for the test.
func pinClock(t *testing.T, now *time.Time) {
	t.Helper()
	t.Cleanup(controllers.SetBiddingNow(func() time.Time { return *now }))
}

func decodeInvites(t *testing.T, body []byte) []inviteJSON {
	t.Helper()
	var r struct {
		Items []inviteJSON `json:"items"`
	}
	require.NoError(t, json.Unmarshal(body, &r))
	return r.Items
}

func TestBiddingDetails_InvitesOnLaunch(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	b := seedLine(t, 1, "trim", "T1-BBBB", "Button", 100, 0.1, true)
	// Launching invites every approved external supplier dealing in a line's
	// Item Category, whatever item name its Business Configuration lists.
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive, [2]string{"Fabric", " 100%  cotton "}) // a's category
	seedSupplierWith(t, 2, "Denim Co", models.SupplierStatusActive, [2]string{"fabric", "Denim"})        // other name, same category
	seedSupplierWith(t, 3, "Draft Mill", models.SupplierStatusDraft, [2]string{"fabric", "100% Cotton"}) // not approved
	seedSupplierWith(t, 4, "Trims Ltd", models.SupplierStatusActive, [2]string{"TRIM", "button"})        // b's category
	seedSupplierWith(t, 5, "Offline Co", models.SupplierStatusActive)                                    // no configuration
	seedSupplierWith(t, 6, "Zip Co", models.SupplierStatusActive, [2]string{"trim", "Zipper"})           // other trim
	// Saved with the section's label rather than its code: still b's category.
	seedSupplierWith(t, 7, "Label Trims", models.SupplierStatusActive, [2]string{"Stitching Trims", "Button"})
	seedSupplierWith(t, 8, "Carton Co", models.SupplierStatusActive, [2]string{"packing", "Carton"}) // other category
	seedSupplierWith(t, 9, "Rejected Mill", models.SupplierStatusRejected, [2]string{"fabric", "Denim"})
	// An approved internal supplier with the same category is also invited.
	seedSupplierOfType(t, 10, "In-house Mill", models.SupplierStatusActive, models.SupplierTypeInternal, [2]string{"fabric", "100% Cotton"})

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{a, b}, "currency": "USD", "biddingDays": 3, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d", e.ID)

	// A draft invites no one yet.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"/invites", nil), http.StatusOK)
	require.Empty(t, decodeInvites(t, w.Body.Bytes()))

	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/launch", nil), http.StatusOK)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"/invites", nil), http.StatusOK)
	invites := decodeInvites(t, w.Body.Bytes())
	var invited []uint
	for _, i := range invites {
		invited = append(invited, i.SupplierID)
		require.Equal(t, models.BiddingInviteSourceSystem, i.Source)
	}
	require.Equal(t, []uint{1, 2, 4, 6, 7, 10}, invited)

	// Staff invite by hand (needs sourcing:bid.write), internal suppliers
	// included; repeats are ignored. Supplier 10 was already system-invited.
	add := map[string]any{"supplierIds": []uint{10, 10, 1}}
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, path+"/invites", add), http.StatusForbidden)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/invites", add), http.StatusOK)
	invites = decodeInvites(t, w.Body.Bytes())
	require.Len(t, invites, 6)
	require.Equal(t, uint(10), invites[5].SupplierID)
	require.Equal(t, models.BiddingInviteSourceSystem, invites[5].Source)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/invites", map[string]any{"supplierIds": []uint{99}}), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "invalid_supplier")

	// Recording an offer invites its supplier.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/offers",
		map[string]any{"offers": []map[string]any{{"itemId": a, "supplierId": 5, "offerPrice": 1.5}}}), http.StatusCreated)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"/invites", nil), http.StatusOK)
	invites = decodeInvites(t, w.Body.Bytes())
	require.Len(t, invites, 7)
	require.Equal(t, uint(5), invites[6].SupplierID)
	require.Equal(t, models.BiddingInviteSourceOffer, invites[6].Source)
	require.True(t, invites[6].HasBid)
	require.False(t, invites[0].HasBid)

	// An invite with offers can't be taken back; one without can.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, path+"/invites/5", nil), http.StatusConflict)
	require.Contains(t, w.Body.String(), "has_offers")
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, path+"/invites/10", nil), http.StatusOK)
	require.Len(t, decodeInvites(t, w.Body.Bytes()), 6)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, path+"/invites/10", nil), http.StatusNotFound)

	// The details page counts them.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"/details", nil), http.StatusOK)
	var d detailsJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &d))
	require.Equal(t, 6, d.Summary.InvitedSupplierCount)
	require.Equal(t, 1, d.Summary.BidsReceived)
	require.Equal(t, 6, d.Event.InviteCount)

	// The Active Bids List carries the count too ("Invited Suppliers").
	var list struct {
		Items []biddingEventJSON `json:"items"`
	}
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/bidding-events?status="+models.BiddingStatusLive, nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &list))
	require.Len(t, list.Items, 1)
	require.Equal(t, 6, list.Items[0].InviteCount)
	// Its responses count suppliers who accepted on the portal; an offer
	// keyed in by staff isn't one (sourcing.ResponseCounts).
	require.Equal(t, 0, list.Items[0].OfferCount)
}

// A supplier is invited to every bid with a line in an Item Category (cost
// sheet section) its Business Configuration has — the sub-category, type and
// item name it lists don't matter. Approved suppliers are invited
// automatically, whether they are external or internal.
func TestBiddingDetails_InvitesMatchCategory(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	label := seedLine(t, 1, "trim", "T1-LBL1", "Woven Main Label Satin Damask", 100, 0.1, true)
	rib := seedLine(t, 1, "fabric", "F1-RIB1", "Piece Dye Rib (1×1, 2×2) 100% Cotton 30s", 10, 2, true)
	wash := seedLine(t, 1, "mis", "M1-WASH", "WASH", 10, 1, true)
	exec := func(sql string, args ...any) { require.NoError(t, config.DB.Exec(sql, args...).Error) }
	exec(`UPDATE items SET item_type = 'Woven', extra = '{"trimCategory":"Main Label"}' WHERE id = ?`, label)
	exec(`UPDATE items SET item_type = 'Rib (1×1, 2×2)', extra = '{"fabricCategory":"Knit Fabric"}' WHERE id = ?`, rib)

	addConfig := func(id uint, name, category, sub, itemType, itemName string) {
		seedSupplierWith(t, id, name, models.SupplierStatusActive)
		require.NoError(t, config.DB.Create(&models.SupplierBusinessConfig{
			SupplierID: id, ItemCategory: category, ItemSubCategory: sub, ItemType: itemType, ItemName: itemName,
		}).Error)
	}
	addConfig(1, "Label House", "trim", "Main Label", "Woven", "Woven Main Label")        // same family + type
	addConfig(2, "Printed Labels", "trim", "Main Label", "Printed", "Printed Main Label") // other type
	addConfig(3, "Any Label", "trim", " main  label ", "", "Main Label")                  // any type
	addConfig(4, "Knit Mill", "fabric", "Knit Fabric", "", "Knit Fabric")                 // same fabric family
	addConfig(5, "Woven Mill", "fabric", "Woven Fabric", "", "Woven Fabric")              // other fabric family
	addConfig(6, "Wash Plant", "mis", "wash", "", "wash")                                 // Value Addition
	addConfig(7, "Zip Co", "trim", "Zipper", "", "Zipper")                                // other trim
	addConfig(8, "Old Row", "Stitching Trims", "", "", "Elastic")                         // section label, other name
	addConfig(9, "Carton Co", "packing", "Carton", "", "Carton")                          // no packing line
	// Same section and internal: it is invited too. Non-approved suppliers are not.
	seedSupplierOfType(t, 10, "In-house Trims", models.SupplierStatusActive, models.SupplierTypeInternal, [2]string{"trim", "Main Label"})
	seedSupplierWith(t, 11, "Rejected Trims", models.SupplierStatusRejected, [2]string{"trim", "Main Label"})
	seedSupplierWith(t, 12, "Pending Trims", models.SupplierStatusAdd, [2]string{"trim", "Main Label"})

	live := map[string]any{"source": "uns_pool", "itemIds": []uint{label, rib, wash}, "currency": "USD", "biddingDays": 3, "action": "launch"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", live), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/bidding-events/%d/invites", e.ID), nil), http.StatusOK)
	var invited []uint
	for _, i := range decodeInvites(t, w.Body.Bytes()) {
		invited = append(invited, i.SupplierID)
	}
	require.ElementsMatch(t, []uint{1, 2, 3, 4, 5, 6, 7, 8, 10}, invited)

	// Suggestions include the same internal and external suppliers as launching.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
		fmt.Sprintf("/bidding-events/%d/supplier-suggestions", e.ID), nil), http.StatusOK)
	var s struct {
		All struct {
			Items []struct {
				SupplierID   uint `json:"supplierId"`
				MatchesItems bool `json:"matchesItems"`
			} `json:"items"`
		} `json:"all"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &s))
	var matching []uint
	for _, r := range s.All.Items {
		if r.MatchesItems {
			matching = append(matching, r.SupplierID)
		}
	}
	require.ElementsMatch(t, []uint{1, 2, 3, 4, 5, 6, 7, 8, 10}, matching)
	require.Len(t, s.All.Items, len(matching))
}

// Source's manual Add Supplier picker: GET /suppliers/summary?type=internal
// &status=<approved>&itemIds= lists the approved internal suppliers dealing
// in the items' Item Category, whatever item names they list.
func TestSupplierSummaries_ForItemsCategory(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	fabric := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	trim := seedLine(t, 1, "trim", "T1-BBBB", "Button", 100, 0.1, true)

	internal := func(id uint, name, status string, configs ...[2]string) {
		seedSupplierOfType(t, id, name, status, models.SupplierTypeInternal, configs...)
	}
	internal(1, "Denim Mill", models.SupplierStatusActive, [2]string{"Fabric", "Denim"}) // other name, same category
	internal(2, "Button Co", models.SupplierStatusActive, [2]string{"Stitching Trims", "Button"})
	internal(3, "Pending Mill", models.SupplierStatusAdd, [2]string{"fabric", "100% Cotton"})
	internal(4, "Rejected Mill", models.SupplierStatusRejected, [2]string{"fabric", "100% Cotton"})
	internal(5, "Sent Mill", models.SupplierStatusSentForApproval, [2]string{"fabric", "100% Cotton"})
	internal(6, "No Config", models.SupplierStatusActive)
	seedSupplierWith(t, 7, "External Mill", models.SupplierStatusActive, [2]string{"fabric", "100% Cotton"})

	list := func(query string) []uint {
		t.Helper()
		w := sapDo(t, router, authedRequest(issuer, 1, "Source", http.MethodGet, "/suppliers/summary?"+query, nil), http.StatusOK)
		var rows []struct {
			ID uint `json:"id"`
		}
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
		ids := []uint{}
		for _, r := range rows {
			ids = append(ids, r.ID)
		}
		return ids
	}
	picker := "type=internal&status=" + models.SupplierStatusActive + "&itemIds="
	require.Equal(t, []uint{1}, list(picker+fmt.Sprint(fabric)))
	require.Equal(t, []uint{2}, list(picker+fmt.Sprint(trim)))
	require.Equal(t, []uint{1, 2}, list(picker+fmt.Sprintf("%d,%d", fabric, trim)))
	// Without the type filter the external one matches too.
	require.Equal(t, []uint{1, 7}, list("itemIds="+fmt.Sprint(fabric)))
	// An item nobody deals in.
	require.Equal(t, []uint{}, list(picker+"99999"))

	w := sapDo(t, router, authedRequest(issuer, 1, "Source", http.MethodGet, "/suppliers/summary?itemIds=1,x", nil), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "invalid_ids")
}

func TestBiddingDetails_LaunchStraightFromThePoolInvites(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive, [2]string{"fabric", "100% Cotton"})

	live := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 3, "action": "launch"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", live), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/bidding-events/%d/invites", e.ID), nil), http.StatusOK)
	require.Len(t, decodeInvites(t, w.Body.Bytes()), 1)
}

func TestBiddingDetails_PauseAndResume(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	now := time.Date(2026, 8, 1, 10, 0, 0, 0, time.Local)
	pinClock(t, &now)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	seedSupplier(t, 1, "Etasia Interlinings Ltd.")

	live := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 3, "action": "launch"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", live), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d", e.ID)
	deadline := now.AddDate(0, 0, 3)
	require.True(t, deadline.Equal(*e.EndAt))
	offer := map[string]any{"offers": []map[string]any{{"itemId": a, "supplierId": 1, "offerPrice": 1.5}}}

	// Only a live, unpaused event pauses; it needs sourcing:bid.write.
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, path+"/pause", nil), http.StatusForbidden)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/resume", nil), http.StatusConflict)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/pause", nil), http.StatusOK)
	require.NotNil(t, decodeEvent(t, w.Body.Bytes()).PausedAt)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/pause", nil), http.StatusConflict)

	// Paused: no offer changes, the countdown is frozen, and it doesn't close.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/offers", offer), http.StatusConflict)
	require.Contains(t, w.Body.String(), "bidding_paused")
	now = now.Add(2 * time.Hour)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"/details", nil), http.StatusOK)
	var d detailsJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &d))
	require.True(t, d.Summary.Paused)
	require.Equal(t, int64(3*24*3600), d.Summary.RemainingSeconds)

	now = deadline.Add(time.Hour)
	require.NoError(t, controllers.AdvanceBidding())
	var stored models.BiddingEvent
	require.NoError(t, config.DB.First(&stored, e.ID).Error)
	require.Equal(t, models.BiddingStatusLive, stored.Status, "a paused event doesn't close")

	// Resuming moves the deadline out by the paused time (3 days 1 hour).
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/resume", nil), http.StatusOK)
	resumed := decodeEvent(t, w.Body.Bytes())
	require.Nil(t, resumed.PausedAt)
	require.True(t, deadline.Add(3*24*time.Hour+time.Hour).Equal(*resumed.EndAt))
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/offers", offer), http.StatusCreated)

	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"/details", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &d))
	require.False(t, d.Summary.Paused)
	require.Equal(t, int64(3*24*3600), d.Summary.RemainingSeconds)
}

func TestBiddingDetails_RankingMatrixAndTrend(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	now := time.Date(2026, 8, 1, 10, 0, 0, 0, time.Local)
	pinClock(t, &now)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true) // CS value 20
	b := seedLine(t, 1, "fabric", "F1-BBBB", "Denim", 5, 4, true)        // CS value 20
	seedSupplier(t, 1, "Etasia Interlinings Ltd.")
	seedSupplier(t, 2, "Tropical Fabrics Inc.")

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{a, b}, "targetPrice": 2, "currency": "USD", "biddingDays": 3, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d", e.ID)

	// Supplier 1: 2.0 for everything, 1.2 (negotiated) for USN a.
	// Supplier 2: 1.1 for USN a only.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/offers", map[string]any{"offers": []map[string]any{
		{"supplierId": 1, "offerPrice": 2},
		{"itemId": a, "supplierId": 1, "offerPrice": 1.5, "negotiatedPrice": 1.2},
		{"itemId": a, "supplierId": 2, "offerPrice": 1.1},
	}}), http.StatusCreated)
	offers := decodeOffers(t, w.Body.Bytes())
	var etasiaA sourcing.OfferView
	for _, o := range offers {
		if o.SupplierID == 1 && o.ItemID != nil {
			etasiaA = o
		}
	}

	// Next day, supplier 1 negotiates USN a down to 1.0.
	now = now.AddDate(0, 0, 1)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, fmt.Sprintf("%s/offers/%d", path, etasiaA.ID),
		map[string]any{"itemId": a, "supplierId": 1, "offerPrice": 1.5, "negotiatedPrice": 1.0}), http.StatusOK)
	// An edit that doesn't touch the price adds no history point.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, fmt.Sprintf("%s/offers/%d", path, etasiaA.ID),
		map[string]any{"itemId": a, "supplierId": 1, "offerPrice": 1.5, "negotiatedPrice": 1.0, "capacity": "5,000 MTR"}), http.StatusOK)
	var points int64
	require.NoError(t, config.DB.Model(&models.BiddingOfferPrice{}).Where("offer_id = ?", etasiaA.ID).Count(&points).Error)
	require.Equal(t, int64(2), points)

	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"/details", nil), http.StatusOK)
	var d detailsJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &d))

	s := d.Summary
	require.InDelta(t, 40.0, s.TotalBudgetedValue, 1e-9)
	require.InDelta(t, 15.0, s.TotalRequiredQty, 1e-9)
	require.InDelta(t, 40.0/15, s.AvgBudgetedPrice, 1e-9)
	require.Equal(t, 2, s.LineCount)
	require.Equal(t, "fabric", s.Category)
	require.Empty(t, s.ItemName, "the lines' item names differ")
	require.Equal(t, "MTR", s.Unit)
	require.InDelta(t, 2.0, s.TargetPrice, 1e-9)
	require.Equal(t, 2, s.BidsReceived)
	require.Equal(t, 3, s.OfferCount)
	require.Equal(t, 2, s.InvitedSupplierCount)
	require.Zero(t, s.RemainingSeconds, "a draft has no countdown")
	require.InDelta(t, 1.1, s.BestBidPrice, 1e-9)

	// Ranked cheapest first on the average unit price over covered lines.
	require.Len(t, d.Suppliers, 2)
	tropical, etasia := d.Suppliers[0], d.Suppliers[1]
	require.Equal(t, uint(2), tropical.SupplierID)
	require.Equal(t, 1, tropical.Rank)
	require.InDelta(t, 11.0, tropical.TotalBidValue, 1e-9)
	require.InDelta(t, 20.0, tropical.BudgetValue, 1e-9)
	require.InDelta(t, -9.0, tropical.BudgetDifference, 1e-9)
	require.Equal(t, 1, tropical.CoveredLineCount)
	require.NotZero(t, tropical.InviteID)
	require.Equal(t, uint(1), etasia.SupplierID)
	require.Equal(t, 2, etasia.Rank)
	require.InDelta(t, 20.0, etasia.TotalBidValue, 1e-9) // 1.0×10 + 2.0×5
	require.InDelta(t, 20.0/15, etasia.BidPrice, 1e-9)
	require.InDelta(t, -20.0, etasia.BudgetDifference, 1e-9)
	require.Len(t, etasia.OfferIDs, 2)

	// Matrix: USN rows, supplier columns in ranking order.
	m := d.Matrix
	require.Equal(t, []sourcing.BidMatrixSupplier{{SupplierID: 2, SupplierName: "Tropical Fabrics Inc."}, {SupplierID: 1, SupplierName: "Etasia Interlinings Ltd."}}, m.Suppliers)
	require.Len(t, m.Items, 2)
	require.Equal(t, "F1-AAAA", m.Items[0].Usn)
	require.InDelta(t, 1.1, *m.ItemPrices[0][0], 1e-9)
	require.InDelta(t, 1.0, *m.ItemPrices[0][1], 1e-9)
	require.Nil(t, m.ItemPrices[1][0], "supplier 2 didn't bid on USN b")
	require.InDelta(t, 2.0, *m.ItemPrices[1][1], 1e-9)
	require.Empty(t, m.Groups, "pool lines have no group rows")

	// Trend: one point per day; supplier 1 was at 22/15 on day 1, 20/15 on day 2.
	require.Equal(t, []string{"2026-08-01", "2026-08-02"}, d.Trend.Labels)
	require.Len(t, d.Trend.Series, 2)
	require.Equal(t, uint(2), d.Trend.Series[0].SupplierID)
	require.InDelta(t, 1.1, *d.Trend.Series[0].Values[0], 1e-9)
	require.InDelta(t, 22.0/15, *d.Trend.Series[1].Values[0], 1e-9)
	require.InDelta(t, 20.0/15, *d.Trend.Series[1].Values[1], 1e-9)

	// Points: one per price change at its exact time. The three offers saved
	// together make one point each for their suppliers, not in-between prices.
	day1 := time.Date(2026, 8, 1, 10, 0, 0, 0, time.Local)
	tp := d.Trend.Series[0].Points
	require.Len(t, tp, 1)
	require.True(t, day1.Equal(tp[0].At))
	require.InDelta(t, 1.1, tp[0].Price, 1e-9)
	ep := d.Trend.Series[1].Points
	require.Len(t, ep, 2)
	require.True(t, day1.Equal(ep[0].At))
	require.InDelta(t, 22.0/15, ep[0].Price, 1e-9)
	require.True(t, day1.AddDate(0, 0, 1).Equal(ep[1].At))
	require.InDelta(t, 20.0/15, ep[1].Price, 1e-9)
	require.True(t, day1.Equal(d.Trend.Start))
	require.True(t, now.Equal(d.Trend.End))

	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/bidding-events/999/details", nil), http.StatusNotFound)
}

// The trend marks a point only when a supplier's price moves: every rebid
// shows at its own time, even several in a day, and a supplier who never
// rebids keeps the one point of their first bid.
func TestBiddingDetails_TrendPointsOnlyOnRebid(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	start := time.Date(2026, 8, 1, 10, 0, 0, 0, time.Local)
	now := start
	pinClock(t, &now)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	seedSupplier(t, 1, "Etasia Interlinings Ltd.")
	seedSupplier(t, 2, "Tropical Fabrics Inc.")

	live := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 3, "action": "launch"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", live), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d", e.ID)

	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/offers", map[string]any{"offers": []map[string]any{
		{"itemId": a, "supplierId": 1, "offerPrice": 1.5},
		{"itemId": a, "supplierId": 2, "offerPrice": 1.4},
	}}), http.StatusCreated)
	var etasia sourcing.OfferView
	for _, o := range decodeOffers(t, w.Body.Bytes()) {
		if o.SupplierID == 1 {
			etasia = o
		}
	}
	rebid := func(at time.Time, price float64) {
		now = at
		sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, fmt.Sprintf("%s/offers/%d", path, etasia.ID),
			map[string]any{"itemId": a, "supplierId": 1, "offerPrice": price}), http.StatusOK)
	}
	// Two rebids on the same day, then one the next day.
	rebid(start.Add(90*time.Minute), 1.3)             // 11:30
	rebid(start.Add(5*time.Hour+45*time.Minute), 1.2) // 15:45
	rebid(start.AddDate(0, 0, 1).Add(-time.Hour), 1.1)
	// The same price saved again (e.g. a supplier resubmitting it) is no rebid.
	same := start.AddDate(0, 0, 1)
	require.NoError(t, config.DB.Create(&models.BiddingOfferPrice{
		BiddingEventID: e.ID, OfferID: etasia.ID, SupplierID: 1, ItemID: &a, OfferPrice: 1.1, RecordedAt: same,
	}).Error)
	now = same.Add(2 * time.Hour)

	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"/details", nil), http.StatusOK)
	var d detailsJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &d))
	require.Len(t, d.Trend.Series, 2)

	byID := map[uint][]sourcing.BidTrendPoint{}
	for _, s := range d.Trend.Series {
		byID[s.SupplierID] = s.Points
	}
	ep := byID[1]
	wantAt := []time.Time{start, start.Add(90 * time.Minute), start.Add(5*time.Hour + 45*time.Minute), start.AddDate(0, 0, 1).Add(-time.Hour)}
	wantPrice := []float64{1.5, 1.3, 1.2, 1.1}
	require.Len(t, ep, len(wantAt))
	for i := range ep {
		require.True(t, wantAt[i].Equal(ep[i].At), "point %d at %v", i, ep[i].At)
		require.InDelta(t, wantPrice[i], ep[i].Price, 1e-9)
	}
	tp := byID[2]
	require.Len(t, tp, 1, "a supplier who never rebids has one point")
	require.True(t, start.Equal(tp[0].At))
	require.InDelta(t, 1.4, tp[0].Price, 1e-9)

	require.True(t, start.Equal(d.Trend.Start))
	require.True(t, now.Equal(d.Trend.End))
	require.Len(t, d.Trend.Labels, 2, "the per-day values are still there")
}

func TestBiddingDetails_GroupMatrix(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	first := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	second := seedLine(t, 1, "fabric", "F1-BBBB", "100% cotton", 30, 2, true)
	seedSupplier(t, 1, "Etasia Interlinings Ltd.")

	var res groupedResultJSON
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", first), nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", second), nil), http.StatusOK)

	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", map[string]any{
		"source": "item_groups", "groupIds": []uint{res.Group.ID}, "currency": "USD", "biddingDays": 3, "action": "draft",
	}), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d", e.ID)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/offers", map[string]any{"offers": []map[string]any{
		{"itemId": first, "supplierId": 1, "offerPrice": 1},
		{"itemId": second, "supplierId": 1, "offerPrice": 3},
	}}), http.StatusCreated)

	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"/details", nil), http.StatusOK)
	var d detailsJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &d))
	require.Len(t, d.Matrix.Groups, 1)
	g := d.Matrix.Groups[0]
	require.Equal(t, res.Group.ID, g.ItemGroupID)
	require.Equal(t, 2, g.LineCount)
	require.Equal(t, "100% Cotton", g.ItemName, "same item name ignoring case")
	require.InDelta(t, 40.0, g.Qty, 1e-9)
	// Qty-weighted: (1×10 + 3×30) ÷ 40.
	require.InDelta(t, 2.5, *d.Matrix.GroupPrices[0][0], 1e-9)
	require.Equal(t, 1, d.Summary.GroupCount)
	require.Equal(t, "100% Cotton", d.Summary.ItemName)
}

func TestBiddingDetails_CommentsAndUnread(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	seedSupplier(t, 1, "Etasia Interlinings Ltd.")

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 3, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d", e.ID)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/offers",
		map[string]any{"offers": []map[string]any{{"itemId": a, "supplierId": 1, "offerPrice": 1.5}}}), http.StatusCreated)

	details := func(userID uint) detailsJSON {
		w := sapDo(t, router, authedRequest(issuer, userID, "Source", http.MethodGet, path+"/details", nil), http.StatusOK)
		var d detailsJSON
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &d))
		return d
	}
	inviteID := details(7).Suppliers[0].InviteID
	require.NotZero(t, inviteID)
	thread := fmt.Sprintf("/activities/biddinginvite/%d", inviteID)

	// User 8 comments on supplier 1's bid; it's unread for user 7, not for 8.
	w = sapDo(t, router, authedRequest(issuer, 8, "Source", http.MethodPost, thread+"/comments", map[string]any{"message": "Can they ship in 3 weeks?"}), http.StatusCreated)
	require.Contains(t, w.Body.String(), "Etasia Interlinings Ltd.")
	d := details(7)
	require.Equal(t, 1, d.Suppliers[0].CommentCount)
	require.Equal(t, 1, d.Suppliers[0].UnreadComments)
	require.Equal(t, 1, d.Invites[0].UnreadComments)
	require.Zero(t, details(8).Suppliers[0].UnreadComments, "your own comments are never unread")

	// Marking the thread read clears it; a newer comment is unread again.
	time.Sleep(5 * time.Millisecond)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, thread+"/read", nil), http.StatusOK)
	d = details(7)
	require.Equal(t, 1, d.Suppliers[0].CommentCount)
	require.Zero(t, d.Suppliers[0].UnreadComments)
	time.Sleep(5 * time.Millisecond)
	sapDo(t, router, authedRequest(issuer, 8, "Source", http.MethodPost, thread+"/comments", map[string]any{"message": "Following up"}), http.StatusCreated)
	require.Equal(t, 1, details(7).Suppliers[0].UnreadComments)
	// Marking read twice just moves the mark.
	time.Sleep(5 * time.Millisecond)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, thread+"/read", nil), http.StatusOK)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, thread+"/read", nil), http.StatusOK)
	require.Zero(t, details(7).Suppliers[0].UnreadComments)

	// Unknown thread / entity type.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/activities/biddinginvite/999/read", nil), http.StatusNotFound)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/activities/nothing/1/read", nil), http.StatusBadRequest)
}

func decodeSuggestions(t *testing.T, body []byte) sourcing.SupplierSuggestions {
	t.Helper()
	var s sourcing.SupplierSuggestions
	require.NoError(t, json.Unmarshal(body, &s))
	return s
}

func suggestedIDs(rows []sourcing.SuggestedSupplier) []uint {
	out := make([]uint, len(rows))
	for i, r := range rows {
		out[i] = r.SupplierID
	}
	return out
}

func TestBiddingDetails_SupplierSuggestions(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	b := seedLine(t, 1, "trim", "T1-BBBB", "Button", 100, 0.1, true)
	// Lines of an earlier event: the same items, spelled differently.
	c := seedLine(t, 1, "fabric", "F1-CCCC", " 100%  COTTON ", 10, 2, true)
	d := seedLine(t, 1, "trim", "T1-DDDD", "button", 100, 0.1, true)
	e := seedLine(t, 1, "trim", "T1-EEEE", "Zipper", 100, 0.1, true)

	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive, [2]string{"fabric", "Denim"})
	seedSupplierWith(t, 2, "Button House", models.SupplierStatusActive, [2]string{"Trims", "Button"}, [2]string{"trim", "Snap"})
	seedSupplierWith(t, 3, "Quote Co", models.SupplierStatusActive, [2]string{"trim", "Label"})
	seedSupplierWith(t, 4, "Draft Mill", models.SupplierStatusDraft, [2]string{"fabric", "100% Cotton"})
	seedSupplierWith(t, 5, "Own Event", models.SupplierStatusActive, [2]string{"fabric", "Poplin"})
	seedSupplierWith(t, 6, "Cotton Match", models.SupplierStatusActive, [2]string{"Fabric", "100% cotton"})
	// No Business Configuration in the lines' categories: never listed, even
	// with an earlier offer.
	seedSupplierWith(t, 7, "Zipper Only", models.SupplierStatusActive)
	seedSupplierWith(t, 8, "Alpha Nothing", models.SupplierStatusActive)
	// Matching internal suppliers are listed too; non-approved suppliers are excluded.
	seedSupplierOfType(t, 9, "In-house Cotton", models.SupplierStatusActive, models.SupplierTypeInternal, [2]string{"fabric", "100% Cotton"})
	seedSupplierWith(t, 10, "Rejected Cotton", models.SupplierStatusRejected, [2]string{"fabric", "100% Cotton"})

	newEvent := func(ids ...uint) string {
		body := map[string]any{"source": "uns_pool", "itemIds": ids, "currency": "USD", "biddingDays": 3, "action": "draft"}
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", body), http.StatusCreated)
		return fmt.Sprintf("/bidding-events/%d", decodeEvent(t, w.Body.Bytes()).ID)
	}
	offers := func(path string, rows ...map[string]any) {
		sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/offers",
			map[string]any{"offers": rows}), http.StatusCreated)
	}

	earlier := newEvent(c, d, e)
	offers(earlier,
		map[string]any{"itemId": c, "supplierId": 1, "offerPrice": 2.5, "negotiatedPrice": 2.2},
		// A whole-event offer counts for each of the event's items.
		map[string]any{"supplierId": 2, "offerPrice": 0.3},
		// Another item: not a repeat.
		map[string]any{"itemId": e, "supplierId": 7, "offerPrice": 0.5},
		// The same item, but an internal supplier.
		map[string]any{"itemId": c, "supplierId": 9, "offerPrice": 2},
	)
	var earlierID uint
	_, err := fmt.Sscanf(earlier, "/bidding-events/%d", &earlierID)
	require.NoError(t, err)
	// A draft supplier's old offer: left out.
	require.NoError(t, config.DB.Create(&models.BiddingOffer{
		BiddingEventID: earlierID, ItemID: &c, SupplierID: 4, SupplierName: "Draft Mill", OfferPrice: 1,
	}).Error)
	// A price quotation for the trim, under the section's label.
	require.NoError(t, config.DB.Exec(
		`INSERT INTO price_quotations (cs_id, cs_order_id, item_id, category, item, supplier_id, supplier, approved_price, ou_id)
		 VALUES (1, 'G26-1', ?, 'Stitching Trims', 'BUTTON', 3, 'Quote Co', 0.25, 1)`, d).Error)

	current := newEvent(a, b)
	// An offer on this event itself is not a repeat.
	offers(current, map[string]any{"itemId": a, "supplierId": 5, "offerPrice": 3})

	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, current+"/supplier-suggestions", nil), http.StatusOK)
	s := decodeSuggestions(t, w.Body.Bytes())

	require.ElementsMatch(t, []uint{1, 2, 3, 9}, suggestedIDs(s.Repeat))
	byID := map[uint]sourcing.SuggestedSupplier{}
	for _, r := range s.Repeat {
		byID[r.SupplierID] = r
		require.Nil(t, r.Rating)
		require.NotNil(t, r.LastOfferAt)
	}
	require.Equal(t, []string{sourcing.RepeatFromBid}, byID[1].RepeatFrom)
	require.InDelta(t, 2.2, *byID[1].LastOfferPrice, 1e-9, "the negotiated price once there is one")
	require.Equal(t, []string{sourcing.RepeatFromBid}, byID[2].RepeatFrom)
	require.Equal(t, []string{sourcing.RepeatFromQuotation}, byID[3].RepeatFrom)
	require.InDelta(t, 0.25, *byID[3].LastOfferPrice, 1e-9)
	// An old free-text category stays as saved; a code gets its label.
	require.Equal(t, []string{"Trims", "Stitching Trims"}, byID[2].Categories)
	require.Equal(t, []string{"Button", "Snap"}, byID[2].ItemNames)
	require.Equal(t, []string{"Stitching Trims"}, byID[3].Categories)

	// All: the approved internal and external suppliers dealing in a line's category
	// (whatever item names they list), by name.
	require.EqualValues(t, 6, s.All.TotalCount)
	require.Equal(t, []uint{2, 6, 1, 9, 5, 3}, suggestedIDs(s.All.Items))
	for _, r := range s.All.Items {
		require.True(t, r.MatchesItems, "supplier %d", r.SupplierID)
	}
	require.Equal(t, []string{"Fabric"}, s.All.Items[1].Categories)
	// Recording the offer invited supplier 5.
	for _, r := range s.All.Items {
		require.Equal(t, r.SupplierID == 5, r.Invited, "supplier %d", r.SupplierID)
	}

	// "Add Now" invites; the popup then shows them invited.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, current+"/invites",
		map[string]any{"supplierIds": []uint{1, 3}}), http.StatusOK)
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, current+"/supplier-suggestions?search=CO&page=1&pageSize=2", nil), http.StatusOK)
	s = decodeSuggestions(t, w.Body.Bytes())
	require.ElementsMatch(t, []uint{3, 9}, suggestedIDs(s.Repeat), "search narrows the repeat list too")
	for _, r := range s.Repeat {
		require.Equal(t, r.SupplierID == 3, r.Invited)
	}
	require.EqualValues(t, 3, s.All.TotalCount) // Cotton Match, In-house Cotton, Quote Co
	require.Equal(t, 2, s.All.PageSize)
	require.Equal(t, []uint{6, 9}, suggestedIDs(s.All.Items))
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, current, nil), http.StatusOK)
	require.Equal(t, 3, decodeEvent(t, w.Body.Bytes()).InviteCount)

	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/bidding-events/999/supplier-suggestions", nil), http.StatusNotFound)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, current+"/supplier-suggestions?page=0", nil), http.StatusBadRequest)
}

// namedRequest is authedRequest from a user with a name, which the bid log
// and the offers' "added by" record.
func namedRequest(issuer *authn.TokenIssuer, userID uint, name, role, method, path string, body any) *http.Request {
	req := authedRequest(issuer, userID, role, method, path, body)
	token, _ := issuer.IssueAccessToken(authn.IssueClaims{UserID: userID, Name: name, Role: role})
	req.Header.Set("Authorization", "Bearer "+token)
	return req
}

// The details page says who keyed in each supplier's offer and when (and
// who last edited it), and keeps the bid's on/off log: who started it, each
// Bid Off and Bid On, and the close — the server's own when the deadline
// is reached.
func TestBiddingDetails_LogAndAuthorship(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	start := time.Date(2026, 8, 1, 10, 0, 0, 0, time.Local)
	now := start
	pinClock(t, &now)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	seedSupplier(t, 1, "Etasia Interlinings Ltd.")
	seedSupplier(t, 2, "Tropical Fabrics Inc.")
	as := func(name, method, path string, body any, status int) []byte {
		t.Helper()
		return sapDo(t, router, namedRequest(issuer, 7, name, "Source", method, path, body), status).Body.Bytes()
	}

	live := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 1, "action": "launch"}
	e := decodeEvent(t, as("Raihan Mia", http.MethodPost, "/bidding-events", live, http.StatusCreated))
	path := fmt.Sprintf("/bidding-events/%d", e.ID)

	now = start.Add(time.Hour)
	offers := decodeOffers(t, as("Sumon", http.MethodPost, path+"/offers", map[string]any{"offers": []map[string]any{
		{"itemId": a, "supplierId": 1, "offerPrice": 1.5},
		{"itemId": a, "supplierId": 2, "offerPrice": 1.4},
	}}, http.StatusCreated))
	var etasia sourcing.OfferView
	for _, o := range offers {
		if o.SupplierID == 1 {
			etasia = o
		}
	}
	now = start.Add(2 * time.Hour)
	as("Nadia", http.MethodPut, fmt.Sprintf("%s/offers/%d", path, etasia.ID),
		map[string]any{"itemId": a, "supplierId": 1, "offerPrice": 1.2}, http.StatusOK)

	now = start.Add(3 * time.Hour)
	as("Nadia", http.MethodPost, path+"/pause", nil, http.StatusOK)
	now = start.Add(4 * time.Hour)
	as("Raihan Mia", http.MethodPost, path+"/resume", nil, http.StatusOK)

	details := func() detailsJSON {
		t.Helper()
		var d detailsJSON
		require.NoError(t, json.Unmarshal(as("Raihan Mia", http.MethodGet, path+"/details", nil, http.StatusOK), &d))
		return d
	}
	d := details()

	// Who keyed each supplier in, and who last edited it.
	byID := map[uint]sourcing.SupplierBid{}
	for _, s := range d.Suppliers {
		byID[s.SupplierID] = s.SupplierBid
	}
	require.Equal(t, "Sumon", byID[1].AddedByName)
	require.Equal(t, "Source", byID[1].AddedByRole)
	require.NotNil(t, byID[1].AddedAt)
	require.Equal(t, "Nadia", byID[1].UpdatedByName)
	require.NotNil(t, byID[1].UpdatedAt)
	require.Equal(t, "Sumon", byID[2].AddedByName)
	require.Nil(t, byID[2].UpdatedAt, "never edited")
	require.Empty(t, byID[2].UpdatedByName)

	// The log so far: started, Bid Off, Bid On.
	type step struct {
		action, by string
		at         time.Time
	}
	steps := func(log []sourcing.BidLogEntry) []step {
		out := make([]step, len(log))
		for i, l := range log {
			out[i] = step{l.Action, l.ByName, l.At.Local()}
		}
		return out
	}
	require.Equal(t, []step{
		{models.BidLogStarted, "Raihan Mia", start},
		{models.BidLogPaused, "Nadia", start.Add(3 * time.Hour)},
		{models.BidLogResumed, "Raihan Mia", start.Add(4 * time.Hour)},
	}, steps(d.Log))

	// The deadline (one day, pushed out by the hour it was off) closes it.
	var stored models.BiddingEvent
	require.NoError(t, config.DB.First(&stored, e.ID).Error)
	deadline := start.AddDate(0, 0, 1).Add(time.Hour)
	require.True(t, deadline.Equal(*stored.EndAt))
	now = deadline.Add(time.Minute)
	require.NoError(t, controllers.AdvanceBidding())
	log := steps(details().Log)
	require.Len(t, log, 4)
	require.Equal(t, step{models.BidLogClosed, models.BidLogSystemName, deadline}, log[3])

	// A bid that went live before the log was kept still shows its start.
	require.NoError(t, config.DB.Where("bidding_event_id = ?", e.ID).Delete(&models.BiddingEventLog{}).Error)
	log = steps(details().Log)
	require.Equal(t, []step{{models.BidLogStarted, "", start}}, log)
}
