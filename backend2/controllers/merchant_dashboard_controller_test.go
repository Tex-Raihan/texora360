package controllers_test

import (
	"encoding/json"
	"net/http"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/merchantdashboard"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/rbac"
	"backend2/models"
)

// merchantDashboardFixture seeds two merchants' work:
//
//	merchant 1 (user 1):
//	  order 1  Acme/APEX ST-1   sheet 1 G26-1 CEO-approved
//	           USNs: approved (1.2), with CEO, in the pool, + a revision_old copy
//	           POs:  PO-A approved (qty 100), PO-B pending Audit (50), PO-C rejected (70)
//	           chat: Audit "please check", merchant "done", Audit "thanks"
//	  order 2  Beta/HBO ST-2 "Add size later"   sheet 2 G26-2 sent back by Audit
//	           chat: merchant only
//	  order 3  draft order (left out)
//	  sheet 4  G26-4 with IE, no order
//	merchant 2 (user 2):
//	  order 5  Acme/APEX ST-5   sheet 5 G26-5 CEO-approved, one approved USN
//	           chat: Audit "hello"
func merchantDashboardFixture(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	router, issuer := setupSourcingRouter(t)
	require.NoError(t, config.DB.AutoMigrate(&models.CostSheetMessage{}, &models.DirectMessage{}))
	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer), authz.DenyRole(rbac.RoleSupplier))
	staff.GET("/merchant/dashboard", controllers.GetMerchantDashboard)
	staff.GET("/merchant/dashboard/stats", controllers.GetMerchantDashboardStats)
	staff.POST("/cost-sheets/:id/messages/read", controllers.MarkCostSheetMessagesRead)

	exec := func(sql string, args ...any) {
		t.Helper()
		require.NoError(t, config.DB.Exec(sql, args...).Error)
	}
	past := time.Now().Add(-48 * time.Hour)
	for _, u := range []struct {
		id         uint
		name, role string
	}{{1, "Merchant One", "Merchandiser"}, {2, "Merchant Two", "Merchandiser"}, {3, "Audit Person", "Audit"}} {
		exec(`INSERT INTO users (id, name, email, role, phone_number) VALUES (?, ?, ?, ?, '+8801700000000')`,
			u.id, u.name, u.name+"@example.com", u.role)
	}
	order := func(id, owner uint, buyer, factory, style, status string, fob, cm, smv float64, sizeLater bool) {
		exec(`INSERT INTO orderbook (id, buyer_id, buyer_name, style_num, factory, status, fob, cm, smv, size_later,
				colour, order_no, ou_id, version, created_at, updated_at)
			VALUES (?, 1, ?, ?, ?, ?, ?, ?, ?, ?, '["Red"]', ?, ?, 1, ?, ?)`,
			id, buyer, style, factory, status, fob, cm, smv, sizeLater, "OB-"+style, owner,
			past.Add(time.Duration(id)*time.Hour), past)
	}
	sheet := func(id, owner uint, orderID any, buyer, style, status string, mcEarning float64, sendBack string) {
		exec(`INSERT INTO cost_sheets (id, order_no, buyer, style, status, order_book_id, ou_id, version, qty, smv,
				financials, audit_sendback_cmnt, created_at, updated_at)
			VALUES (?, ?, ?, ?, ?, ?, ?, 1, 100, 10, ?, ?, ?, ?)`,
			id, "G26-"+string(rune('0'+id)), buyer, style, status, orderID, owner,
			`{"fob": 5, "cm": 1, "mcEarningPerDay": `+jsonNumber(mcEarning)+`}`, sendBack,
			past, past.Add(time.Duration(id)*time.Minute))
	}
	item := func(sheetID uint, category, usn, sourcing string, approved any) uint {
		exec(`INSERT INTO items (cost_sheet_id, category, usn, item_name, description, price, visibility, version,
				sourcing_status, approved_price)
			VALUES (?, ?, ?, 'Cotton', 'Main Fabric', 1.5, ?, 1, ?, ?)`,
			sheetID, category, usn, true, sourcing, approved)
		var id uint
		require.NoError(t, config.DB.Raw(`SELECT id FROM items WHERE usn = ? AND category = ?`, usn, category).Scan(&id).Error)
		return id
	}
	po := func(orderID uint, number, status string, orderQty int) {
		matrix := `[{"colour":"Red","size":"S","qty":` + jsonNumber(float64(orderQty)/2) +
			`,"orderQty":` + jsonNumber(float64(orderQty)) + `},{"colour":"Red","size":"M","qty":` +
			jsonNumber(float64(orderQty)/2) + `,"orderQty":` + jsonNumber(float64(orderQty)) + `}]`
		exec(`INSERT INTO po_orderbook (order_book_id, buyer_id, buyer_name, po_number, pcd, ship_date, status, matrix,
				po_fob, ou_id, version)
			VALUES (?, 1, 'Acme', ?, '2026-12-20', '2027-01-10', ?, ?, 0, 1, 1)`,
			orderID, number, status, matrix)
	}
	message := func(sheetID, sender uint, body string, at time.Time) {
		exec(`INSERT INTO cost_sheet_messages (cost_sheet_id, sender_id, body, created_at) VALUES (?, ?, ?, ?)`,
			sheetID, sender, body, at)
	}

	order(1, 1, "Acme", "APEX", "ST-1", "", 5, 1, 10, false)
	order(2, 1, "Beta", "HBO", "ST-2", "", 4, 2, 20, true)
	order(3, 1, "Acme", "APEX", "ST-3", "20_order_draft", 3, 1, 30, false)
	order(5, 2, "Acme", "APEX", "ST-5", "", 6, 1, 12, false)
	exec(`UPDATE orderbook SET style_images = ?, style_image_thumbnails = ? WHERE id = 1`,
		`["https://cdn.example/ST-1.webp"]`, `["https://cdn.example/ST-1-thumb.webp"]`)
	exec(`UPDATE orderbook SET style_images = ? WHERE id = 2`,
		`["https://cdn.example/ST-2.webp"]`)

	sheet(1, 1, 1, "Acme", "ST-1", models.CostSheetStatusCeoApproved, 30, "")
	sheet(2, 1, 2, "Beta", "ST-2", models.CostSheetStatusAuditSentBack, 0, "fix trims")
	sheet(4, 1, nil, "Acme", "ST-1", models.CostSheetStatusIeReview, 10, "")
	sheet(5, 2, 5, "Acme", "ST-5", models.CostSheetStatusCeoApproved, 50, "")

	approvedItem := item(1, "fabric", "F1-AAAA", models.BidQuotationStatusApproved, 1.2)
	item(1, "trim", "T1-BBBB", models.BidQuotationStatusCeoReview, nil)
	item(1, "packing", "P1-CCCC", "", nil)
	item(1, "revision_old", "F1-AAAA", "", nil)
	item(5, "fabric", "F5-AAAA", models.BidQuotationStatusApproved, 2.0)

	// The approved USN's bid and quotation.
	exec(`INSERT INTO bidding_events (id, code, source, status, currency, bidding_days, target_price, ou_id, version)
		VALUES (9, 'BID-0009', 'uns_pool', ?, 'USD', 3, 0, 7, 1)`, models.BiddingStatusClosed)
	exec(`INSERT INTO bidding_event_items (bidding_event_id, item_id, version) VALUES (9, ?, 1)`, approvedItem)
	exec(`INSERT INTO bid_quotations (bidding_event_id, code, status, currency, target_price, ou_id, version)
		VALUES (9, 'PQ-0009', ?, 'USD', 0, 7, 1)`, models.BidQuotationStatusApproved)

	po(1, "PO-A", models.PoStatusApproved, 100)
	po(1, "PO-B", models.PoStatusPendingApproval, 50)
	po(1, "PO-C", models.PoStatusRejected, 70)

	message(1, 3, "please check", past.Add(1*time.Hour))
	message(1, 1, "done", past.Add(2*time.Hour))
	message(1, 3, "thanks", past.Add(3*time.Hour))
	message(2, 1, "note to self", past.Add(4*time.Hour))
	message(5, 3, "hello", past.Add(5*time.Hour))
	return router, issuer
}

