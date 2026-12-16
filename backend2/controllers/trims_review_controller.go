package controllers

import (
	"errors"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/internal/sourcing"
	"backend2/models"
)

// Consumption Control › Trims And Others: the CCT review of a cost sheet's
// trim lines. The lines are the four "Trims And Others" sections of the Cost
// Details page; the review itself lives in models.TrimsReview and the query
// threads in models.ItemQuery.
//
// Every endpoint is governed by the cost sheet's own permissions, CAD buyer
// assignments included (costSheetAccessPolicy): reading and raising or
// answering a query need view on the sheet; setting the CCT waste, approving
// and submitting need patch.

// trimsCategories are the item categories the page covers, in tab order.
var trimsCategories = []models.ItemCategory{
	models.ItemCategoryTrim,
	models.ItemCategoryPacking,
	models.ItemCategoryMis,
	models.ItemCategoryOther,
}

// trimsCategoryLabels are the tab names the page shows for each category.
var trimsCategoryLabels = map[models.ItemCategory]string{
	models.ItemCategoryTrim:    "Stitching Trims",
	models.ItemCategoryPacking: "Packing Trims",
	models.ItemCategoryMis:     "Value Addition",
	models.ItemCategoryOther:   "Other Charge",
}

func trimsCategoryOrder(cat models.ItemCategory) int {
	for i, c := range trimsCategories {
		if c == cat {
			return i
		}
	}
	return len(trimsCategories)
}

// parseTrimsCategories reads ?category= (comma-separated codes: trim,
// packing, mis, other); empty means all four. An unknown code is a 400.
func parseTrimsCategories(c *gin.Context) ([]models.ItemCategory, bool) {
	raw := strings.TrimSpace(c.Query("category"))
	if raw == "" {
		return trimsCategories, true
	}
	var out []models.ItemCategory
	for _, v := range strings.Split(raw, ",") {
		v = strings.ToLower(strings.TrimSpace(v))
		if v == "" {
			continue
		}
		cat := models.ItemCategory(v)
		if _, ok := trimsCategoryLabels[cat]; !ok {
			httpx.Fail(c, http.StatusBadRequest, "invalid_category", "category must be trim, packing, mis or other")
			return nil, false
		}
		out = append(out, cat)
	}
	if len(out) == 0 {
		return trimsCategories, true
	}
	return out, true
}

// trimsMaterial is the line's name; Value Addition and Other Charge lines
// often carry only their type.
func trimsMaterial(name, itemType string) string {
	if name = strings.TrimSpace(name); name != "" {
		return name
	}
	return strings.TrimSpace(itemType)
}

// ---------------------------------------------------------------------------
// List
// ---------------------------------------------------------------------------

// TrimsReviewRowDTO is one row of the Trims And Others list (and its View
// Submit list): one trim line of a cost sheet. It carries every Fabric
// Review column, Material being the line's name, plus its category and
// review state.
type TrimsReviewRowDTO struct {
	FabricReviewRowDTO
	Usn           string `json:"usn"`
	Category      string `json:"category"`      // trim, packing, mis, other
	CategoryLabel string `json:"categoryLabel"` // "Stitching Trims", …
	// submitted, submittedAt, submittedByName, reviewStatus and status
	// ("cad_approved" once submitted) come with FabricReviewRowDTO.
}

// trimsReviewRow is fabricReviewRow's columns plus the trim ones. It is
// flat on purpose: GORM's Scan does not fill an unexported embedded struct.
type trimsReviewRow struct {
	ItemID      uint
	CostSheetID uint
	OrderBookID *uint
	OrderNo     string
	Buyer       string
	Style       string
	Status      string
	Shipment    string
	ItemName    string
	ItemType    string
	Usn         string
	Category    string
	Gsm         string
	Yy          float64
	Um          string
	Wastage     float64
	Factory     string
	Merchant    string

	SubmittedAt     *time.Time
	SubmittedByName string
	ReviewStatus    string
}

func (r trimsReviewRow) fabric() fabricReviewRow {
	return fabricReviewRow{
		ItemID: r.ItemID, CostSheetID: r.CostSheetID, OrderBookID: r.OrderBookID, OrderNo: r.OrderNo,
		Buyer: r.Buyer, Style: r.Style, Status: r.Status, Shipment: r.Shipment,
		ItemName: r.ItemName, Gsm: r.Gsm, Yy: r.Yy, Um: r.Um, Wastage: r.Wastage,
		Factory: r.Factory, Merchant: r.Merchant,
		SubmittedAt: r.SubmittedAt, SubmittedByName: r.SubmittedByName, ReviewStatus: r.ReviewStatus,
	}
}

