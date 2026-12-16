package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"
	"time"

	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/internal/sourcing"
	"backend2/models"
)

type biddingEventJSON struct {
	models.BiddingEvent
	Items       []sourcing.EventLine `json:"items"`
	LineCount   int                  `json:"lineCount"`
	GroupCount  int                  `json:"groupCount"`
	TotalValue  float64              `json:"totalValue"`
	OfferCount  int                  `json:"offerCount"`
	InviteCount int                  `json:"inviteCount"`
}

func decodeEvent(t *testing.T, body []byte) biddingEventJSON {
	t.Helper()
	var e biddingEventJSON
	require.NoError(t, json.Unmarshal(body, &e))
	return e
}

func groupStatus(t *testing.T, id uint) string {
	t.Helper()
	var g models.ItemGroup
	require.NoError(t, config.DB.Unscoped().First(&g, id).Error)
	return g.Status
}

func TestBidding_DraftFromPoolReservesLines(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	b := seedLine(t, 1, "trim", "T1-BBBB", "Button", 100, 0.1, true)
	seedLine(t, 1, "trim", "T1-CCCC", "Zipper", 5, 1, true)

	body := map[string]any{
		"source": "uns_pool", "itemIds": []uint{a, b}, "targetPrice": 1.5,
		"currency": "usd", "biddingDays": 3, "action": "draft",
	}
	// Bidding needs sourcing:bid.write.
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, "/bidding-events", body), http.StatusForbidden)

	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", body), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	require.Equal(t, models.BiddingStatusDraft, e.Status)
	require.Equal(t, models.BiddingEventCode(e.ID), e.Code)
	require.Equal(t, "USD", e.Currency)
	require.Nil(t, e.StartAt)
	require.Len(t, e.Items, 2)
	require.Equal(t, 30.0, e.TotalValue)
	require.Zero(t, e.GroupCount)

	// The lines left the pool, and the pool's ?ids= shows only those asked.
	require.Equal(t, int64(1), poolPage(t, router, issuer, "").TotalCount)
	require.Zero(t, poolPage(t, router, issuer, fmt.Sprintf("?ids=%d,%d", a, b)).TotalCount)

	// Another event can't take a reserved line.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", body), http.StatusConflict)
	require.Contains(t, w.Body.String(), "not_in_pool")

	// Removing a line from the draft puts it back; the last can't go.
	path := fmt.Sprintf("/bidding-events/%d", e.ID)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, path, map[string]any{"removeItemIds": []uint{b}, "targetPrice": 2}), http.StatusOK)
	e = decodeEvent(t, w.Body.Bytes())
	require.Len(t, e.Items, 1)
	require.Equal(t, 2.0, e.TargetPrice)
	require.Equal(t, int64(2), poolPage(t, router, issuer, "").TotalCount)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, path, map[string]any{"removeItemIds": []uint{a}}), http.StatusConflict)
	require.Contains(t, w.Body.String(), "last_line")

	// Deleting the draft releases its lines.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, path, nil), http.StatusOK)
	require.Equal(t, int64(3), poolPage(t, router, issuer, "").TotalCount)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path, nil), http.StatusNotFound)
}

func TestBidding_GroupLaunchLocksAndCancelReopens(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	first := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	second := seedLine(t, 1, "fabric", "F1-BBBB", "100% cotton", 5, 2, true)
	later := seedLine(t, 1, "fabric", "F1-CCCC", "100% Cotton", 1, 2, true)

	add := func(id uint) groupedResultJSON {
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", id), nil), http.StatusOK)
		var res groupedResultJSON
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
		return res
	}
	group := add(first).Group
	add(second)

	// ?ids= narrows the group list.
	var groups groupPage
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/item-groups?ids=%d", group.ID), nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &groups))
	require.Equal(t, int64(1), groups.TotalCount)

	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", map[string]any{
		"source": "item_groups", "groupIds": []uint{group.ID}, "targetPrice": 1.9,
		"currency": "USD", "biddingDays": 5, "action": "launch",
	}), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	require.Equal(t, models.BiddingStatusLive, e.Status)
	require.NotNil(t, e.StartAt)
	require.NotNil(t, e.LaunchedAt)
	require.Equal(t, e.StartAt.AddDate(0, 0, 5), *e.EndAt)
	require.Len(t, e.Items, 2)
	require.Equal(t, 1, e.GroupCount)
	require.Equal(t, models.ItemGroupCode("fabric", group.ID), e.Items[0].GroupCode)

	// The group is locked and off the groups list.
	require.Equal(t, models.ItemGroupStatusBidding, groupStatus(t, group.ID))
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/item-groups", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &groups))
	require.Zero(t, groups.TotalCount)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, fmt.Sprintf("/item-groups/%d/items/%d", group.ID, first), nil), http.StatusConflict)
	require.Contains(t, w.Body.String(), "group_locked")
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/item-groups/%d/items", group.ID), map[string]any{"itemId": later}), http.StatusConflict)

	// A matching USN now starts a fresh open group.
	fresh := add(later)
	require.True(t, fresh.Created)
	require.NotEqual(t, group.ID, fresh.Group.ID)

	// A live event can't be edited or deleted, only cancelled.
	path := fmt.Sprintf("/bidding-events/%d", e.ID)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, path, map[string]any{"targetPrice": 1}), http.StatusConflict)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, path, nil), http.StatusConflict)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/cancel", nil), http.StatusOK)
	require.Equal(t, models.BiddingStatusCancelled, decodeEvent(t, w.Body.Bytes()).Status)

	// Cancelling released the lines into the open group started meanwhile.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/item-groups", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &groups))
	require.Equal(t, int64(1), groups.TotalCount)
	require.Equal(t, fresh.Group.ID, groups.Items[0].ID)
	require.Len(t, groups.Items[0].Items, 3)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/cancel", nil), http.StatusConflict)
}

