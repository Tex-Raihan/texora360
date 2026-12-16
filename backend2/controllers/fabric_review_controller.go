package controllers

import (
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/rbac"
	"backend2/models"
)

// FabricReviewRowDTO is one row of the Consumption Control › Fabric Review
// list: one fabric line of a cost sheet.
type FabricReviewRowDTO struct {
	ItemID      uint   `json:"itemId"`
	CostSheetID uint   `json:"costSheetId"`
	OrderBookID uint   `json:"orderBookId"` // 0 when the sheet has no order
	CsNumber    string `json:"csNumber"`
	Buyer       string `json:"buyer"`
	Style       string `json:"style"`
	// Material is the fabric's name with its GSM ("Single Jersey 160gsm");
	// Costed is its costed consumption ("0.286 KG +5%"). The figures behind
	// them come too, for a client that formats them itself.
	Material    string  `json:"material"`
	Costed      string  `json:"costed"`
	Consumption float64 `json:"consumption"`
	Unit        string  `json:"unit"`
	Wastage     float64 `json:"wastage"`
	Factory     string  `json:"factory"`
	Merchant    string  `json:"merchant"`
	// Assigned is the CAD users Head of CAD assigned the sheet's buyer to,
	// comma-separated; empty when nobody is.
	Assigned string `json:"assigned"`
	// ShipmentDate is the sheet's shipment (its order's first PO ship date,
	// YYYY-MM-DD). DueDays counts days left until it — negative once past,
	// null with no date — and DueDay is the same as text ("10 Days",
	// "Today", "3 Days overdue", "" with no date).
	ShipmentDate string `json:"shipmentDate"`
	DueDays      *int   `json:"dueDays"`
	DueDay       string `json:"dueDay"`
	Overdue      bool   `json:"overdue"`
	// Status is "cad_approved" once a CAD user has submitted the line,
	// else the cost sheet's status code (label it with the app's status
	// map). CostSheetStatus is always the sheet's code.
	Status          string `json:"status"`
	CostSheetStatus string `json:"costSheetStatus"`
	// The line's CAD review: Submitted / SubmittedAt / SubmittedByName say
	// whether, when and by whom it was submitted; ReviewStatus is
	// "cad_approved" then, "" before.
	Submitted       bool       `json:"submitted"`
	SubmittedAt     *time.Time `json:"submittedAt"`
	SubmittedByName string     `json:"submittedByName"`
	ReviewStatus    string     `json:"reviewStatus"`
}

type fabricReviewRow struct {
	ItemID      uint
	CostSheetID uint
	OrderBookID *uint
	OrderNo     string
	Buyer       string
	Style       string
	Status      string
	Shipment    string
	ItemName    string
	Gsm         string
	Yy          float64
	Um          string
	Wastage     float64
	Factory     string
	Merchant    string
	// From the line's review row (fabric_reviews or trims_reviews).
	SubmittedAt     *time.Time
	SubmittedByName string
	ReviewStatus    string
}

// GetFabricReviews handles GET /api/v0.1/fabric-reviews — the Fabric Review
// list: every visible fabric line of the cost sheets the caller may see,
// newest sheet first, paged as {items, page, pageSize, totalCount}.
//
// Scoped like every cost sheet list (scopeCostSheetTable): a CAD user sees the
// sheets of the buyers Head of CAD assigned them (plus their own); with
// ?scope=all a caller holding "Can view every cost sheet?" (Head of CAD,
// ADMIN) sees every sheet.
//
// Optional: ?q= searches CS number, buyer, style, fabric, factory and
// merchant; ?status= (comma-separated) narrows to those row statuses —
// "cad_approved" or cost sheet codes; ?submitted=true is the View Submit
// page, the lines the caller submitted (?submittedBy=all: everyone's, for
// "Can view every cost sheet?" holders), false the lines not submitted
// yet; ?page= / ?pageSize= (max 100). See applyCadReviewFilters.
func GetFabricReviews(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	query := config.DB.WithContext(c.Request.Context()).Table("items").
		Joins("JOIN cost_sheets ON cost_sheets.id = items.cost_sheet_id AND cost_sheets.deleted_at IS NULL").
		Joins("LEFT JOIN orderbook ON orderbook.id = cost_sheets.order_book_id AND orderbook.deleted_at IS NULL").
		Joins("LEFT JOIN users ON users.id = cost_sheets.ou_id").
		Joins("LEFT JOIN fabric_reviews ON fabric_reviews.item_id = items.id").
		Where("items.category = ? AND items.visibility = ? AND items.deleted_at IS NULL", models.ItemCategoryFabric, true)
	// Qualified owner column: items, orderbook and users all have ou_id too.
	query, ok = scopeCostSheetTable(c, claims, query, "cost_sheets", "cost_sheets.id", "cost_sheets.ou_id")
	if !ok {
		return
	}
	if q := strings.ToLower(strings.TrimSpace(c.Query("q"))); q != "" {
		like := "%" + q + "%"
		query = query.Where(`(LOWER(COALESCE(cost_sheets.order_no, '')) LIKE ? OR LOWER(COALESCE(cost_sheets.buyer, '')) LIKE ?
			OR LOWER(COALESCE(cost_sheets.style, '')) LIKE ? OR LOWER(COALESCE(items.item_name, '')) LIKE ?
			OR LOWER(COALESCE(orderbook.factory, '')) LIKE ? OR LOWER(COALESCE(users.name, '')) LIKE ?)`,
			like, like, like, like, like, like)
	}
	query = applyCadReviewFilters(c, claims, query, "fabric_reviews")

	page, _ := strconv.Atoi(c.DefaultQuery("page", "1"))
	if page < 1 {
		page = 1
	}
	pageSize, _ := strconv.Atoi(c.DefaultQuery("pageSize", strconv.Itoa(dbmodel.DefaultPageSize)))
	switch {
	case pageSize < 1:
		pageSize = dbmodel.DefaultPageSize
	case pageSize > dbmodel.MaxPageSize:
		pageSize = dbmodel.MaxPageSize
	}

	var total int64
	if err := query.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	var rows []fabricReviewRow
	if err := query.Select(`items.id AS item_id, cost_sheets.id AS cost_sheet_id, cost_sheets.order_book_id,
			cost_sheets.order_no, cost_sheets.buyer, cost_sheets.style, cost_sheets.status, cost_sheets.shipment,
			items.item_name, items.gsm, items.yy, items.um, items.wastage,
			COALESCE(orderbook.factory, '') AS factory, COALESCE(users.name, '') AS merchant,
			fabric_reviews.submitted_at, COALESCE(fabric_reviews.submitted_by_name, '') AS submitted_by_name,
			COALESCE(fabric_reviews.status, '') AS review_status`).
		Order("cost_sheets.id DESC, items.id ASC").
		Offset((page - 1) * pageSize).Limit(pageSize).
		Scan(&rows).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	buyers := make([]string, 0, len(rows))
	for _, r := range rows {
		buyers = append(buyers, r.Buyer)
	}
	assigned, err := rbac.CadUserNamesByBuyer(c.Request.Context(), config.DB, buyers)
	if err != nil {
		writeServiceError(c, err)
		return
	}

	today := time.Now()
	items := make([]FabricReviewRowDTO, 0, len(rows))
	for _, r := range rows {
		items = append(items, toFabricReviewRow(r, assigned[rbac.NormalizeBuyerName(r.Buyer)], today))
	}
	c.JSON(http.StatusOK, dbmodel.Page[FabricReviewRowDTO]{Items: items, Page: page, PageSize: pageSize, TotalCount: total})
}