// GetTrimsReviews handles GET /api/v0.1/trims-and-others — every visible
// trim line of the cost sheets the caller may see, newest sheet first,
// paged as {items, page, pageSize, totalCount}. Scoped exactly like
// GetFabricReviews (?scope=all for "Can view every cost sheet?" holders).
//
// Optional: ?q= searches CS number, buyer, style, item name / type,
// factory and merchant; ?status= (comma-separated row statuses —
// "cad_approved" or cost sheet codes); ?category= (trim,packing,mis,other);
// ?submitted=true is the View Submit page, the lines the caller submitted
// (?submittedBy=all: everyone's, for "Can view every cost sheet?"
// holders), false only unsubmitted ones; ?page= / ?pageSize= (max 100).
// See applyCadReviewFilters.
func GetTrimsReviews(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	cats, ok := parseTrimsCategories(c)
	if !ok {
		return
	}
	query := config.DB.WithContext(c.Request.Context()).Table("items").
		Joins("JOIN cost_sheets ON cost_sheets.id = items.cost_sheet_id AND cost_sheets.deleted_at IS NULL").
		Joins("LEFT JOIN orderbook ON orderbook.id = cost_sheets.order_book_id AND orderbook.deleted_at IS NULL").
		Joins("LEFT JOIN users ON users.id = cost_sheets.ou_id").
		Joins("LEFT JOIN trims_reviews ON trims_reviews.item_id = items.id").
		Where("items.category IN ? AND items.visibility = ? AND items.deleted_at IS NULL", cats, true)
	query, ok = scopeCostSheetTable(c, claims, query, "cost_sheets", "cost_sheets.id", "cost_sheets.ou_id")
	if !ok {
		return
	}
	if q := strings.ToLower(strings.TrimSpace(c.Query("q"))); q != "" {
		like := "%" + q + "%"
		query = query.Where(`(LOWER(COALESCE(cost_sheets.order_no, '')) LIKE ? OR LOWER(COALESCE(cost_sheets.buyer, '')) LIKE ?
			OR LOWER(COALESCE(cost_sheets.style, '')) LIKE ? OR LOWER(COALESCE(items.item_name, '')) LIKE ?
			OR LOWER(COALESCE(items.item_type, '')) LIKE ? OR LOWER(COALESCE(orderbook.factory, '')) LIKE ?
			OR LOWER(COALESCE(users.name, '')) LIKE ?)`,
			like, like, like, like, like, like, like)
	}
	query = applyCadReviewFilters(c, claims, query, "trims_reviews")

	page, pageSize := parsePageParams(c)
	var total int64
	if err := query.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	var rows []trimsReviewRow
	if err := query.Select(`items.id AS item_id, cost_sheets.id AS cost_sheet_id, cost_sheets.order_book_id,
			cost_sheets.order_no, cost_sheets.buyer, cost_sheets.style, cost_sheets.status, cost_sheets.shipment,
			items.item_name, items.item_type, items.usn, items.category, items.gsm, items.yy, items.um, items.wastage,
			COALESCE(orderbook.factory, '') AS factory, COALESCE(users.name, '') AS merchant,
			trims_reviews.submitted_at, COALESCE(trims_reviews.submitted_by_name, '') AS submitted_by_name,
			COALESCE(trims_reviews.status, '') AS review_status`).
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
	items := make([]TrimsReviewRowDTO, 0, len(rows))
	for _, r := range rows {
		base := toFabricReviewRow(r.fabric(), assigned[rbac.NormalizeBuyerName(r.Buyer)], today)
		base.Material = trimsMaterial(r.ItemName, r.ItemType)
		cat := models.ItemCategory(r.Category)
		items = append(items, TrimsReviewRowDTO{
			FabricReviewRowDTO: base,
			Usn:                r.Usn,
			Category:           r.Category,
			CategoryLabel:      trimsCategoryLabels[cat],
		})
	}
	c.JSON(http.StatusOK, dbmodel.Page[TrimsReviewRowDTO]{Items: items, Page: page, PageSize: pageSize, TotalCount: total})
}

// ---------------------------------------------------------------------------
// Details
// ---------------------------------------------------------------------------

// TrimsReviewDetailsDTO is the Trims And Others Details page: the cost
// sheet's header, how many lines each tab holds, and the lines.
type TrimsReviewDetailsDTO struct {
	CostSheetID  uint   `json:"costSheetId"`
	OrderBookID  uint   `json:"orderBookId"`
	CsNumber     string `json:"csNumber"`
	Buyer        string `json:"buyer"`
	Style        string `json:"style"`
	Factory      string `json:"factory"`
	Merchant     string `json:"merchant"`
	ShipmentDate string `json:"shipmentDate"`
	Status       string `json:"status"`
	// CanEdit is whether the caller may set CCT waste, approve and submit
	// (patch on the sheet); a viewer only reads and raises queries.
	CanEdit bool `json:"canEdit"`
	// Counts is the number of lines per tab badge: "all" plus each category
	// code (trim, packing, mis, other). It always covers every tab, also
	// when ?category= narrows Items.
	Counts  map[string]int        `json:"counts"`
	Summary TrimsReviewSummaryDTO `json:"summary"`
	Items   []TrimsReviewItemDTO  `json:"items"`
}

// TrimsReviewSummaryDTO sums up the whole sheet (every tab): how far the
// review has got and what still waits on a query.
type TrimsReviewSummaryDTO struct {
	Total           int  `json:"total"`
	Submitted       int  `json:"submitted"`
	Pending         int  `json:"pending"` // not submitted yet
	Approved        int  `json:"approved"`
	NotApproved     int  `json:"notApproved"`
	OpenQueries     int  `json:"openQueries"`     // raised, not answered
	UnreadResponses int  `json:"unreadResponses"` // answered, not read
	AllSubmitted    bool `json:"allSubmitted"`
}

