package controllers

import (
	"net/http"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/httpx"
	"backend2/internal/platform/listquery"
	"backend2/internal/sourcing"
	"backend2/models"
)

// Server-side, Excel-style filtering for the ERP's list pages
// (internal/platform/listquery's in-memory engine). Each list keeps its
// existing endpoint untouched and gains three more next to it:
//
//	GET <path>          one page, filtered/sorted/searched over every row
//	GET <path>/values   a column's cascading value list with counts
//	GET <path>/export   the filtered rows as .xlsx
//
// The rows come from the same service the existing endpoint uses, so
// business rules live in one place; only paging moves after filtering.
// Column keys are the rows' JSON field names.

// MountServerLists registers every in-memory list on the authenticated
// group (the same group, and so the same gates, as the existing lists).
func MountServerLists(protected gin.IRoutes) {
	listquery.Mount(protected, "/uns-pool/list", poolListSpec, "USN Pool", loadPoolList)
	listquery.Mount(protected, "/item-groups/list", itemGroupListSpec, "Item Groups", loadItemGroupList)
	listquery.Mount(protected, "/bidding-events/list", biddingEventListSpec, "Bids", loadBiddingEventList)
	listquery.Mount(protected, "/bid-quotations/complete/list", quotationListSpec, "Complete Bids",
		quotationListLoader(sourcing.CompleteBids))
	listquery.Mount(protected, "/bid-quotations/approved/list", quotationListSpec, "Approved Quotations",
		quotationListLoader(sourcing.ApprovedQuotations))
	listquery.Mount(protected, "/bid-quotations/price-approvals/list", priceApprovalListSpec, "Price Approvals",
		loadPriceApprovalList)
	listquery.Mount(protected, "/awarded-bids/list", awardedListSpec, "Awarded List", loadAwardedList)
	listquery.Mount(protected, "/cost-sheets/filtered", costSheetListSpec, "Cost Sheets", loadCostSheetList)
	listquery.Mount(protected, "/cost-sheets/approved-items/list", approvedItemListSpec, "Price Approvals",
		loadApprovedItemList)
	listquery.Mount(protected, "/materials-bookings/list", materialsBookingListSpec, "Materials Booking",
		loadMaterialsBookingList)
	listquery.Mount(protected, "/pis/list", piListSpec, "PI Management", loadPiList)
}

// MountPortalServerLists registers the Supplier Portal's bid lists on the
// portal group (the signed-in supplier's own bids only).
func MountPortalServerLists(portal gin.IRoutes) {
	listquery.Mount(portal, "/bids/waiting/list", portalBidListSpec, "Waiting for Bidding",
		portalBidLoader(waitingStatuses, waitingPick))
	listquery.Mount(portal, "/bids/opted-out/list", portalBidListSpec, "Opted Out",
		portalBidLoader(portalVisibleStatuses, optedOutPick))
	listquery.Mount(portal, "/bids/active/list", portalBidListSpec, "Active Bidding",
		portalBidLoader(activeStatuses, activePick))
	listquery.Mount(portal, "/approved-prices/list", portalApprovedPriceListSpec, "Approved Prices",
		loadPortalAwardList)
	listquery.Mount(portal, "/bookings/list", portalBookingListSpec, "Bookings",
		loadPortalAwardList)
	listquery.Mount(portal, "/pi-submissions/list", portalPiListSpec, "PI Submissions",
		loadPortalPiList)
}

// collectPages reads every page of a paged service call.
func collectPages[T any](fetch func(page, pageSize int) ([]T, int64, error)) ([]T, error) {
	const size = 500
	out := []T{}
	for page := 1; ; page++ {
		items, total, err := fetch(page, size)
		if err != nil {
			return nil, err
		}
		out = append(out, items...)
		if len(items) < size || int64(len(out)) >= total {
			return out, nil
		}
	}
}

// pageParam is c's query parameter, or "" when the loader is asked to
// ignore the page's own filter bar.
func pageParam(c *gin.Context, pageFilters bool, name string) string {
	if !pageFilters {
		return ""
	}
	return strings.TrimSpace(c.Query(name))
}

// splitList is a comma-separated parameter's non-empty values.
func splitList(raw string) []string {
	var out []string
	for _, v := range strings.Split(raw, ",") {
		if v = strings.TrimSpace(v); v != "" {
			out = append(out, v)
		}
	}
	return out
}

// pageDates is ?dates= (the page's date filter), nil when ignored.
func pageDates(c *gin.Context, pageFilters bool) (*sourcing.DateSelection, bool) {
	if !pageFilters {
		return nil, true
	}
	return datesQuery(c)
}

func yesNo(b bool, yes, no string) string {
	if b {
		return yes
	}
	return no
}

// ---- USN Pool ------------------------------------------------------------

var poolListSpec = listquery.RowSpec[sourcing.Line]{
	Columns: []listquery.RowColumn[sourcing.Line]{
		{Key: "csNumber", Label: "CS Number", Get: func(l sourcing.Line) any { return l.CsNumber }},
		{Key: "buyer", Label: "Buyer", Get: func(l sourcing.Line) any { return l.Buyer }},
		{Key: "factory", Label: "Factory", Get: func(l sourcing.Line) any { return l.Factory }},
		{Key: "category", Label: "Category", Get: func(l sourcing.Line) any { return sourcing.SectionLabel(l.Category) }},
		{Key: "usn", Label: "USN", Get: func(l sourcing.Line) any { return l.Usn }},
		{Key: "itemName", Label: "Item Name", Get: func(l sourcing.Line) any { return l.ItemName }},
		{Key: "description", Label: "Description", Get: func(l sourcing.Line) any { return l.Description }},
		{Key: "qty", Label: "Qty", Type: listquery.Number, Get: func(l sourcing.Line) any { return l.Qty }},
		{Key: "unit", Label: "Unit", Get: func(l sourcing.Line) any { return l.Unit }},
		{Key: "price", Label: "Price", Type: listquery.Number, Get: func(l sourcing.Line) any { return l.Price }},
		{Key: "totalValue", Label: "Total Value", Type: listquery.Number, Get: func(l sourcing.Line) any { return l.TotalValue }},
		{Key: "pcdDate", Label: "PCD Date", Type: listquery.Date, Get: func(l sourcing.Line) any { return l.PcdDate }},
		{Key: "dueDays", Label: "Due Days", Type: listquery.Number, Get: func(l sourcing.Line) any { return l.DueDays }},
		{Key: "dueSince", Label: "Due Since", Type: listquery.Number, Get: func(l sourcing.Line) any { return l.DueSince }},
		{Key: "source", Label: "Source", Get: func(l sourcing.Line) any { return yesNo(l.Nominated, "Nominated", "Non-Nominated") }},
		{Key: "supplier", Label: "Supplier", Get: func(l sourcing.Line) any { return l.Supplier }},
		{Key: "statusPercent", Label: "Status %", Type: listquery.Number, Get: func(l sourcing.Line) any { return l.StatusPercent }},
		{Key: "verifyStatus", Label: "Verification", Get: func(l sourcing.Line) any { return yesNo(l.Verified || !l.VerifyRequested, "Verified", "Non-Verified") }},
	},
	SearchKeys: []string{"csNumber", "buyer", "factory", "category", "usn", "itemName", "description", "supplier"},
	PageParams: []string{"factory", "category", "dates"},
}

// loadPoolList is every USN Pool line (?ids=, ?removedFromGroup=true fix
// the scope; ?factory=, ?category=, ?dates= are the page's filter bar).
func loadPoolList(c *gin.Context, pageFilters bool) ([]sourcing.Line, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return nil, false
	}
	buyers, ok := partialBuyers(c, claims.UserID)
	if !ok {
		return nil, false
	}
	ids, ok := idsQuery(c)
	if !ok {
		return nil, false
	}
	dates, ok := pageDates(c, pageFilters)
	if !ok {
		return nil, false
	}
	f := sourcing.Filter{
		Factory:          pageParam(c, pageFilters, "factory"),
		Category:         pageParam(c, pageFilters, "category"),
		ItemIDs:          ids,
		Dates:            dates,
		RemovedFromGroup: c.Query("removedFromGroup") == "true",
		Buyers:           buyers,
	}
	lines, err := collectPages(func(page, size int) ([]sourcing.Line, int64, error) {
		return sourcing.Pool(config.DB, f, page, size)
	})
	if err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	return lines, true
}

