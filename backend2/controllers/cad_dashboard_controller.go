package controllers

import (
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
)

// Consumption Control › CAD Dashboard › Open Tasks: the cost sheet lines
// still waiting on CAD's consumption review, one tab per kind of line.
//
//   - fabric    — Fabric: a fabric line is open until its CAD review
//     (models.ReviewInformation, stage "cad") is submitted or approved.
//   - stitching — Stitching Trims (items.category "trim") and
//   - packing   — Finishing & Packing Trims ("packing"): open until the line
//     is submitted on the Trims And Others page (models.TrimsReview).
//
// Rows are scoped like every cost sheet list (scopeCostSheetTable): a CAD
// user sees the sheets of the buyers Head of CAD assigned them plus their
// own; ?scope=all widens that for "Can view every cost sheet?" holders.

// cadTaskTabs maps a tab code to the item category behind it.
var cadTaskTabs = map[string]models.ItemCategory{
	"fabric":    models.ItemCategoryFabric,
	"stitching": models.ItemCategoryTrim,
	"packing":   models.ItemCategoryPacking,
}

// cadTaskTabOrder is the tabs in the order the dashboard shows them.
var cadTaskTabOrder = []string{"fabric", "stitching", "packing"}

// Status codes of an open task, most urgent first, with the label the
// dashboard shows.
const (
	CadTaskOverdue          = "overdue"
	CadTaskAwaitingMerchant = "awaiting_merchant"
	CadTaskOverAuthority    = "over_authority"
	CadTaskMarkerPending    = "marker_pending"
	CadTaskPendingApproval  = "pending_approval"
)

var cadTaskStatusLabels = map[string]string{
	CadTaskOverdue:          "Overdue",
	CadTaskAwaitingMerchant: "Awaiting merchant",
	CadTaskOverAuthority:    "Over authority",
	CadTaskMarkerPending:    "Marker pending",
	CadTaskPendingApproval:  "Pending approval",
}

// CadOpenTaskDTO is one row of the Open Tasks table.
type CadOpenTaskDTO struct {
	ItemID      uint   `json:"itemId"`
	CostSheetID uint   `json:"costSheetId"`
	OrderBookID uint   `json:"orderBookId"` // 0 when the sheet has no order
	Tab         string `json:"tab"`         // fabric, stitching, packing
	Category    string `json:"category"`    // the item category
	Usn         string `json:"usn"`
	CsNumber    string `json:"csNumber"`
	Buyer       string `json:"buyer"`
	Style       string `json:"style"`
	// StyleImage is the order's first style thumbnail (else its first
	// image); empty when it has none.
	StyleImage string `json:"styleImage"`

	// Material is the line's name, MaterialSub the line under it: the GSM
	// for a fabric ("160gsm"), the item type or description for a trim.
	Material    string `json:"material"`
	MaterialSub string `json:"materialSub"`
	// Costed is the costed consumption per garment ("0.28 kg/pc"),
	// CostedSub its wastage ("+5%"). The figures come too.
	Costed      string  `json:"costed"`
	CostedSub   string  `json:"costedSub"`
	Consumption float64 `json:"consumption"`
	Unit        string  `json:"unit"`
	Wastage     float64 `json:"wastage"`

	Factory  string `json:"factory"`
	Merchant string `json:"merchant"`
	// Assigned is the CAD users Head of CAD assigned the buyer to,
	// comma-separated.
	Assigned string `json:"assigned"`

	// The sheet's shipment, the days left until it (negative once past,
	// null without a date) and the same as text ("10 Days", "Today",
	// "3 Days overdue").
	ShipmentDate string `json:"shipmentDate"`
	DueDays      *int   `json:"dueDays"`
	DueDay       string `json:"dueDay"`
	Overdue      bool   `json:"overdue"`

	// Status is the label the table shows, StatusCode the code behind it
	// (overdue, awaiting_merchant, over_authority, marker_pending,
	// pending_approval). CostSheetStatus is the sheet's own status code.
	Status          string `json:"status"`
	StatusCode      string `json:"statusCode"`
	CostSheetStatus string `json:"costSheetStatus"`
	OpenQueries     int    `json:"openQueries"`
}

