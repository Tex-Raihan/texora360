package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"
	"time"

	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/models"
)

type dashboardJSON struct {
	SupplierName string `json:"supplierName"`
	Kpis         []struct {
		Key      string  `json:"key"`
		Value    float64 `json:"value"`
		Upcoming bool    `json:"upcoming"`
	} `json:"kpis"`
	BiddingItems   []portalBidRowJSON `json:"biddingItems"`
	ApprovedPrices []struct {
		QuotationID string  `json:"quotationId"`
		EventID     uint    `json:"eventId"`
		Buyer       string  `json:"buyer"`
		Category    string  `json:"category"`
		ItemName    string  `json:"itemName"`
		Factory     string  `json:"factory"`
		UnitPrice   float64 `json:"unitPrice"`
		Currency    string  `json:"currency"`
		TotalQty    float64 `json:"totalQty"`
		Unit        string  `json:"unit"`
		Status      string  `json:"status"`
	} `json:"approvedPrices"`
}

type notificationsJSON struct {
	Items []struct {
		ID      string `json:"id"`
		Type    string `json:"type"`
		Title   string `json:"title"`
		Message string `json:"message"`
		IsRead  bool   `json:"isRead"`
		EventID uint   `json:"eventId"`
	} `json:"items"`
	HasUnread bool `json:"hasUnread"`
}

func (d dashboardJSON) kpi(t *testing.T, key string) (float64, bool) {
	t.Helper()
	for _, k := range d.Kpis {
		if k.Key == key {
			return k.Value, k.Upcoming
		}
	}
	t.Fatalf("no KPI %q", key)
	return 0, false
}

