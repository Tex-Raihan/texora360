package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/procurementdashboard"
	"backend2/models"
)

// procurementDashboardFixture seeds what the Procurement Dashboard shows,
// across two factories, PCD dates in two text formats and one blank:
//
//	APEX, PCD 2026-11-10 (ISO):    Cotton x2 (pool), Thread (live bid 20-22 Nov),
//	                               Tape (closed bid, completed 5 Nov)
//	HBO,  PCD 15/11/2026:          Button x2 (pool), Zipper (open group),
//	                               Label (scheduled bid 5-8 Jan 2030),
//	                               Hook (closed bid, completed 6 Nov, approved 8 Nov)
//	APEX, no PCD:                  Poly Bag (pool)
func procurementDashboardFixture(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	router, issuer := setupSourcingRouter(t)
	dash := router.Group("")
	dash.Use(authz.AuthMiddleware(issuer))
	dash.GET("/procurement/dashboard", controllers.GetProcurementDashboard)

	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "APEX", "2026-11-10")
	seedSheet(t, 2, models.CostSheetStatusCeoApproved, "HBO", "15/11/2026")
	seedSheet(t, 3, models.CostSheetStatusCeoApproved, "APEX", "")
	seedLine(t, 1, "fabric", "F1-AAAA", "Cotton", 10, 1, true)
	seedLine(t, 1, "fabric", "F1-BBBB", "Cotton", 5, 1, true)
	thread := seedLine(t, 1, "trim", "T1-CCCC", "Thread", 10, 1, true)
	tape := seedLine(t, 1, "trim", "T1-DDDD", "Tape", 10, 1, true)
	seedLine(t, 2, "trim", "T2-AAAA", "Button", 100, 0.1, true)
	seedLine(t, 2, "trim", "T2-BBBB", "Button", 50, 0.1, true)
	zipper := seedLine(t, 2, "trim", "T2-CCCC", "Zipper", 10, 1, true)
	label := seedLine(t, 2, "trim", "T2-DDDD", "Label", 10, 1, true)
	hook := seedLine(t, 2, "trim", "T2-EEEE", "Hook", 10, 1, true)
	seedLine(t, 3, "packing", "P3-AAAA", "Poly Bag", 10, 1, true)

	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", zipper), nil), http.StatusOK)

	at := func(y int, m time.Month, d int) time.Time { return time.Date(y, m, d, 10, 0, 0, 0, time.Local) }
	launch := func(itemID uint) uint {
		body := map[string]any{"source": "uns_pool", "itemIds": []uint{itemID}, "currency": "USD", "biddingDays": 3, "action": "launch"}
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", body), http.StatusCreated)
		return decodeEvent(t, w.Body.Bytes()).ID
	}
	setEvent := func(id uint, status string, start, end time.Time) {
		require.NoError(t, config.DB.Exec(`UPDATE bidding_events SET status = ?, start_at = ?, end_at = ? WHERE id = ?`,
			status, start, end, id).Error)
	}
	setEvent(launch(thread), models.BiddingStatusLive, at(2026, 11, 20), at(2026, 11, 22))
	setEvent(launch(label), models.BiddingStatusScheduled, at(2030, 1, 5), at(2030, 1, 8))
	setEvent(launch(tape), models.BiddingStatusClosed, at(2026, 11, 2), at(2026, 11, 5))
	approvedEvent := launch(hook)
	setEvent(approvedEvent, models.BiddingStatusClosed, at(2026, 11, 3), at(2026, 11, 6))
	require.NoError(t, config.DB.Exec(
		`INSERT INTO bid_quotations (bidding_event_id, code, status, currency, target_price, approved_at, ou_id, version)
		 VALUES (?, 'PQ-0001', ?, 'USD', 0, ?, 1, 1)`,
		approvedEvent, models.BidQuotationStatusApproved, at(2026, 11, 8)).Error)
	return router, issuer
}

func dashboardOf(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, query string) procurementdashboard.Dashboard {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, "/procurement/dashboard"+query, nil), http.StatusOK)
	var d procurementdashboard.Dashboard
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &d))
	return d
}