// CadOpenTasksDTO is the Open Tasks card: the rows of the selected tab and
// the badge of every tab, all under the same filters.
type CadOpenTasksDTO struct {
	Tab    string           `json:"tab"`
	Counts map[string]int64 `json:"counts"` // fabric, stitching, packing
	// Buyers and Factories are the filter dropdowns' options: every buyer /
	// factory with an open line the caller may see, whatever filters are on.
	Buyers     []string         `json:"buyers"`
	Factories  []string         `json:"factories"`
	Items      []CadOpenTaskDTO `json:"items"`
	Page       int              `json:"page"`
	PageSize   int              `json:"pageSize"`
	TotalCount int64            `json:"totalCount"`
}

type cadOpenTaskRow struct {
	ItemID          uint
	CostSheetID     uint
	OrderBookID     *uint
	OrderNo         string
	Buyer           string
	Style           string
	Status          string
	Shipment        string
	Category        string
	Usn             string
	ItemName        string
	ItemType        string
	Description     string
	Gsm             string
	Yy              float64
	Um              string
	Wastage         float64
	Factory         string
	Merchant        string
	StyleThumbnails datatypes.JSON
	StyleImages     datatypes.JSON
	// The line's review so far: a trim's CCT waste; a fabric's CAD review
	// row (whether there is one, its revised consumption and mini marker).
	CctWaste          *float64
	CadReviewID       *uint
	ReviseConsumption string
	MiniMarker        string
}