// A group's suppliers become the event's offers when it goes to bid; cancelling
// must hand them back, or the reopened group loses them — also when the group
// is merged into one that was started meanwhile.
func TestBidding_CancelReturnsGroupSuppliersToTheGroup(t *testing.T) {
	for _, merged := range []bool{false, true} {
		t.Run(fmt.Sprintf("merged=%v", merged), func(t *testing.T) {
			router, issuer := setupSourcingRouter(t)
			seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
			first := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
			second := seedLine(t, 1, "fabric", "F1-BBBB", "100% cotton", 5, 2, true)
			later := seedLine(t, 1, "fabric", "F1-CCCC", "100% Cotton", 1, 2, true)
			add := func(id uint) groupedResultJSON {
				w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", id), nil), http.StatusOK)
				var res groupedResultJSON
				require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
				return res
			}
			group := add(first).Group
			add(second)

			// A supplier added to the group before it goes to bid.
			require.NoError(t, config.DB.Create(&models.GroupOffer{
				BaseModel:   models.BaseModel{Visibility: true},
				ItemGroupID: group.ID, ItemID: &first,
				SupplierID: 11, SupplierName: "Supplier A", OfferPrice: 1.7,
			}).Error)

			w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", map[string]any{
				"source": "item_groups", "groupIds": []uint{group.ID}, "targetPrice": 1.9,
				"currency": "USD", "biddingDays": 5, "action": "draft",
			}), http.StatusCreated)
			e := decodeEvent(t, w.Body.Bytes())

			var held, offers int64
			config.DB.Model(&models.GroupOffer{}).Where("item_group_id = ?", group.ID).Count(&held)
			config.DB.Model(&models.BiddingOffer{}).Where("bidding_event_id = ?", e.ID).Count(&offers)
			require.Zero(t, held)
			require.Equal(t, int64(1), offers)

			target := group.ID
			if merged {
				// A matching USN starts a fresh open group, which the released
				// one is merged into on cancel.
				target = add(later).Group.ID
				require.NotEqual(t, group.ID, target)
			}
			sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/cancel", e.ID), nil), http.StatusOK)

			// Back on the group the lines are in, with price and USN, and gone
			// from the event.
			var back []models.GroupOffer
			require.NoError(t, config.DB.Where("item_group_id = ?", target).Find(&back).Error)
			require.Len(t, back, 1)
			require.Equal(t, uint(11), back[0].SupplierID)
			require.Equal(t, 1.7, back[0].OfferPrice)
			require.NotNil(t, back[0].ItemID)
			require.Equal(t, first, *back[0].ItemID)
			config.DB.Model(&models.BiddingOffer{}).Where("bidding_event_id = ?", e.ID).Count(&offers)
			require.Zero(t, offers)
		})
	}
}

func TestBidding_ScheduleAndLaunchADraft(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	b := seedLine(t, 1, "fabric", "F1-BBBB", "Denim", 10, 2, true)

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 2, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d", e.ID)

	// Schedule needs a future start.
	past := time.Now().Add(-time.Hour)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/schedule", map[string]any{"startAt": past}), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "invalid_start")
	start := time.Now().Add(2 * time.Hour).Truncate(time.Second)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/schedule", map[string]any{"startAt": start}), http.StatusOK)
	e = decodeEvent(t, w.Body.Bytes())
	require.Equal(t, models.BiddingStatusScheduled, e.Status)
	require.True(t, start.Equal(*e.StartAt))
	require.True(t, start.AddDate(0, 0, 2).Equal(*e.EndAt))

	// A stale If-Match is refused.
	stale := authedRequest(issuer, 7, "Source", http.MethodPost, path+"/launch", nil)
	stale.Header.Set("If-Match", "1")
	sapDo(t, router, stale, http.StatusConflict)

	// Launch now.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/launch", nil), http.StatusOK)
	require.Equal(t, models.BiddingStatusLive, decodeEvent(t, w.Body.Bytes()).Status)

	// Scheduling straight from the pool, and listing by status.
	sched := map[string]any{"source": "uns_pool", "itemIds": []uint{b}, "currency": "USD", "biddingDays": 2, "action": "schedule", "startAt": start}
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", sched), http.StatusCreated)
	var page struct {
		Items []biddingEventJSON `json:"items"`
		Total int64              `json:"totalCount"`
	}
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/bidding-events?status="+models.BiddingStatusScheduled+","+models.BiddingStatusDraft, nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Equal(t, int64(1), page.Total)
	require.Equal(t, 1, page.Items[0].LineCount)
	require.Nil(t, page.Items[0].Items, "the list leaves lines out")

	// Bad requests.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events",
		map[string]any{"source": "uns_pool", "currency": "USD", "biddingDays": 2, "action": "draft"}), http.StatusBadRequest)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events",
		map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 2, "action": "go"}), http.StatusUnprocessableEntity)
}