// TrimsReviewItemDTO is one line of the details table.
type TrimsReviewItemDTO struct {
	ID            uint   `json:"id"`
	Usn           string `json:"usn"`
	Category      string `json:"category"`
	CategoryLabel string `json:"categoryLabel"`
	ItemName      string `json:"itemName"`
	ItemType      string `json:"itemType"`
	Description   string `json:"description"`
	Uom           string `json:"uom"`

	// BudgetedConsumption is the costed consumption per garment (items.yy);
	// RequiredQty the total required (items.total_req).
	BudgetedConsumption float64 `json:"budgetedConsumption"`
	ApprovedConsumption float64 `json:"approvedConsumption"`
	RequiredQty         float64 `json:"requiredQty"`

	// CostedWaste is the costed wastage %. CctWaste is the one Consumption
	// Control set, the costed one until they change it; VsCosted is
	// CostedWaste - CctWaste.
	CostedWaste float64 `json:"costedWaste"`
	CctWaste    float64 `json:"cctWaste"`
	VsCosted    float64 `json:"vsCosted"`
	Approved    bool    `json:"approved"`

	Submitted       bool       `json:"submitted"`
	SubmittedAt     *time.Time `json:"submittedAt"`
	SubmittedByName string     `json:"submittedByName"`
	// Status is "cad_approved" once submitted, "" before.
	Status string `json:"status"`

	// Query state for the Action column: QueryCount every query raised,
	// OpenQueryCount those still unanswered; HasResponse is whether any
	// was answered, HasUnreadResponse whether an answer is still unread,
	// ResponsePreview the latest answer.
	// QueryTitles are the query dialog's Title dropdown options: the
	// fields of this line's own Add popup (a stitching trim's Construction,
	// Height, Width, UOM…; a value addition's Item Name, Consumption…). Any
	// typed title is accepted too (POST /trims-and-others/items/:id/queries).
	QueryTitles       []string `json:"queryTitles"`
	QueryCount        int      `json:"queryCount"`
	OpenQueryCount    int      `json:"openQueryCount"`
	HasResponse       bool     `json:"hasResponse"`
	HasUnreadResponse bool     `json:"hasUnreadResponse"`
	ResponsePreview   string   `json:"responsePreview"`

	// Spec is the item information card of the query dialog: the line's
	// costing columns plus its category-specific Extra as stored.
	Spec TrimsItemSpecDTO `json:"spec"`
}

// TrimsItemSpecDTO is the query dialog's item information card.
type TrimsItemSpecDTO struct {
	Gsm             string  `json:"gsm"`
	Um              string  `json:"um"`
	TotalReq        float64 `json:"totalReq"`
	FinishType      string  `json:"finishType"`
	ShrinkageLength float64 `json:"shrinkageLength"`
	ShrinkageWidth  float64 `json:"shrinkageWidth"`
	YarnCount       float64 `json:"yarnCount"`
	DeliveryDate    string  `json:"deliveryDate"`
	Extra           any     `json:"extra"`
}

type trimsSheetHeader struct {
	ID          uint
	OrderBookID *uint
	OrderNo     string
	Buyer       string
	Style       string
	Status      string
	Shipment    string
	OUId        uint `gorm:"column:ou_id"`
	OUGid       uint `gorm:"column:ou_gid"`
	Factory     string
	Merchant    string
}

// loadTrimsSheet reads a cost sheet's header and checks the caller may view
// it; it writes the 404 / 403 itself. canEdit reports patch on the sheet.
func loadTrimsSheet(c *gin.Context, claims *authn.Claims, id uint) (h trimsSheetHeader, canEdit, ok bool) {
	err := config.DB.WithContext(c.Request.Context()).Table("cost_sheets").
		Joins("LEFT JOIN orderbook ON orderbook.id = cost_sheets.order_book_id AND orderbook.deleted_at IS NULL").
		Joins("LEFT JOIN users ON users.id = cost_sheets.ou_id").
		Where("cost_sheets.id = ? AND cost_sheets.deleted_at IS NULL", id).
		Select(`cost_sheets.id, cost_sheets.order_book_id, cost_sheets.order_no, cost_sheets.buyer, cost_sheets.style,
			cost_sheets.status, cost_sheets.shipment, cost_sheets.ou_id, cost_sheets.ou_gid,
			COALESCE(orderbook.factory, '') AS factory, COALESCE(users.name, '') AS merchant`).
		Take(&h).Error
	if err != nil {
		writeServiceError(c, err)
		return h, false, false
	}
	ref := dbmodel.RowRef{ID: h.ID, GrantID: h.ID, OwnerID: h.OUId, OwnerGroupID: h.OUGid}
	ctx := c.Request.Context()
	policy := costSheetAccessPolicy()
	if !dbmodel.AllowRow(ctx, policy, dbmodel.ActionViewAll, dbmodel.ActionViewLess, ref, claims.UserID, claims.Role) {
		forbidCostSheetAction(c)
		return h, false, false
	}
	canEdit = dbmodel.AllowRow(ctx, policy, dbmodel.ActionPatchAll, dbmodel.ActionPatchLess, ref, claims.UserID, claims.Role)
	return h, canEdit, true
}

// GetTrimsReviewDetails handles GET /api/v0.1/trims-and-others/:id — the
// Trims And Others Details page for cost sheet :id. Optional ?category=
// narrows the lines (the counts always cover all four tabs).
func GetTrimsReviewDetails(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	writeTrimsDetails(c, claims, id)
}

// GetTrimsReviewDetailsByOrderBook handles GET
// /api/v0.1/trims-and-others/order-book/:id — the details page opened from
// a list row by its orderBookId: the trim lines of order book :id's cost
// sheet. 404 when the order book does not exist or has no cost sheet yet.
// Same response and ?category= as GetTrimsReviewDetails.
func GetTrimsReviewDetailsByOrderBook(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	sheetID, ok := orderBookTrimsSheet(c)
	if !ok {
		return
	}
	writeTrimsDetails(c, claims, sheetID)
}