func TestProcurementDashboard_FactoryDateAndSearchFilters(t *testing.T) {
	router, issuer := procurementDashboardFixture(t)

	all := dashboardOf(t, router, issuer, "")
	require.EqualValues(t, 5, all.Stats.TotalOpenUSN, "the USN Pool: Cotton x2, Button x2, Poly Bag")
	require.EqualValues(t, 1, all.Stats.DueForBidding, "Zipper's open group")
	require.EqualValues(t, 1, all.Stats.Accumulating, "Zipper")
	require.EqualValues(t, 1, all.Stats.ActiveBids)
	require.Len(t, all.UpcomingReleases, 1)
	require.Len(t, all.ConsolidationOpportunities, 2, "Cotton x2 and Button x2")
	allDates := []string{"2026-11-05", "2026-11-06", "2026-11-08", "2026-11-10", "2026-11-15",
		"2026-11-20", "2026-11-22", "2030-01-05", "2030-01-08"}
	require.Equal(t, allDates, all.DateOptions.Dates)
	require.True(t, all.DateOptions.HasBlanks, "Poly Bag has no PCD")

	// Factory narrows every part, the date list included.
	apex := dashboardOf(t, router, issuer, "?factory=APEX")
	require.EqualValues(t, 3, apex.Stats.TotalOpenUSN)
	require.Zero(t, apex.Stats.DueForBidding)
	require.Zero(t, apex.Stats.Accumulating)
	require.EqualValues(t, 1, apex.Stats.ActiveBids)
	require.Empty(t, apex.UpcomingReleases)
	require.Len(t, apex.ConsolidationOpportunities, 1)
	require.Equal(t, "Cotton", apex.ConsolidationOpportunities[0].ItemName)
	require.Equal(t, []string{"2026-11-05", "2026-11-10", "2026-11-20", "2026-11-22"}, apex.DateOptions.Dates)
	require.True(t, apex.DateOptions.HasBlanks)
	hbo := dashboardOf(t, router, issuer, "?factory=HBO")
	require.EqualValues(t, 2, hbo.Stats.TotalOpenUSN)
	require.EqualValues(t, 1, hbo.Stats.DueForBidding)
	require.EqualValues(t, 1, hbo.Stats.Accumulating)
	require.Zero(t, hbo.Stats.ActiveBids)
	require.Len(t, hbo.UpcomingReleases, 1)
	require.Equal(t, []string{"2026-11-06", "2026-11-08", "2026-11-15", "2030-01-05", "2030-01-08"}, hbo.DateOptions.Dates)
	require.False(t, hbo.DateOptions.HasBlanks)

	// Dates narrow every part, but not the list of dates to choose from.
	pcd := dashboardOf(t, router, issuer, "?dates=2026-11-10")
	require.EqualValues(t, 2, pcd.Stats.TotalOpenUSN, "Cotton x2 (Thread is out to bid)")
	require.Zero(t, pcd.Stats.DueForBidding)
	require.Zero(t, pcd.Stats.ActiveBids, "the live bid runs 20-22 Nov")
	require.Empty(t, pcd.UpcomingReleases)
	require.Len(t, pcd.ConsolidationOpportunities, 1)
	require.Equal(t, allDates, pcd.DateOptions.Dates)
	require.EqualValues(t, 1, dashboardOf(t, router, issuer, "?dates=blank").Stats.TotalOpenUSN)
	nov15 := dashboardOf(t, router, issuer, "?dates=2026-11-15")
	require.EqualValues(t, 2, nov15.Stats.TotalOpenUSN, "Button x2")
	require.EqualValues(t, 1, nov15.Stats.DueForBidding)
	require.EqualValues(t, 1, nov15.Stats.Accumulating)
	live := dashboardOf(t, router, issuer, "?dates=2026-11-20~2026-11-21")
	require.EqualValues(t, 1, live.Stats.ActiveBids)
	require.Zero(t, live.Stats.TotalOpenUSN)
	require.Len(t, dashboardOf(t, router, issuer, "?dates=2030-01-05").UpcomingReleases, 1)
	require.Empty(t, dashboardOf(t, router, issuer, "?dates=2030-01-08").UpcomingReleases, "a release is dated by its start")

	// Search narrows the releases and the opportunities, not the counts.
	button := dashboardOf(t, router, issuer, "?search=button")
	require.EqualValues(t, 5, button.Stats.TotalOpenUSN)
	require.Empty(t, button.UpcomingReleases)
	require.Len(t, button.ConsolidationOpportunities, 1)
	require.Equal(t, "Button", button.ConsolidationOpportunities[0].ItemName)
	require.Len(t, dashboardOf(t, router, issuer, "?search=label").UpcomingReleases, 1)

	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet, "/procurement/dashboard?dates=10/11/2026", nil), http.StatusBadRequest)
}