// ---- Item's Groups -------------------------------------------------------

var itemGroupListSpec = listquery.RowSpec[itemGroupDTO]{
	Columns: []listquery.RowColumn[itemGroupDTO]{
		{Key: "code", Label: "Group Code", Get: func(g itemGroupDTO) any { return g.Code }},
		{Key: "category", Label: "Category", Get: func(g itemGroupDTO) any { return sourcing.SectionLabel(g.Category) }},
		{Key: "itemName", Label: "Item Name", Get: func(g itemGroupDTO) any { return g.ItemName }},
		{Key: "subtitle", Label: "Description", Get: func(g itemGroupDTO) any { return g.Subtitle }},
		{Key: "source", Label: "Source", Get: func(g itemGroupDTO) any { return itemGroupSource(g) }},
		{Key: "supplierName", Label: "Supplier", Get: func(g itemGroupDTO) any { return g.SupplierName }},
		{Key: "lineCount", Label: "USNs", Type: listquery.Number, Get: func(g itemGroupDTO) any { return len(g.Items) }},
		{Key: "grossValue", Label: "Gross Value", Type: listquery.Number, Get: func(g itemGroupDTO) any { return g.GrossValue }},
		{Key: "status", Label: "Status", Get: func(g itemGroupDTO) any { return g.Status }},
		{Key: "createdAt", Label: "Created", Type: listquery.Date, Get: func(g itemGroupDTO) any { return g.CreatedAt }},
		{Key: "csNumber", Label: "CS Number", GetValues: func(g itemGroupDTO) []any {
			return itemGroupValues(g, func(line sourcing.Line) any { return line.CsNumber })
		}},
		{Key: "usn", Label: "USN", GetValues: func(g itemGroupDTO) []any {
			return itemGroupValues(g, func(line sourcing.Line) any { return line.Usn })
		}},
		{Key: "lineItemName", Label: "Line Item Name", GetValues: func(g itemGroupDTO) []any {
			return itemGroupValues(g, func(line sourcing.Line) any { return line.ItemName })
		}},
		{Key: "buyer", Label: "Buyer", GetValues: func(g itemGroupDTO) []any {
			return itemGroupValues(g, func(line sourcing.Line) any { return line.Buyer })
		}},
		{Key: "qty", Label: "Required Qty", Type: listquery.Number, GetValues: func(g itemGroupDTO) []any {
			return itemGroupValues(g, func(line sourcing.Line) any { return line.Qty })
		}},
		{Key: "price", Label: "CS Price/pc", Type: listquery.Number, GetValues: func(g itemGroupDTO) []any {
			return itemGroupValues(g, func(line sourcing.Line) any { return line.Price })
		}},
		{Key: "totalValue", Label: "Total CS Value", Type: listquery.Number, GetValues: func(g itemGroupDTO) []any {
			return itemGroupValues(g, func(line sourcing.Line) any { return line.TotalValue })
		}},
		{Key: "dueDays", Label: "Due Days", Type: listquery.Number, GetValues: func(g itemGroupDTO) []any {
			return itemGroupValues(g, func(line sourcing.Line) any { return line.DueDays })
		}},
	},
	SearchKeys: []string{"code", "category", "itemName", "subtitle", "supplierName", "csNumber", "usn", "lineItemName", "buyer"},
	PageParams: []string{"factory", "dates"},
}

func itemGroupValues(g itemGroupDTO, value func(sourcing.Line) any) []any {
	values := make([]any, len(g.Items))
	for i, line := range g.Items {
		values[i] = value(line)
	}
	return values
}

func itemGroupSource(g itemGroupDTO) string {
	nominated := len(g.Items) > 0
	for _, line := range g.Items {
		if !line.Nominated {
			nominated = false
			break
		}
	}
	return yesNo(nominated, "Nominated (M)", "Non-nominated")
}

// loadItemGroupList is every open group, newest first (?ids= fixes the
// scope; ?factory=, ?dates= are the page's filter bar).
func loadItemGroupList(c *gin.Context, pageFilters bool) ([]itemGroupDTO, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return nil, false
	}
	buyers, ok := partialBuyers(c, claims.UserID)
	if !ok {
		return nil, false
	}
	wantIDs, ok := idsQuery(c)
	if !ok {
		return nil, false
	}
	dates, ok := pageDates(c, pageFilters)
	if !ok {
		return nil, false
	}
	query, err := sourcing.GroupFilter(config.DB, pageParam(c, pageFilters, "factory"), dates)
	if err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	if wantIDs != nil {
		query = query.Where("item_groups.id IN ?", wantIDs)
	}
	if buyers != nil {
		query = sourcing.RestrictGroupsToBuyers(config.DB, query, *buyers)
	}
	var groups []models.ItemGroup
	if err := query.Order("item_groups.id DESC").Find(&groups).Error; err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	ids := make([]uint, len(groups))
	for i, g := range groups {
		ids[i] = g.ID
	}
	byGroup, err := sourcing.GroupLines(config.DB, ids)
	if err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	out := make([]itemGroupDTO, len(groups))
	for i, g := range groups {
		out[i] = toItemGroupDTO(g, byGroup[g.ID])
	}
	return out, true
}

// ---- Bid lists (Draft, Schedule, Active) ---------------------------------

var biddingEventListSpec = listquery.RowSpec[biddingEventDTO]{
	Columns: []listquery.RowColumn[biddingEventDTO]{
		{Key: "code", Label: "Bid ID", Get: func(e biddingEventDTO) any { return e.Code }},
		{Key: "groupLabel", Label: "Group / USN", Get: func(e biddingEventDTO) any { return e.GroupLabel }},
		{Key: "item", Label: "Item", Get: func(e biddingEventDTO) any { return e.Item }},
		{Key: "sourceType", Label: "Source Type", Get: func(e biddingEventDTO) any { return e.SourceType }},
		{Key: "source", Label: "Source", Get: func(e biddingEventDTO) any {
			return yesNo(e.Source == models.BiddingSourceItemGroups, "Item's Groups", "USN Pool")
		}},
		{Key: "type", Label: "Type", Get: func(e biddingEventDTO) any { return bidType(e) }},
		{Key: "totalItemOrName", Label: "Total Item/Name", Get: func(e biddingEventDTO) any { return bidTotalItemOrName(e) }},
		{Key: "status", Label: "Status", Get: func(e biddingEventDTO) any { return e.Status }},
		{Key: "currency", Label: "Currency", Get: func(e biddingEventDTO) any { return e.Currency }},
		{Key: "targetPrice", Label: "Target Price", Type: listquery.Number, Get: func(e biddingEventDTO) any { return e.TargetPrice }},
		{Key: "biddingDays", Label: "Bidding Days", Type: listquery.Number, Get: func(e biddingEventDTO) any { return e.BiddingDays }},
		{Key: "lineCount", Label: "USNs", Type: listquery.Number, Get: func(e biddingEventDTO) any { return e.LineCount }},
		{Key: "groupCount", Label: "Groups", Type: listquery.Number, Get: func(e biddingEventDTO) any { return e.GroupCount }},
		{Key: "totalQty", Label: "Total Qty", Type: listquery.Number, Get: func(e biddingEventDTO) any { return e.TotalQty }},
		{Key: "totalValue", Label: "Total Value", Type: listquery.Number, Get: func(e biddingEventDTO) any { return e.TotalValue }},
		{Key: "offerCount", Label: "Offers", Type: listquery.Number, Get: func(e biddingEventDTO) any { return e.OfferCount }},
		{Key: "inviteCount", Label: "Invited Suppliers", Type: listquery.Number, Get: func(e biddingEventDTO) any { return e.InviteCount }},
		{Key: "startAt", Label: "Start", Type: listquery.Date, Get: func(e biddingEventDTO) any { return e.StartAt }},
		{Key: "endAt", Label: "End", Type: listquery.Date, Get: func(e biddingEventDTO) any { return e.EndAt }},
		{Key: "launchedAt", Label: "Launched", Type: listquery.Date, Get: func(e biddingEventDTO) any { return e.LaunchedAt }},
		{Key: "createdAt", Label: "Created", Type: listquery.Date, Get: func(e biddingEventDTO) any { return e.CreatedAt }},
		{Key: "createdByName", Label: "Created By", Get: func(e biddingEventDTO) any { return e.CreatedByName }},
	},
	SearchKeys: []string{"code", "groupLabel", "item", "sourceType", "createdByName"},
	PageParams: []string{"factory", "dates"},
}

