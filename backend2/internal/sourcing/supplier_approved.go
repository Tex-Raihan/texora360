package sourcing

import (
	"fmt"
	"sort"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// supplier_approved.go is the supplier portal's Approved Price List: every
// CEO-approved bid (the staff Awarded List's bids), one row per bid, with its
// lines' buyer, category, item and factory, and its awards' price and quantity.

// SupplierApprovedStatusAwaitingBooking is the Status of every row until a
// booking record exists in the backend (none does yet).
const SupplierApprovedStatusAwaitingBooking = "awaiting_booking"

// SupplierApprovedRow is one row of the supplier's Approved Price List.
type SupplierApprovedRow struct {
	EventID uint   `json:"eventId"`
	BidID   string `json:"bidId"`
	// Buyer, Category, ItemName and Factory are the awarded lines' values,
	// each once, comma-separated ("Mixed" category / "N items" when several).
	Buyer    string `json:"buyer"`
	Category string `json:"category"`
	ItemName string `json:"itemName"`
	Factory  string `json:"factory"`
	// UnitPrice is the supplier's awards' quantity-weighted average price,
	// TotalQty their quantity in Unit.
	UnitPrice    float64    `json:"unitPrice"`
	TotalQty     float64    `json:"totalQty"`
	Unit         string     `json:"unit"`
	Currency     string     `json:"currency"`
	ApprovedDate *time.Time `json:"approvedDate"`
	Status       string     `json:"status"`
}

// SupplierApprovedList is one page of the supplier's Approved Price List.
type SupplierApprovedList struct {
	Items      []SupplierApprovedRow `json:"items"`
	Page       int                   `json:"page"`
	PageSize   int                   `json:"pageSize"`
	TotalCount int64                 `json:"totalCount"`
}

// ListSupplierApproved answers one page, latest approved first, of every
// CEO-approved bid (the same bids as the staff Awarded List), whoever won
// them. search narrows it by any text a row shows.
func ListSupplierApproved(db *gorm.DB, search string, page, pageSize int) (SupplierApprovedList, error) {
	out := SupplierApprovedList{Items: []SupplierApprovedRow{}, Page: page, PageSize: pageSize}

	var awards []struct {
		EventID    uint
		EventCode  string
		Currency   string
		ApprovedAt *time.Time
		Qty        float64
		Value      float64
	}
	// LEFT JOIN: an approved bid with no award rows is still listed.
	if err := db.Table("bid_quotations AS q").
		Joins("JOIN bidding_events AS e ON e.id = q.bidding_event_id AND e.deleted_at IS NULL").
		Joins("LEFT JOIN bid_quotation_awards AS aw ON aw.bid_quotation_id = q.id AND aw.deleted_at IS NULL").
		Where("q.deleted_at IS NULL AND q.status = ?", models.BidQuotationStatusApproved).
		Select(`e.id AS event_id, e.code AS event_code, e.currency AS currency,
			q.approved_at AS approved_at, COALESCE(aw.qty, 0) AS qty,
			COALESCE(aw.value, 0) AS value`).
		Scan(&awards).Error; err != nil {
		return out, err
	}
	if len(awards) == 0 {
		return out, nil
	}

	type bid struct {
		row   SupplierApprovedRow
		value float64
	}
	bids := map[uint]*bid{}
	var ids []uint
	for _, a := range awards {
		b := bids[a.EventID]
		if b == nil {
			b = &bid{row: SupplierApprovedRow{
				EventID: a.EventID, BidID: a.EventCode, Currency: a.Currency,
				ApprovedDate: a.ApprovedAt, Status: SupplierApprovedStatusAwaitingBooking,
			}}
			bids[a.EventID] = b
			ids = append(ids, a.EventID)
		}
		b.row.TotalQty += a.Qty
		b.value += a.Value
	}

	byEvent, err := EventLines(db, ids)
	if err != nil {
		return out, err
	}
	rows := make([]SupplierApprovedRow, 0, len(bids))
	for _, id := range ids {
		b := bids[id]
		names, categories, buyers, factories, units := distinctList{}, distinctList{}, distinctList{}, distinctList{}, distinctList{}
		for _, l := range byEvent[id] {
			names.add(l.ItemName)
			categories.add(SectionLabel(l.Category))
			buyers.add(l.Buyer)
			factories.add(l.Factory)
			units.add(l.Unit)
		}
		switch {
		case len(names) == 1:
			b.row.ItemName = names[0]
		case len(names) > 1:
			b.row.ItemName = fmt.Sprintf("%d items", len(names))
		}
		switch {
		case len(categories) == 1:
			b.row.Category = categories[0]
		case len(categories) > 1:
			b.row.Category = "Mixed"
		}
		b.row.Buyer = strings.Join(buyers, ", ")
		b.row.Factory = strings.Join(factories, ", ")
		if len(units) > 0 {
			b.row.Unit = units[0]
		}
		if b.row.TotalQty > 0 {
			b.row.UnitPrice = b.value / b.row.TotalQty
		}
		rows = append(rows, b.row)
	}

	s := strings.ToLower(strings.TrimSpace(search))
	if s != "" {
		kept := rows[:0]
		for _, r := range rows {
			text := strings.ToLower(strings.Join([]string{
				r.BidID, r.Buyer, r.Category, r.ItemName, r.Factory, "awaiting booking",
			}, "\n"))
			if strings.Contains(text, s) {
				kept = append(kept, r)
			}
		}
		rows = kept
	}

	sort.SliceStable(rows, func(i, j int) bool {
		a, b := rows[i].ApprovedDate, rows[j].ApprovedDate
		switch {
		case a == nil && b == nil:
			return rows[i].EventID > rows[j].EventID
		case a == nil:
			return false
		case b == nil:
			return true
		case a.Equal(*b):
			return rows[i].EventID > rows[j].EventID
		}
		return a.After(*b)
	})

	out.TotalCount = int64(len(rows))
	start := (page - 1) * pageSize
	if start >= len(rows) {
		return out, nil
	}
	end := start + pageSize
	if end > len(rows) {
		end = len(rows)
	}
	out.Items = rows[start:end]
	return out, nil
}