func jsonNumber(f float64) string {
	b, _ := json.Marshal(f)
	return string(b)
}

func dashboard(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, query string) merchantdashboard.Dashboard {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodGet, "/merchant/dashboard"+query, nil), http.StatusOK)
	var out merchantdashboard.Dashboard
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out), w.Body.String())
	return out
}

func TestMerchantDashboard_StatsAndCounts(t *testing.T) {
	router, issuer := merchantDashboardFixture(t)
	d := dashboard(t, router, issuer, "")

	// Orders 1 and 2 (order 3 is a draft, order 5 another merchant's).
	require.Equal(t, int64(3), d.Stats.Styles)
	// Only PO-A counts: PO-B waits on Audit, PO-C was rejected.
	require.Equal(t, 300, d.Stats.OrderQty)
	require.InDelta(t, 1500, d.Stats.FobValue, 1e-9)
	require.InDelta(t, 300, d.Stats.CmValue, 1e-9)
	require.InDelta(t, 10, d.Stats.AvgSmv, 1e-9)
	require.InDelta(t, 20, d.Stats.McEarningPerDay, 1e-9) // sheets 1 (30) and 4 (10); sheet 2 has none

	require.Equal(t, map[string]int64{"draft": 0, "ie": 1, "audit": 0, "ceo": 0, "sent_back": 1, "approved": 1}, d.CostSheets.Counts)
	require.Equal(t, int64(3), d.CostSheets.Total)
	require.Equal(t, map[string]int64{"waiting_bidding": 1, "waiting_audit": 0, "waiting_ceo": 1, "approved": 1}, d.PriceApprovals.Counts)
	require.Equal(t, int64(3), d.PriceApprovals.Total) // the revision_old copy is not a USN of its own
	require.Equal(t, int64(2), d.Orders.Booked)
	require.Equal(t, int64(1), d.Orders.PendingSizes)
	require.Equal(t, int64(2), d.OrderTrack.Total)
	require.Equal(t, int64(2), d.CostSheetChats.Threads)
	require.Equal(t, int64(1), d.CostSheetChats.UnreadThreads)
	require.Equal(t, int64(2), d.CostSheetChats.Unread)
}