// The cards and the timeline follow the client's definitions: Total Open USN
// is the USN Pool, Due for Bidding the open groups, Accumulating their USNs,
// Critical the overdue ones of both; lines on a bid of any status are left
// to the bid cards.
func TestProcurementDashboard_CardsMatchPoolAndGroups(t *testing.T) {
	router, issuer := procurementDashboardFixture(t)
	groups := func(query string) int64 {
		w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/item-groups"+query, nil), http.StatusOK)
		var p groupPage
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &p))
		return p.TotalCount
	}
	for _, q := range []string{"", "?factory=APEX", "?factory=HBO", "?dates=2026-11-10", "?dates=2026-11-15", "?dates=blank", "?factory=HBO&dates=2026-11-10"} {
		d := dashboardOf(t, router, issuer, q)
		require.Equal(t, poolPage(t, router, issuer, q).TotalCount, d.Stats.TotalOpenUSN, "Total Open USN is the USN Pool (%q)", q)
		require.Equal(t, groups(q), d.Stats.DueForBidding, "Due for Bidding is the Item Groups tab (%q)", q)
	}

	// PCD 10 and 15 Nov 2026 have passed; Poly Bag has none.
	d := dashboardOf(t, router, issuer, "")
	byCategory := map[string]procurementdashboard.CategoryTimeline{}
	for _, c := range d.Timeline {
		byCategory[c.Category] = c
	}
	require.Equal(t, procurementdashboard.CategoryTimeline{Category: "fabric", Label: "Fabric",
		TotalUSN: 2, Critical: 2}, byCategory["fabric"])
	require.Equal(t, procurementdashboard.CategoryTimeline{Category: "trim", Label: "Stitching Trims",
		TotalUSN: 2, Due: 1, Critical: 3, CriticalDue: 1}, byCategory["trim"],
		"Button x2 ungrouped, Zipper grouped; Thread, Label, Tape and Hook are on bids")
	require.Equal(t, procurementdashboard.CategoryTimeline{Category: "packing", Label: "Packing Trims",
		TotalUSN: 1}, byCategory["packing"])
	require.EqualValues(t, 5, d.Stats.Critical)
}

// Row five's own search box (tabSearch) narrows each tab on top of the
// topbar search (search): both must match. It also finds what the tables
// show beyond the old search: a line's Source Type and nominated supplier,
// a nominated group's supplier, and the Awarded list's Approve By.
func TestProcurementDashboard_TabSearchNarrowsTheTabs(t *testing.T) {
	router, issuer := procurementDashboardFixture(t)
	exec := func(sql string, args ...any) { require.NoError(t, config.DB.Exec(sql, args...).Error) }
	exec(`UPDATE items SET source = 'Nominated', develop_supplier = 'YKK Zippers' WHERE usn = 'F1-AAAA'`)
	exec(`UPDATE items SET source = 'Nominated', extra = '{"developSupplier":"Coats Mill"}' WHERE usn = 'F1-BBBB'`)
	exec(`UPDATE items SET source = 'TBA' WHERE usn = 'P3-AAAA'`)
	exec(`UPDATE items SET source = 'Nominated', develop_supplier = 'Thread Works' WHERE usn = 'T1-CCCC'`)
	exec(`UPDATE bid_quotations SET ceo_by_name = 'Rahim Chowdhury' WHERE code = 'PQ-0001'`)

	// USN Pool.
	usns := func(query string) []string {
		out := []string{}
		for _, l := range poolPage(t, router, issuer, query).Items {
			out = append(out, l.Usn)
		}
		return out
	}
	require.ElementsMatch(t, []string{"F1-AAAA", "F1-BBBB", "P3-AAAA"}, usns("?search=apex"))
	require.ElementsMatch(t, []string{"F1-AAAA", "F1-BBBB"}, usns("?search=apex&tabSearch=cotton"))
	require.ElementsMatch(t, []string{"F1-AAAA", "F1-BBBB"}, usns("?tabSearch=cotton"), "on its own, like search")
	require.Empty(t, usns("?search=apex&tabSearch=button"), "both must match")
	require.Equal(t, []string{"F1-AAAA"}, usns("?tabSearch=ykk"), "nominated supplier (column)")
	require.Equal(t, []string{"F1-BBBB"}, usns("?tabSearch=coats"), "nominated supplier (extra)")
	require.Equal(t, []string{"P3-AAAA"}, usns("?tabSearch=tba"), "source")

	// Item's Groups: Zipper's open group (HBO).
	groups := func(query string) int64 {
		w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/item-groups"+query, nil), http.StatusOK)
		var p groupPage
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &p))
		return p.TotalCount
	}
	require.EqualValues(t, 1, groups("?search=hbo&tabSearch=zipper"))
	require.Zero(t, groups("?search=hbo&tabSearch=cotton"))
	require.EqualValues(t, 1, groups("?tabSearch=zipper"))

	// Active Bids: Thread's live bid (APEX).
	liveBids := func(query string) int64 {
		w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/bidding-events?status="+models.BiddingStatusLive+query, nil), http.StatusOK)
		var p struct {
			TotalCount int64 `json:"totalCount"`
		}
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &p))
		return p.TotalCount
	}
	require.EqualValues(t, 1, liveBids("&search=apex&tabSearch=thread"))
	require.Zero(t, liveBids("&search=apex&tabSearch=hbo"))
	require.EqualValues(t, 1, liveBids("&tabSearch=thread%20works"), "its line's nominated supplier")

	// Pending Approvals (Tape, APEX) and Awarded (Hook, HBO).
	pending := func(query string) int64 {
		return quotationList(t, router, issuer, "/bid-quotations/complete"+query).TotalCount
	}
	awarded := func(query string) int64 {
		return quotationList(t, router, issuer, "/bid-quotations/approved"+query).TotalCount
	}
	require.EqualValues(t, 1, pending("?search=apex&tabSearch=tape"))
	require.Zero(t, pending("?search=tape&tabSearch=hook"))
	require.EqualValues(t, 1, awarded("?search=hbo&tabSearch=hook"))
	require.Zero(t, awarded("?search=hbo&tabSearch=apex"))
	require.EqualValues(t, 1, awarded("?tabSearch=rahim"), "Approve By")

	// The dashboard read (cards, releases, consolidation) ignores it.
	require.Equal(t, dashboardOf(t, router, issuer, ""), dashboardOf(t, router, issuer, "?tabSearch=nothing-matches-this"))
}

