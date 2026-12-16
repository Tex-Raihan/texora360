package controllers_test

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	ssehub "backend2/internal/platform/sse"
	"backend2/internal/rbac"
	"backend2/internal/sourcing"
	"backend2/models"
)

type portalBidRowJSON struct {
	ID                uint       `json:"id"`
	BidID             string     `json:"bidId"`
	Status            string     `json:"status"`
	Buyer             string     `json:"buyer"`
	Category          string     `json:"category"`
	ItemName          string     `json:"itemName"`
	Quantity          float64    `json:"quantity"`
	Unit              string     `json:"unit"`
	Currency          string     `json:"currency"`
	InvitedSuppliers  int        `json:"invitedSuppliers"`
	ResponseSuppliers int        `json:"responseSuppliers"`
	LowestPrice       float64    `json:"lowestPrice"`
	MyRank            int        `json:"myRank"`
	MyLastBidPrice    float64    `json:"myLastBidPrice"`
	OptedOutAt        *time.Time `json:"optedOutAt"`
	OptOutReason      string     `json:"optOutReason"`
	AcceptedAt        *time.Time `json:"acceptedAt"`
}

// addPortalBidRoutes wires the supplier portal's bidding routes onto the
// sourcing test router, gated as routes.go gates them.
func addPortalBidRoutes(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer) {
	t.Helper()
	// The company card reads factories, which the sourcing harness leaves out.
	require.NoError(t, config.DB.AutoMigrate(&models.Factory{}))
	portal := router.Group("/supplier-portal")
	portal.Use(authz.AuthMiddleware(issuer), authz.RequireRole(rbac.RoleSupplier))
	controllers.MountPortalServerLists(portal)
	portal.GET("/bids/waiting", controllers.GetMyWaitingBids)
	portal.GET("/bids/opted-out", controllers.GetMyOptedOutBids)
	portal.GET("/bids/active", controllers.GetMyActiveBids)
	portal.GET("/bids/:id", controllers.GetMyBid)
	portal.GET("/bids/:id/messages", controllers.GetMyBidMessages)
	portal.POST("/bids/:id/messages", controllers.PostMyBidMessage)
	portal.PUT("/bids/:id/offer", controllers.PutMyBid)
	portal.DELETE("/bids/:id/offer", controllers.WithdrawMyBid)
	portal.POST("/bids/:id/join", controllers.JoinMyBid)
	portal.POST("/bids/:id/opt-out", controllers.OptOutOfBid)
	portal.GET("/dashboard", controllers.GetMyDashboard)
	portal.GET("/notifications", controllers.GetMyNotifications)
	portal.GET("/notifications/events", controllers.NotificationsSSE)
	portal.POST("/notifications/read", controllers.MarkMyNotificationsRead)
}

func TestSupplierPortalBids_AcceptInvitationCountsAsResponse(t *testing.T) {
	router, issuer, _, e, asSupplier := portalBidSetup(t)
	path := fmt.Sprintf("/supplier-portal/bids/%d/join", e.ID)

	counts, err := sourcing.ResponseCounts(config.DB, []uint{e.ID})
	require.NoError(t, err)
	require.Zero(t, counts[e.ID])

	sapDo(t, router, asSupplier(etasiaUser, http.MethodPost, path, nil), http.StatusOK)
	rows := portalList(t, router, issuer, etasiaUser, "waiting")
	require.Len(t, rows, 1)
	require.NotNil(t, rows[0].AcceptedAt)

	counts, err = sourcing.ResponseCounts(config.DB, []uint{e.ID})
	require.NoError(t, err)
	require.Equal(t, 1, counts[e.ID])

	// The endpoint is idempotent and a second click cannot inflate the count.
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPost, path, nil), http.StatusOK)
	counts, err = sourcing.ResponseCounts(config.DB, []uint{e.ID})
	require.NoError(t, err)
	require.Equal(t, 1, counts[e.ID])
}