func TestMerchantDashboard_StatsEndpoint(t *testing.T) {
	router, issuer := merchantDashboardFixture(t)
	w := sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodGet, "/merchant/dashboard/stats", nil), http.StatusOK)
	var stats merchantdashboard.Stats
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &stats), w.Body.String())
	require.Equal(t, int64(3), stats.Styles)
	require.Equal(t, 300, stats.OrderQty)
	require.InDelta(t, 1500, stats.FobValue, 1e-9)
	require.InDelta(t, 300, stats.CmValue, 1e-9)
	require.InDelta(t, 10, stats.AvgSmv, 1e-9)
	require.InDelta(t, 20, stats.McEarningPerDay, 1e-9)
}

func TestMerchantDashboard_Sections(t *testing.T) {
	router, issuer := merchantDashboardFixture(t)
	d := dashboard(t, router, issuer, "")

	// Cost Sheet Data: most recently changed first.
	require.Len(t, d.CostSheets.Items, 3)
	require.Equal(t, []string{"G26-4", "G26-2", "G26-1"},
		[]string{d.CostSheets.Items[0].OrderNo, d.CostSheets.Items[1].OrderNo, d.CostSheets.Items[2].OrderNo})
	sent := d.CostSheets.Items[1]
	require.Equal(t, "sent_back", sent.Stage)
	require.Equal(t, "Sent Back", sent.StageLabel)
	require.Equal(t, "audit", sent.SentBackBy)
	require.Equal(t, "fix trims", sent.SentBackComment)
	require.Equal(t, "HBO", sent.Factory)
	require.Equal(t, "https://cdn.example/ST-2.webp", sent.StyleImage)
	require.InDelta(t, 5, sent.Fob, 1e-9)

	// Order Breakdown: newest first, POs as the Order Book lists them.
	require.Len(t, d.Orders.Items, 2)
	two, one := d.Orders.Items[0], d.Orders.Items[1]
	require.Equal(t, uint(2), two.OrderBookID)
	require.True(t, two.SizeBreakdownPending)
	require.Equal(t, 0, two.PoCount)
	require.Equal(t, []string{}, two.PoNumbers)
	require.Equal(t, "sent_back", two.CostSheetStage)
	require.Equal(t, "G26-1", one.OrderNo) // the OAN, not the order book's own number
	require.Equal(t, "OB-ST-1", one.OrderBookNo)
	require.Equal(t, []string{"PO-A", "PO-B"}, one.PoNumbers) // PO-C rejected
	require.Equal(t, 2, one.PoCount)
	require.Equal(t, 150, one.OrderQty)
	require.InDelta(t, 750, one.FobValue, 1e-9)
	require.Equal(t, merchantdashboard.POStatusCounts{PendingAudit: 1, Approved: 1}, one.PoStatus)
	require.Equal(t, "2026-12-20", one.EarliestPcd)
	require.Equal(t, "2027-01-10", one.Shipment)
	require.Equal(t, "approved", one.CostSheetStage)
	require.Equal(t, []string{"Red"}, one.Colours)

	// Price Approval: newest sheet first, in line order.
	require.Equal(t, []string{"F1-AAAA", "T1-BBBB", "P1-CCCC"},
		[]string{d.PriceApprovals.Items[0].Usn, d.PriceApprovals.Items[1].Usn, d.PriceApprovals.Items[2].Usn})
	price := d.PriceApprovals.Items[0]
	require.Equal(t, "G26-1", price.CsNumber)
	require.Equal(t, "https://cdn.example/ST-1-thumb.webp", price.StyleImage)
	require.InDelta(t, 1.5, price.CostPrice, 1e-9)
	require.NotNil(t, price.ApprovedPrice)
	require.InDelta(t, 1.2, *price.ApprovedPrice, 1e-9)
	require.Equal(t, "approved", price.Status)
	require.Equal(t, "Approved", price.StatusLabel)
	require.Equal(t, uint(9), price.EventID)
	require.Equal(t, "BID-0009", price.EventCode)
	require.Equal(t, "PQ-0009", price.QuotationNo)
	waiting := d.PriceApprovals.Items[1]
	require.Equal(t, "waiting_ceo", waiting.Status)
	require.Nil(t, waiting.ApprovedPrice)
	require.Zero(t, waiting.EventID)

	// Conversation: the unread thread first, though sheet 2's is newer.
	require.Len(t, d.CostSheetChats.Items, 2)
	conv := d.CostSheetChats.Items[0]
	require.Equal(t, uint(1), conv.CostSheetID)
	require.Equal(t, "G26-1", conv.OrderNo)
	require.Equal(t, int64(3), conv.MessageCount)
	require.Equal(t, int64(2), conv.UnreadCount) // Audit's two, not the merchant's reply
	require.Equal(t, "thanks", conv.LastMessage.Preview)
	require.Equal(t, "Audit Person", conv.LastMessage.SenderName)
	require.Equal(t, uint(3), conv.LastMessage.SenderID)
	require.Equal(t, uint(2), d.CostSheetChats.Items[1].CostSheetID)
	require.Equal(t, int64(0), d.CostSheetChats.Items[1].UnreadCount) // only the merchant's own message

	// Order Track List: the same orders as the Order Breakdown.
	require.Len(t, d.OrderTrack.Items, 2)
	trackTwo, trackOne := d.OrderTrack.Items[0], d.OrderTrack.Items[1]
	require.Equal(t, "sent_back", trackTwo.Costing.State)
	require.Equal(t, "audit", trackTwo.Costing.SentBackBy)
	require.Equal(t, "pending", trackTwo.PriceApproval.State)
	require.Equal(t, "complete", trackOne.Costing.State)
	require.Equal(t, "approved", trackOne.Costing.Stage)
	require.Equal(t, merchantdashboard.PriceStep{
		State: "in_progress", TotalUsn: 3, Approved: 1, WaitingCeo: 1, WaitingBidding: 1,
	}, trackOne.PriceApproval)
}