// bidType is the Active Bids List's Type: how many groups, or USNs.
func bidType(e biddingEventDTO) string {
	switch {
	case e.GroupCount > 1:
		return "Multi Group"
	case e.GroupCount == 1:
		return "Single Group"
	case e.LineCount == 1:
		return "Single USN"
	}
	return "Multi USN"
}

// bidTotalItemOrName is the Active Bids List's "Total Item/Name".
func bidTotalItemOrName(e biddingEventDTO) string {
	if e.GroupCount > 1 {
		return strconv.Itoa(e.GroupCount)
	}
	return strconv.Itoa(e.LineCount) + " USN"
}

// loadBiddingEventList is every bid, newest first (?status=a,b fixes the
// list — draft, scheduled, live…; ?factory=, ?dates= are the page's
// filter bar, as on GET /bidding-events).
func loadBiddingEventList(c *gin.Context, pageFilters bool) ([]biddingEventDTO, bool) {
	if _, ok := requireClaims(c); !ok {
		return nil, false
	}
	query := config.DB.Model(&models.BiddingEvent{})
	if raw := strings.TrimSpace(c.Query("status")); raw != "" {
		query = query.Where("status IN ?", strings.Split(raw, ","))
	}
	// ?factory= is one factory name (the dashboard) or several, comma-
	// separated (the Active Bids List's multi-select): bids holding a line
	// of any of them.
	if names := splitList(pageParam(c, pageFilters, "factory")); len(names) == 1 {
		query = sourcing.EventFactory(query, "bidding_events.id", names[0])
	} else if len(names) > 1 {
		query = query.Where(`EXISTS (SELECT 1 FROM bidding_event_items AS fb
			JOIN items AS fi ON fi.id = fb.item_id AND fi.deleted_at IS NULL
			JOIN cost_sheets AS fcs ON fcs.id = fi.cost_sheet_id AND fcs.deleted_at IS NULL
			JOIN orderbook AS fob ON fob.id = fcs.order_book_id
			WHERE fb.bidding_event_id = bidding_events.id AND fb.deleted_at IS NULL AND fob.factory IN ?)`, names)
	}
	dates, ok := pageDates(c, pageFilters)
	if !ok {
		return nil, false
	}
	query = dates.Apply(query, "bidding_events.start_at", "bidding_events.end_at")
	var events []models.BiddingEvent
	if err := query.Order("id DESC").Find(&events).Error; err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	out, err := biddingEventRows(events)
	if err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	return out, true
}

// ---- Complete Bid List / Pending Approvals / Approved Quotations ---------

var quotationListSpec = listquery.RowSpec[sourcing.QuotationRow]{
	Columns: []listquery.RowColumn[sourcing.QuotationRow]{
		{Key: "eventCode", Label: "Bid ID", Get: func(r sourcing.QuotationRow) any { return r.EventCode }},
		{Key: "quotationNo", Label: "Quotation No", Get: func(r sourcing.QuotationRow) any { return r.QuotationNo }},
		{Key: "groupLabel", Label: "Group / USN", Get: func(r sourcing.QuotationRow) any { return r.GroupLabel }},
		{Key: "item", Label: "Item", Get: func(r sourcing.QuotationRow) any { return r.Item }},
		{Key: "category", Label: "Category", Get: func(r sourcing.QuotationRow) any { return r.Category }},
		{Key: "buyer", Label: "Buyer", Get: func(r sourcing.QuotationRow) any { return r.Buyer }},
		{Key: "style", Label: "Style", Get: func(r sourcing.QuotationRow) any { return r.Style }},
		{Key: "source", Label: "Source", Get: func(r sourcing.QuotationRow) any { return r.Source }},
		{Key: "lineCount", Label: "USNs", Type: listquery.Number, Get: func(r sourcing.QuotationRow) any { return r.LineCount }},
		{Key: "bidCompleteDate", Label: "Bid Complete Date", Type: listquery.Date, Get: func(r sourcing.QuotationRow) any { return r.BidCompleteDate }},
		{Key: "dueSince", Label: "Due Since (days)", Type: listquery.Number, Get: func(r sourcing.QuotationRow) any {
			if r.BidCompleteDate == nil {
				return nil
			}
			return max(int(time.Since(*r.BidCompleteDate).Hours()/24), 0)
		}},
		{Key: "eventAttend", Label: "Event Attend", Type: listquery.Number, Get: func(r sourcing.QuotationRow) any { return r.EventAttend }},
		{Key: "inviteCount", Label: "Invited Suppliers", Type: listquery.Number, Get: func(r sourcing.QuotationRow) any { return r.InviteCount }},
		{Key: "launchedByName", Label: "Launched By", Get: func(r sourcing.QuotationRow) any { return r.LaunchedByName }},
		{Key: "statusLabel", Label: "Status", Get: func(r sourcing.QuotationRow) any { return r.StatusLabel }},
		{Key: "currency", Label: "Currency", Get: func(r sourcing.QuotationRow) any { return r.Currency }},
		{Key: "approvedDate", Label: "Approved Date", Type: listquery.Date, Get: func(r sourcing.QuotationRow) any { return r.ApprovedDate }},
		{Key: "csPrice", Label: "CS Price", Type: listquery.Number, Get: func(r sourcing.QuotationRow) any { return r.CsPrice }},
		{Key: "csValue", Label: "CS Value", Type: listquery.Number, Get: func(r sourcing.QuotationRow) any { return r.CsValue }},
		{Key: "approvedPrice", Label: "Approved Price", Type: listquery.Number, Get: func(r sourcing.QuotationRow) any { return r.ApprovedPrice }},
		{Key: "approvedValue", Label: "Approved Value", Type: listquery.Number, Get: func(r sourcing.QuotationRow) any { return r.ApprovedValue }},
		{Key: "approvedByName", Label: "Approved By", Get: func(r sourcing.QuotationRow) any { return r.ApprovedByName }},
		{Key: "approvedSuppliers", Label: "Approved Suppliers", Get: func(r sourcing.QuotationRow) any { return strings.Join(r.ApprovedSuppliers, ", ") }},
	},
	SearchKeys: []string{"eventCode", "quotationNo", "groupLabel", "item", "category", "buyer", "style", "launchedByName", "approvedSuppliers"},
	PageParams: []string{"factory", "dates", "category", "buyer", "style"},
}

// quotationListLoader is every row of a quotation list (?factory=,
// ?dates=, ?category=, ?buyer=, ?style= are the page's filter bar).
func quotationListLoader(kind sourcing.QuotationListKind) listquery.Loader[sourcing.QuotationRow] {
	return func(c *gin.Context, pageFilters bool) ([]sourcing.QuotationRow, bool) {
		if _, ok := requireClaims(c); !ok {
			return nil, false
		}
		dates, ok := pageDates(c, pageFilters)
		if !ok {
			return nil, false
		}
		f := sourcing.QuotationFilter{
			Category: pageParam(c, pageFilters, "category"), Buyer: pageParam(c, pageFilters, "buyer"),
			Style: pageParam(c, pageFilters, "style"), Factory: pageParam(c, pageFilters, "factory"), Dates: dates,
		}
		rows, err := collectPages(func(page, size int) ([]sourcing.QuotationRow, int64, error) {
			list, err := sourcing.ListQuotations(config.DB, kind, f, page, size)
			return list.Items, list.TotalCount, err
		})
		if err != nil {
			writeServiceError(c, err)
			return nil, false
		}
		// ?excludeStatus=a,b fixes the list: Pending Approvals leaves out
		// the bids already sent to Audit or the CEO.
		if skip := splitList(c.Query("excludeStatus")); len(skip) > 0 {
			kept := rows[:0]
			for _, r := range rows {
				if !slices.Contains(skip, r.Status) {
					kept = append(kept, r)
				}
			}
			rows = kept
		}
		return rows, true
	}
}

