package merchantdashboard

import (
	"encoding/json"
	"time"

	"gorm.io/gorm"

	"backend2/internal/directchat"
	"backend2/models"
)

// Stats are the dashboard's stat cards, over the caller's booked orders.
type Stats struct {
	// Styles counts scoped cost sheets, including sheets sharing a style name.
	Styles int64 `json:"styles"`
	// OrderQty is Σ the counted POs' order qty (models.PoCountsSQL: the
	// qty that counts towards the order — the Capacity Board's confirmed
	// bookings), each colour's OrderQty once per PO.
	OrderQty int `json:"orderQty"`
	// FobValue is Σ qty × the PO's FOB (the order's when the PO has none);
	// CmValue Σ qty × the order's CM. Both per piece, as the Capacity Board
	// values a booking (models.BookingFobValue / BookingCmValue).
	FobValue float64 `json:"fobValue"`
	CmValue  float64 `json:"cmValue"`
	// AvgSmv is the mean SMV of the orders that have one.
	AvgSmv float64 `json:"avgSmv"`
	// McEarningPerDay is the mean machine earning per day of the caller's
	// cost sheets that have one (financials.mcEarningPerDay).
	McEarningPerDay float64 `json:"mcEarningPerDay"`
}

// Dashboard is GET /merchant/dashboard: the stat cards and every section,
// each with its counts over everything in scope and its first rows. A
// section's "View All" opens its list page; the dashboard does not page.
type Dashboard struct {
	Stats          Stats            `json:"stats"`
	CostSheets     CostSheetSection `json:"costSheets"`
	Orders         OrderSection     `json:"orders"`
	PriceApprovals PriceSection     `json:"priceApprovals"`
	// Conversations is the Conversation panel: the caller's one-to-one
	// chats, one row per person, the latest message first
	// (internal/directchat; GET /conversations pages through them all).
	// It is the caller's own, so neither scope nor the filters apply.
	Conversations directchat.InboxSection `json:"conversations"`
	// CostSheetChats is the scoped cost sheets' chats, one row per sheet,
	// the unread ones first.
	CostSheetChats CostSheetChatSection `json:"costSheetChats"`
	OrderTrack     TrackSection         `json:"orderTrack"`
}

// Build returns the dashboard for userID: everything in s, narrowed by f,
// with at most limit rows per section (DefaultLimit when limit < 1,
// MaxLimit at most).
func Build(db *gorm.DB, s Scope, f Filter, userID uint, limit int, now time.Time) (Dashboard, error) {
	var out Dashboard
	if s.Sheets == nil || s.Orders == nil {
		return out, ErrNoScope
	}
	f = f.normalized()
	limit = clampLimit(limit)

	var err error
	if err = loadOrderStats(db, s, f, &out); err != nil {
		return out, err
	}
	if out.Stats, err = costSheetStats(db, s, f); err != nil {
		return out, err
	}
	if out.CostSheets, err = costSheetSection(db, s, f, limit, now); err != nil {
		return out, err
	}
	if out.PriceApprovals, err = priceSection(db, s, f, limit); err != nil {
		return out, err
	}
	if out.Conversations, err = directchat.Inbox(db, userID, "", limit, 0); err != nil {
		return out, err
	}
	if out.CostSheetChats, err = costSheetChatSection(db, s, f, userID, limit); err != nil {
		return out, err
	}

	// The Order Breakdown and the Order Track List show the same orders.
	heads, err := newestOrders(db, s, f, limit)
	if err != nil {
		return out, err
	}
	if out.Orders.Items, err = orderRows(db, heads); err != nil {
		return out, err
	}
	if out.OrderTrack.Items, err = trackRows(db, heads); err != nil {
		return out, err
	}
	out.OrderTrack.Total = out.Orders.Booked
	return out, nil
}