func TestMerchantDashboard_ScopeFiltersAndLimit(t *testing.T) {
	router, issuer := merchantDashboardFixture(t)

	// A head with costsheet:view.all sees the other merchant's rows in
	// every section.
	all := dashboard(t, router, issuer, "?scope=all")
	require.Equal(t, int64(4), all.Stats.Styles)
	require.Equal(t, int64(2), all.CostSheets.Counts["approved"])
	require.Equal(t, int64(4), all.PriceApprovals.Total)
	require.Equal(t, int64(3), all.CostSheetChats.Threads)
	require.Equal(t, int64(3), all.OrderTrack.Total)
	require.Len(t, all.OrderTrack.Items, 3)
	require.Equal(t, uint(5), all.OrderTrack.Items[0].OrderBookID) // newest
	require.Equal(t, "complete", all.OrderTrack.Items[0].PriceApproval.State)

	beta := dashboard(t, router, issuer, "?buyer=%20beta%20")
	require.Equal(t, int64(1), beta.Stats.Styles)
	require.Equal(t, int64(1), beta.CostSheets.Counts["sent_back"])
	require.Equal(t, int64(0), beta.CostSheets.Counts["approved"])
	require.Equal(t, int64(0), beta.PriceApprovals.Total)
	require.Equal(t, int64(1), beta.CostSheetChats.Threads)

	hbo := dashboard(t, router, issuer, "?factory=hbo")
	require.Equal(t, int64(1), hbo.Orders.Booked)
	require.Len(t, hbo.Orders.Items, 1)
	require.Equal(t, uint(2), hbo.Orders.Items[0].OrderBookID)

	// limit caps every section's rows; the counts stay whole.
	one := dashboard(t, router, issuer, "?limit=1")
	require.Len(t, one.CostSheets.Items, 1)
	require.Len(t, one.Orders.Items, 1)
	require.Len(t, one.PriceApprovals.Items, 1)
	require.Len(t, one.CostSheetChats.Items, 1)
	require.Len(t, one.OrderTrack.Items, 1)
	require.Equal(t, int64(3), one.CostSheets.Total)
	require.Equal(t, int64(3), one.PriceApprovals.Total)
	require.Equal(t, int64(2), one.CostSheetChats.Threads)
	require.Equal(t, int64(2), one.OrderTrack.Total)
	// Above the maximum is capped, not refused.
	require.Len(t, dashboard(t, router, issuer, "?limit=500").CostSheets.Items, 3)
}