// orderBookTrimsSheet resolves path :id (an order book) to its cost sheet,
// writing the 400 / 404 itself. Access is checked on the sheet afterwards.
func orderBookTrimsSheet(c *gin.Context) (uint, bool) {
	orderBookID, ok := parseIDParam(c)
	if !ok {
		return 0, false
	}
	db := config.DB.WithContext(c.Request.Context())
	var n int64
	if err := db.Table("orderbook").Where("id = ? AND deleted_at IS NULL", orderBookID).Count(&n).Error; err != nil {
		writeServiceError(c, err)
		return 0, false
	}
	if n == 0 {
		httpx.Fail(c, http.StatusNotFound, "not_found", "order book not found")
		return 0, false
	}
	var ids []uint
	if err := db.Table("cost_sheets").Where("order_book_id = ? AND deleted_at IS NULL", orderBookID).
		Order("id DESC").Limit(1).Pluck("id", &ids).Error; err != nil {
		writeServiceError(c, err)
		return 0, false
	}
	if len(ids) == 0 {
		httpx.Fail(c, http.StatusNotFound, "no_cost_sheet", "this order book has no cost sheet yet")
		return 0, false
	}
	return ids[0], true
}

// writeTrimsDetails answers the details page for cost sheet id.
func writeTrimsDetails(c *gin.Context, claims *authn.Claims, id uint) {
	cats, ok := parseTrimsCategories(c)
	if !ok {
		return
	}
	h, canEdit, ok := loadTrimsSheet(c, claims, id)
	if !ok {
		return
	}
	db := config.DB.WithContext(c.Request.Context())

	var lines []models.Item
	if err := db.Where("cost_sheet_id = ? AND category IN ? AND visibility = ?", id, trimsCategories, true).
		Order("id ASC").Find(&lines).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	sort.SliceStable(lines, func(i, j int) bool {
		return trimsCategoryOrder(lines[i].Category) < trimsCategoryOrder(lines[j].Category)
	})

	ids := make([]uint, 0, len(lines))
	for _, l := range lines {
		ids = append(ids, l.ID)
	}
	reviews := map[uint]models.TrimsReview{}
	queries := map[uint][]models.ItemQuery{}
	if len(ids) > 0 {
		var rs []models.TrimsReview
		if err := db.Where("item_id IN ?", ids).Find(&rs).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		for _, r := range rs {
			reviews[r.ItemID] = r
		}
		var qs []models.ItemQuery
		if err := db.Where("item_id IN ?", ids).Order("id ASC").Find(&qs).Error; err != nil {
			writeServiceError(c, err)
			return
		}
		for _, q := range qs {
			queries[q.ItemID] = append(queries[q.ItemID], q)
		}
	}

	wanted := map[models.ItemCategory]bool{}
	for _, cat := range cats {
		wanted[cat] = true
	}
	out := TrimsReviewDetailsDTO{
		CostSheetID:     h.ID,
		CsNumber:        h.OrderNo,
		Buyer:           h.Buyer,
		Style:           h.Style,
		Factory:         h.Factory,
		Merchant:        h.Merchant,
		Status:          h.Status,
		CanEdit:         canEdit,
		Counts:          map[string]int{"all": len(lines)},
		Items:           []TrimsReviewItemDTO{},
	}
	if h.OrderBookID != nil {
		out.OrderBookID = *h.OrderBookID
	}
	if ship, ok := parseShipmentDate(h.Shipment); ok {
		out.ShipmentDate = ship.Format("2006-01-02")
	}
	for _, cat := range trimsCategories {
		out.Counts[string(cat)] = 0
	}
	sum := &out.Summary
	for _, l := range lines {
		out.Counts[string(l.Category)]++
		review, reviewed := reviews[l.ID]
		item := toTrimsReviewItem(l, review, reviewed, queries[l.ID], out.ShipmentDate)
		sum.Total++
		if item.Submitted {
			sum.Submitted++
		}
		if item.Approved {
			sum.Approved++
		}
		sum.OpenQueries += item.OpenQueryCount
		for _, q := range queries[l.ID] {
			if q.AnsweredAt != nil && q.AnswerReadAt == nil {
				sum.UnreadResponses++
			}
		}
		if wanted[l.Category] {
			out.Items = append(out.Items, item)
		}
	}
	sum.Pending = sum.Total - sum.Submitted
	sum.NotApproved = sum.Total - sum.Approved
	sum.AllSubmitted = sum.Total > 0 && sum.Pending == 0
	c.JSON(http.StatusOK, out)
}