func toFabricReviewRow(r fabricReviewRow, assigned []string, today time.Time) FabricReviewRowDTO {
	out := FabricReviewRowDTO{
		ItemID:      r.ItemID,
		CostSheetID: r.CostSheetID,
		CsNumber:    r.OrderNo,
		Buyer:       r.Buyer,
		Style:       r.Style,
		Material:    fabricMaterial(r.ItemName, r.Gsm),
		Costed:      fabricCosted(r.Yy, r.Um, r.Wastage),
		Consumption: r.Yy,
		Unit:        r.Um,
		Wastage:     r.Wastage,
		Factory:     r.Factory,
		Merchant:    r.Merchant,
		Assigned:    strings.Join(assigned, ", "),
		Status:      r.Status,

		CostSheetStatus: r.Status,
		Submitted:       r.SubmittedAt != nil,
		SubmittedAt:     r.SubmittedAt,
		SubmittedByName: r.SubmittedByName,
		ReviewStatus:    cadReviewStatus(r.ReviewStatus, r.SubmittedAt),
	}
	out.Status = cadReviewRowStatus(r.Status, out.ReviewStatus)
	if r.OrderBookID != nil {
		out.OrderBookID = *r.OrderBookID
	}
	if ship, ok := parseShipmentDate(r.Shipment); ok {
		out.ShipmentDate = ship.Format("2006-01-02")
		days := daysBetween(today, ship)
		out.DueDays = &days
		out.Overdue = days < 0
		out.DueDay = dueDayLabel(days)
	}
	return out
}

// fabricMaterial is "<name> <gsm>gsm", leaving a GSM that already carries
// its unit as it is.
func fabricMaterial(name, gsm string) string {
	name, gsm = strings.TrimSpace(name), strings.TrimSpace(gsm)
	if gsm == "" {
		return name
	}
	if !strings.HasSuffix(strings.ToLower(gsm), "gsm") {
		gsm += "gsm"
	}
	if name == "" {
		return gsm
	}
	return name + " " + gsm
}

// fabricCosted is "<consumption> <unit> +<wastage>%", e.g. "0.286 KG +5%";
// empty when nothing is costed yet.
func fabricCosted(yy float64, um string, wastage float64) string {
	if yy == 0 && wastage == 0 {
		return ""
	}
	s := strconv.FormatFloat(yy, 'f', -1, 64)
	if um = strings.TrimSpace(um); um != "" {
		s += " " + um
	}
	if wastage != 0 {
		s += " +" + strconv.FormatFloat(wastage, 'f', -1, 64) + "%"
	}
	return s
}

// parseShipmentDate reads a sheet's shipment, an ISO date possibly followed
// by a time.
func parseShipmentDate(s string) (time.Time, bool) {
	s = strings.TrimSpace(s)
	if len(s) < 10 {
		return time.Time{}, false
	}
	t, err := time.Parse("2006-01-02", s[:10])
	if err != nil {
		return time.Time{}, false
	}
	return t, true
}

// daysBetween is the whole calendar days from today's date to due.
func daysBetween(today, due time.Time) int {
	from := time.Date(today.Year(), today.Month(), today.Day(), 0, 0, 0, 0, time.UTC)
	to := time.Date(due.Year(), due.Month(), due.Day(), 0, 0, 0, 0, time.UTC)
	return int(to.Sub(from).Hours() / 24)
}

func dueDayLabel(days int) string {
	plural := func(n int) string {
		if n == 1 {
			return "1 Day"
		}
		return strconv.Itoa(n) + " Days"
	}
	switch {
	case days == 0:
		return "Today"
	case days < 0:
		return plural(-days) + " overdue"
	}
	return plural(days)
}
