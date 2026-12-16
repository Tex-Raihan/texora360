package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
	"sort"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"github.com/xuri/excelize/v2"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/listquery"
	"backend2/internal/sourcing"
	"backend2/models"
)

func serverList[T any](t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, path string, params url.Values) listquery.Page[T] {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"?"+params.Encode(), nil), http.StatusOK)
	var page listquery.Page[T]
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	return page
}

func serverValues(t *testing.T, router *gin.Engine, issuer *authn.TokenIssuer, path string, params url.Values) listquery.Values {
	t.Helper()
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, path+"/values?"+params.Encode(), nil), http.StatusOK)
	var vals listquery.Values
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &vals))
	return vals
}

func seedPoolForLists(t *testing.T) (lines []uint) {
	t.Helper()
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "2026-01-05")
	seedSheet(t, 2, models.CostSheetStatusCeoApproved, "Factory 2", "05/02/2026")
	lines = append(lines,
		seedLine(t, 1, "fabric", "F1-AAAA", "Poplin", 1031, 2, true),
		seedLine(t, 1, "trim", "T1-BBBB", "Button", 12, 0.1, true),
		seedLine(t, 2, "fabric", "F2-CCCC", "Twill", 1200, 3, true),
		seedLine(t, 2, "trim", "T2-DDDD", "Zipper", 130, 1, true),
	)
	return lines
}

func usns(p listquery.Page[sourcing.Line]) []string {
	out := []string{}
	for _, l := range p.Items {
		out = append(out, l.Usn)
	}
	return out
}

func TestServerLists_CostSheetsFilterByPhase(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")

	type row struct {
		ID     uint  `json:"id"`
		Phases []int `json:"phases"`
	}
	page := serverList[row](t, router, issuer, "/cost-sheets/filtered", url.Values{
		"scope": {"all"},
		"phase": {"1"},
	})
	require.Len(t, page.Items, 1)
	assert.Equal(t, []int{1}, page.Items[0].Phases)
	assert.EqualValues(t, 1, page.TotalCount)
	assert.EqualValues(t, 1, page.UnfilteredCount)

	page = serverList[row](t, router, issuer, "/cost-sheets/filtered", url.Values{
		"scope": {"all"},
		"phase": {"2"},
	})
	assert.Empty(t, page.Items)
	assert.EqualValues(t, 0, page.TotalCount)
	// The phase is the tab (scope), not a filter: an empty tab is not
	// "filtered from" the other tabs' rows.
	assert.EqualValues(t, 0, page.UnfilteredCount)
	assert.False(t, page.Filtered)

	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
		"/cost-sheets/filtered?scope=all&phase=5", nil), http.StatusBadRequest)
}

func TestServerLists_CostSheetDateRangeFiltersTheCEOQueue(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoReview, "Factory 1", "")
	seedSheet(t, 2, models.CostSheetStatusCeoReview, "Factory 1", "")
	require.NoError(t, config.DB.Exec(
		"UPDATE cost_sheets SET ceo_submitted_at = ? WHERE id = ?",
		"2026-03-10T12:00:00Z", 1,
	).Error)
	require.NoError(t, config.DB.Exec(
		"UPDATE cost_sheets SET ceo_submitted_at = ? WHERE id = ?",
		"2026-03-11T12:00:00Z", 2,
	).Error)

	type row struct {
		ID uint `json:"id"`
	}
	page := serverList[row](t, router, issuer, "/cost-sheets/filtered", url.Values{
		"scope":       {"all"},
		"reviewQueue": {"true"},
		"dateFrom":    {"2026-03-10"},
		"dateTo":      {"2026-03-10"},
	})
	require.Len(t, page.Items, 1)
	assert.EqualValues(t, 1, page.Items[0].ID)
	assert.EqualValues(t, 1, page.TotalCount)
	assert.EqualValues(t, 2, page.UnfilteredCount)
	assert.True(t, page.Filtered)

	// Without a date range the CEO queue is not "filtered" at all, and its
	// count is the queue's, not every cost sheet's.
	seedSheet(t, 3, models.CostSheetStatusDraft, "Factory 1", "")
	page = serverList[row](t, router, issuer, "/cost-sheets/filtered", url.Values{
		"scope":       {"all"},
		"reviewQueue": {"true"},
	})
	assert.False(t, page.Filtered)
	assert.Equal(t, page.TotalCount, page.UnfilteredCount)

	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
		"/cost-sheets/filtered?scope=all&reviewQueue=true&dateFrom=2026-03-12&dateTo=2026-03-10", nil),
		http.StatusBadRequest)
}