func toTrimsReviewItem(l models.Item, r models.TrimsReview, reviewed bool, qs []models.ItemQuery, delivery string) TrimsReviewItemDTO {
	out := TrimsReviewItemDTO{
		ID:                  l.ID,
		Usn:                 l.Usn,
		Category:            string(l.Category),
		CategoryLabel:       trimsCategoryLabels[l.Category],
		ItemName:            trimsMaterial(l.ItemName, l.ItemType),
		ItemType:            l.ItemType,
		Description:         l.Description,
		Uom:                 l.Um,
		BudgetedConsumption: l.Yy,
		ApprovedConsumption: l.ApprovedConsumption,
		RequiredQty:         l.TotalReq,
		CostedWaste:         l.Wastage,
		CctWaste:            l.Wastage,
		Approved:            true,
		QueryTitles:         sourcing.QueryTitles(string(l.Category), l.Extra),
		Spec: TrimsItemSpecDTO{
			Gsm:             l.Gsm,
			Um:              l.Um,
			TotalReq:        l.TotalReq,
			FinishType:      l.FinishType,
			ShrinkageLength: l.ShrinkageLength,
			ShrinkageWidth:  l.ShrinkageWidth,
			YarnCount:       l.YarnCount,
			DeliveryDate:    delivery,
			Extra:           l.Extra,
		},
	}
	if reviewed {
		if r.CctWaste != nil {
			out.CctWaste = *r.CctWaste
		}
		out.Approved = r.Approved
		out.Submitted = r.SubmittedAt != nil
		out.SubmittedAt = r.SubmittedAt
		out.SubmittedByName = r.SubmittedByName
		out.Status = cadReviewStatus(r.Status, r.SubmittedAt)
	}
	out.VsCosted = out.CostedWaste - out.CctWaste

	out.QueryCount = len(qs)
	var latest *time.Time
	for _, q := range qs {
		if q.AnsweredAt == nil {
			out.OpenQueryCount++
			continue
		}
		out.HasResponse = true
		if q.AnswerReadAt == nil {
			out.HasUnreadResponse = true
		}
		if latest == nil || !q.AnsweredAt.Before(*latest) {
			latest = q.AnsweredAt
			out.ResponsePreview = q.Answer
		}
	}
	return out
}

// ---------------------------------------------------------------------------
// Review: CCT waste, approve, submit
// ---------------------------------------------------------------------------

// loadTrimsItem reads trim line :id and its sheet header and checks the
// caller may view the sheet (and, with edit, patch it). It writes the error
// response itself.
func loadTrimsItem(c *gin.Context, claims *authn.Claims, edit bool) (models.Item, trimsSheetHeader, bool) {
	var item models.Item
	id, ok := parseIDParam(c)
	if !ok {
		return item, trimsSheetHeader{}, false
	}
	if err := config.DB.WithContext(c.Request.Context()).
		Where("id = ? AND category IN ? AND visibility = ?", id, trimsCategories, true).
		First(&item).Error; err != nil {
		writeServiceError(c, err)
		return item, trimsSheetHeader{}, false
	}
	h, canEdit, ok := loadTrimsSheet(c, claims, item.CostSheetID)
	if !ok {
		return item, h, false
	}
	if edit && !canEdit {
		forbidCostSheetAction(c)
		return item, h, false
	}
	return item, h, true
}

// TrimsReviewPatchRequest is the body of PATCH
// /trims-and-others/items/:id. Only the fields sent change.
type TrimsReviewPatchRequest struct {
	CctWaste *float64 `json:"cctWaste"`
	Approved *bool    `json:"approved"`
}

var errTrimsSubmitted = errors.New("this line is already submitted")

// PatchTrimsReviewItem handles PATCH /api/v0.1/trims-and-others/items/:id
// — sets a trim line's CCT waste and / or approval. Needs patch on the
// sheet; a submitted line can no longer change (409 trims_submitted).
// Returns the line as the details page shows it.
func PatchTrimsReviewItem(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var req TrimsReviewPatchRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if req.CctWaste == nil && req.Approved == nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "send cctWaste and / or approved")
		return
	}
	if req.CctWaste != nil && (*req.CctWaste < 0 || *req.CctWaste > 100) {
		httpx.Fail(c, http.StatusBadRequest, "invalid_cct_waste", "cctWaste must be between 0 and 100")
		return
	}
	item, h, ok := loadTrimsItem(c, claims, true)
	if !ok {
		return
	}

	var review models.TrimsReview
	err := config.DB.WithContext(c.Request.Context()).Transaction(func(tx *gorm.DB) error {
		var err error
		review, err = findOrInitTrimsReview(tx, item)
		if err != nil {
			return err
		}
		if review.SubmittedAt != nil {
			return errTrimsSubmitted
		}
		if req.CctWaste != nil {
			v := *req.CctWaste
			review.CctWaste = &v
		}
		if req.Approved != nil {
			review.Approved = *req.Approved
		}
		review.UpdatedByID, review.UpdatedByName = claims.UserID, claims.Name
		if err := tx.Save(&review).Error; err != nil {
			return err
		}
		item.ApprovedConsumption, err = syncTrimsApprovedConsumption(tx, item, review)
		return err
	})
	if errors.Is(err, errTrimsSubmitted) {
		httpx.Fail(c, http.StatusConflict, "trims_submitted", err.Error())
		return
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}
	var qs []models.ItemQuery
	if err := config.DB.WithContext(c.Request.Context()).Where("item_id = ?", item.ID).Order("id ASC").Find(&qs).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	delivery := ""
	if ship, ok := parseShipmentDate(h.Shipment); ok {
		delivery = ship.Format("2006-01-02")
	}
	c.JSON(http.StatusOK, toTrimsReviewItem(item, review, true, qs, delivery))
}