// ---- Awarded List ---------------------------------------------------------

var awardedListSpec = listquery.RowSpec[sourcing.AwardedRow]{
	Columns: []listquery.RowColumn[sourcing.AwardedRow]{
		{Key: "bidId", Label: "Bid ID", Get: func(r sourcing.AwardedRow) any { return r.BidID }},
		{Key: "type", Label: "Type", Get: func(r sourcing.AwardedRow) any { return r.Type }},
		{Key: "sourceType", Label: "Source Type", Get: func(r sourcing.AwardedRow) any { return r.SourceType }},
		{Key: "itemName", Label: "Item Name", Get: func(r sourcing.AwardedRow) any { return r.ItemName }},
		{Key: "approvedSupplier", Label: "Approved Supplier", Get: func(r sourcing.AwardedRow) any { return r.ApprovedSupplier }},
		{Key: "supplierCount", Label: "Total Supplier", Type: listquery.Number, Get: func(r sourcing.AwardedRow) any { return r.SupplierCount }},
		{Key: "totalCsValue", Label: "Total CS Value", Type: listquery.Number, Get: func(r sourcing.AwardedRow) any { return r.TotalCsValue }},
		{Key: "totalBidValue", Label: "Total Bid Value", Type: listquery.Number, Get: func(r sourcing.AwardedRow) any { return r.TotalBidValue }},
		{Key: "totalSavedValue", Label: "Total Saved Value", Type: listquery.Number, Get: func(r sourcing.AwardedRow) any { return r.TotalSavedValue }},
		{Key: "approvedBy", Label: "Approved By", Get: func(r sourcing.AwardedRow) any { return r.ApprovedBy }},
		{Key: "approvedDate", Label: "Approved Date", Type: listquery.Date, Get: func(r sourcing.AwardedRow) any { return r.ApprovedDate }},
		{Key: "currency", Label: "Currency", Get: func(r sourcing.AwardedRow) any { return r.Currency }},
	},
	SearchKeys: []string{"bidId", "type", "sourceType", "itemName", "approvedSupplier", "approvedBy"},
}

func loadAwardedList(c *gin.Context, _ bool) ([]sourcing.AwardedRow, bool) {
	if _, ok := requireClaims(c); !ok {
		return nil, false
	}
	rows, err := collectPages(func(page, size int) ([]sourcing.AwardedRow, int64, error) {
		list, err := sourcing.ListAwarded(config.DB, sourcing.QuotationFilter{}, page, size)
		return list.Items, list.TotalCount, err
	})
	if err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	return rows, true
}

// ---- Cost sheet lists (Pending / Approved, CEO, IE review) ---------------

var costSheetListSpec = listquery.RowSpec[dto.CostSheetListRowDTO]{
	Columns: []listquery.RowColumn[dto.CostSheetListRowDTO]{
		{Key: "orderNo", Label: "Order No", Get: func(r dto.CostSheetListRowDTO) any { return r.OrderNo }},
		{Key: "buyer", Label: "Buyer", Get: func(r dto.CostSheetListRowDTO) any { return r.Buyer }},
		{Key: "brand", Label: "Brand", Get: func(r dto.CostSheetListRowDTO) any { return r.Brand }},
		{Key: "department", Label: "Department", Get: func(r dto.CostSheetListRowDTO) any { return r.Department }},
		{Key: "factory", Label: "Factory", Get: func(r dto.CostSheetListRowDTO) any { return r.Factory }},
		{Key: "style", Label: "Style", Get: func(r dto.CostSheetListRowDTO) any { return r.Style }},
		{Key: "qty", Label: "Qty", Type: listquery.Number, Get: func(r dto.CostSheetListRowDTO) any { return r.Qty }},
		{Key: "smv", Label: "SMV", Type: listquery.Number, Get: func(r dto.CostSheetListRowDTO) any { return r.Smv }},
		{Key: "epm", Label: "EPM", Type: listquery.Number, Get: func(r dto.CostSheetListRowDTO) any { return r.Epm }},
		{Key: "cm", Label: "CM", Type: listquery.Number, Get: func(r dto.CostSheetListRowDTO) any { return r.Cm }},
		{Key: "fob", Label: "FOB", Type: listquery.Number, Get: func(r dto.CostSheetListRowDTO) any { return r.Fob }},
		{Key: "mcEarningPerDay", Label: "M/C Earning Per Day", Type: listquery.Number, Get: func(r dto.CostSheetListRowDTO) any { return r.McEarningPerDay }},
		{Key: "shipment", Label: "Shipment", Type: listquery.Date, Get: func(r dto.CostSheetListRowDTO) any { return r.Shipment }},
		{Key: "createdAt", Label: "Created", Type: listquery.Date, Get: func(r dto.CostSheetListRowDTO) any { return r.CreatedAt }},
		{Key: "submitdate", Label: "Submit Date", Type: listquery.Date, Get: func(r dto.CostSheetListRowDTO) any { return r.Submitdate }},
		{Key: "ceoSubmittedAt", Label: "Sent to CEO", Type: listquery.Date, Get: func(r dto.CostSheetListRowDTO) any { return r.CeoSubmittedAt }},
		{Key: "ceoWaitSince", Label: "Due Since", Type: listquery.Date, Get: func(r dto.CostSheetListRowDTO) any {
			if r.Status == models.CostSheetStatusCeoApproved {
				return r.RevisionCeoSince
			}
			return r.CeoSubmittedAt
		}},
		{Key: "approvedDate", Label: "Approved Date", Type: listquery.Date, Get: func(r dto.CostSheetListRowDTO) any { return r.ApprovedDate }},
		{Key: "status", Label: "Status", Get: func(r dto.CostSheetListRowDTO) any { return r.Status }},
	},
	SearchKeys: []string{"orderNo", "buyer", "brand", "department", "factory", "style", "status"},
	// phase and reviewQueue fix the list (a tab / the reviewer's queue), so
	// they are scope, not filters: only the date range narrows it, and
	// "filtered from N" counts the list without the dates.
	PageParams: []string{"dateFrom", "dateTo"},
}

// loadCostSheetList is every cost sheet list row the caller may see
// (?status= fixes the list, as on GET /cost-sheets/list).
func loadCostSheetList(c *gin.Context, pageFilters bool) ([]dto.CostSheetListRowDTO, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return nil, false
	}
	rows, ok := costSheetListRows(c, claims)
	if !ok {
		return nil, false
	}
	if phase := pageParam(c, true, "phase"); phase != "" {
		n, err := strconv.Atoi(phase)
		if err != nil || n < 1 || n > 4 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_phase", "phase must be between 1 and 4")
			return nil, false
		}
		rows = filterCostSheetRows(rows, func(row dto.CostSheetListRowDTO) bool {
			return slices.Contains(row.Phases, n)
		})
	}
	if pageParam(c, true, "reviewQueue") == "true" {
		rows = filterCostSheetRows(rows, func(row dto.CostSheetListRowDTO) bool {
			return costSheetVisibleToRole(row, claims.Role)
		})
	}
	if !pageFilters {
		return rows, true
	}
	dateFrom, dateTo := pageParam(c, true, "dateFrom"), pageParam(c, true, "dateTo")
	if dateFrom != "" || dateTo != "" {
		from, err := parseCostSheetListDate(dateFrom)
		if err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_date_range", "dateFrom must use YYYY-MM-DD")
			return nil, false
		}
		to, err := parseCostSheetListDate(dateTo)
		if err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_date_range", "dateTo must use YYYY-MM-DD")
			return nil, false
		}
		if from != nil && to != nil && from.After(*to) {
			httpx.Fail(c, http.StatusBadRequest, "invalid_date_range", "dateFrom must not be after dateTo")
			return nil, false
		}
		reviewQueue := pageParam(c, true, "reviewQueue") == "true"
		rows = filterCostSheetRows(rows, func(row dto.CostSheetListRowDTO) bool {
			rawDate := row.ApprovedDate
			if reviewQueue {
				rawDate = row.CeoSubmittedAt
				if row.Status == models.CostSheetStatusCeoApproved {
					rawDate = row.RevisionCeoSince
				}
			}
			date, err := parseCostSheetListDate(rawDate)
			if err != nil || date == nil {
				return false
			}
			return (from == nil || !date.Before(*from)) &&
				(to == nil || !date.After(*to))
		})
	}
	return rows, true
}