// GetCadOpenTasks handles GET /api/v0.1/cad-dashboard/open-tasks — the
// CAD Dashboard's Open Tasks card.
//
// ?tab= picks the rows (fabric — the default —, stitching or packing);
// the counts cover all three tabs. Filters, which apply to the rows and the
// counts alike: ?buyer= and ?factory= (exact, case-insensitive; "All …" or
// empty means every one), ?from= / ?to= (YYYY-MM-DD, on the shipment
// date), ?q= (CS number, buyer, style, material, merchant), ?scope=all.
// Rows come most urgent first (earliest shipment, undated last), paged by
// ?page= / ?pageSize= (max 100; the dashboard shows the first page).
func GetCadOpenTasks(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	tab := strings.ToLower(strings.TrimSpace(c.DefaultQuery("tab", "fabric")))
	if _, ok := cadTaskTabs[tab]; !ok {
		httpx.Fail(c, http.StatusBadRequest, "invalid_tab", "tab must be fabric, stitching or packing")
		return
	}
	from, ok := parseDateParam(c, "from")
	if !ok {
		return
	}
	to, ok := parseDateParam(c, "to")
	if !ok {
		return
	}

	out := CadOpenTasksDTO{Tab: tab, Counts: map[string]int64{}, Items: []CadOpenTaskDTO{}}
	for _, t := range cadTaskTabOrder {
		query, ok := cadOpenTasksQuery(c, claims, t, from, to, true)
		if !ok {
			return
		}
		var n int64
		if err := query.Count(&n).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		out.Counts[t] = n
	}
	out.TotalCount = out.Counts[tab]
	out.Page, out.PageSize = parsePageParams(c)

	// The dropdowns' options: the same scope, none of the filters.
	buyerSet, factorySet := map[string]string{}, map[string]string{}
	for _, t := range cadTaskTabOrder {
		query, ok := cadOpenTasksQuery(c, claims, t, nil, nil, false)
		if !ok {
			return
		}
		var pairs []struct{ Buyer, Factory string }
		if err := query.Distinct().
			Select("TRIM(COALESCE(cost_sheets.buyer, '')) AS buyer, TRIM(COALESCE(orderbook.factory, '')) AS factory").
			Scan(&pairs).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		for _, p := range pairs {
			if p.Buyer != "" {
				buyerSet[strings.ToLower(p.Buyer)] = p.Buyer
			}
			if p.Factory != "" {
				factorySet[strings.ToLower(p.Factory)] = p.Factory
			}
		}
	}
	out.Buyers, out.Factories = sortedValues(buyerSet), sortedValues(factorySet)

	query, ok := cadOpenTasksQuery(c, claims, tab, from, to, true)
	if !ok {
		return
	}
	var rows []cadOpenTaskRow
	if err := query.Select(`items.id AS item_id, cost_sheets.id AS cost_sheet_id, cost_sheets.order_book_id,
			cost_sheets.order_no, cost_sheets.buyer, cost_sheets.style, cost_sheets.status, cost_sheets.shipment,
			items.category, items.usn, items.item_name, items.item_type, items.description,
			items.gsm, items.yy, items.um, items.wastage,
			COALESCE(orderbook.factory, '') AS factory, COALESCE(users.name, '') AS merchant,
			orderbook.style_image_thumbnails AS style_thumbnails, orderbook.style_images,
			trims_reviews.cct_waste, cad_review.id AS cad_review_id,
			COALESCE(cad_review.revise_consumption, '') AS revise_consumption,
			COALESCE(cad_review.upload_mini_marker, '') AS mini_marker`).
		Order(`CASE WHEN COALESCE(cost_sheets.shipment, '') = '' THEN 1 ELSE 0 END, cost_sheets.shipment ASC,
			cost_sheets.id DESC, items.id ASC`).
		Offset((out.Page - 1) * out.PageSize).Limit(out.PageSize).
		Scan(&rows).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if len(rows) == 0 {
		c.JSON(http.StatusOK, out)
		return
	}

	ctx := c.Request.Context()
	buyers := make([]string, 0, len(rows))
	itemIDs := make([]uint, 0, len(rows))
	for _, r := range rows {
		buyers = append(buyers, r.Buyer)
		itemIDs = append(itemIDs, r.ItemID)
	}
	assigned, err := rbac.CadUserNamesByBuyer(ctx, config.DB, buyers)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	openQueries := map[uint]int{}
	var counts []struct {
		ItemID uint
		N      int
	}
	if err := config.DB.WithContext(ctx).Model(&models.ItemQuery{}).
		Select("item_id, COUNT(*) AS n").
		Where("item_id IN ? AND answered_at IS NULL", itemIDs).
		Group("item_id").Scan(&counts).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	for _, q := range counts {
		openQueries[q.ItemID] = q.N
	}

	today := time.Now()
	for _, r := range rows {
		out.Items = append(out.Items, toCadOpenTask(r, tab, assigned[rbac.NormalizeBuyerName(r.Buyer)], openQueries[r.ItemID], today))
	}
	c.JSON(http.StatusOK, out)
}