// findOrInitTrimsReview loads a line's review, or a new unsaved one that
// starts approved with the costed waste.
// syncTrimsApprovedConsumption copies a saved review onto its cost sheet
// item's Approved Consumption, which the Cost Details item popup shows
// under Consumption Information: an approved line gets its CCT waste (the
// costed wastage while Consumption Control has not changed it), a line not
// approved gets 0 ("not recorded yet"). It writes the one column without
// hooks or a version bump, like the other flows that fill these fields.
// Returns the value written.
func syncTrimsApprovedConsumption(tx *gorm.DB, item models.Item, review models.TrimsReview) (float64, error) {
	v := 0.0
	if review.Approved {
		v = item.Wastage
		if review.CctWaste != nil {
			v = *review.CctWaste
		}
	}
	err := tx.Model(&models.Item{}).Where("id = ?", item.ID).
		UpdateColumn("approved_consumption", v).Error
	return v, err
}

func findOrInitTrimsReview(tx *gorm.DB, item models.Item) (models.TrimsReview, error) {
	var review models.TrimsReview
	err := tx.Where("item_id = ?", item.ID).First(&review).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return models.TrimsReview{ItemID: item.ID, CostSheetID: item.CostSheetID, Approved: true}, nil
	}
	return review, err
}

// TrimsSubmitRequest is the body of POST /trims-and-others/:id/submit (and
// /trims-and-others/order-book/:id/submit).
//
// Items carries the values the details page edited in place — each line's
// CCT waste and / or approval — and submits those lines with them, all in
// one transaction. ItemIDs submits lines as they are saved. Lines named in
// both are submitted once. With neither, every line of the sheet not yet
// submitted is submitted (Submit All with nothing ticked).
type TrimsSubmitRequest struct {
	ItemIDs []uint             `json:"itemIds"`
	Items   []TrimsSubmitValue `json:"items"`
}

// TrimsSubmitValue is one edited line sent with a submit.
type TrimsSubmitValue struct {
	ItemID   uint     `json:"itemId"`
	CctWaste *float64 `json:"cctWaste"`
	Approved *bool    `json:"approved"`
}

// TrimsSubmitResponse reports what a submit did.
type TrimsSubmitResponse struct {
	Submitted        int       `json:"submitted"`
	AlreadySubmitted int       `json:"alreadySubmitted"`
	SubmittedAt      time.Time `json:"submittedAt"`
	ItemIDs          []uint    `json:"itemIds"` // the lines submitted now
}

// SubmitTrimsReview handles POST /api/v0.1/trims-and-others/:id/submit —
// submits trim lines of cost sheet :id with their CCT waste and approval.
// Needs patch on the sheet. Lines already submitted are left as they are
// (an edited value sent for one is a 409); an id that is not a trim line
// of this sheet is a 400.
func SubmitTrimsReview(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	submitTrims(c, claims, id)
}

// SubmitTrimsReviewByOrderBook handles POST
// /api/v0.1/trims-and-others/order-book/:id/submit — SubmitTrimsReview for
// order book :id's cost sheet.
func SubmitTrimsReviewByOrderBook(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	sheetID, ok := orderBookTrimsSheet(c)
	if !ok {
		return
	}
	submitTrims(c, claims, sheetID)
}