func TestServerLists_PoolMatchesTheExistingEndpointAndFilters(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedPoolForLists(t)

	old := poolPage(t, router, issuer, "?pageSize=100")
	all := serverList[sourcing.Line](t, router, issuer, "/uns-pool/list", url.Values{"pageSize": {"100"}})
	oldUsns := []string{}
	for _, l := range old.Items {
		oldUsns = append(oldUsns, l.Usn)
	}
	newUsns := usns(all)
	sort.Strings(oldUsns)
	sort.Strings(newUsns)
	assert.Equal(t, oldUsns, newUsns, "same rows as GET /uns-pool")
	assert.False(t, all.Filtered)

	// Category AND qty, sorted by qty as numbers.
	p := serverList[sourcing.Line](t, router, issuer, "/uns-pool/list", url.Values{
		"filters": {`[{"col":"category","values":["Fabric"]},{"col":"qty","op":"gt","value":1000}]`},
		"sort":    {"qty"},
	})
	assert.Equal(t, []string{"F1-AAAA", "F2-CCCC"}, usns(p))
	assert.EqualValues(t, 2, p.TotalCount)
	assert.EqualValues(t, 4, p.UnfilteredCount)

	// The page's factory filter combines, and "filtered from" still counts
	// the whole pool.
	p = serverList[sourcing.Line](t, router, issuer, "/uns-pool/list", url.Values{"factory": {"Factory 2"}, "sort": {"qty"}, "order": {"desc"}})
	assert.Equal(t, []string{"F2-CCCC", "T2-DDDD"}, usns(p))
	assert.EqualValues(t, 4, p.UnfilteredCount)
	assert.True(t, p.Filtered)

	// Value lists cascade, with counts; PCD dates stored as text in either
	// layout come back as days.
	vals := serverValues(t, router, issuer, "/uns-pool/list", url.Values{
		"column": {"itemName"}, "filters": {`[{"col":"category","values":["Stitching Trims"]}]`},
	})
	got := []string{}
	for _, v := range vals.Values {
		got = append(got, fmt.Sprintf("%s (%d)", v.Value, v.Count))
	}
	assert.Equal(t, []string{"Button (1)", "Zipper (1)"}, got)
	vals = serverValues(t, router, issuer, "/uns-pool/list", url.Values{"column": {"pcdDate"}})
	assert.Equal(t, []listquery.ValueCount{{Value: "2026-01-05", Count: 2}, {Value: "2026-02-05", Count: 2}}, vals.Values)

	// Export: the filtered rows exactly.
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
		"/uns-pool/list/export?"+url.Values{"columns": {"usn,qty"}, "sort": {"qty"},
			"filters": {`[{"col":"factory","values":["Factory 1"]}]`}}.Encode(), nil), http.StatusOK)
	f, err := excelize.OpenReader(w.Body)
	require.NoError(t, err)
	rows, err := f.GetRows("USN Pool")
	require.NoError(t, err)
	assert.Equal(t, [][]string{{"USN", "Qty"}, {"T1-BBBB", "12"}, {"F1-AAAA", "1031"}}, rows)
}

func TestServerLists_ItemGroupFiltersNestedLines(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "2026-01-05")
	first := seedLine(t, 1, "fabric", "F1-AAAA", "Poplin", 100, 2, true)
	second := seedLine(t, 1, "fabric", "F1-ABBB", "Poplin", 300, 3, true)

	for _, id := range []uint{first, second} {
		sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost,
			fmt.Sprintf("/uns-pool/%d/add-to-group", id), nil), http.StatusOK)
	}

	type groupRow struct {
		Items []sourcing.Line `json:"items"`
	}
	page := serverList[groupRow](t, router, issuer, "/item-groups/list", url.Values{
		"filters": {`[{"col":"usn","values":["F1-ABBB"]}]`},
	})
	require.Len(t, page.Items, 1)
	require.Len(t, page.Items[0].Items, 2)
	assert.EqualValues(t, 1, page.TotalCount)
	assert.EqualValues(t, 1, page.UnfilteredCount)

	values := serverValues(t, router, issuer, "/item-groups/list", url.Values{
		"column":  {"usn"},
		"filters": {`[{"col":"csNumber","values":["G26-1"]}]`},
	})
	assert.Equal(t, []listquery.ValueCount{
		{Value: "F1-AAAA", Count: 1},
		{Value: "F1-ABBB", Count: 1},
	}, values.Values)

	page = serverList[groupRow](t, router, issuer, "/item-groups/list", url.Values{
		"search": {"F1-ABBB"},
	})
	assert.Len(t, page.Items, 1, "top-level search covers each group's item lines")
}