func parseCostSheetListDate(value string) (*time.Time, error) {
	if strings.TrimSpace(value) == "" {
		return nil, nil
	}
	date, err := time.Parse("2006-01-02", strings.TrimSpace(value))
	if err != nil {
		date, err = time.Parse(time.RFC3339, strings.TrimSpace(value))
	}
	if err != nil {
		return nil, err
	}
	date = time.Date(date.Year(), date.Month(), date.Day(), 0, 0, 0, 0, time.UTC)
	return &date, nil
}

func filterCostSheetRows(
	rows []dto.CostSheetListRowDTO,
	include func(dto.CostSheetListRowDTO) bool,
) []dto.CostSheetListRowDTO {
	filtered := make([]dto.CostSheetListRowDTO, 0, len(rows))
	for _, row := range rows {
		if include(row) {
			filtered = append(filtered, row)
		}
	}
	return filtered
}

func costSheetVisibleToRole(row dto.CostSheetListRowDTO, role string) bool {
	normalizedRole := strings.ToLower(strings.TrimSpace(role))
	for _, stage := range models.CostSheetApprovalStages {
		if stage.Role != normalizedRole {
			continue
		}
		if stage.Role == "audit" && row.RevisionsWithAudit > 0 {
			return true
		}
		if stage.Role == "ceo" && row.RevisionsWithCeo > 0 {
			return true
		}
		return slices.Contains(stage.Review, row.Status)
	}
	return true
}

// ---- Supplier Portal bid lists --------------------------------------------

var portalBidListSpec = listquery.RowSpec[portalBidRow]{
	Columns: []listquery.RowColumn[portalBidRow]{
		{Key: "bidId", Label: "Bid ID", Get: func(r portalBidRow) any { return r.BidID }},
		{Key: "status", Label: "Status", Get: func(r portalBidRow) any { return r.Status }},
		{Key: "buyer", Label: "Buyer", Get: func(r portalBidRow) any { return r.Buyer }},
		{Key: "category", Label: "Category", Get: func(r portalBidRow) any { return r.Category }},
		{Key: "itemName", Label: "Item Name", Get: func(r portalBidRow) any { return r.ItemName }},
		{Key: "quantity", Label: "Quantity", Type: listquery.Number, Get: func(r portalBidRow) any { return r.Quantity }},
		{Key: "unit", Label: "Unit", Get: func(r portalBidRow) any { return r.Unit }},
		{Key: "lineCount", Label: "USNs", Type: listquery.Number, Get: func(r portalBidRow) any { return r.LineCount }},
		{Key: "targetPrice", Label: "Target Price", Type: listquery.Number, Get: func(r portalBidRow) any { return r.TargetPrice }},
		{Key: "currency", Label: "Currency", Get: func(r portalBidRow) any { return r.Currency }},
		{Key: "startAt", Label: "Start", Type: listquery.Date, Get: func(r portalBidRow) any { return r.StartAt }},
		{Key: "endAt", Label: "End", Type: listquery.Date, Get: func(r portalBidRow) any { return r.EndAt }},
		{Key: "deadline", Label: "Deadline", Type: listquery.Date, Get: func(r portalBidRow) any { return r.Deadline }},
		{Key: "invitedSuppliers", Label: "Invited Suppliers", Type: listquery.Number, Get: func(r portalBidRow) any { return r.InvitedSuppliers }},
		{Key: "responseSuppliers", Label: "Responses", Type: listquery.Number, Get: func(r portalBidRow) any { return r.ResponseSuppliers }},
		{Key: "lowestPrice", Label: "Lowest Price", Type: listquery.Number, Get: func(r portalBidRow) any { return r.LowestPrice }},
		{Key: "myRank", Label: "My Rank", Type: listquery.Number, Get: func(r portalBidRow) any { return r.MyRank }},
		{Key: "myLastBidPrice", Label: "My Last Bid", Type: listquery.Number, Get: func(r portalBidRow) any { return r.MyLastBidPrice }},
		{Key: "optedOutAt", Label: "Opted Out", Type: listquery.Date, Get: func(r portalBidRow) any { return r.OptedOutAt }},
		{Key: "optOutReason", Label: "Reason", Get: func(r portalBidRow) any { return r.OptOutReason }},
	},
	SearchKeys: []string{"bidId", "buyer", "category", "itemName", "optOutReason"},
}

// portalBidLoader is one of the signed-in supplier's bid lists (myBidRows).
func portalBidLoader(statuses []string, pick bidPick) listquery.Loader[portalBidRow] {
	return func(c *gin.Context, _ bool) ([]portalBidRow, bool) {
		_, me, ok := loadPortalBidder(c)
		if !ok {
			return nil, false
		}
		rows, err := myBidRows(config.DB, me.ID, statuses, pick)
		if err != nil {
			writeServiceError(c, err)
			return nil, false
		}
		return rows, true
	}
}

type portalAwardRow struct {
	AwardID      uint    `json:"awardId"`
	ItemID       uint    `json:"itemId"`
	SupplierName string  `json:"supplierName"`
	EventID      uint    `json:"eventId"`
	BookingID    string  `json:"bookingId"`
	BidID        string  `json:"bidId"`
	QuotationID  string  `json:"quotationId"`
	Buyer        string  `json:"buyer"`
	Category     string  `json:"category"`
	ItemName     string  `json:"itemName"`
	Factory      string  `json:"factory"`
	Unit         string  `json:"unit"`
	Quantity     float64 `json:"quantity"`
	UnitPrice    float64 `json:"unitPrice"`
	TotalQty     float64 `json:"totalQty"`
	BookingDate  string  `json:"bookingDate"`
	ApprovedAt   string  `json:"approvedAt"`
	RequiredDate string  `json:"requiredDate"`
	Style        string  `json:"style"`
	GarmentPO    string  `json:"garmentPo"`
	Status       string  `json:"status"`
	Approved     bool    `json:"approved"`
}

var portalApprovedPriceListSpec = listquery.RowSpec[portalAwardRow]{
	Columns: []listquery.RowColumn[portalAwardRow]{
		{Key: "bidId", Label: "Bid ID", Get: func(r portalAwardRow) any { return r.BidID }},
		{Key: "quotationId", Label: "Quotation ID", Get: func(r portalAwardRow) any { return r.QuotationID }},
		{Key: "buyer", Label: "Buyer", Get: func(r portalAwardRow) any { return r.Buyer }},
		{Key: "category", Label: "Category", Get: func(r portalAwardRow) any { return r.Category }},
		{Key: "itemName", Label: "Item Name", Get: func(r portalAwardRow) any { return r.ItemName }},
		{Key: "factory", Label: "Factory", Get: func(r portalAwardRow) any { return r.Factory }},
		{Key: "unitPrice", Label: "Per Unit Price", Type: listquery.Number, Get: func(r portalAwardRow) any { return r.UnitPrice }},
		{Key: "totalQty", Label: "Total Qty", Type: listquery.Number, Get: func(r portalAwardRow) any { return r.TotalQty }},
		{Key: "approvedAt", Label: "Approved Date", Type: listquery.Date, Get: func(r portalAwardRow) any { return r.ApprovedAt }},
		{Key: "status", Label: "Status", Get: func(r portalAwardRow) any { return r.Status }},
	},
	SearchKeys: []string{"bidId", "quotationId", "buyer", "category", "itemName", "factory", "status"},
}