func TestMerchantDashboard_Access(t *testing.T) {
	router, issuer := merchantDashboardFixture(t)
	// No cost sheet permission at all.
	sapDo(t, router, authedRequest(issuer, 9, "Nobody", http.MethodGet, "/merchant/dashboard", nil), http.StatusForbidden)
	sapDo(t, router, authedRequest(issuer, 9, "Nobody", http.MethodGet, "/merchant/dashboard?scope=all", nil), http.StatusForbidden)
	// Suppliers are not staff.
	sapDo(t, router, authedRequest(issuer, 9, rbac.RoleSupplier, http.MethodGet, "/merchant/dashboard", nil), http.StatusForbidden)
	// A bad limit.
	for _, bad := range []string{"0", "-1", "abc"} {
		sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodGet, "/merchant/dashboard?limit="+bad, nil), http.StatusBadRequest)
	}
}

func TestMerchantDashboard_MarkChatRead(t *testing.T) {
	router, issuer := merchantDashboardFixture(t)
	require.Equal(t, int64(2), dashboard(t, router, issuer, "").CostSheetChats.Unread)

	// Reading the chat clears it.
	sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodPost, "/cost-sheets/1/messages/read", nil), http.StatusOK)
	after := dashboard(t, router, issuer, "")
	require.Equal(t, int64(0), after.CostSheetChats.Unread)
	require.Equal(t, int64(0), after.CostSheetChats.UnreadThreads)
	require.Equal(t, int64(0), after.CostSheetChats.Items[0].UnreadCount)

	// A newer message is unread again.
	require.NoError(t, config.DB.Exec(`INSERT INTO cost_sheet_messages (cost_sheet_id, sender_id, body, created_at) VALUES (1, 3, 'one more', ?)`,
		time.Now().Add(time.Minute)).Error)
	again := dashboard(t, router, issuer, "")
	require.Equal(t, int64(1), again.CostSheetChats.Unread)
	require.Equal(t, "one more", again.CostSheetChats.Items[0].LastMessage.Preview)

	// Marking another merchant's chat read needs access to it.
	sapDo(t, router, authedRequest(issuer, 9, "Nobody", http.MethodPost, "/cost-sheets/5/messages/read", nil), http.StatusForbidden)
}

