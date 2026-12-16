package controllers

// OrderBook's bespoke read endpoints. Everything else about /orderbook
// (GET/POST/PUT/PATCH/DELETE) is still the generic BaseController wired by
// registerScoped in registry.go; this file only adds what that can't
// express.

import (
	"encoding/json"
	"errors"
	"net/http"
	"time"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/merchantdashboard"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// orderBookController is set once NewGenericControllers(db) runs (see
// registry.go), same as poOrderBookController.
var orderBookController *BaseController[models.OrderBook, *models.OrderBook, dto.OrderBookSummaryDTO]

// draftOrderStatuses are the Order Book status codes for an order still
// being drafted (texora360/lib/model/status/statusmap.dart: 20, 24, 25,
// 26). A draft isn't a booked order yet, so it can't have a pending task.
var draftOrderStatuses = merchantdashboard.DraftOrderStatuses()

// applyListScope narrows q to the rows the caller may list: their own rows
// by default, every row with ?scope=all — the same gate as
// GenericService.ListMine/ListAll (dbmodel/service.go), for handlers that
// bypass those methods to run an unpaginated or aggregated read. table is
// the (possibly aliased) table q selects from. On a denied caller it has
// already written the 401/403 and returns false.
//
// A partial user (access groups) also only gets rows of their buyers:
// table.buyer_id is ANDed on.
func applyListScope(c *gin.Context, policy dbmodel.AccessPolicy, q *gorm.DB, table, noun string) (*gorm.DB, bool) {
	scoped, ok := applyListScopeByGroup(c, policy, q, table, noun)
	if !ok {
		return nil, false
	}
	claims, _ := requireClaims(c)
	ids, restricted := dbmodel.BuyerScopeFor(c.Request.Context(), policy, claims.UserID)
	if !restricted {
		return scoped, true
	}
	return dbmodel.RestrictToBuyers(scoped, table+".buyer_id", ids), true
}

func applyFactoryListScope(c *gin.Context, policy dbmodel.AccessPolicy, q *gorm.DB, factoryExpr string) *gorm.DB {
	claims, _ := requireClaims(c)
	ids, restricted := dbmodel.FactoryScopeFor(c.Request.Context(), policy, claims.UserID)
	if !restricted {
		return q
	}
	return rbac.FactoryNameFilter(factoryExpr)(q, ids)
}

// applyListScopeByGroup is applyListScope without the access group filter.
func applyListScopeByGroup(c *gin.Context, policy dbmodel.AccessPolicy, q *gorm.DB, table, noun string) (*gorm.DB, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return nil, false
	}
	scopeAll := c.Query("scope") == "all"
	mode := dbmodel.ListModeMine
	if scopeAll {
		mode = dbmodel.ListModeAll
	}
	if scope, allowed, handled := dbmodel.ScopeFor(c.Request.Context(), policy, claims.UserID, mode); handled {
		if !allowed {
			httpx.Fail(c, http.StatusForbidden, "forbidden", "not allowed to list "+noun)
			return nil, false
		}
		return scope(q, table, ""), true
	}
	switch {
	case scopeAll && (policy.Can == nil || !policy.Can(claims.Role, dbmodel.ActionViewAll)):
		httpx.Fail(c, http.StatusForbidden, "forbidden", "not allowed to list "+noun)
		return nil, false
	case !scopeAll && (policy.Can == nil ||
		(!policy.Can(claims.Role, dbmodel.ActionViewLess) && !policy.Can(claims.Role, dbmodel.ActionViewAll))):
		httpx.Fail(c, http.StatusForbidden, "forbidden", "not allowed to list "+noun)
		return nil, false
	}
	if !scopeAll {
		q = q.Where(table+".ou_id = ?", claims.UserID)
	}
	return q, true
}