// cadOpenTasksQuery is the scoped, filtered query over one tab's open lines.
func cadOpenTasksQuery(c *gin.Context, claims *authn.Claims, tab string, from, to *time.Time, filtered bool) (*gorm.DB, bool) {
	query := config.DB.WithContext(c.Request.Context()).Table("items").
		Joins("JOIN cost_sheets ON cost_sheets.id = items.cost_sheet_id AND cost_sheets.deleted_at IS NULL").
		Joins("LEFT JOIN orderbook ON orderbook.id = cost_sheets.order_book_id AND orderbook.deleted_at IS NULL").
		Joins("LEFT JOIN users ON users.id = cost_sheets.ou_id").
		Where("items.category = ? AND items.visibility = ? AND items.deleted_at IS NULL", cadTaskTabs[tab], true)

	if tab == "fabric" {
		// The line's newest CAD review; the line stays open until that
		// review is submitted or approved.
		query = query.
			Joins(`LEFT JOIN review_informations cad_review ON cad_review.id = (
				SELECT MAX(ri.id) FROM review_informations ri
				WHERE ri.item_id = items.id AND ri.stage = ? AND ri.deleted_at IS NULL)`, models.ReviewStageCAD).
			Joins("LEFT JOIN trims_reviews ON 1 = 0").
			// The Fabric Review page's own submit (fabric_reviews).
			Joins("LEFT JOIN fabric_reviews ON fabric_reviews.item_id = items.id").
			Where("fabric_reviews.submitted_at IS NULL").
			Where("(cad_review.id IS NULL OR (COALESCE(cad_review.submit_date, '') = '' AND COALESCE(cad_review.approved_at, '') = ''))")
	} else {
		query = query.
			Joins("LEFT JOIN trims_reviews ON trims_reviews.item_id = items.id").
			Joins("LEFT JOIN review_informations cad_review ON 1 = 0").
			Where("trims_reviews.submitted_at IS NULL")
	}

	query, ok := scopeCostSheetTable(c, claims, query, "cost_sheets", "cost_sheets.id", "cost_sheets.ou_id")
	if !ok {
		return nil, false
	}
	if !filtered {
		return query, true
	}
	if buyer := allFilter(c.Query("buyer")); buyer != "" {
		query = query.Where("LOWER(TRIM(COALESCE(cost_sheets.buyer, ''))) = ?", buyer)
	}
	if factory := allFilter(c.Query("factory")); factory != "" {
		query = query.Where("LOWER(TRIM(COALESCE(orderbook.factory, ''))) = ?", factory)
	}
	// Shipment is stored as an ISO date, possibly with a time after it, so
	// its first ten characters compare as dates.
	if from != nil {
		query = query.Where("SUBSTR(COALESCE(cost_sheets.shipment, ''), 1, 10) >= ?", from.Format("2006-01-02"))
	}
	if to != nil {
		query = query.Where("COALESCE(cost_sheets.shipment, '') <> '' AND SUBSTR(cost_sheets.shipment, 1, 10) <= ?", to.Format("2006-01-02"))
	}
	if q := strings.ToLower(strings.TrimSpace(c.Query("q"))); q != "" {
		like := "%" + q + "%"
		query = query.Where(`(LOWER(COALESCE(cost_sheets.order_no, '')) LIKE ? OR LOWER(COALESCE(cost_sheets.buyer, '')) LIKE ?
			OR LOWER(COALESCE(cost_sheets.style, '')) LIKE ? OR LOWER(COALESCE(items.item_name, '')) LIKE ?
			OR LOWER(COALESCE(items.item_type, '')) LIKE ? OR LOWER(COALESCE(users.name, '')) LIKE ?)`,
			like, like, like, like, like, like)
	}
	return query, true
}

func toCadOpenTask(r cadOpenTaskRow, tab string, assigned []string, openQueries int, today time.Time) CadOpenTaskDTO {
	out := CadOpenTaskDTO{
		ItemID:          r.ItemID,
		CostSheetID:     r.CostSheetID,
		Tab:             tab,
		Category:        r.Category,
		Usn:             r.Usn,
		CsNumber:        r.OrderNo,
		Buyer:           r.Buyer,
		Style:           r.Style,
		Consumption:     r.Yy,
		Unit:            r.Um,
		Wastage:         r.Wastage,
		Factory:         r.Factory,
		Merchant:        r.Merchant,
		Assigned:        strings.Join(assigned, ", "),
		CostSheetStatus: r.Status,
		OpenQueries:     openQueries,
	}
	if r.OrderBookID != nil {
		out.OrderBookID = *r.OrderBookID
	}
	if out.StyleImage = firstJSONString(r.StyleThumbnails); out.StyleImage == "" {
		out.StyleImage = firstJSONString(r.StyleImages)
	}

	if tab == "fabric" {
		out.Material = strings.TrimSpace(r.ItemName)
		if gsm := strings.TrimSpace(r.Gsm); gsm != "" {
			if !strings.HasSuffix(strings.ToLower(gsm), "gsm") {
				gsm += "gsm"
			}
			out.MaterialSub = gsm
		}
	} else {
		out.Material = trimsMaterial(r.ItemName, r.ItemType)
		switch {
		case strings.TrimSpace(r.ItemName) != "" && strings.TrimSpace(r.ItemType) != "":
			out.MaterialSub = strings.TrimSpace(r.ItemType)
		default:
			out.MaterialSub = strings.TrimSpace(r.Description)
		}
	}
	out.Costed, out.CostedSub = cadCosted(r.Yy, r.Um, r.Wastage)

	if ship, ok := parseShipmentDate(r.Shipment); ok {
		out.ShipmentDate = ship.Format("2006-01-02")
		days := daysBetween(today, ship)
		out.DueDays = &days
		out.Overdue = days < 0
		out.DueDay = dueDayLabel(days)
	}

	out.StatusCode = cadTaskStatus(r, tab, out.Overdue, openQueries)
	out.Status = cadTaskStatusLabels[out.StatusCode]
	return out
}