// linkPortalUser makes user userID the portal login of supplier id.
func linkPortalUser(t *testing.T, supplierID, userID uint, country string) {
	t.Helper()
	require.NoError(t, config.DB.Exec(`UPDATE suppliers SET portal_user_id = ?, country = ? WHERE id = ?`,
		userID, country, supplierID).Error)
}

func portalList(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, userID uint, tab string) []portalBidRowJSON {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, userID, rbac.RoleSupplier, http.MethodGet, "/supplier-portal/bids/"+tab, nil), http.StatusOK)
	var r struct {
		Items []portalBidRowJSON `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &r))
	return r.Items
}

// The portal users of the suppliers portalBidSetup seeds.
const (
	etasiaUser    = 101 // Etasia, active, matches the line
	tropicalUser  = 102 // Tropical, active, matches the line
	draftMillUser = 103 // Draft Mill, not approved
	outsiderUser  = 104 // Not Invited, active, no matching configuration
)

// portalBidSetup is one CEO-approved fabric line (10 MTR, factory
// "Factory 1" = GoodEarth Apparel Limited) and the four suppliers above,
// with a live bidding event launched on the line (target 1.9 USD) — so
// Etasia and Tropical are invited. It answers the event and a request
// builder for a supplier's portal calls.
func portalBidSetup(t *testing.T) (*gin.Engine, *authn.TokenIssuer, *time.Time, biddingEventJSON,
	func(user uint, method, path string, body any) *http.Request) {
	t.Helper()
	router, issuer := setupSourcingRouter(t)
	addPortalBidRoutes(t, router, issuer)
	now := time.Date(2026, 8, 1, 10, 0, 0, 0, time.Local)
	pinClock(t, &now)

	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	// The order book names the factory by its short name; the card shows the full one.
	require.NoError(t, config.DB.Create(&models.Factory{FullName: "GoodEarth Apparel Limited", ShortName: "Factory 1", Address: "Uttara,\nDhaka"}).Error)
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive, [2]string{"fabric", "100% Cotton"})
	seedSupplierWith(t, 2, "Tropical", models.SupplierStatusActive, [2]string{"fabric", "100% Cotton"})
	seedSupplierWith(t, 3, "Draft Mill", models.SupplierStatusDraft, [2]string{"fabric", "100% Cotton"})
	seedSupplierWith(t, 4, "Not Invited", models.SupplierStatusActive)
	linkPortalUser(t, 1, etasiaUser, "Bangladesh")
	linkPortalUser(t, 2, tropicalUser, "India")
	linkPortalUser(t, 3, draftMillUser, "Bangladesh")
	linkPortalUser(t, 4, outsiderUser, "China")

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "targetPrice": 1.9, "currency": "USD", "biddingDays": 3, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	// A draft is nobody's business yet.
	require.Empty(t, portalList(t, router, issuer, etasiaUser, "waiting"))
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/launch", e.ID), nil), http.StatusOK)

	asSupplier := func(user uint, method, path string, body any) *http.Request {
		return authedRequest(issuer, user, rbac.RoleSupplier, method, path, body)
	}
	return router, issuer, &now, e, asSupplier
}

func TestSupplierPortalBids_WaitingList(t *testing.T) {
	router, issuer, _, e, asSupplier := portalBidSetup(t)

	waiting := portalList(t, router, issuer, etasiaUser, "waiting")
	require.Len(t, waiting, 1)
	row := waiting[0]
	require.Equal(t, e.ID, row.ID)
	require.Equal(t, e.Code, row.BidID)
	require.Equal(t, models.BiddingStatusLive, row.Status)
	require.Equal(t, "Acme", row.Buyer)
	require.Equal(t, "100% Cotton", row.ItemName)
	require.InDelta(t, 10.0, row.Quantity, 1e-9)
	require.Equal(t, "MTR", row.Unit)
	require.Equal(t, "USD", row.Currency)
	require.Equal(t, 2, row.InvitedSuppliers)
	require.Zero(t, row.MyRank)
	require.Len(t, portalList(t, router, issuer, tropicalUser, "waiting"), 1)

	// Not approved: no bids at all. Not invited: an empty list.
	sapDo(t, router, asSupplier(draftMillUser, http.MethodGet, "/supplier-portal/bids/waiting", nil), http.StatusForbidden)
	require.Empty(t, portalList(t, router, issuer, outsiderUser, "waiting"))
	// Staff tokens never reach the portal.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, "/supplier-portal/bids/waiting", nil), http.StatusForbidden)
}

type portalBidDetailJSON struct {
	portalBidRowJSON
	Company struct {
		Name    string `json:"name"`
		Address string `json:"address"`
	} `json:"company"`
	Lines []struct {
		Usn  string `json:"usn"`
		Spec []struct {
			Key   string `json:"key"`
			Value string `json:"value"`
		} `json:"spec"`
	} `json:"lines"`
	Invited bool `json:"invited"`
	MyOffer *struct {
		Price     float64 `json:"price"`
		UnitPrice float64 `json:"unitPrice"`
	} `json:"myOffer"`
	Suppliers []struct {
		Rank         int     `json:"rank"`
		SupplierName string  `json:"supplierName"`
		Country      string  `json:"country"`
		BidPrice     float64 `json:"bidPrice"`
		IsLowest     bool    `json:"isLowest"`
		IsMine       bool    `json:"isMine"`
	} `json:"suppliers"`
	Actions struct {
		CanBid      bool `json:"canBid"`
		CanRevise   bool `json:"canRevise"`
		CanWithdraw bool `json:"canWithdraw"`
		CanOptOut   bool `json:"canOptOut"`
	} `json:"actions"`
}

func portalDetail(t *testing.T, body []byte) portalBidDetailJSON {
	t.Helper()
	var d portalBidDetailJSON
	require.NoError(t, json.Unmarshal(body, &d))
	return d
}

func TestSupplierPortalBids_BidDetailsJoinAndOptOut(t *testing.T) {
	router, issuer, _, e, asSupplier := portalBidSetup(t)
	bid := fmt.Sprintf("/supplier-portal/bids/%d", e.ID)

	// Not invited: the bid doesn't exist for it. Nor does a made-up id.
	sapDo(t, router, asSupplier(outsiderUser, http.MethodGet, bid, nil), http.StatusNotFound)
	sapDo(t, router, asSupplier(outsiderUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1}), http.StatusNotFound)
	sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, "/supplier-portal/bids/999", nil), http.StatusNotFound)
	sapDo(t, router, asSupplier(draftMillUser, http.MethodGet, bid, nil), http.StatusForbidden)

	// The details: no staff-only figures, the spec, and what may be done.
	w := sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, bid, nil), http.StatusOK)
	for _, staffOnly := range []string{"budgetValue", "budgetDifference", "csNumber", "totalBudgetedValue"} {
		require.NotContains(t, w.Body.String(), staffOnly)
	}
	d := portalDetail(t, w.Body.Bytes())
	require.True(t, d.Invited)
	require.Equal(t, "GoodEarth Apparel Limited", d.Company.Name)
	require.Equal(t, "Uttara, Dhaka", d.Company.Address)
	require.Len(t, d.Lines, 1)
	require.Equal(t, "F1-AAAA", d.Lines[0].Usn)
	require.NotEmpty(t, d.Lines[0].Spec)
	require.Nil(t, d.MyOffer)
	require.True(t, d.Actions.CanBid)
	require.True(t, d.Actions.CanOptOut)
	require.False(t, d.Actions.CanRevise)

	// Join: the price must be positive and in the event's currency.
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1.8, "currency": "EUR"}), http.StatusUnprocessableEntity)
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPut, bid+"/offer", map[string]any{"price": 0}), http.StatusBadRequest)
	w = sapDo(t, router, asSupplier(etasiaUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1.8, "currency": "usd"}), http.StatusCreated)
	d = portalDetail(t, w.Body.Bytes())
	require.NotNil(t, d.MyOffer)
	require.InDelta(t, 1.8, d.MyOffer.Price, 1e-9)
	require.Equal(t, 1, d.MyRank)
	require.False(t, d.Actions.CanBid)
	require.True(t, d.Actions.CanRevise)
	require.True(t, d.Actions.CanOptOut)
	// Submitting an offer directly is not the explicit list-page response.
	responseCounts, err := sourcing.ResponseCounts(config.DB, []uint{e.ID})
	require.NoError(t, err)
	require.Zero(t, responseCounts[e.ID])
	// Joined, it leaves Waiting for Bidding; staff see the offer.
	require.Empty(t, portalList(t, router, issuer, etasiaUser, "waiting"))
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, fmt.Sprintf("/bidding-events/%d/offers", e.ID), nil), http.StatusOK)
	require.Len(t, decodeOffers(t, w.Body.Bytes()), 1)

	// Opting out preserves an existing offer for staff history/details, while
	// removing the event from the supplier's active list.
	w = sapDo(t, router, asSupplier(etasiaUser, http.MethodPost, bid+"/opt-out", nil), http.StatusOK)
	d = portalDetail(t, w.Body.Bytes())
	require.NotNil(t, d.OptedOutAt)
	require.NotNil(t, d.MyOffer)
	require.False(t, d.Actions.CanRevise)
	require.Empty(t, portalList(t, router, issuer, etasiaUser, "active"))
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, fmt.Sprintf("/bidding-events/%d/offers", e.ID), nil), http.StatusOK)
	require.Len(t, decodeOffers(t, w.Body.Bytes()), 1)

	w = sapDo(t, router, asSupplier(tropicalUser, http.MethodPost, bid+"/opt-out", map[string]any{"reason": "No capacity"}), http.StatusOK)
	d = portalDetail(t, w.Body.Bytes())
	require.NotNil(t, d.OptedOutAt)
	require.Equal(t, "No capacity", d.OptOutReason)
	require.False(t, d.Actions.CanOptOut)
	require.False(t, d.Actions.CanBid)
	require.Empty(t, portalList(t, router, issuer, tropicalUser, "waiting"))

	// Joining again takes the opt-out back.
	w = sapDo(t, router, asSupplier(tropicalUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1.5}), http.StatusCreated)
	d = portalDetail(t, w.Body.Bytes())
	require.Nil(t, d.OptedOutAt)
	require.Equal(t, 1, d.MyRank)
}

func TestSupplierPortalBids_ConversationMirrorsStaffAndActivity(t *testing.T) {
	router, issuer, _, e, asSupplier := portalBidSetup(t)
	path := fmt.Sprintf("/supplier-portal/bids/%d/messages", e.ID)
	var invite models.BiddingInvite
	require.NoError(t, config.DB.Where("bidding_event_id = ? AND supplier_id = ?", e.ID, 1).Take(&invite).Error)
	hub := ssehub.NewHub()
	controllers.InitSSE(hub)
	t.Cleanup(func() { controllers.InitSSE(nil) })
	events, unsubscribe := hub.Subscribe([]string{ssehub.TopicBiddingInvite(invite.ID)})
	defer unsubscribe()

	// The supplier's message is stored in the dedicated chat table and as
	// the biddinginvite comment read by the Source/Admin popup.
	w := sapDo(t, router, asSupplier(etasiaUser, http.MethodPost, path,
		map[string]any{"message": " Can delivery be moved forward? "}), http.StatusCreated)
	var sent struct {
		ID              uint   `json:"id"`
		BiddingInviteID uint   `json:"biddingInviteId"`
		Message         string `json:"message"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &sent))
	require.NotZero(t, sent.ID)
	require.NotZero(t, sent.BiddingInviteID)
	require.Equal(t, "Can delivery be moved forward?", sent.Message)
	select {
	case event := <-events:
		require.Equal(t, "bidding_invite.message_created", event.Name)
	case <-time.After(time.Second):
		t.Fatal("supplier message did not publish its bidding-invite SSE event")
	}

	var messages int64
	require.NoError(t, config.DB.Model(&models.BiddingInviteMessage{}).
		Where("bidding_invite_id = ?", sent.BiddingInviteID).Count(&messages).Error)
	require.Equal(t, int64(1), messages)
	var activities int64
	require.NoError(t, config.DB.Model(&models.Activity{}).
		Where("entity_type = ? AND entity_id = ? AND action = ?",
			"biddinginvite", sent.BiddingInviteID, "comment").Count(&activities).Error)
	require.Equal(t, int64(1), activities)

	// A staff reply through the existing comment popup is mirrored back to
	// the chat table, so the supplier sees the same two-way conversation.
	staffPath := fmt.Sprintf("/activities/biddinginvite/%d/comments", sent.BiddingInviteID)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, staffPath,
		map[string]any{"message": "We are checking with the buyer."}), http.StatusCreated)
	select {
	case event := <-events:
		require.Equal(t, "bidding_invite.message_created", event.Name)
	case <-time.After(time.Second):
		t.Fatal("staff reply did not publish its bidding-invite SSE event")
	}
	w = sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, path, nil), http.StatusOK)
	var page struct {
		Items []struct {
			Message string `json:"message"`
		} `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Len(t, page.Items, 2)
	require.Equal(t, "We are checking with the buyer.", page.Items[0].Message)
	require.Equal(t, "Can delivery be moved forward?", page.Items[1].Message)

	// Another invited supplier has a different invite and an empty thread.
	w = sapDo(t, router, asSupplier(tropicalUser, http.MethodGet, path, nil), http.StatusOK)
	require.JSONEq(t, `{"items":[]}`, w.Body.String())
}

func TestSupplierPortalBids_ScheduledBidWaitsButTakesNoBid(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	addPortalBidRoutes(t, router, issuer)
	now := time.Date(2026, 8, 1, 10, 0, 0, 0, time.Local)
	pinClock(t, &now)

	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive, [2]string{"fabric", "100% Cotton"})
	linkPortalUser(t, 1, etasiaUser, "Bangladesh")

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 3, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	// Staff invite by hand before it starts, then schedule it for tomorrow.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/invites", e.ID),
		map[string]any{"supplierIds": []uint{1}}), http.StatusOK)

	// An invited draft is visible in Waiting, but cannot take a supplier bid.
	waiting := portalList(t, router, issuer, etasiaUser, "waiting")
	require.Len(t, waiting, 1)
	require.Equal(t, models.BiddingStatusDraft, waiting[0].Status)
	bid := fmt.Sprintf("/supplier-portal/bids/%d", e.ID)
	w = sapDo(t, router, authedRequest(issuer, etasiaUser, rbac.RoleSupplier, http.MethodGet, bid, nil), http.StatusOK)
	d := portalDetail(t, w.Body.Bytes())
	require.False(t, d.Actions.CanBid)
	require.False(t, d.Actions.CanOptOut)
	sapDo(t, router, authedRequest(issuer, etasiaUser, rbac.RoleSupplier, http.MethodPut, bid+"/offer", map[string]any{"price": 1}), http.StatusConflict)

	// A preliminary offer entered by Source does not hide an invited draft.
	offer := models.BiddingOffer{
		BiddingEventID: e.ID,
		SupplierID:     1,
		SupplierName:   "Etasia",
		OfferPrice:     1.5,
	}
	require.NoError(t, config.DB.Create(&offer).Error)
	waiting = portalList(t, router, issuer, etasiaUser, "waiting")
	require.Len(t, waiting, 1)
	require.Equal(t, models.BiddingStatusDraft, waiting[0].Status)
	require.NoError(t, config.DB.Delete(&offer).Error)

	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/schedule", e.ID),
		map[string]any{"startAt": now.Add(24 * time.Hour)}), http.StatusOK)

	waiting = portalList(t, router, issuer, etasiaUser, "waiting")
	require.Len(t, waiting, 1)
	require.Equal(t, models.BiddingStatusScheduled, waiting[0].Status)
	w = sapDo(t, router, authedRequest(issuer, etasiaUser, rbac.RoleSupplier, http.MethodGet, bid, nil), http.StatusOK)
	d = portalDetail(t, w.Body.Bytes())
	require.False(t, d.Actions.CanBid)
	require.True(t, d.Actions.CanOptOut)
	sapDo(t, router, authedRequest(issuer, etasiaUser, rbac.RoleSupplier, http.MethodPut, bid+"/offer", map[string]any{"price": 1}), http.StatusConflict)
}

func TestSupplierPortalBids_OptedOutList(t *testing.T) {
	router, issuer, _, e, asSupplier := portalBidSetup(t)
	bid := fmt.Sprintf("/supplier-portal/bids/%d", e.ID)
	require.Empty(t, portalList(t, router, issuer, tropicalUser, "opted-out"))

	sapDo(t, router, asSupplier(tropicalUser, http.MethodPost, bid+"/opt-out", map[string]any{"reason": "No capacity"}), http.StatusOK)
	out := portalList(t, router, issuer, tropicalUser, "opted-out")
	require.Len(t, out, 1)
	require.Equal(t, e.Code, out[0].BidID)
	require.NotNil(t, out[0].OptedOutAt)
	require.Equal(t, "No capacity", out[0].OptOutReason)
	// Only the supplier that opted out lists it.
	require.Empty(t, portalList(t, router, issuer, etasiaUser, "opted-out"))

	// A cancelled bid drops off the list (closed ones stay).
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/cancel", e.ID), nil), http.StatusOK)
	require.Empty(t, portalList(t, router, issuer, tropicalUser, "opted-out"))
}

func TestSupplierPortalBids_ActiveList(t *testing.T) {
	router, issuer, _, e, asSupplier := portalBidSetup(t)
	bid := fmt.Sprintf("/supplier-portal/bids/%d", e.ID)
	require.Empty(t, portalList(t, router, issuer, etasiaUser, "active"))

	sapDo(t, router, asSupplier(etasiaUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1.8}), http.StatusCreated)
	active := portalList(t, router, issuer, etasiaUser, "active")
	require.Len(t, active, 1)
	require.Equal(t, e.Code, active[0].BidID)
	require.Equal(t, 1, active[0].MyRank)
	require.InDelta(t, 1.8, active[0].MyLastBidPrice, 1e-9)
	require.InDelta(t, 1.8, active[0].LowestPrice, 1e-9)
	require.Equal(t, 1, active[0].ResponseSuppliers)
	require.Empty(t, portalList(t, router, issuer, tropicalUser, "active"))

	// Tropical undercuts: Etasia drops to rank 2.
	sapDo(t, router, asSupplier(tropicalUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1.5}), http.StatusCreated)
	active = portalList(t, router, issuer, etasiaUser, "active")
	require.Len(t, active, 1)
	require.Equal(t, 2, active[0].MyRank)
	require.InDelta(t, 1.8, active[0].MyLastBidPrice, 1e-9)
	require.InDelta(t, 1.5, active[0].LowestPrice, 1e-9)
	require.Equal(t, 2, active[0].ResponseSuppliers)

	// Once the bid is cancelled it is no longer active.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/cancel", e.ID), nil), http.StatusOK)
	require.Empty(t, portalList(t, router, issuer, etasiaUser, "active"))
}

func TestSupplierPortalBids_ActiveDetailsReviseWithdraw(t *testing.T) {
	router, issuer, now, e, asSupplier := portalBidSetup(t)
	bid := fmt.Sprintf("/supplier-portal/bids/%d", e.ID)
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1.8}), http.StatusCreated)
	sapDo(t, router, asSupplier(tropicalUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1.5}), http.StatusCreated)

	// The ranking shows every supplier, with names and countries.
	w := sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, bid, nil), http.StatusOK)
	d := portalDetail(t, w.Body.Bytes())
	require.Equal(t, 2, d.MyRank)
	require.Len(t, d.Suppliers, 2)
	require.Equal(t, "Tropical", d.Suppliers[0].SupplierName)
	require.Equal(t, "India", d.Suppliers[0].Country)
	require.True(t, d.Suppliers[0].IsLowest)
	require.False(t, d.Suppliers[0].IsMine)
	require.Equal(t, "Etasia", d.Suppliers[1].SupplierName)
	require.True(t, d.Suppliers[1].IsMine)
	require.True(t, d.Actions.CanRevise)
	require.True(t, d.Actions.CanWithdraw)

	// Etasia revises below it: back to rank 1, and staff see the new price
	// with its history.
	*now = now.Add(time.Hour)
	w = sapDo(t, router, asSupplier(etasiaUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1.2}), http.StatusOK)
	require.Equal(t, 1, portalDetail(t, w.Body.Bytes()).MyRank)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, fmt.Sprintf("/bidding-events/%d/offers", e.ID), nil), http.StatusOK)
	var etasiaOffer uint
	for _, o := range decodeOffers(t, w.Body.Bytes()) {
		if o.SupplierID == 1 {
			etasiaOffer = o.ID
			require.InDelta(t, 1.2, o.OfferPrice, 1e-9)
		}
	}
	var points int64
	require.NoError(t, config.DB.Model(&models.BiddingOfferPrice{}).Where("offer_id = ?", etasiaOffer).Count(&points).Error)
	require.Equal(t, int64(2), points)

	// Tropical withdraws: it may bid again, or opt out now.
	w = sapDo(t, router, asSupplier(tropicalUser, http.MethodDelete, bid+"/offer", nil), http.StatusOK)
	d = portalDetail(t, w.Body.Bytes())
	require.Nil(t, d.MyOffer)
	require.True(t, d.Actions.CanBid)
	require.True(t, d.Actions.CanOptOut)
	require.Empty(t, portalList(t, router, issuer, tropicalUser, "active"))
	sapDo(t, router, asSupplier(tropicalUser, http.MethodDelete, bid+"/offer", nil), http.StatusNotFound)

	// While staff pause the bid, nothing changes.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/pause", e.ID), nil), http.StatusOK)
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1.0}), http.StatusConflict)
	sapDo(t, router, asSupplier(etasiaUser, http.MethodDelete, bid+"/offer", nil), http.StatusConflict)
	w = sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, bid, nil), http.StatusOK)
	d = portalDetail(t, w.Body.Bytes())
	require.False(t, d.Actions.CanRevise)
	require.False(t, d.Actions.CanWithdraw)
}

func TestSupplierPortalBids_PauseBlocksAllOfferWritesAndNotifies(t *testing.T) {
	router, issuer, now, e, asSupplier := portalBidSetup(t)
	bid := fmt.Sprintf("/supplier-portal/bids/%d", e.ID)
	staff := fmt.Sprintf("/bidding-events/%d", e.ID)
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1.8}), http.StatusCreated)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, staff+"/pause", nil), http.StatusOK)
	for _, user := range []uint{etasiaUser, tropicalUser} {
		w := sapDo(t, router, asSupplier(user, http.MethodPut, bid+"/offer", map[string]any{"price": 1.2}), http.StatusConflict)
		require.Contains(t, w.Body.String(), "bidding_paused")
	}
	w := sapDo(t, router, asSupplier(etasiaUser, http.MethodDelete, bid+"/offer", nil), http.StatusConflict)
	require.Contains(t, w.Body.String(), "bidding_paused")
	read := func() map[string]any {
		w := sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, bid, nil), http.StatusOK)
		var body map[string]any
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &body))
		return body
	}
	paused := read()
	require.Equal(t, true, paused["paused"])
	*now = now.Add(2 * time.Hour)
	require.Equal(t, paused["remainingSeconds"], read()["remainingSeconds"])
	active := portalList(t, router, issuer, etasiaUser, "active")
	require.Len(t, active, 1)
	require.Equal(t, 1, active[0].ResponseSuppliers)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, staff+"/resume", nil), http.StatusOK)
	resumed := read()
	require.Equal(t, false, resumed["paused"])
	require.Equal(t, paused["remainingSeconds"], resumed["remainingSeconds"])
	w = sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, "/supplier-portal/notifications", nil), http.StatusOK)
	require.Contains(t, w.Body.String(), "bid_paused")
	require.Contains(t, w.Body.String(), "bid_resumed")
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPut, bid+"/offer", map[string]any{"price": 1.2}), http.StatusOK)
	sapDo(t, router, asSupplier(etasiaUser, http.MethodDelete, bid+"/offer", nil), http.StatusOK)
}

func TestSupplierPortalBids_PauseStatePushedOnlyToInvitedUsers(t *testing.T) {
	router, issuer, _, e, _ := portalBidSetup(t)
	hub := ssehub.NewHub()
	controllers.InitSSE(hub)
	t.Cleanup(func() { controllers.InitSSE(nil) })
	events, cancel := hub.Subscribe([]string{ssehub.TopicUser(etasiaUser)})
	defer cancel()
	other, cancelOther := hub.Subscribe([]string{ssehub.TopicUser(outsiderUser)})
	defer cancelOther()
	for _, action := range []string{"pause", "resume"} {
		sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/%s", e.ID, action), nil), http.StatusOK)
		select {
		case event := <-events:
			body, err := json.Marshal(event.Data)
			require.NoError(t, err)
			var data map[string]any
			require.NoError(t, json.Unmarshal(body, &data))
			require.Equal(t, "supplier_bid.state", data["kind"])
			require.Equal(t, action == "pause", data["paused"])
			require.NotContains(t, data, "items")
			require.NotContains(t, data, "targetPrice")
		default:
			t.Fatal("state should be pushed before the mutation returns")
		}
		select {
		case <-other:
			t.Fatal("uninvited supplier received event state")
		default:
		}
	}
}

func TestSupplierPortalBids_StreamFlushesAndDeliversPause(t *testing.T) {
	router, issuer, _, e, asSupplier := portalBidSetup(t)
	controllers.InitSSE(ssehub.NewHub())
	t.Cleanup(func() { controllers.InitSSE(nil) })
	server := httptest.NewServer(router)
	defer server.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	auth := asSupplier(etasiaUser, http.MethodGet, "/supplier-portal/notifications/events", nil)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, server.URL+auth.URL.Path, nil)
	require.NoError(t, err)
	req.Header = auth.Header
	response, err := server.Client().Do(req)
	require.NoError(t, err, "stream headers must arrive before any mutation")
	defer response.Body.Close()
	require.Equal(t, http.StatusOK, response.StatusCode)
	require.Equal(t, "no", response.Header.Get("X-Accel-Buffering"))
	scanner := bufio.NewScanner(response.Body)
	require.True(t, scanner.Scan())
	require.Equal(t, ": connected", scanner.Text())
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/bidding-events/%d/pause", e.ID), nil), http.StatusOK)
	for scanner.Scan() {
		if strings.HasPrefix(scanner.Text(), "data:") {
			require.Contains(t, scanner.Text(), "supplier_bid.state")
			var state map[string]any
			require.NoError(t, json.Unmarshal([]byte(strings.TrimSpace(strings.TrimPrefix(scanner.Text(), "data:"))), &state))
			require.Equal(t, true, state["paused"])
			return
		}
	}
	t.Fatal("pause event was not delivered on the supplier HTTP stream", scanner.Err())
}
