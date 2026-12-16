// Package costing keeps a cost sheet's stored quantities in step with its
// order's POs.
//
// The Cost Details page works out each line's Total Required Quantity from
// the order qty (texora360 CostSheetCalculation.requiredQty) and saves it in
// items.total, with items.cost and items.per_pcs_value beside it, and the
// order qty in cost_sheets.qty. Those stored figures are what the Sourcing
// pages (UNS Pool, Item's Groups, Launch Bidding) read. Without this
// package they would only change when the sheet is saved again, so a PO
// added, edited or deleted afterwards would leave them wrong. Every PO write
// calls RefreshOrderBook (controllers/registry.go), and boot runs RefreshAll
// once over every sheet (config/database.go).
package costing

import (
	"encoding/json"
	"math"

	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/models"
)

// OrderQty is one PO's quantity: its matrix's OrderQty with each colour
// counted once — a colour's OrderQty is repeated on each of its size rows,
// not split across them (models.PoOrderBookMatrixEntry). Same as the app's
// OrderCostSheet.orderQty.
func OrderQty(matrix datatypes.JSON) int {
	var entries []models.PoOrderBookMatrixEntry
	if len(matrix) == 0 || json.Unmarshal(matrix, &entries) != nil {
		return 0
	}
	seen := map[string]bool{}
	total := 0
	for _, e := range entries {
		if seen[e.RowKey()] {
			continue
		}
		seen[e.RowKey()] = true
		total += e.OrderQty
	}
	return total
}

// revisionCategories are the Revision Log's categories (models.Item).
var revisionCategories = map[models.ItemCategory]bool{
	models.ItemCategoryRevision:    true,
	models.ItemCategoryRevisionOld: true,
	models.ItemCategoryRevisionNew: true,
}

// LineFigures is a line's stored costing figures.
type LineFigures struct {
	Total       float64 // Total Required Quantity
	Cost        float64 // Total × Price
	PerPcsValue float64 // Cost ÷ order qty
}

// Figures works out item's figures for orderQty as the Cost Details page
// does: a Revision Log line's quantity is fixed (Extra.quantity, 0 when it
// has none); any other line needs yy × order qty × (1 + wastage %).
func Figures(item *models.Item, orderQty int) LineFigures {
	var total float64
	if item.Revision || revisionCategories[item.Category] {
		total = fixedQuantity(item.Extra)
	} else {
		total = item.Yy * float64(orderQty) * (1 + item.Wastage/100)
	}
	f := LineFigures{Total: total, Cost: total * item.Price}
	if orderQty > 0 {
		f.PerPcsValue = f.Cost / float64(orderQty)
	}
	return f
}

// fixedQuantity is Extra.quantity when it is a number.
func fixedQuantity(extra datatypes.JSON) float64 {
	var m map[string]any
	if len(extra) == 0 || json.Unmarshal(extra, &m) != nil {
		return 0
	}
	if v, ok := m["quantity"].(float64); ok {
		return v
	}
	return 0
}

// RefreshOrderBook brings the stored quantities of every cost sheet on
// order book orderBookID in line with its live POs. Run it inside the PO
// write's transaction.
func RefreshOrderBook(tx *gorm.DB, orderBookID uint) error {
	if orderBookID == 0 {
		return nil
	}
	return refresh(tx, &orderBookID)
}

// RefreshAll brings every order-book cost sheet's stored quantities in line
// with its POs. It writes only what differs, so running it again is cheap.
func RefreshAll(db *gorm.DB) error {
	return refresh(db, nil)
}

// refresh is RefreshOrderBook for one order book, or RefreshAll for nil.
// Three reads (POs, sheets, visible lines), then a write per changed row.
// The writes are UpdateColumn(s): no version bump and no updated_at, so a
// Cost Details page open on the sheet can still save — what it sends is
// the same figure, worked out the same way.
func refresh(db *gorm.DB, orderBookID *uint) error {
	scope := func(q *gorm.DB) *gorm.DB {
		if orderBookID != nil {
			return q.Where("order_book_id = ?", *orderBookID)
		}
		return q
	}

	var sheets []models.CostSheet
	if err := scope(db.Model(&models.CostSheet{}).Where("order_book_id IS NOT NULL")).
		Select("id", "order_book_id", "qty").Find(&sheets).Error; err != nil {
		return err
	}
	if len(sheets) == 0 {
		return nil
	}

	// Only the POs whose qty counts (models.PoCountsSQL): approved ones, and
	// drafts while the sheet is still being costed. A PO added after the
	// sheet's approval moves the material qty once Audit approves it.
	var pos []models.PoOrderBook
	if err := scope(db.Model(&models.PoOrderBook{})).Where(models.PoCountsSQL("po_orderbook")).
		Select("id", "order_book_id", "matrix").Find(&pos).Error; err != nil {
		return err
	}
	qtyByOrder := map[uint]int{}
	for _, po := range pos {
		qtyByOrder[po.OrderBookID] += OrderQty(po.Matrix)
	}

	sheetQty := make(map[uint]int, len(sheets))
	sheetIDs := make([]uint, len(sheets))
	for i, s := range sheets {
		qty := qtyByOrder[*s.OrderBookID]
		sheetQty[s.ID], sheetIDs[i] = qty, s.ID
		if s.Qty != qty {
			if err := db.Model(&models.CostSheet{}).Where("id = ?", s.ID).
				UpdateColumn("qty", qty).Error; err != nil {
				return err
			}
		}
	}

	var items []models.Item
	if err := db.Model(&models.Item{}).
		Where("cost_sheet_id IN ? AND visibility = ?", sheetIDs, true).
		Select("id", "cost_sheet_id", "category", "yy", "wastage", "price", "revision", "extra",
			"total", "cost", "per_pcs_value").
		Find(&items).Error; err != nil {
		return err
	}
	for i := range items {
		it := &items[i]
		f := Figures(it, sheetQty[it.CostSheetID])
		if same(it.Total, f.Total) && same(it.Cost, f.Cost) && same(it.PerPcsValue, f.PerPcsValue) {
			continue
		}
		if err := db.Model(&models.Item{}).Where("id = ?", it.ID).UpdateColumns(map[string]any{
			"total": f.Total, "cost": f.Cost, "per_pcs_value": f.PerPcsValue,
		}).Error; err != nil {
			return err
		}
	}
	return nil
}

// same is a == b to well within what the numeric columns keep.
func same(a, b float64) bool {
	return math.Abs(a-b) <= 1e-6*math.Max(1, math.Max(math.Abs(a), math.Abs(b)))
}
