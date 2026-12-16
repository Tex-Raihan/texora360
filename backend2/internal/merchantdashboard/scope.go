package merchantdashboard

import (
	"errors"
	"strings"

	"gorm.io/gorm"
)

// Scope is what the caller may see, as id subqueries the controller builds
// from the cost sheet access policy (own rows, or ?scope=all):
//   - Sheets selects cost_sheets.id;
//   - Orders selects orderbook.id.
//
// Both must be reusable (built with Session) because every section uses
// them in more than one query.
type Scope struct {
	Sheets *gorm.DB
	Orders *gorm.DB
}

// ErrNoScope is returned when the dashboard is asked for without a scope:
// a programming error, never a caller's.
var ErrNoScope = errors.New("merchant dashboard: scope is missing")

// Filter is the dashboard header's filters, each matching exactly
// (ignoring case and surrounding spaces). Searching and per-section
// filtering belong to the list pages the sections' "View All" opens.
type Filter struct {
	// BuyerID narrows to one buyer by its id (orders' and cost sheets'
	// buyer_id, #1855). Buyer, by name, is for callers that don't send
	// it; BuyerID wins when both are set.
	BuyerID uint
	Buyer   string
	Factory string
}

func (f Filter) normalized() Filter {
	return Filter{
		BuyerID: f.BuyerID,
		Buyer:   strings.ToLower(strings.TrimSpace(f.Buyer)),
		Factory: strings.ToLower(strings.TrimSpace(f.Factory)),
	}
}

// byBuyer narrows q to f's buyer: idColumn = f.BuyerID, else nameColumn
// matching f.Buyer (eq), else not at all.
func byBuyer(q *gorm.DB, idColumn, nameColumn string, f Filter) *gorm.DB {
	if f.BuyerID != 0 {
		return q.Where(idColumn+" = ?", f.BuyerID)
	}
	return eq(q, nameColumn, f.Buyer)
}

// eq narrows q to LOWER(TRIM(column)) = value when value is set.
func eq(q *gorm.DB, column, value string) *gorm.DB {
	if value == "" {
		return q
	}
	return q.Where("LOWER(TRIM(COALESCE("+column+", ''))) = ?", value)
}

// How many rows each section lists: the dashboard shows a section's first
// rows only; "View All" opens its list page.
const (
	DefaultLimit = 10
	MaxLimit     = 50
)

// clampLimit keeps limit within 1..MaxLimit, DefaultLimit when unset.
func clampLimit(limit int) int {
	switch {
	case limit < 1:
		return DefaultLimit
	case limit > MaxLimit:
		return MaxLimit
	}
	return limit
}

// draftOrderStatuses are the Order Book statuses of an order still being
// drafted (texora360/lib/model/status/statusmap.dart: 20, 24, 25, 26). A
// draft isn't a booked order yet, so the dashboard leaves it out.
var draftOrderStatuses = []string{"20_order_draft", "24_new_order", "25_repeat_order", "26_convert_order"}

// DraftOrderStatuses returns draftOrderStatuses (a copy).
func DraftOrderStatuses() []string { return append([]string{}, draftOrderStatuses...) }

// bookedOrders is the scoped, live, non-draft orders AS ob, narrowed by f.
func bookedOrders(db *gorm.DB, s Scope, f Filter) *gorm.DB {
	q := db.Table("orderbook AS ob").
		Where("ob.deleted_at IS NULL").
		Where("COALESCE(ob.status, '') NOT IN ?", draftOrderStatuses).
		Where("ob.id IN (?)", s.Orders)
	q = byBuyer(q, "ob.buyer_id", "ob.buyer_name", f)
	q = eq(q, "ob.factory", f.Factory)
	return q
}

func deref(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}