func submitTrims(c *gin.Context, claims *authn.Claims, id uint) {
	var req TrimsSubmitRequest
	if c.Request.ContentLength != 0 {
		if err := c.ShouldBindJSON(&req); err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
			return
		}
	}
	values := map[uint]TrimsSubmitValue{}
	wantIDs := uniqueUints(req.ItemIDs)
	for _, v := range req.Items {
		if v.ItemID == 0 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_item", "every item needs an itemId")
			return
		}
		if v.CctWaste != nil && (*v.CctWaste < 0 || *v.CctWaste > 100) {
			httpx.Fail(c, http.StatusBadRequest, "invalid_cct_waste", "cctWaste must be between 0 and 100")
			return
		}
		values[v.ItemID] = v
		wantIDs[v.ItemID] = struct{}{}
	}
	_, canEdit, ok := loadTrimsSheet(c, claims, id)
	if !ok {
		return
	}
	if !canEdit {
		forbidCostSheetAction(c)
		return
	}

	db := config.DB.WithContext(c.Request.Context())
	var lines []models.Item
	q := db.Where("cost_sheet_id = ? AND category IN ? AND visibility = ?", id, trimsCategories, true)
	if len(wantIDs) > 0 {
		ids := make([]uint, 0, len(wantIDs))
		for itemID := range wantIDs {
			ids = append(ids, itemID)
		}
		q = q.Where("id IN ?", ids)
	}
	if err := q.Order("id ASC").Find(&lines).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if len(wantIDs) > 0 && len(lines) != len(wantIDs) {
		httpx.Fail(c, http.StatusBadRequest, "invalid_item", "every item must be a trim line of this cost sheet")
		return
	}
	if len(lines) == 0 {
		httpx.Fail(c, http.StatusBadRequest, "nothing_to_submit", "this cost sheet has no trim lines")
		return
	}

	name, err := callerName(c, claims)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out := TrimsSubmitResponse{SubmittedAt: time.Now(), ItemIDs: []uint{}}
	err = db.Transaction(func(tx *gorm.DB) error {
		for _, l := range lines {
			review, err := findOrInitTrimsReview(tx, l)
			if err != nil {
				return err
			}
			v, edited := values[l.ID]
			if review.SubmittedAt != nil {
				if edited && (v.CctWaste != nil || v.Approved != nil) {
					return errTrimsSubmitted
				}
				out.AlreadySubmitted++
				continue
			}
			if v.CctWaste != nil {
				w := *v.CctWaste
				review.CctWaste = &w
			}
			if v.Approved != nil {
				review.Approved = *v.Approved
			}
			at := out.SubmittedAt
			review.SubmittedAt = &at
			review.SubmittedByID, review.SubmittedByName = claims.UserID, name
			review.Status = models.ReviewStatusCadApproved
			review.UpdatedByID, review.UpdatedByName = claims.UserID, claims.Name
			if err := tx.Save(&review).Error; err != nil {
				return err
			}
			if _, err := syncTrimsApprovedConsumption(tx, l, review); err != nil {
				return err
			}
			out.Submitted++
			out.ItemIDs = append(out.ItemIDs, l.ID)
		}
		return nil
	})
	if errors.Is(err, errTrimsSubmitted) {
		httpx.Fail(c, http.StatusConflict, "trims_submitted", "a line sent with new values is already submitted")
		return
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// ---------------------------------------------------------------------------
// Queries
// ---------------------------------------------------------------------------

// ItemQueryDTO is one query of the query / response dialog.
type ItemQueryDTO struct {
	ID             uint       `json:"id"`
	ItemID         uint       `json:"itemId"`
	Title          string     `json:"title"`
	Description    string     `json:"description"`
	AskedByID      uint       `json:"askedById"`
	AskedByName    string     `json:"askedByName"`
	AskedAt        time.Time  `json:"askedAt"`
	Answer         string     `json:"answer"`
	AnsweredByID   uint       `json:"answeredById"`
	AnsweredByName string     `json:"answeredByName"`
	AnsweredAt     *time.Time `json:"answeredAt"`
	AttachmentURL  string     `json:"attachmentUrl"`
	AttachmentName string     `json:"attachmentName"`
	AttachmentSize int64      `json:"attachmentSize"`
	Answered       bool       `json:"answered"`
	HasUnread      bool       `json:"hasUnread"`
	Confirmed      bool       `json:"confirmed"`
	ConfirmedAt    *time.Time `json:"confirmedAt"`
}

func toItemQueryDTO(q models.ItemQuery) ItemQueryDTO {
	return ItemQueryDTO{
		ID: q.ID, ItemID: q.ItemID, Title: q.Title, Description: q.Description,
		AskedByID: q.AskedByID, AskedByName: q.AskedByName, AskedAt: q.AskedAt,
		Answer: q.Answer, AnsweredByID: q.AnsweredByID, AnsweredByName: q.AnsweredByName, AnsweredAt: q.AnsweredAt,
		AttachmentURL: q.AttachmentURL, AttachmentName: q.AttachmentName, AttachmentSize: q.AttachmentSize,
		Answered:  q.AnsweredAt != nil,
		HasUnread: q.AnsweredAt != nil && q.AnswerReadAt == nil,
		Confirmed: q.Confirmed, ConfirmedAt: q.ConfirmedAt,
	}
}

// GetItemQueries handles GET /api/v0.1/trims-and-others/items/:id/queries
// — every query raised on trim line :id, oldest first.
func GetItemQueries(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	item, _, ok := loadTrimsItem(c, claims, false)
	if !ok {
		return
	}
	writeItemQueries(c, item.ID)
}

// writeItemQueries answers every query raised on line itemID, oldest
// first. The caller has already checked access to the line's sheet.
func writeItemQueries(c *gin.Context, itemID uint) {
	var qs []models.ItemQuery
	if err := config.DB.WithContext(c.Request.Context()).Where("item_id = ?", itemID).Order("id ASC").Find(&qs).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	out := make([]ItemQueryDTO, 0, len(qs))
	for _, q := range qs {
		out = append(out, toItemQueryDTO(q))
	}
	c.JSON(http.StatusOK, gin.H{"items": out})
}

// ItemQueryCreateRequest is the body of POST
// /trims-and-others/items/:id/queries and POST /fabric-reviews/:id/queries.
type ItemQueryCreateRequest struct {
	Title       string `json:"title"`
	Description string `json:"description"`
}

// maxItemQueryTitleLength matches models.ItemQuery.Title's column size.
const maxItemQueryTitleLength = 150

// bindItemQueryCreate reads and validates a new query's body, writing the
// 400 itself. The title is free text: the screens offer the line's field
// names, but a user may type a new one.
func bindItemQueryCreate(c *gin.Context) (ItemQueryCreateRequest, bool) {
	var req ItemQueryCreateRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return req, false
	}
	req.Title, req.Description = strings.TrimSpace(req.Title), strings.TrimSpace(req.Description)
	switch {
	case req.Title == "":
		httpx.Fail(c, http.StatusBadRequest, "invalid_title", "title is required")
		return req, false
	case len(req.Title) > maxItemQueryTitleLength:
		httpx.Fail(c, http.StatusBadRequest, "invalid_title", "title must be at most 150 characters")
		return req, false
	case req.Description == "":
		httpx.Fail(c, http.StatusBadRequest, "invalid_description", "description is required")
		return req, false
	}
	return req, true
}

// createItemQuery stores req as a new query on item, asked by the caller,
// and answers 201 with it. The caller has already checked access.
func createItemQuery(c *gin.Context, claims *authn.Claims, item models.Item, req ItemQueryCreateRequest) {
	q := models.ItemQuery{
		ItemID: item.ID, CostSheetID: item.CostSheetID,
		Title: req.Title, Description: req.Description,
		AskedByID: claims.UserID, AskedByName: claims.Name, AskedAt: time.Now(),
	}
	if err := config.DB.WithContext(c.Request.Context()).Create(&q).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusCreated, toItemQueryDTO(q))
}