var portalBookingListSpec = listquery.RowSpec[portalAwardRow]{
	Columns: []listquery.RowColumn[portalAwardRow]{
		{Key: "bookingId", Label: "Booking ID", Get: func(r portalAwardRow) any { return r.BookingID }},
		{Key: "bidId", Label: "Reference Bid ID", Get: func(r portalAwardRow) any { return r.BidID }},
		{Key: "buyer", Label: "Buyer", Get: func(r portalAwardRow) any { return r.Buyer }},
		{Key: "category", Label: "Category", Get: func(r portalAwardRow) any { return r.Category }},
		{Key: "itemName", Label: "Item Name", Get: func(r portalAwardRow) any { return r.ItemName }},
		{Key: "factory", Label: "Factory", Get: func(r portalAwardRow) any { return r.Factory }},
		{Key: "bookingDate", Label: "Booking Date", Type: listquery.Date, Get: func(r portalAwardRow) any { return r.BookingDate }},
		{Key: "quantity", Label: "Booking Qty", Type: listquery.Number, Get: func(r portalAwardRow) any { return r.Quantity }},
		{Key: "requiredDate", Label: "Required Date", Type: listquery.Date, Get: func(r portalAwardRow) any { return r.RequiredDate }},
		{Key: "status", Label: "Status", Get: func(r portalAwardRow) any { return r.Status }},
	},
	SearchKeys: []string{"bookingId", "bidId", "buyer", "category", "itemName", "factory"},
}

func loadPortalAwardList(c *gin.Context, _ bool) ([]portalAwardRow, bool) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return nil, false
	}
	return awardRows(c, "award.supplier_id = ?", me.ID)
}

// awardRows is the material bookings (approved quotations' supplier
// allocations) matching where, newest first.
func awardRows(c *gin.Context, where string, args ...any) ([]portalAwardRow, bool) {
	var rows []portalAwardRow
	err := config.DB.Table("bid_quotation_awards AS award").
		Select(`award.id AS award_id, award.item_id AS item_id, award.supplier_name AS supplier_name,
			event.id AS event_id,
			'BKN-' || award.id AS booking_id, event.code AS bid_id,
			quotation.code AS quotation_id, sheet.buyer AS buyer,
			item.category AS category, item.item_name AS item_name,
			orderbook.factory AS factory, item.um AS unit,
			award.qty AS quantity, award.approved_price AS unit_price,
			award.qty AS total_qty, 			COALESCE(quotation.approved_at, quotation.created_at) AS booking_date,
			COALESCE(quotation.approved_at, quotation.created_at) AS approved_at, COALESCE(event.delivery_date, '') AS required_date,
			orderbook.style_num AS style, '' AS garment_po,
			'Booked' AS status, TRUE AS approved`).
		Joins("JOIN bid_quotations AS quotation ON quotation.id = award.bid_quotation_id AND quotation.deleted_at IS NULL").
		Joins("JOIN bidding_events AS event ON event.id = quotation.bidding_event_id AND event.deleted_at IS NULL").
		Joins("JOIN items AS item ON item.id = award.item_id AND item.deleted_at IS NULL").
		Joins("LEFT JOIN cost_sheets AS sheet ON sheet.id = item.cost_sheet_id AND sheet.deleted_at IS NULL").
		Joins("LEFT JOIN orderbook AS orderbook ON orderbook.id = sheet.order_book_id AND orderbook.deleted_at IS NULL").
		Where("award.deleted_at IS NULL AND quotation.status = ?", models.BidQuotationStatusApproved).
		Where(where, args...).
		Order("quotation.approved_at DESC, award.id DESC").
		Scan(&rows).Error
	if err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	// Required Date is the Delivery Date the bid went out with; bids from
	// before it was stored have it worked out here.
	dates := map[uint]string{}
	for i := range rows {
		rows[i].Category = sourcing.SectionLabel(rows[i].Category)
		if rows[i].RequiredDate != "" {
			continue
		}
		date, seen := dates[rows[i].EventID]
		if !seen {
			event := models.BiddingEvent{BaseModel: models.BaseModel{ID: rows[i].EventID}}
			if date, err = sourcing.DeliveryDate(config.DB, &event); err != nil {
				writeServiceError(c, err)
				return nil, false
			}
			dates[rows[i].EventID] = date
		}
		rows[i].RequiredDate = date
	}
	return rows, true
}

// ---- CEO Price Approvals --------------------------------------------------

// priceApprovalRow is a bid sent for approval with its lowest bidder (the
// first-ranked supplier of the bid's details).
type priceApprovalRow struct {
	sourcing.QuotationRow
	LowestBidder      string  `json:"lowestBidder"`
	LowestBidPrice    float64 `json:"lowestBidPrice"`
	Pnl               float64 `json:"pnl"`
	HasUnreadComments bool    `json:"hasUnreadComments"`
	DueDays           int     `json:"dueDays"`
}

var priceApprovalListSpec = listquery.RowSpec[priceApprovalRow]{
	Columns: append(rowColumnsOf(quotationListSpec.Columns, func(r priceApprovalRow) sourcing.QuotationRow { return r.QuotationRow }),
		listquery.RowColumn[priceApprovalRow]{Key: "sourceSubmitDate", Label: "Source Submit Date", Type: listquery.Date, Get: func(r priceApprovalRow) any { return r.SourceSubmitDate }},
		listquery.RowColumn[priceApprovalRow]{Key: "lowestBidder", Label: "Lowest Bidder", Get: func(r priceApprovalRow) any { return r.LowestBidder }},
		listquery.RowColumn[priceApprovalRow]{Key: "lowestBidPrice", Label: "Lowest Bid Price", Type: listquery.Number, Get: func(r priceApprovalRow) any { return r.LowestBidPrice }},
		listquery.RowColumn[priceApprovalRow]{Key: "pnl", Label: "P&L", Type: listquery.Number, Get: func(r priceApprovalRow) any { return r.Pnl }},
		listquery.RowColumn[priceApprovalRow]{Key: "dueDays", Label: "Due Days", Type: listquery.Number, Get: func(r priceApprovalRow) any { return r.DueDays }},
	),
	SearchKeys: append(append([]string{}, quotationListSpec.SearchKeys...), "lowestBidder"),
	PageParams: []string{"dates", "completedFrom", "completedTo", "submittedFrom", "submittedTo"},
}

// rowColumnsOf reuses another list's columns over a row that embeds its row.
func rowColumnsOf[T, U any](cols []listquery.RowColumn[T], inner func(U) T) []listquery.RowColumn[U] {
	out := make([]listquery.RowColumn[U], len(cols))
	for i, col := range cols {
		get := col.Get
		out[i] = listquery.RowColumn[U]{Key: col.Key, Label: col.Label, Type: col.Type, Get: func(u U) any { return get(inner(u)) }}
	}
	return out
}

// loadPriceApprovalList is the CEO's Price Approvals: the complete bids
// sent to Audit or the CEO (?status=a,b, the sent statuses), each with its
// lowest bidder and whether its suppliers have comments the caller has not
// read. ?dates=, ?completedFrom=, ?completedTo= (bid complete day) are the
// page's date filter.
func loadPriceApprovalList(c *gin.Context, pageFilters bool) ([]priceApprovalRow, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return nil, false
	}
	dates, ok := pageDates(c, pageFilters)
	if !ok {
		return nil, false
	}
	rows, err := collectPages(func(page, size int) ([]sourcing.QuotationRow, int64, error) {
		list, err := sourcing.ListQuotations(config.DB, sourcing.CompleteBids, sourcing.QuotationFilter{Dates: dates}, page, size)
		return list.Items, list.TotalCount, err
	})
	if err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	want := splitList(c.Query("status"))
	from, to := pageParam(c, pageFilters, "completedFrom"), pageParam(c, pageFilters, "completedTo")
	submittedFrom, submittedTo := pageParam(c, pageFilters, "submittedFrom"), pageParam(c, pageFilters, "submittedTo")
	now := time.Now()
	out := []priceApprovalRow{}
	for _, r := range rows {
		if len(want) > 0 && !slices.Contains(want, r.Status) {
			continue
		}
		// ?completedFrom= / ?completedTo= (YYYY-MM-DD, inclusive): the
		// page's date range, on the bid complete day.
		if from != "" || to != "" {
			if r.BidCompleteDate == nil {
				continue
			}
			day := r.BidCompleteDate.Format(time.DateOnly)
			if (from != "" && day < from) || (to != "" && day > to) {
				continue
			}
		}
		if submittedFrom != "" || submittedTo != "" {
			if r.SourceSubmitDate == nil {
				continue
			}
			day := r.SourceSubmitDate.Format(time.DateOnly)
			if (submittedFrom != "" && day < submittedFrom) || (submittedTo != "" && day > submittedTo) {
				continue
			}
		}
		row := priceApprovalRow{QuotationRow: r, LowestBidder: "-"}
		if r.BidCompleteDate != nil {
			row.DueDays = max(int(now.Sub(*r.BidCompleteDate).Hours()/24), 0)
		}
		details, err := loadBiddingDetails(c.Request.Context(), claims, r.EventID)
		if err != nil {
			writeServiceError(c, err)
			return nil, false
		}
		if len(details.Suppliers) > 0 {
			lowest := details.Suppliers[0]
			row.LowestBidder, row.LowestBidPrice, row.Pnl = lowest.SupplierName, lowest.BidPrice, lowest.BudgetDifference
		}
		for _, s := range details.Suppliers {
			if s.UnreadComments > 0 {
				row.HasUnreadComments = true
			}
		}
		out = append(out, row)
	}
	return out, true
}

