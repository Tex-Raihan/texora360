package controllers

// PoOrderBook: named handler functions for routes/routes.go to wire
// /po-orderbook explicitly (GET/POST/PUT/PATCH/DELETE), the same visible
// style as CostSheet/Buyer's routes, instead of the generic
// BaseController.RegisterRoutes helper the rest of registry.go's models
// use.
//
// Each one is a thin delegation onto poOrderBookController (built once, in
// NewGenericControllers below) — the actual request handling (validation,
// costSheetScoped access checks, DTO mapping) is still GenericService's,
// unchanged from every other model on this scheme (see generic.go). This
// file only exists to give /po-orderbook named functions to call from
// routes.go, not to reimplement that logic — GetPoOrderBookSummaries'
// ?orderBookId= handling and GetPoOrderBookOrderSummaries are the two
// exceptions: the former still goes through BaseController.listFiltered,
// the latter queries and aggregates directly since it deliberately isn't
// paginated (see its own doc comment).

import (
	"encoding/json"
	"net/http"
	"sort"
	"strconv"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/models"

	"github.com/gin-gonic/gin"
)

// poOrderBookController is set once NewGenericControllers(db) runs (see
// registry.go) — every handler below is a no-op until then, so
// RegisterRoutes must be called (as routes.go already does) before the
// server starts accepting requests.
var poOrderBookController *BaseController[models.PoOrderBook, *models.PoOrderBook, dto.PoOrderBookSummaryDTO]

// GetPoOrderBookSummaries handles GET /api/v0.1/po-orderbook — the list of
// PO rows the caller can see (scoped the same way every costSheetScoped
// model is: own rows by default, ?scope=all with costsheet:view.all).
//
// ?orderBookId= narrows the result to one Order Book row's own POs — the
// Order Book Details page and the New/Edit Order form both need exactly
// that, and asking the server for it directly (rather than fetching a
// page of every caller's POs and filtering client-side by orderBookId)
// means the order's POs show up regardless of how many other POs exist or
// how they sort.
func GetPoOrderBookSummaries(c *gin.Context) {
	var filters []dbmodel.Filter
	if s := c.Query("orderBookId"); s != "" {
		id, err := strconv.ParseUint(s, 10, 64)
		if err != nil || id == 0 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_order_book_id", "orderBookId must be a positive integer")
			return
		}
		filters = append(filters, dbmodel.Filter{Key: "order_book_id", Value: uint(id)})
	}
	if c.Query("scope") == "approval" {
		getPoOrderBookApprovalScope(c, filters)
		return
	}
	poOrderBookController.listFiltered(c, filters)
}

// getPoOrderBookApprovalScope lets an approver open the order from their
// queue and see all of its POs, without granting them the global view-all
// permission. Access is limited to an order that has been through the
// approval workflow: at least one of its POs was submitted for approval, or
// an edit request was raised on it.
func getPoOrderBookApprovalScope(c *gin.Context, filters []dbmodel.Filter) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	if len(filters) != 1 || !hasPoApprovalPermission(claims.Role) {
		httpx.Fail(c, http.StatusForbidden, "forbidden", "approval scope requires an order and PO approval permission")
		return
	}

	// Once the order has reached the approvers it stays viewable, whatever
	// status its POs have now. Checking only for a PO still waiting at the
	// caller's stage locked the approver out on the very next reload after
	// they approved or rejected it from the details page. submitted_at is
	// stamped on submit and never cleared, so it survives later decisions;
	// POs approved together with their cost sheet never reach the approvers
	// and don't count, and draft-only orders stay hidden.
	orderBookID := filters[0].Value.(uint)
	ctx := c.Request.Context()
	var reached int64
	if err := config.DB.WithContext(ctx).
		Model(&models.PoOrderBook{}).
		Where("order_book_id = ? AND submitted_at IS NOT NULL", orderBookID).
		Count(&reached).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if reached == 0 {
		if err := config.DB.WithContext(ctx).
			Model(&models.PoChangeRequest{}).
			Where("order_book_id = ?", orderBookID).
			Count(&reached).Error; err != nil {
			writeServiceError(c, err)
			return
		}
	}
	if reached == 0 {
		httpx.Fail(c, http.StatusForbidden, "forbidden", "the order has not been sent for PO approval")
		return
	}

	page, _ := strconv.Atoi(c.DefaultQuery("page", "1"))
	pageSize, _ := strconv.Atoi(c.DefaultQuery("pageSize", strconv.Itoa(dbmodel.DefaultPageSize)))
	if page < 1 {
		page = 1
	}
	if pageSize < 1 {
		pageSize = dbmodel.DefaultPageSize
	} else if pageSize > dbmodel.MaxPageSize {
		pageSize = dbmodel.MaxPageSize
	}

	query := config.DB.WithContext(c.Request.Context()).
		Model(&models.PoOrderBook{}).
		Where("order_book_id = ?", orderBookID)
	var total int64
	if err := query.Count(&total).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	var pos []models.PoOrderBook
	if err := query.Order("id ASC").
		Offset((page - 1) * pageSize).
		Limit(pageSize).
		Find(&pos).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	items := make([]dto.PoOrderBookSummaryDTO, len(pos))
	for i := range pos {
		items[i] = dto.ToPoOrderBookSummaryDTO(&pos[i])
	}
	httpx.OK(c, dbmodel.Page[dto.PoOrderBookSummaryDTO]{
		Items: items, Page: page, PageSize: pageSize, TotalCount: total,
	})
}