// BuildStats returns the six stat-card values for the caller's scoped orders
// and cost sheets without loading the dashboard's list sections.
func BuildStats(db *gorm.DB, s Scope, f Filter) (Stats, error) {
	var out Dashboard
	if s.Sheets == nil || s.Orders == nil {
		return out.Stats, ErrNoScope
	}
	f = f.normalized()
	if err := loadOrderStats(db, s, f, &out); err != nil {
		return out.Stats, err
	}
	return costSheetStats(db, s, f)
}

// loadOrderStats fills the order-based stat cards and the Order Breakdown
// counts.
func loadOrderStats(db *gorm.DB, s Scope, f Filter, out *Dashboard) error {
	var counts struct {
		Booked       int64
		PendingSizes int64
		Styles       int64
	}
	if err := bookedOrders(db, s, f).
		Select(`COUNT(*) AS booked,
			COALESCE(SUM(CASE WHEN ob.size_later THEN 1 ELSE 0 END), 0) AS pending_sizes,
			COUNT(DISTINCT NULLIF(LOWER(TRIM(ob.style_num)), '')) AS styles`).
		Scan(&counts).Error; err != nil {
		return err
	}
	out.Orders.Booked, out.Orders.PendingSizes, out.Stats.Styles = counts.Booked, counts.PendingSizes, counts.Styles

	var orders []struct {
		ID  uint
		Fob float64
		Cm  float64
		Smv float64
	}
	if err := bookedOrders(db, s, f).Select("ob.id, ob.fob, ob.cm, ob.smv").Scan(&orders).Error; err != nil {
		return err
	}
	fob := make(map[uint]float64, len(orders))
	var smvSum float64
	var smvN int
	for _, o := range orders {
		fob[o.ID] = o.Fob
		if o.Smv > 0 {
			smvSum += o.Smv
			smvN++
		}
	}
	if smvN > 0 {
		out.Stats.AvgSmv = smvSum / float64(smvN)
	}

	pos, err := RollupPOs(db, bookedOrders(db, s, f).Select("ob.id"), POsCounted, fob)
	if err != nil {
		return err
	}
	for _, o := range orders {
		a := pos[o.ID]
		if a == nil {
			continue
		}
		out.Stats.OrderQty += a.Qty
		out.Stats.FobValue += a.FobValue
		out.Stats.CmValue += models.BookingCmValue(a.Qty, o.Cm)
	}
	return nil
}

// meanMcEarning averages the scoped cost sheets' machine earning per day,
// over the sheets that have one.
func costSheetStats(db *gorm.DB, s Scope, f Filter) (Stats, error) {
	var rows []struct { Style string; Qty int; Smv float64; Financials []byte }
	if err := costSheets(db, s, f).Select("cs.style, cs.qty, cs.smv, cs.financials").Scan(&rows).Error; err != nil {
		return Stats{}, err
	}
	var out Stats
	var smvSum, earningSum float64
	var smvN, earningN int
	for _, r := range rows {
		out.OrderQty += r.Qty
		if r.Smv > 0 { smvSum += r.Smv; smvN++ }
		if len(r.Financials) == 0 {
			continue
		}
		var fin models.Financials
		if json.Unmarshal(r.Financials, &fin) != nil {
			continue
		}
		out.FobValue += models.BookingFobValue(r.Qty, fin.Fob)
		out.CmValue += models.BookingCmValue(r.Qty, fin.Cm)
		if fin.McEarningPerDay > 0 { earningSum += fin.McEarningPerDay; earningN++ }
	}
	out.Styles = int64(len(rows))
	if smvN > 0 { out.AvgSmv = smvSum / float64(smvN) }
	if earningN > 0 { out.McEarningPerDay = earningSum / float64(earningN) }
	return out, nil
}

// firstStyleImage returns the first non-empty order style-image URL,
// preferring the smaller thumbnail used by dashboard tables.
func firstStyleImage(thumbnails, images []byte) string {
	for _, raw := range [][]byte{thumbnails, images} {
		var urls []string
		if json.Unmarshal(raw, &urls) != nil {
			continue
		}
		for _, url := range urls {
			if url != "" {
				return url
			}
		}
	}
	return ""
}