func TestMerchantDashboard_Conversations(t *testing.T) {
	router, issuer := merchantDashboardFixture(t)
	require.Equal(t, int64(0), dashboard(t, router, issuer, "").Conversations.Threads)

	// One-to-one chats, one row per person, the latest message first; the
	// cost sheet chats stay under costSheetChats.
	at := time.Now()
	dm := func(from, to uint, body string, minutes int) {
		require.NoError(t, config.DB.Exec(`INSERT INTO direct_messages (sender_id, recipient_id, body, created_at) VALUES (?, ?, ?, ?)`,
			from, to, body, at.Add(time.Duration(minutes)*time.Minute)).Error)
	}
	dm(3, 1, "Reference site about the audit", 1)
	dm(1, 3, "on it", 2)
	dm(2, 1, "lunch?", 3)
	dm(3, 2, "not the merchant's", 4)

	d := dashboard(t, router, issuer, "")
	require.Equal(t, int64(2), d.Conversations.Threads)
	require.Equal(t, int64(2), d.Conversations.Unread)
	require.Len(t, d.Conversations.Items, 2)
	require.Equal(t, uint(2), d.Conversations.Items[0].User.ID)
	require.Equal(t, "GEAL-2", d.Conversations.Items[0].User.Code)
	require.Equal(t, "Merchant Two", d.Conversations.Items[0].User.Name)
	require.Equal(t, "lunch?", d.Conversations.Items[0].LastMessage.Preview)
	audit := d.Conversations.Items[1]
	require.Equal(t, "Audit Person", audit.User.Name)
	require.Equal(t, "Audit", audit.User.Role)
	require.Equal(t, int64(2), audit.MessageCount)
	require.Equal(t, int64(1), audit.UnreadCount)
	require.True(t, audit.LastMessage.Mine)
	require.Equal(t, int64(2), d.CostSheetChats.Threads)

	require.Len(t, dashboard(t, router, issuer, "?limit=1").Conversations.Items, 1)
}

// #1855: the header's Buyer filter sends the buyer's id. It follows the
// orders' and cost sheets' buyer_id, so a sheet whose buyer name text is
// out of date is still the buyer's; ?buyer= (by name) stays for callers
// that send a name.
func TestMerchantDashboard_FilterByBuyerID(t *testing.T) {
	router, issuer := merchantDashboardFixture(t)
	exec := func(sql string, args ...any) {
		t.Helper()
		require.NoError(t, config.DB.Exec(sql, args...).Error)
	}
	exec(`UPDATE orderbook SET buyer_id = CASE WHEN buyer_name = 'Beta' THEN 2 ELSE 1 END`)
	exec(`UPDATE cost_sheets SET buyer_id = CASE WHEN buyer = 'Beta' THEN 2 ELSE 1 END`)
	// Beta's sheet still says its old name.
	exec(`UPDATE cost_sheets SET buyer = 'Beta Old Name' WHERE id = 2`)

	beta := dashboard(t, router, issuer, "?buyerId=2")
	require.Equal(t, int64(1), beta.Stats.Styles)
	require.Equal(t, int64(1), beta.CostSheets.Counts["sent_back"])
	require.Equal(t, int64(0), beta.CostSheets.Counts["approved"])
	require.Equal(t, int64(0), beta.PriceApprovals.Total)
	require.Equal(t, int64(1), beta.CostSheetChats.Threads)
	require.Len(t, beta.Orders.Items, 1)
	require.Equal(t, uint(2), beta.Orders.Items[0].OrderBookID)

	// By name, the renamed sheet is missed: the id is what to send.
	byName := dashboard(t, router, issuer, "?buyer=beta")
	require.Equal(t, int64(0), byName.CostSheets.Counts["sent_back"])
	// The id wins over a name.
	require.Equal(t, int64(1), dashboard(t, router, issuer, "?buyerId=2&buyer=acme").CostSheets.Counts["sent_back"])

	acme := dashboard(t, router, issuer, "?buyerId=1")
	require.Equal(t, int64(0), acme.CostSheets.Counts["sent_back"])
	require.Equal(t, int64(1), acme.CostSheets.Counts["approved"])

	w := sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodGet, "/merchant/dashboard/stats?buyerId=2", nil), http.StatusOK)
	var stats merchantdashboard.Stats
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &stats))
	require.Equal(t, int64(1), stats.Styles)

	sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodGet, "/merchant/dashboard?buyerId=abc", nil), http.StatusBadRequest)
	sapDo(t, router, authedRequest(issuer, 1, "Merchandiser", http.MethodGet, "/merchant/dashboard/stats?buyerId=0", nil), http.StatusBadRequest)
}