// A Consolidation Opportunities row names the open group its USNs would
// join, when there is one: its "View Group" opens that group.
func TestProcurementDashboard_OpportunityCarriesItsOpenGroup(t *testing.T) {
	router, issuer := procurementDashboardFixture(t)
	button := func(d procurementdashboard.Dashboard) procurementdashboard.ConsolidationOpportunity {
		for _, o := range d.ConsolidationOpportunities {
			if o.ItemName == "Button" {
				return o
			}
		}
		t.Fatal("no Button opportunity")
		return procurementdashboard.ConsolidationOpportunity{}
	}

	// Button x2 in the pool, no Button group yet.
	o := button(dashboardOf(t, router, issuer, ""))
	require.EqualValues(t, 2, o.USNCount)
	require.EqualValues(t, 2, o.PoolCount)
	require.Zero(t, o.GroupedCount)
	require.Zero(t, o.GroupID)
	require.Empty(t, o.GroupCode)
	require.Zero(t, o.GroupCount)
	require.InDelta(t, 150, o.TotalQty, 1e-9)

	// A third Button USN starts the Button group: the row still counts the
	// pair in the pool (USN, QTY), notes the grouped one, and names the group.
	third := seedLine(t, 2, "trim", "T2-FFFF", "Button", 10, 0.1, true)
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", third), nil), http.StatusOK)
	var added groupedResultJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &added))
	require.True(t, added.Created)

	o = button(dashboardOf(t, router, issuer, ""))
	require.EqualValues(t, 2, o.USNCount, "pool USNs only")
	require.EqualValues(t, 2, o.PoolCount)
	require.EqualValues(t, 1, o.GroupedCount)
	require.InDelta(t, 150, o.TotalQty, 1e-9, "pool quantity only")
	require.Equal(t, added.Group.ID, o.GroupID)
	require.NotEmpty(t, o.GroupCode)
	require.EqualValues(t, 1, o.GroupCount)

	// Zipper sits alone in its open group, with none left in the pool: not
	// listed.
	for _, o := range dashboardOf(t, router, issuer, "").ConsolidationOpportunities {
		require.NotEqual(t, "Zipper", o.ItemName)
	}
}