// GetOrderBookPendingBreakdown handles GET
// /api/v0.1/orderbook/pending-breakdown — the Merchandising Dashboard's
// "Order Breakdown" open tasks: every booked (non-draft) order saved with
// "Add size later" (models.OrderBook.SizeLater) whose size breakdown hasn't
// been given yet, oldest first, each with its POs rolled up the same way
// GetPoOrderBookOrderSummaries does.
//
// Scoped like the Order Book list (own orders by default, ?scope=all with
// costsheet:view.all). Not paginated: it's bounded by how many orders are
// waiting on a breakdown, and an order leaves the list as soon as it's
// saved with sizes.
func GetOrderBookPendingBreakdown(c *gin.Context) {
	q := config.DB.Table("orderbook AS ob").
		Select("ob.id, ob.style_num, ob.buyer_id, ob.buyer_name, ob.brand, ob.factory, ob.status, ob.colour, ob.created_at, ob.created_by_name, COALESCE(cs.order_no, '') AS cs_number").
		Joins("LEFT JOIN cost_sheets AS cs ON cs.order_book_id = ob.id AND cs.deleted_at IS NULL").
		Where("ob.deleted_at IS NULL AND ob.size_later = ? AND ob.status NOT IN ?", true, draftOrderStatuses).
		Order("ob.created_at, ob.id")
	q, ok := applyListScope(c, orderBookController.Service.Policy, q, "ob", "orders")
	if !ok {
		return
	}
	q = applyFactoryListScope(c, orderBookController.Service.Policy, q, "ob.factory")
	var orders []struct {
		ID            uint
		StyleNum      string
		BuyerID       uint
		BuyerName     string
		Brand         string
		Factory       string
		Status        string
		Colour        []byte
		CreatedAt     time.Time
		CreatedByName string
		CSNumber      string
	}
	if err := q.Find(&orders).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	out := make([]dto.OrderBookPendingBreakdownDTO, 0, len(orders))
	if len(orders) == 0 {
		httpx.OK(c, out)
		return
	}
	ids := make([]uint, len(orders))
	for i, o := range orders {
		ids[i] = o.ID
	}
	// The order's POs, rolled up as the Order Book lists them (shared with
	// the Merchant Dashboard's Order Breakdown).
	byOrder, err := merchantdashboard.RollupPOs(config.DB, ids, merchantdashboard.POsListed, nil)
	if errors.Is(err, merchantdashboard.ErrBadMatrix) {
		httpx.Fail(c, http.StatusInternalServerError, "internal_error", "failed to read a PO's matrix")
		return
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}

	now := time.Now()
	for _, o := range orders {
		row := dto.OrderBookPendingBreakdownDTO{
			OrderBookID: o.ID, CSNumber: o.CSNumber, StyleNum: o.StyleNum, BuyerID: o.BuyerID, BuyerName: o.BuyerName,
			Brand: o.Brand, Factory: o.Factory, Status: o.Status, Colour: []string{}, PoNumbers: []string{},
			CreatedAt: o.CreatedAt, CreatedByName: o.CreatedByName,
			DaysPending: int(now.Sub(o.CreatedAt).Hours() / 24),
		}
		if len(o.Colour) > 0 {
			_ = json.Unmarshal(o.Colour, &row.Colour) // validated on save
		}
		if a, ok := byOrder[o.ID]; ok {
			row.PoNumbers, row.OrderQty, row.Pcd = a.PoNumbers, a.Qty, a.EarliestPcd
			row.ShipDate, row.SalesContractNumber = a.EarliestShip, a.SalesContractNumber
		}
		out = append(out, row)
	}
	httpx.OK(c, out)
}

func cascadeDeleteOrderBookChildren(tx *gorm.DB, orderBookID uint) error {
	var poIDs []uint
	if err := tx.Model(&models.PoOrderBook{}).Where("order_book_id = ?", orderBookID).Pluck("id", &poIDs).Error; err != nil {
		return err
	}
	crs := tx.Where("order_book_id = ?", orderBookID)
	if len(poIDs) > 0 {
		crs = tx.Where("order_book_id = ? OR po_id IN ?", orderBookID, poIDs)
	}
	if err := crs.Delete(&models.PoChangeRequest{}).Error; err != nil {
		return err
	}
	if err := tx.Where("order_book_id = ?", orderBookID).Delete(&models.PoOrderBook{}).Error; err != nil {
		return err
	}

	var costSheetIDs []uint
	if err := tx.Model(&models.CostSheet{}).Where("order_book_id = ?", orderBookID).Pluck("id", &costSheetIDs).Error; err != nil {
		return err
	}
	logs := tx.Where("order_book_id = ?", orderBookID)
	if len(costSheetIDs) > 0 {
		logs = tx.Where("order_book_id = ? OR cost_sheet_id IN ?", orderBookID, costSheetIDs)
	}
	if err := logs.Delete(&models.RevisionLogUpdateOrder{}).Error; err != nil {
		return err
	}
	for _, id := range costSheetIDs {
		if err := cascadeDeleteCostSheetChildren(tx, id); err != nil {
			return err
		}
	}
	if len(costSheetIDs) > 0 {
		if err := tx.Where("id IN ?", costSheetIDs).Delete(&models.CostSheet{}).Error; err != nil {
			return err
		}
	}
	return nil
}