func TestServerLists_BidListsMatchTheExistingEndpoints(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	lines := seedPoolForLists(t)
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive)

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{lines[0]}, "currency": "USD", "biddingDays": 3, "action": "draft"}
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	_, closedID := launchAndClose(t, router, issuer, []uint{lines[1], lines[2]},
		map[string]any{"itemId": lines[1], "supplierId": 1, "offerPrice": 0.09})

	type event struct {
		ID        uint    `json:"id"`
		Status    string  `json:"status"`
		LineCount int     `json:"lineCount"`
		Total     float64 `json:"totalValue"`
	}
	drafts := serverList[event](t, router, issuer, "/bidding-events/list", url.Values{"status": {models.BiddingStatusDraft}})
	require.Len(t, drafts.Items, 1)
	assert.Equal(t, 1, drafts.Items[0].LineCount)

	// Columns worked out in Go (line count, totals) filter like any other.
	p := serverList[event](t, router, issuer, "/bidding-events/list", url.Values{
		"filters": {`[{"col":"lineCount","op":"gte","value":2}]`},
	})
	require.Len(t, p.Items, 1)
	assert.Equal(t, closedID, p.Items[0].ID)
	assert.EqualValues(t, 2, p.UnfilteredCount)

	complete := quotationList(t, router, issuer, "/bid-quotations/complete")
	newComplete := serverList[sourcing.QuotationRow](t, router, issuer, "/bid-quotations/complete/list", nil)
	require.EqualValues(t, complete.TotalCount, newComplete.TotalCount)
	require.Equal(t, complete.Items[0].EventID, newComplete.Items[0].EventID)

	// Price Approvals: each bid with its lowest bidder, worked out on the
	// server, filterable like any column.
	type priceRow struct {
		EventID      uint    `json:"eventId"`
		LowestBidder string  `json:"lowestBidder"`
		LowestPrice  float64 `json:"lowestBidPrice"`
	}
	prices := serverList[priceRow](t, router, issuer, "/bid-quotations/price-approvals/list", url.Values{
		"filters": {`[{"col":"lowestBidder","values":["Etasia"]}]`},
	})
	require.Len(t, prices.Items, 1)
	assert.Equal(t, closedID, prices.Items[0].EventID)
	assert.Equal(t, "Etasia", prices.Items[0].LowestBidder)

	awarded := awardedList(t, router, issuer, "/awarded-bids")
	newAwarded := serverList[sourcing.AwardedRow](t, router, issuer, "/awarded-bids/list", nil)
	assert.EqualValues(t, awarded.TotalCount, newAwarded.TotalCount)
}

func TestPortalAwardListsUseTheSignedInSuppliersAllocations(t *testing.T) {
	router, _, _, event, asSupplier := portalBidSetup(t)
	approvedAt := time.Date(2026, 8, 2, 10, 0, 0, 0, time.UTC)
	quotation := models.BidQuotation{
		BiddingEventID: event.ID,
		Code:           "PQ-0001",
		Status:         models.BidQuotationStatusApproved,
		Currency:       "USD",
		ApprovedAt:     &approvedAt,
	}
	require.NoError(t, config.DB.Create(&quotation).Error)
	var item models.Item
	require.NoError(t, config.DB.Where("usn = ?", "F1-AAAA").First(&item).Error)
	for _, allocation := range []models.BidQuotationAward{
		{BidQuotationID: quotation.ID, ItemID: item.ID, SupplierID: 1, SupplierName: "Etasia", Qty: 6, ApprovedPrice: 1.5, Value: 9},
		{BidQuotationID: quotation.ID, ItemID: item.ID, SupplierID: 2, SupplierName: "Tropical", Qty: 4, ApprovedPrice: 1.8, Value: 7.2},
	} {
		require.NoError(t, config.DB.Create(&allocation).Error)
	}

	type row struct {
		AwardID     uint    `json:"awardId"`
		BookingID   string  `json:"bookingId"`
		QuotationID string  `json:"quotationId"`
		BidID       string  `json:"bidId"`
		Quantity    float64 `json:"quantity"`
		UnitPrice   float64 `json:"unitPrice"`
		Status      string  `json:"status"`
	}
	readPage := func(user uint, path string) listquery.Page[row] {
		t.Helper()
		w := sapDo(t, router, asSupplier(user, http.MethodGet, path, nil), http.StatusOK)
		var page listquery.Page[row]
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
		return page
	}

	approved := readPage(etasiaUser, "/supplier-portal/approved-prices/list")
	require.Len(t, approved.Items, 1)
	assert.Equal(t, "PQ-0001", approved.Items[0].QuotationID)
	assert.Equal(t, "Booked", approved.Items[0].Status)
	assert.EqualValues(t, 6, approved.Items[0].Quantity)
	assert.EqualValues(t, 1.5, approved.Items[0].UnitPrice)

	bookings := readPage(etasiaUser, "/supplier-portal/bookings/list")
	require.Len(t, bookings.Items, 1)
	assert.Equal(t, fmt.Sprintf("BKN-%d", approved.Items[0].AwardID), bookings.Items[0].BookingID)
	assert.Equal(t, event.Code, bookings.Items[0].BidID)

	otherSupplier := readPage(tropicalUser, "/supplier-portal/approved-prices/list")
	require.Len(t, otherSupplier.Items, 1)
	assert.NotEqual(t, approved.Items[0].AwardID, otherSupplier.Items[0].AwardID)

	valuesRequest := "/supplier-portal/approved-prices/list/values?" +
		url.Values{"column": {"quotationId"}}.Encode()
	valuesResponse := sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, valuesRequest, nil), http.StatusOK)
	var values listquery.Values
	require.NoError(t, json.Unmarshal(valuesResponse.Body.Bytes(), &values))
	assert.Equal(t, []listquery.ValueCount{{Value: "PQ-0001", Count: 1}}, values.Values)
}