// cadTaskStatus picks the most urgent state of an open line:
//
//  1. overdue — its shipment date has passed;
//  2. awaiting_merchant — a query on it is still unanswered;
//  3. over_authority — CAD has put it above what was costed (a trim's CCT
//     waste above its costed waste; a fabric's revised consumption above
//     its costed consumption), which needs a higher approval;
//  4. marker_pending — a fabric whose CAD review has started but has no
//     mini marker uploaded yet;
//  5. pending_approval — otherwise.
func cadTaskStatus(r cadOpenTaskRow, tab string, overdue bool, openQueries int) string {
	switch {
	case overdue:
		return CadTaskOverdue
	case openQueries > 0:
		return CadTaskAwaitingMerchant
	}
	if tab == "fabric" {
		if revised, err := strconv.ParseFloat(strings.TrimSpace(r.ReviseConsumption), 64); err == nil && r.Yy > 0 && revised > r.Yy {
			return CadTaskOverAuthority
		}
		if r.CadReviewID != nil && strings.TrimSpace(r.MiniMarker) == "" {
			return CadTaskMarkerPending
		}
		return CadTaskPendingApproval
	}
	if r.CctWaste != nil && *r.CctWaste > r.Wastage {
		return CadTaskOverAuthority
	}
	return CadTaskPendingApproval
}

// cadCosted is the costed consumption per garment and its wastage, as the
// table's two lines: ("0.28 kg/pc", "+5%"). Both are empty when nothing is
// costed.
func cadCosted(yy float64, um string, wastage float64) (string, string) {
	var costed, sub string
	if yy != 0 {
		costed = strconv.FormatFloat(yy, 'f', -1, 64)
		if um = strings.ToLower(strings.TrimSpace(um)); um != "" {
			costed += " " + um + "/pc"
		}
	}
	if wastage != 0 {
		sub = "+" + strconv.FormatFloat(wastage, 'f', -1, 64) + "%"
	}
	return costed, sub
}

// sortedValues is a case-insensitive set's values, A to Z; never nil so the
// JSON is [] rather than null.
func sortedValues(set map[string]string) []string {
	out := make([]string, 0, len(set))
	for _, v := range set {
		out = append(out, v)
	}
	sort.Slice(out, func(i, j int) bool { return strings.ToLower(out[i]) < strings.ToLower(out[j]) })
	return out
}

// allFilter normalises a dropdown filter: "", "All …" and the dropdown's
// own placeholder ("Buyer", "Factory") mean no filter.
func allFilter(v string) string {
	v = strings.ToLower(strings.TrimSpace(v))
	if v == "" || v == "buyer" || v == "factory" || strings.HasPrefix(v, "all ") || v == "all" {
		return ""
	}
	return v
}

// parseDateParam reads an optional YYYY-MM-DD query parameter, writing the
// 400 itself.
func parseDateParam(c *gin.Context, name string) (*time.Time, bool) {
	raw := strings.TrimSpace(c.Query(name))
	if raw == "" {
		return nil, true
	}
	t, err := time.Parse("2006-01-02", raw)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_"+name, name+" must be a date (YYYY-MM-DD)")
		return nil, false
	}
	return &t, true
}