// ---- Price Approvals (Merchandising) ---------------------------------------

// approvedItemRow is one item line of a CEO-approved cost sheet, as the
// Merchandising Price Approvals page lists it.
type approvedItemRow struct {
	ItemID          uint     `json:"itemId"`
	OrderBookID     uint     `json:"orderBookId"`
	CsNumber        string   `json:"csNumber"`
	Buyer           string   `json:"buyer"`
	Style           string   `json:"style"`
	Usn             string   `json:"usn"`
	ItemName        string   `json:"itemName"`
	ItemDescription string   `json:"itemDescription"`
	Source          string   `json:"source"`
	Currency        string   `json:"currency"`
	CostPrice       float64  `json:"costPrice"`
	ApprovedPrice   *float64 `json:"approvedPrice"`
	Status          string   `json:"status"`
	Category        string   `json:"category"`
	ApprovedDate    string   `json:"approvedDate"`
}

var approvedItemListSpec = listquery.RowSpec[approvedItemRow]{
	Columns: []listquery.RowColumn[approvedItemRow]{
		{Key: "csNumber", Label: "CS Number", Get: func(r approvedItemRow) any { return r.CsNumber }},
		{Key: "buyer", Label: "Buyer", Get: func(r approvedItemRow) any { return r.Buyer }},
		{Key: "style", Label: "Style", Get: func(r approvedItemRow) any { return r.Style }},
		{Key: "usn", Label: "USN Number", Get: func(r approvedItemRow) any { return r.Usn }},
		{Key: "itemName", Label: "Item Name", Get: func(r approvedItemRow) any { return r.ItemName }},
		{Key: "itemDescription", Label: "Item Description", Get: func(r approvedItemRow) any { return r.ItemDescription }},
		{Key: "source", Label: "Source", Get: func(r approvedItemRow) any { return r.Source }},
		{Key: "costPrice", Label: "Cost Price", Type: listquery.Number, Get: func(r approvedItemRow) any { return r.CostPrice }},
		{Key: "approvedPrice", Label: "Approved Price", Type: listquery.Number, Get: func(r approvedItemRow) any {
			if r.ApprovedPrice == nil || *r.ApprovedPrice <= 0 {
				return nil
			}
			return *r.ApprovedPrice
		}},
		{Key: "status", Label: "Status", Get: func(r approvedItemRow) any { return r.Status }},
		{Key: "category", Label: "Category", Get: func(r approvedItemRow) any { return r.Category }},
	},
	SearchKeys: []string{"csNumber", "buyer", "style", "usn", "itemName", "itemDescription", "source", "costPrice", "approvedPrice", "status"},
	PageParams: []string{"category"},
}

// approvedItemStatus is a line's price stage, from its own status when
// another item process owns it, else its sourcing (bid / quotation) status.
func approvedItemStatus(item models.Item) string {
	raw := strings.TrimSpace(item.Status)
	if raw == "" || strings.EqualFold(raw, "pending") {
		if s := strings.TrimSpace(item.SourcingStatus); s != "" {
			raw = s
		}
	}
	v := strings.ToLower(raw)
	switch {
	case strings.Contains(v, "approved") || strings.Contains(v, "6340"):
		return "Approved"
	case strings.Contains(v, "ceo") || strings.Contains(v, "6330"):
		return "Waiting for the CEO"
	case strings.Contains(v, "audit") || strings.Contains(v, "6320"):
		return "Waiting for the Audit"
	}
	return "Waiting for bidding"
}

// approvedItemCategory is the page's category button a line belongs to.
func approvedItemCategory(category models.ItemCategory) string {
	v := strings.ToLower(strings.TrimSpace(string(category)))
	switch {
	case v == "fabric":
		return "Fabric"
	case v == "trim" || strings.Contains(v, "stitching"):
		return "Stitching Trim"
	case strings.Contains(v, "packing"):
		return "Packing"
	case v == "mis" || strings.Contains(v, "value"):
		return "Value Addition"
	case strings.Contains(v, "other"):
		return "Other Charge"
	}
	return string(category)
}

// loadApprovedItemList is every visible item line of the CEO-approved cost
// sheets the caller may see (?scope= as on /cost-sheets/list), newest sheet
// first. ?category= (a category button: Fabric, Stitching Trim…) is the
// page's filter bar.
func loadApprovedItemList(c *gin.Context, pageFilters bool) ([]approvedItemRow, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return nil, false
	}
	sheets, ok := costSheetListRows(c, claims)
	if !ok {
		return nil, false
	}
	bySheet := map[uint]dto.CostSheetListRowDTO{}
	ids := []uint{}
	for _, s := range sheets {
		if s.Status != models.CostSheetStatusCeoApproved || s.OrderBookID == nil {
			continue
		}
		bySheet[s.ID] = s
		ids = append(ids, s.ID)
	}
	out := []approvedItemRow{}
	if len(ids) == 0 {
		return out, true
	}
	var items []models.Item
	if err := config.DB.Where("cost_sheet_id IN ? AND visibility = ?", ids, true).
		Order("id asc").Find(&items).Error; err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	byID := map[uint][]models.Item{}
	for _, item := range items {
		byID[item.CostSheetID] = append(byID[item.CostSheetID], item)
	}
	category := pageParam(c, pageFilters, "category")
	for _, id := range ids {
		sheet := bySheet[id]
		for _, item := range byID[id] {
			row := approvedItemRow{
				ItemID: item.ID, OrderBookID: *sheet.OrderBookID, CsNumber: sheet.OrderNo,
				Buyer: sheet.Buyer, Style: sheet.Style, Usn: item.Usn, ItemName: item.ItemName,
				ItemDescription: item.Description, Source: item.Source, Currency: sheet.FobCurrency,
				CostPrice: item.Price, ApprovedPrice: item.ApprovedPrice,
				Status: approvedItemStatus(item), Category: approvedItemCategory(item.Category),
				ApprovedDate: sheet.ApprovedDate,
			}
			if category != "" && category != "All" && row.Category != category {
				continue
			}
			out = append(out, row)
		}
	}
	return out, true
}

// ---- Supplier Portal: PI Submission List -----------------------------------

// portalPiRow is one of the signed-in supplier's bookings with the PI it
// has submitted for it (its latest one), if any.
type portalPiRow struct {
	portalAwardRow
	PiNumber string `json:"piNumber"`
	PiStatus string `json:"piStatus"`
	// DueDays is how many days are left until the Required Date (0 once it
	// has passed); null when the booking has no Required Date.
	DueDays *int `json:"dueDays"`
}

var portalPiListSpec = listquery.RowSpec[portalPiRow]{
	Columns: []listquery.RowColumn[portalPiRow]{
		{Key: "piNumber", Label: "PI Number", Get: func(r portalPiRow) any { return r.PiNumber }},
		{Key: "bookingId", Label: "Booking ID", Get: func(r portalPiRow) any { return r.BookingID }},
		{Key: "buyer", Label: "Buyer", Get: func(r portalPiRow) any { return r.Buyer }},
		{Key: "category", Label: "Category", Get: func(r portalPiRow) any { return r.Category }},
		{Key: "itemName", Label: "Item Name", Get: func(r portalPiRow) any { return r.ItemName }},
		{Key: "factory", Label: "Factory", Get: func(r portalPiRow) any { return r.Factory }},
		{Key: "quantity", Label: "Booking Qty", Type: listquery.Number, Get: func(r portalPiRow) any { return r.Quantity }},
		{Key: "bookingDate", Label: "Booking Date", Type: listquery.Date, Get: func(r portalPiRow) any { return r.BookingDate }},
		{Key: "requiredDate", Label: "Required Date", Type: listquery.Date, Get: func(r portalPiRow) any { return r.RequiredDate }},
		{Key: "dueDays", Label: "Due Day", Type: listquery.Number, Get: func(r portalPiRow) any {
			if r.DueDays == nil {
				return nil
			}
			return *r.DueDays
		}},
		{Key: "piStatus", Label: "Status", Get: func(r portalPiRow) any { return r.PiStatus }},
	},
	SearchKeys: []string{"piNumber", "bookingId", "buyer", "category", "itemName", "factory"},
}