func TestServerLists_ApprovedItemsListsTheApprovedSheetsLines(t *testing.T) {
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	seedSheet(t, 2, models.CostSheetStatusCeoReview, "Factory 1", "")
	seedLine(t, 1, "fabric", "F1-AAAA", "Poplin", 1031, 2, true)
	seedLine(t, 1, "trim", "T1-BBBB", "Button", 12, 0.1, true)
	seedLine(t, 1, "trim", "T1-HIDE", "Hidden", 1, 1, false)
	seedLine(t, 2, "fabric", "F2-CCCC", "Twill", 1200, 3, true)

	type row struct {
		Usn       string  `json:"usn"`
		Category  string  `json:"category"`
		Status    string  `json:"status"`
		CostPrice float64 `json:"costPrice"`
	}
	path := "/cost-sheets/approved-items/list"
	page := serverList[row](t, router, issuer, path, url.Values{"scope": {"all"}})
	// Only the approved sheet's visible lines; nothing filtered.
	require.Len(t, page.Items, 2)
	assert.EqualValues(t, 2, page.TotalCount)
	assert.False(t, page.Filtered)
	assert.Equal(t, "Waiting for bidding", page.Items[0].Status)

	// The Fabric button narrows it, "filtered from" the whole list.
	page = serverList[row](t, router, issuer, path, url.Values{"scope": {"all"}, "category": {"Fabric"}})
	require.Len(t, page.Items, 1)
	assert.Equal(t, "F1-AAAA", page.Items[0].Usn)
	assert.Equal(t, "Fabric", page.Items[0].Category)
	assert.EqualValues(t, 2, page.UnfilteredCount)
	assert.True(t, page.Filtered)

	// Cost Price sorts as a number, not as text.
	page = serverList[row](t, router, issuer, path, url.Values{"scope": {"all"}, "sort": {"costPrice"}})
	require.Len(t, page.Items, 2)
	assert.Equal(t, 0.1, page.Items[0].CostPrice)
	assert.Equal(t, 2.0, page.Items[1].CostPrice)
}