// CreateItemQuery handles POST /api/v0.1/trims-and-others/items/:id/queries
// — raises a query on trim line :id. Needs view on the sheet.
func CreateItemQuery(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	req, ok := bindItemQueryCreate(c)
	if !ok {
		return
	}
	item, _, ok := loadTrimsItem(c, claims, false)
	if !ok {
		return
	}
	createItemQuery(c, claims, item, req)
}

// loadItemQuery reads query :id and checks the caller may view its sheet.
func loadItemQuery(c *gin.Context, claims *authn.Claims) (models.ItemQuery, bool) {
	var q models.ItemQuery
	id, ok := parseIDParam(c)
	if !ok {
		return q, false
	}
	if err := config.DB.WithContext(c.Request.Context()).First(&q, id).Error; err != nil {
		writeServiceError(c, err)
		return q, false
	}
	if _, _, ok := loadTrimsSheet(c, claims, q.CostSheetID); !ok {
		return q, false
	}
	return q, true
}

// ItemQueryAnswerRequest is the body of POST /item-queries/:id/answer. The
// attachment is uploaded first through POST /upload/firebase.
type ItemQueryAnswerRequest struct {
	Answer         string `json:"answer"`
	AttachmentURL  string `json:"attachmentUrl"`
	AttachmentName string `json:"attachmentName"`
	AttachmentSize int64  `json:"attachmentSize"`
}

// AnswerItemQuery handles POST /api/v0.1/item-queries/:id/answer — the
// merchandiser's answer. Answering again replaces the answer and marks it
// unread; a confirmed query can no longer be answered (409).
func AnswerItemQuery(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var req ItemQueryAnswerRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	req.Answer, req.AttachmentURL = strings.TrimSpace(req.Answer), strings.TrimSpace(req.AttachmentURL)
	if req.Answer == "" && req.AttachmentURL == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_answer", "send an answer or an attachment")
		return
	}
	if req.AttachmentSize < 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_attachment", "attachmentSize must not be negative")
		return
	}
	q, ok := loadItemQuery(c, claims)
	if !ok {
		return
	}
	if q.Confirmed {
		httpx.Fail(c, http.StatusConflict, "query_confirmed", "this query is already confirmed")
		return
	}
	now := time.Now()
	q.Answer = req.Answer
	q.AnsweredByID, q.AnsweredByName, q.AnsweredAt = claims.UserID, claims.Name, &now
	q.AttachmentURL, q.AttachmentName, q.AttachmentSize = req.AttachmentURL, strings.TrimSpace(req.AttachmentName), req.AttachmentSize
	q.AnswerReadAt = nil
	if err := config.DB.WithContext(c.Request.Context()).Save(&q).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, toItemQueryDTO(q))
}

// MarkItemQueryRead handles POST /api/v0.1/item-queries/:id/read — the
// asker's side opened the answer. The one who answered opening it changes
// nothing, nor does reading an unanswered query.
func MarkItemQueryRead(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	q, ok := loadItemQuery(c, claims)
	if !ok {
		return
	}
	if q.AnsweredAt != nil && q.AnswerReadAt == nil && q.AnsweredByID != claims.UserID {
		now := time.Now()
		q.AnswerReadAt = &now
		if err := config.DB.WithContext(c.Request.Context()).Model(&q).Update("answer_read_at", now).Error; err != nil {
			writeServiceError(c, err)
			return
		}
	}
	c.JSON(http.StatusOK, toItemQueryDTO(q))
}

// ConfirmItemQuery handles POST /api/v0.1/item-queries/:id/confirm — the
// asker accepts the answer, which closes the query. Only an answered
// query can be confirmed (409 otherwise).
func ConfirmItemQuery(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	q, ok := loadItemQuery(c, claims)
	if !ok {
		return
	}
	if q.AnsweredAt == nil {
		httpx.Fail(c, http.StatusConflict, "query_unanswered", "only an answered query can be confirmed")
		return
	}
	if !q.Confirmed {
		now := time.Now()
		q.Confirmed, q.ConfirmedAt = true, &now
		if q.AnswerReadAt == nil {
			q.AnswerReadAt = &now
		}
		if err := config.DB.WithContext(c.Request.Context()).Save(&q).Error; err != nil {
			writeServiceError(c, err)
			return
		}
	}
	c.JSON(http.StatusOK, toItemQueryDTO(q))
}

// ---------------------------------------------------------------------------
// helpers
// ---------------------------------------------------------------------------

// parsePageParams reads ?page= / ?pageSize= the way every paged list does.
func parsePageParams(c *gin.Context) (page, pageSize int) {
	page, _ = strconv.Atoi(c.DefaultQuery("page", "1"))
	if page < 1 {
		page = 1
	}
	pageSize, _ = strconv.Atoi(c.DefaultQuery("pageSize", strconv.Itoa(dbmodel.DefaultPageSize)))
	switch {
	case pageSize < 1:
		pageSize = dbmodel.DefaultPageSize
	case pageSize > dbmodel.MaxPageSize:
		pageSize = dbmodel.MaxPageSize
	}
	return page, pageSize
}

func splitCSV(s string) []string {
	var out []string
	for _, v := range strings.Split(s, ",") {
		if v = strings.TrimSpace(v); v != "" {
			out = append(out, v)
		}
	}
	return out
}

func uniqueUints(ids []uint) map[uint]struct{} {
	out := make(map[uint]struct{}, len(ids))
	for _, id := range ids {
		out[id] = struct{}{}
	}
	return out
}