// GetPoOrderBookOrderSummaries handles GET /api/v0.1/po-orderbook/summary
// — one row per Order Book id, with that order's own POs rolled up (see
// dto.PoOrderBookOrderSummaryDTO): PO numbers, Order Qty, earliest PCD/ship
// date. Built for the Order Book list page, which needs this for every
// order it shows at once — computed here, grouped by order_book_id, so the
// response is bounded by how many *orders* the caller can see, not by how
// many POs exist. That matters because GET /po-orderbook is paginated
// (100 rows max per page): fetching one page of raw POs and correlating
// them client-side, keyed by orderBookId — which is what the list page
// used to do — silently drops an order's data once its POs fall outside
// that page. (GetPoOrderBookSummaries's ?orderBookId= fixes the same class
// of bug for a single order, on the Order Book Details / Edit Order pages,
// where the raw PO rows themselves are actually needed.)
//
// Scoped like GetPoOrderBookSummaries: the caller's own POs by default,
// ?scope=all with costsheet:view.all. Deliberately not paginated (see
// above) — every scoped, non-deleted PO is read and aggregated in one go.
func GetPoOrderBookOrderSummaries(c *gin.Context) {
	var rows []struct {
		OrderBookID uint
		PoNumber    string
		Pcd         string
		ShipDate    string
		Matrix      []byte
		PoValue     float64
		Status      string
		Counts      int
	}
	// Superseded and Cancelled POs drop out of the roll-up: a superseded one
	// has been replaced by a new PO (counting both would double the qty).
	// Counts marks the POs the cost sheet is costed on (models.PoCountsSQL).
	q := config.DB.Table("po_orderbook").
		Select("order_book_id, po_number, pcd, ship_date, matrix, po_value, status, " +
			"CASE WHEN " + models.PoCountsSQL("po_orderbook") + " THEN 1 ELSE 0 END AS counts").
		Where("deleted_at IS NULL").
		Where(models.PoVisibleSQL("po_orderbook"))
	q, ok := applyListScope(c, poOrderBookController.Service.Policy, q, "po_orderbook", "purchase orders")
	if !ok {
		return
	}
	if err := q.Find(&rows).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	type acc struct {
		poNumbers []string
		qty       int
		costedQty int
		pcd       string
		shipDate  string
		value     float64
		statuses  map[string]int
	}
	byOrder := map[uint]*acc{}
	var order []uint
	for _, r := range rows {
		a, ok := byOrder[r.OrderBookID]
		if !ok {
			a = &acc{statuses: map[string]int{}}
			byOrder[r.OrderBookID] = a
			order = append(order, r.OrderBookID)
		}
		if r.PoNumber != "" {
			a.poNumbers = append(a.poNumbers, r.PoNumber)
		}
		a.statuses[models.NormalizePoStatus(r.Status)]++
		// A rejected PO is listed (the merchant corrects it from there) but
		// its pieces and value are not part of the order.
		rejected := r.Status == models.PoStatusRejected
		if !rejected {
			a.value += r.PoValue
		}
		if r.Pcd != "" && (a.pcd == "" || r.Pcd < a.pcd) {
			a.pcd = r.Pcd
		}
		if r.ShipDate != "" && (a.shipDate == "" || r.ShipDate < a.shipDate) {
			a.shipDate = r.ShipDate
		}
		if len(r.Matrix) == 0 {
			continue
		}
		var matrix []models.PoOrderBookMatrixEntry
		if err := json.Unmarshal(r.Matrix, &matrix); err != nil {
			httpx.Fail(c, http.StatusInternalServerError, "internal_error", "failed to read a PO's matrix")
			return
		}
		if rejected {
			continue
		}
		seenColours := map[string]bool{}
		for _, e := range matrix {
			if seenColours[e.RowKey()] {
				continue
			}
			seenColours[e.RowKey()] = true
			a.qty += e.OrderQty
			if r.Counts == 1 {
				a.costedQty += e.OrderQty
			}
		}
	}
	sort.Slice(order, func(i, j int) bool { return order[i] < order[j] })

	out := make([]dto.PoOrderBookOrderSummaryDTO, 0, len(order))
	for _, id := range order {
		a := byOrder[id]
		out = append(out, dto.PoOrderBookOrderSummaryDTO{
			OrderBookID: id, PoNumbers: a.poNumbers, OrderQty: a.qty, CostedQty: a.costedQty, Pcd: a.pcd, ShipDate: a.shipDate,
			TotalPoValue: models.PoValueFor(1, a.value), StatusCounts: a.statuses,
		})
	}
	httpx.OK(c, out)
}

// GetPoOrderBook handles GET /api/v0.1/po-orderbook/:id.
func GetPoOrderBook(c *gin.Context) { poOrderBookController.Get(c) }

// CreatePoOrderBook handles POST /api/v0.1/po-orderbook — requires
// costsheet:create (see registry.go's costSheetScoped policy).
func CreatePoOrderBook(c *gin.Context) { poOrderBookController.Create(c) }

// UpdatePoOrderBook handles PUT /api/v0.1/po-orderbook/:id — full replace.
func UpdatePoOrderBook(c *gin.Context) { poOrderBookController.Update(c) }

// PatchPoOrderBook handles PATCH /api/v0.1/po-orderbook/:id — partial
// update.
func PatchPoOrderBook(c *gin.Context) { poOrderBookController.Patch(c) }

// DeletePoOrderBook handles DELETE /api/v0.1/po-orderbook/:id —
// soft-delete.
func DeletePoOrderBook(c *gin.Context) { poOrderBookController.Delete(c) }