func TestPortalPiListShowsEachBookingsPi(t *testing.T) {
	router, _, _, event, asSupplier := portalBidSetup(t)
	approvedAt := time.Date(2026, 8, 2, 10, 0, 0, 0, time.UTC)
	quotation := models.BidQuotation{
		BiddingEventID: event.ID, Code: "PQ-0001", Status: models.BidQuotationStatusApproved,
		Currency: "USD", ApprovedAt: &approvedAt,
	}
	require.NoError(t, config.DB.Create(&quotation).Error)
	var first models.Item
	require.NoError(t, config.DB.Order("id asc").First(&first).Error)
	seedLine(t, first.CostSheetID, "trim", "T1-PIPI", "Button", 12, 0.1, true)
	var items []models.Item
	require.NoError(t, config.DB.Order("id asc").Limit(2).Find(&items).Error)
	require.Len(t, items, 2)
	for _, item := range items {
		award := models.BidQuotationAward{BidQuotationID: quotation.ID, ItemID: item.ID, SupplierID: 1,
			SupplierName: "Etasia", Qty: 6, ApprovedPrice: 1.5, Value: 9}
		require.NoError(t, config.DB.Create(&award).Error)
	}
	supplierID := uint(1)
	require.NoError(t, config.DB.Create(&models.PI{SupplierID: &supplierID, ItemID: items[0].ID,
		PINumber: "PI-0001", USNValue: items[0].Usn, SupplierName: "Etasia", Status: "approved"}).Error)

	type row struct {
		BookingID string `json:"bookingId"`
		PiNumber  string `json:"piNumber"`
		PiStatus  string `json:"piStatus"`
	}
	read := func(query url.Values) listquery.Page[row] {
		t.Helper()
		w := sapDo(t, router, asSupplier(etasiaUser, http.MethodGet,
			"/supplier-portal/pi-submissions/list?"+query.Encode(), nil), http.StatusOK)
		var page listquery.Page[row]
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
		return page
	}
	page := read(url.Values{})
	require.Len(t, page.Items, 2)
	statuses := map[string]string{}
	for _, r := range page.Items {
		statuses[r.PiStatus] = r.PiNumber
	}
	assert.Equal(t, map[string]string{"Approved": "PI-0001", "Pending PI": ""}, statuses)

	// The Status column filters on the server, "filtered from" the whole list.
	page = read(url.Values{"filters": {`[{"col":"piStatus","values":["Pending PI"]}]`}})
	require.Len(t, page.Items, 1)
	assert.Equal(t, "", page.Items[0].PiNumber)
	assert.EqualValues(t, 2, page.UnfilteredCount)
	assert.True(t, page.Filtered)
}

func TestServerLists_MaterialsBookingAndPiManagementCoverEverySupplier(t *testing.T) {
	router, issuer, _, event, _ := portalBidSetup(t)
	approvedAt := time.Date(2026, 8, 2, 10, 0, 0, 0, time.UTC)
	quotation := models.BidQuotation{
		BiddingEventID: event.ID, Code: "PQ-0001", Status: models.BidQuotationStatusApproved,
		Currency: "USD", ApprovedAt: &approvedAt,
	}
	require.NoError(t, config.DB.Create(&quotation).Error)
	var item models.Item
	require.NoError(t, config.DB.Where("usn = ?", "F1-AAAA").First(&item).Error)
	for _, award := range []models.BidQuotationAward{
		{BidQuotationID: quotation.ID, ItemID: item.ID, SupplierID: 1, SupplierName: "Etasia", Qty: 6, ApprovedPrice: 1.5, Value: 9},
		{BidQuotationID: quotation.ID, ItemID: item.ID, SupplierID: 2, SupplierName: "Tropical", Qty: 4, ApprovedPrice: 1.8, Value: 7.2},
	} {
		require.NoError(t, config.DB.Create(&award).Error)
	}

	type booking struct {
		SupplierName string  `json:"supplierName"`
		Quantity     float64 `json:"quantity"`
	}
	bookings := serverList[booking](t, router, issuer, "/materials-bookings/list", url.Values{"sort": {"quantity"}})
	require.Len(t, bookings.Items, 2)
	assert.Equal(t, "Tropical", bookings.Items[0].SupplierName)
	assert.Equal(t, "Etasia", bookings.Items[1].SupplierName)

	supplierID := uint(1)
	require.NoError(t, config.DB.Create(&models.PI{SupplierID: &supplierID, ItemID: item.ID, PINumber: "PI-0001",
		USNValue: item.Usn, SupplierName: "Etasia", AllPIQty: 6, AllPiValue: 9, Status: "submitted"}).Error)
	type pi struct {
		PiNumber     string  `json:"piNumber"`
		SupplierName string  `json:"supplierName"`
		Usn          string  `json:"usn"`
		ItemName     string  `json:"itemName"`
		Value        float64 `json:"value"`
		Status       string  `json:"status"`
	}
	pis := serverList[pi](t, router, issuer, "/pis/list", url.Values{
		"filters": {`[{"col":"supplierName","values":["Etasia"]}]`},
	})
	require.Len(t, pis.Items, 1)
	assert.Equal(t, pi{PiNumber: "PI-0001", SupplierName: "Etasia", Usn: "F1-AAAA", ItemName: item.ItemName, Value: 9, Status: "submitted"}, pis.Items[0])
}