// portalPiStatus is a booking's PI stage from its latest PI's status.
func portalPiStatus(pi *models.PI) string {
	if pi == nil {
		return "Pending PI"
	}
	v := strings.ToLower(pi.Status)
	switch {
	case strings.Contains(v, "approv"):
		return "Approved"
	case strings.Contains(v, "return"), strings.Contains(v, "reject"), strings.Contains(v, "back"):
		return "Returned"
	}
	return "Submitted"
}

// portalDueDays is the days left from today until raw (a date or RFC 3339
// time), 0 once past; nil when raw is not a date.
func portalDueDays(raw string, now time.Time) *int {
	raw = strings.TrimSpace(raw)
	day, err := time.Parse(time.DateOnly, raw)
	if err != nil {
		t, err2 := time.Parse(time.RFC3339, raw)
		if err2 != nil {
			return nil
		}
		day = t
	}
	due := time.Date(day.Year(), day.Month(), day.Day(), 0, 0, 0, 0, time.UTC)
	today := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, time.UTC)
	days := max(int(due.Sub(today).Hours()/24), 0)
	return &days
}

// loadPortalPiList is the signed-in supplier's bookings, each with the
// latest PI it submitted for that booking's item.
func loadPortalPiList(c *gin.Context, pageFilters bool) ([]portalPiRow, bool) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return nil, false
	}
	bookings, ok := loadPortalAwardList(c, pageFilters)
	if !ok {
		return nil, false
	}
	itemIDs := make([]uint, 0, len(bookings))
	for _, b := range bookings {
		itemIDs = append(itemIDs, b.ItemID)
	}
	latest := map[uint]*models.PI{}
	if len(itemIDs) > 0 {
		var pis []models.PI
		if err := config.DB.Where("supplier_id = ? AND item_id IN ?", me.ID, uniqueIDs(itemIDs)).
			Order("id asc").Find(&pis).Error; err != nil {
			writeServiceError(c, err)
			return nil, false
		}
		for i := range pis {
			latest[pis[i].ItemID] = &pis[i]
		}
	}
	now := time.Now()
	out := make([]portalPiRow, 0, len(bookings))
	for _, b := range bookings {
		pi := latest[b.ItemID]
		row := portalPiRow{portalAwardRow: b, PiStatus: portalPiStatus(pi), DueDays: portalDueDays(b.RequiredDate, now)}
		if pi != nil {
			row.PiNumber = pi.PINumber
		}
		out = append(out, row)
	}
	return out, true
}

// ---- ERP: Materials Booking ------------------------------------------------

// materialsBookingListSpec is the Booking List's columns plus the supplier,
// over every supplier's bookings.
var materialsBookingListSpec = listquery.RowSpec[portalAwardRow]{
	Columns: append([]listquery.RowColumn[portalAwardRow]{
		{Key: "supplierName", Label: "Supplier", Get: func(r portalAwardRow) any { return r.SupplierName }},
	}, append(portalBookingListSpec.Columns,
		listquery.RowColumn[portalAwardRow]{Key: "unitPrice", Label: "Unit Price", Type: listquery.Number, Get: func(r portalAwardRow) any { return r.UnitPrice }},
	)...),
	SearchKeys: append([]string{"supplierName"}, portalBookingListSpec.SearchKeys...),
}

// loadMaterialsBookingList is every supplier's material bookings.
func loadMaterialsBookingList(c *gin.Context, _ bool) ([]portalAwardRow, bool) {
	if _, ok := requireClaims(c); !ok {
		return nil, false
	}
	return awardRows(c, "TRUE")
}

// ---- ERP: PI Management ----------------------------------------------------

// piListRow is one PI record with the cost sheet line it is for.
type piListRow struct {
	ID           uint    `json:"id"`
	PiNumber     string  `json:"piNumber"`
	SupplierName string  `json:"supplierName"`
	Usn          string  `json:"usn"`
	ItemName     string  `json:"itemName"`
	Category     string  `json:"category"`
	Buyer        string  `json:"buyer"`
	CsNumber     string  `json:"csNumber"`
	PiType       string  `json:"piType"`
	Qty          float64 `json:"qty"`
	Unit         string  `json:"unit"`
	Currency     string  `json:"currency"`
	Value        float64 `json:"value"`
	SubmitDate   string  `json:"submitDate"`
	ApproveDate  string  `json:"approveDate"`
	Status       string  `json:"status"`
}

var piListSpec = listquery.RowSpec[piListRow]{
	Columns: []listquery.RowColumn[piListRow]{
		{Key: "piNumber", Label: "PI Number", Get: func(r piListRow) any { return r.PiNumber }},
		{Key: "supplierName", Label: "Supplier", Get: func(r piListRow) any { return r.SupplierName }},
		{Key: "usn", Label: "USN", Get: func(r piListRow) any { return r.Usn }},
		{Key: "itemName", Label: "Item Name", Get: func(r piListRow) any { return r.ItemName }},
		{Key: "category", Label: "Category", Get: func(r piListRow) any { return r.Category }},
		{Key: "buyer", Label: "Buyer", Get: func(r piListRow) any { return r.Buyer }},
		{Key: "csNumber", Label: "CS Number", Get: func(r piListRow) any { return r.CsNumber }},
		{Key: "piType", Label: "PI Type", Get: func(r piListRow) any { return r.PiType }},
		{Key: "qty", Label: "PI Qty", Type: listquery.Number, Get: func(r piListRow) any { return r.Qty }},
		{Key: "unit", Label: "UM", Get: func(r piListRow) any { return r.Unit }},
		{Key: "currency", Label: "Currency", Get: func(r piListRow) any { return r.Currency }},
		{Key: "value", Label: "PI Value", Type: listquery.Number, Get: func(r piListRow) any { return r.Value }},
		{Key: "submitDate", Label: "Submit Date", Type: listquery.Date, Get: func(r piListRow) any { return r.SubmitDate }},
		{Key: "approveDate", Label: "Approve Date", Type: listquery.Date, Get: func(r piListRow) any { return r.ApproveDate }},
		{Key: "status", Label: "Status", Get: func(r piListRow) any { return r.Status }},
	},
	SearchKeys: []string{"piNumber", "supplierName", "usn", "itemName", "category", "buyer", "csNumber", "status"},
}

// loadPiList is every PI record, newest first.
func loadPiList(c *gin.Context, _ bool) ([]piListRow, bool) {
	if _, ok := requireClaims(c); !ok {
		return nil, false
	}
	var rows []piListRow
	err := config.DB.Table("pi").
		Select(`pi.id AS id, pi.pi_number AS pi_number, pi.supplier_name AS supplier_name,
			COALESCE(NULLIF(item.usn, ''), pi.usn_value) AS usn, item.item_name AS item_name,
			item.category AS category, sheet.buyer AS buyer, sheet.order_no AS cs_number,
			pi.pi_type AS pi_type, pi.all_pi_qty AS qty, pi.um AS unit, pi.currency AS currency,
			pi.all_pi_value AS value, pi.submit_date AS submit_date,
			pi.approve_date AS approve_date, pi.status AS status`).
		Joins("LEFT JOIN items AS item ON item.id = pi.item_id AND item.deleted_at IS NULL").
		Joins("LEFT JOIN cost_sheets AS sheet ON sheet.id = item.cost_sheet_id AND sheet.deleted_at IS NULL").
		Where("pi.deleted_at IS NULL").
		Order("pi.id DESC").
		Scan(&rows).Error
	if err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	for i := range rows {
		rows[i].Category = sourcing.SectionLabel(rows[i].Category)
	}
	return rows, true
}