func TestSupplierPortalDashboard_KpisBiddingItemsApprovedPricesNotifications(t *testing.T) {
	router, issuer, _, e, asSupplier := portalBidSetup(t)
	approvedAt := time.Date(2026, 7, 1, 9, 0, 0, 0, time.Local)
	require.NoError(t, config.DB.Exec(`UPDATE suppliers SET approved_at = ? WHERE id = 1`, approvedAt).Error)

	dashboard := func() dashboardJSON {
		w := sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, "/supplier-portal/dashboard", nil), http.StatusOK)
		var d dashboardJSON
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &d))
		return d
	}
	notifications := func() notificationsJSON {
		w := sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, "/supplier-portal/notifications", nil), http.StatusOK)
		var n notificationsJSON
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &n))
		return n
	}

	// Invited to one live bid: one invitation, nothing approved yet, and
	// the modules not built yet at 0, marked upcoming.
	d := dashboard()
	require.Equal(t, "Etasia", d.SupplierName)
	require.Len(t, d.Kpis, 6)
	v, upcoming := d.kpi(t, "biddingInvitations")
	require.Equal(t, 1.0, v)
	require.False(t, upcoming)
	v, upcoming = d.kpi(t, "approvedPrices")
	require.Zero(t, v)
	require.False(t, upcoming)
	for _, key := range []string{"bookingsToAction", "piAwaitingApproval", "openLcs", "paymentDue"} {
		v, upcoming = d.kpi(t, key)
		require.Zero(t, v, key)
		require.True(t, upcoming, key)
	}
	require.Len(t, d.BiddingItems, 1)
	require.Equal(t, e.Code, d.BiddingItems[0].BidID)
	require.Empty(t, d.ApprovedPrices)

	// Notifications: the invitation and the account's approval, unread.
	n := notifications()
	require.True(t, n.HasUnread)
	require.Len(t, n.Items, 2)
	require.Equal(t, "Bid invitation.", n.Items[0].Title)
	require.Contains(t, n.Items[0].Message, e.Code+" 100% Cotton: bidding closes")
	require.Equal(t, e.ID, n.Items[0].EventID)
	require.False(t, n.Items[0].IsRead)
	require.Equal(t, "account", n.Items[1].ID)

	// Etasia bids: no longer an open invitation.
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPut, fmt.Sprintf("/supplier-portal/bids/%d/offer", e.ID), map[string]any{"price": 1.2}), http.StatusCreated)
	v, _ = dashboard().kpi(t, "biddingInvitations")
	require.Zero(t, v)
	require.Empty(t, dashboard().BiddingItems)

	// The bid closes; Sourcing awards the line to Etasia; Audit and the CEO
	// approve it.
	require.NoError(t, config.DB.Exec(`UPDATE bidding_events SET status = ? WHERE id = ?`, models.BiddingStatusClosed, e.ID).Error)
	var itemID uint
	require.NoError(t, config.DB.Raw(`SELECT id FROM items WHERE usn = 'F1-AAAA'`).Scan(&itemID).Error)
	path := fmt.Sprintf("/bidding-events/%d", e.ID)
	awards := []map[string]any{{"itemId": itemID, "supplierId": 1, "qty": 10, "approvedPrice": 1.2}}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPut, path+"/quotation", map[string]any{"version": 0, "awards": awards}), http.StatusOK)
	q := decodeQuotation(t, w.Body.Bytes())
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/quotation/submit", map[string]any{"version": q.Quotation.Version}), http.StatusOK)
	qPath := fmt.Sprintf("/bid-quotations/%d", q.Quotation.ID)
	sapDo(t, router, authedRequest(issuer, 5, "Audit", http.MethodPost, qPath+"/audit/approve", nil), http.StatusOK)
	sapDo(t, router, authedRequest(issuer, 6, "CEO", http.MethodPost, qPath+"/ceo/approve", nil), http.StatusOK)

	d = dashboard()
	v, _ = d.kpi(t, "approvedPrices")
	require.Equal(t, 1.0, v)
	require.Len(t, d.ApprovedPrices, 1)
	p := d.ApprovedPrices[0]
	require.Equal(t, q.Quotation.Code, p.QuotationID)
	require.Equal(t, e.ID, p.EventID)
	require.Equal(t, "Acme", p.Buyer)
	require.Equal(t, "100% Cotton", p.ItemName)
	require.Equal(t, "Factory 1", p.Factory)
	require.InDelta(t, 1.2, p.UnitPrice, 1e-9)
	require.Equal(t, "USD", p.Currency)
	require.InDelta(t, 10.0, p.TotalQty, 1e-9)
	require.Equal(t, "MTR", p.Unit)
	require.Equal(t, "awaiting_booking", p.Status)
	// Tropical won nothing.
	w = sapDo(t, router, asSupplier(tropicalUser, http.MethodGet, "/supplier-portal/dashboard", nil), http.StatusOK)
	var other dashboardJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &other))
	require.Empty(t, other.ApprovedPrices)

	n = notifications()
	var priceNotice string
	for _, it := range n.Items {
		if it.Type == "price_approved" {
			priceNotice = it.Message
		}
	}
	require.Equal(t, fmt.Sprintf("100%% Cotton at USD 1.20 for 10 MTR was approved (%s).", q.Quotation.Code), priceNotice)

	// Mark all read; a later invitation is unread again.
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPost, "/supplier-portal/notifications/read", nil), http.StatusOK)
	n = notifications()
	require.False(t, n.HasUnread)
	for _, it := range n.Items {
		require.True(t, it.IsRead, it.ID)
	}
	time.Sleep(5 * time.Millisecond)
	b := seedLine(t, 1, "fabric", "F1-CCCC", "100% Cotton", 5, 2, true)
	launch := map[string]any{"source": "uns_pool", "itemIds": []uint{b}, "currency": "USD", "biddingDays": 3, "action": "launch"}
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", launch), http.StatusCreated)
	n = notifications()
	require.True(t, n.HasUnread)
	require.Equal(t, "Bid invitation.", n.Items[0].Title)
	require.False(t, n.Items[0].IsRead)

	// Unapproved suppliers and staff are refused.
	sapDo(t, router, asSupplier(draftMillUser, http.MethodGet, "/supplier-portal/dashboard", nil), http.StatusForbidden)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, "/supplier-portal/notifications", nil), http.StatusForbidden)
}
