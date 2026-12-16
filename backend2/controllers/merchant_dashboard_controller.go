package controllers

import (
	"net/http"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/merchantdashboard"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/httpx"
)

// merchantScope builds the Merchant Dashboard's scope: the cost sheets and
// the orders the caller may list, as the cost sheet and Order Book lists
// scope them. On a denied caller it has already written the 403 and
// returns false.
func merchantScope(c *gin.Context, claims *authn.Claims) (merchantdashboard.Scope, bool) {
	sheets, ok := scopeCostSheetList(c, claims, config.DB.Table("cost_sheets").
		Select("cost_sheets.id").Where("cost_sheets.deleted_at IS NULL"))
	if !ok {
		return merchantdashboard.Scope{}, false
	}
	orders, ok := scopeCostSheetTable(c, claims, config.DB.Table("orderbook").
		Select("orderbook.id").Where("orderbook.deleted_at IS NULL"), "orderbook", "", "orderbook.ou_id")
	if !ok {
		return merchantdashboard.Scope{}, false
	}
	// Session: the dashboard uses both subqueries in many queries.
	return merchantdashboard.Scope{
		Sheets: sheets.Session(&gorm.Session{}),
		Orders: orders.Session(&gorm.Session{}),
	}, true
}

// merchantFilter reads the dashboard header's filters: ?buyerId= (a
// buyer's id; #1855), ?buyer= (a buyer's name, for callers that don't send
// the id) and ?factory=. A bad buyerId has written the 400 and returns
// false.
func merchantFilter(c *gin.Context) (merchantdashboard.Filter, bool) {
	f := merchantdashboard.Filter{Buyer: c.Query("buyer"), Factory: c.Query("factory")}
	if raw := c.Query("buyerId"); raw != "" {
		id, err := strconv.ParseUint(raw, 10, 64)
		if err != nil || id == 0 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_buyer_id", "buyerId must be a positive integer")
			return f, false
		}
		f.BuyerID = uint(id)
	}
	return f, true
}

// GetMerchantDashboard handles GET /api/v0.1/merchant/dashboard
// ?scope=&buyerId=&buyer=&factory=&limit= — the whole Merchandising
// Dashboard in one read (internal/merchantdashboard,
// docs/merchant-dashboard.md): the stat cards, and Cost Sheet Data, Order
// Breakdown, Price Approval, Conversation and the Order Track List, each
// with its counts and its first limit rows (default 10, at most 50). A
// section's "View All" opens its list page.
//
// Scoped like the cost sheet list: the caller's own rows by default,
// ?scope=all for everything their groups hold costsheet:view.all on (a
// Head of Merchant over their merchants). It only reads; the actions stay
// on their own endpoints, and a chat is marked read with
// POST /cost-sheets/:id/messages/read.
func GetMerchantDashboard(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	limit := merchantdashboard.DefaultLimit
	if raw := c.Query("limit"); raw != "" {
		v, err := strconv.Atoi(raw)
		if err != nil || v < 1 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_limit", "limit must be a positive integer")
			return
		}
		limit = v // Build caps it at merchantdashboard.MaxLimit
	}
	filter, ok := merchantFilter(c)
	if !ok {
		return
	}
	scope, ok := merchantScope(c, claims)
	if !ok {
		return
	}
	out, err := merchantdashboard.Build(config.DB, scope, filter, claims.UserID, limit, time.Now())
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, out)
}

// GetMerchantDashboardStats handles GET /api/v0.1/merchant/dashboard/stats
// ?scope=&buyerId=&buyer=&factory=. It returns only the six merchant
// stat-card values.
func GetMerchantDashboardStats(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	filter, ok := merchantFilter(c)
	if !ok {
		return
	}
	scope, ok := merchantScope(c, claims)
	if !ok {
		return
	}
	out, err := merchantdashboard.BuildStats(config.DB, scope, filter)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, out)
}