// The Group Item Summary counts USNs by item, whatever their source: two
// USNs nominated with no supplier (each "single nominated") are one row,
// and a lone pool USN beside a grouped one of its item is a row too.
func TestProcurementDashboard_SummaryCountsUSNsByItem(t *testing.T) {
	router, issuer := procurementDashboardFixture(t)
	row := func(name string) *procurementdashboard.ConsolidationOpportunity {
		for _, o := range dashboardOf(t, router, issuer, "").ConsolidationOpportunities {
			if strings.EqualFold(o.ItemName, name) {
				return &o
			}
		}
		return nil
	}

	// The WASH case: nominated, no supplier, so never groupable by key.
	seedSourcedLine(t, 1, "M1-WASH1", "WASH", "Nominated", "", false)
	seedSourcedLine(t, 2, "M2-WASH2", " wash ", "Nominated", "", false)
	wash := row("wash")
	require.NotNil(t, wash, "two single nominated USNs of one item are listed")
	require.EqualValues(t, 2, wash.PoolCount)
	require.Zero(t, wash.GroupedCount)
	require.Empty(t, wash.Supplier)

	// Silk: one in the pool alone is not listed; beside a grouped Silk
	// (a non-nominated group of the item) it is, naming that group.
	seedSourcedLine(t, 1, "F1-SILK1", "Silk", "Nominated", "Mill X", false)
	require.Nil(t, row("silk"))
	silk2 := seedSourcedLine(t, 2, "F2-SILK2", "Silk", "TBA", "", false)
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, fmt.Sprintf("/uns-pool/%d/add-to-group", silk2), nil), http.StatusOK)
	var added groupedResultJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &added))
	silk := row("silk")
	require.NotNil(t, silk)
	require.EqualValues(t, 1, silk.PoolCount)
	require.EqualValues(t, 1, silk.GroupedCount)
	require.EqualValues(t, 1, silk.USNCount, "pool USNs only")
	require.Equal(t, added.Group.ID, silk.GroupID)
}

func TestProcurementDashboard_TabsFilterByFactoryAndDate(t *testing.T) {
	router, issuer := procurementDashboardFixture(t)
	usns := func(query string) []string {
		var out []string
		for _, l := range poolPage(t, router, issuer, query).Items {
			out = append(out, l.Usn)
		}
		return out
	}

	// USN Pool: by PCD, read from either text format; blank for none.
	require.ElementsMatch(t, []string{"F1-AAAA", "F1-BBBB"}, usns("?dates=2026-11-10"))
	require.ElementsMatch(t, []string{"T2-AAAA", "T2-BBBB"}, usns("?dates=2026-11-15"))
	require.ElementsMatch(t, []string{"P3-AAAA"}, usns("?dates=blank"))
	require.ElementsMatch(t, []string{"F1-AAAA", "F1-BBBB", "P3-AAAA"}, usns("?dates=2026-11-10,blank"))
	require.ElementsMatch(t, []string{"F1-AAAA", "F1-BBBB"}, usns("?dates=2026-11-10,blank&factory=APEX&search=cotton"))
	require.Empty(t, usns("?dates=2026-11-11"))
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/uns-pool?dates=soon", nil), http.StatusBadRequest)

	// Item's Groups: a group holding a line on a selected PCD date.
	groups := func(query string) int64 {
		w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/item-groups"+query, nil), http.StatusOK)
		var p groupPage
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &p))
		return p.TotalCount
	}
	require.EqualValues(t, 1, groups("?dates=2026-11-15"))
	require.Zero(t, groups("?dates=2026-11-10"))
	require.EqualValues(t, 1, groups("?dates=2026-11-15&factory=HBO"))
	require.Zero(t, groups("?dates=2026-11-15&factory=APEX"))

	// Active Bids: factory, and a start or end on a selected day.
	liveBids := func(query string) int64 {
		w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/bidding-events?status="+models.BiddingStatusLive+query, nil), http.StatusOK)
		var p struct {
			TotalCount int64 `json:"totalCount"`
		}
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &p))
		return p.TotalCount
	}
	require.EqualValues(t, 1, liveBids("&factory=APEX"))
	require.Zero(t, liveBids("&factory=HBO"))
	require.EqualValues(t, 1, liveBids("&dates=2026-11-22"))
	require.EqualValues(t, 1, liveBids("&dates=2026-11-20"))
	require.Zero(t, liveBids("&dates=2026-11-21"))

	// Pending Approvals: completion day. Awarded: completion or approval day.
	pending := func(query string) int64 {
		return quotationList(t, router, issuer, "/bid-quotations/complete"+query).TotalCount
	}
	awarded := func(query string) int64 {
		return quotationList(t, router, issuer, "/bid-quotations/approved"+query).TotalCount
	}
	require.EqualValues(t, 1, pending(""))
	require.EqualValues(t, 1, pending("?factory=APEX"))
	require.Zero(t, pending("?factory=HBO"))
	require.EqualValues(t, 1, pending("?dates=2026-11-05"))
	require.Zero(t, pending("?dates=2026-11-06"))
	require.EqualValues(t, 1, awarded("?factory=HBO"))
	require.Zero(t, awarded("?factory=APEX"))
	require.EqualValues(t, 1, awarded("?dates=2026-11-06"))
	require.EqualValues(t, 1, awarded("?dates=2026-11-08"))
	require.Zero(t, awarded("?dates=2026-11-07"))
}
