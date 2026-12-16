package costing

import (
	"testing"

	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/internal/platform/testutil"
	"backend2/models"
)

func setup(t *testing.T) *gorm.DB {
	t.Helper()
	return testutil.SetupDB(t, &models.OrderBook{}, &models.PoOrderBook{}, &models.CostSheet{}, &models.Item{})
}

func exec(t *testing.T, db *gorm.DB, sql string, args ...any) {
	t.Helper()
	if err := db.Exec(sql, args...).Error; err != nil {
		t.Fatal(err)
	}
}

// po adds a PO on order book orderBookID with matrix.
func po(t *testing.T, db *gorm.DB, orderBookID uint, matrix string) {
	t.Helper()
	exec(t, db, `INSERT INTO po_orderbook (order_book_id, buyer_id, po_number, matrix, version) VALUES (?, 1, 'PO', ?, 1)`,
		orderBookID, matrix)
}

// line adds a visible line to cost sheet sheetID and returns its id.
func line(t *testing.T, db *gorm.DB, sheetID uint, category string, yy, wastage, price float64, revision bool, extra string, visible bool) uint {
	t.Helper()
	exec(t, db, `INSERT INTO items (cost_sheet_id, category, usn, item_name, yy, wastage, price, revision, extra, visibility, total, version)
		VALUES (?, ?, ?, 'X', ?, ?, ?, ?, ?, ?, 777, 1)`,
		sheetID, category, category+"-"+string(rune('A'+sheetID)), yy, wastage, price, revision, extra, visible)
	var id uint
	if err := db.Raw(`SELECT MAX(id) FROM items`).Scan(&id).Error; err != nil {
		t.Fatal(err)
	}
	return id
}

func figures(t *testing.T, db *gorm.DB, id uint) LineFigures {
	t.Helper()
	var r struct{ Total, Cost, PerPcsValue float64 }
	if err := db.Raw(`SELECT total, cost, per_pcs_value FROM items WHERE id = ?`, id).Scan(&r).Error; err != nil {
		t.Fatal(err)
	}
	return LineFigures{r.Total, r.Cost, r.PerPcsValue}
}

func sheetQty(t *testing.T, db *gorm.DB, id uint) int {
	t.Helper()
	var q int
	if err := db.Raw(`SELECT qty FROM cost_sheets WHERE id = ?`, id).Scan(&q).Error; err != nil {
		t.Fatal(err)
	}
	return q
}

func near(a, b float64) bool { return same(a, b) }

func TestOrderQty_CountsEachColourOnce(t *testing.T) {
	m := datatypes.JSON(`[{"colour":"Navy","size":"S","orderQty":40},{"colour":"Navy","size":"M","orderQty":40},{"colour":"White","orderQty":20}]`)
	if got := OrderQty(m); got != 60 {
		t.Fatalf("OrderQty = %d, want 60", got)
	}
	if OrderQty(nil) != 0 || OrderQty(datatypes.JSON(`{}`)) != 0 {
		t.Fatal("empty or malformed matrix is 0")
	}
}

// Two rows of the same colour with different items (Auto Extract of a PO
// with two item codes both in PINK) are two colour rows: both count.
func TestOrderQty_SameColourDifferentItems(t *testing.T) {
	m := datatypes.JSON(`[
		{"colour":"PINK","item":"RSI0077","size":"S","orderQty":5000},
		{"colour":"PINK","item":"RSI0077","size":"M","orderQty":5000},
		{"colour":"PINK","item":"RSI0078","size":"S","orderQty":5000},
		{"colour":"PINK","item":"RSI0078","size":"M","orderQty":5000},
		{"colour":"BLUE","size":"S","orderQty":5000}]`)
	if got := OrderQty(m); got != 15000 {
		t.Fatalf("OrderQty = %d, want 15000", got)
	}
}

func TestRefreshOrderBook(t *testing.T) {
	db := setup(t)
	exec(t, db, `INSERT INTO orderbook (id, buyer_id, style_num, version) VALUES (1, 1, 'S1', 1), (2, 1, 'S2', 1)`)
	exec(t, db, `INSERT INTO cost_sheets (id, order_no, order_book_id, qty, ou_id, version) VALUES (10, 'G26-1', 1, 5, 1, 1), (20, 'G26-2', 2, 0, 1, 1)`)
	// Two POs: Navy counted once (40) + White 20, and 40 more.
	po(t, db, 1, `[{"colour":"Navy","size":"S","orderQty":40},{"colour":"Navy","size":"M","orderQty":40},{"colour":"White","orderQty":20}]`)
	po(t, db, 1, `[{"colour":"Black","orderQty":40}]`)

	fabric := line(t, db, 10, "fabric", 1.5, 10, 2, false, `{}`, true)
	fixed := line(t, db, 10, "revision_new", 3, 0, 4, false, `{"quantity":250}`, true)
	flagged := line(t, db, 10, "trim", 3, 0, 1, true, `{}`, true) // revision flag, no quantity
	hidden := line(t, db, 10, "packing", 1, 0, 1, false, `{}`, false)
	other := line(t, db, 20, "fabric", 1, 0, 1, false, `{}`, true)

	if err := RefreshOrderBook(db, 1); err != nil {
		t.Fatal(err)
	}
	if q := sheetQty(t, db, 10); q != 100 {
		t.Fatalf("sheet qty = %d, want 100", q)
	}
	// 1.5 × 100 × 1.10 = 165; cost 330; per pc 3.3.
	if f := figures(t, db, fabric); !near(f.Total, 165) || !near(f.Cost, 330) || !near(f.PerPcsValue, 3.3) {
		t.Fatalf("fabric = %+v", f)
	}
	// Revision Log: the fixed quantity, whatever the order qty.
	if f := figures(t, db, fixed); !near(f.Total, 250) || !near(f.Cost, 1000) || !near(f.PerPcsValue, 10) {
		t.Fatalf("revision line = %+v", f)
	}
	if f := figures(t, db, flagged); f.Total != 0 {
		t.Fatalf("a revision line without a quantity is 0, got %+v", f)
	}
	if f := figures(t, db, hidden); f.Total != 777 {
		t.Fatalf("a hidden line is left alone, got %+v", f)
	}
	if f := figures(t, db, other); f.Total != 777 {
		t.Fatalf("another order's sheet is left alone, got %+v", f)
	}

	// PO deleted: the qty follows.
	exec(t, db, `UPDATE po_orderbook SET deleted_at = CURRENT_TIMESTAMP WHERE id = 2`)
	if err := RefreshOrderBook(db, 1); err != nil {
		t.Fatal(err)
	}
	if f := figures(t, db, fabric); sheetQty(t, db, 10) != 60 || !near(f.Total, 99) {
		t.Fatalf("after delete: qty %d, fabric %+v", sheetQty(t, db, 10), f)
	}

	// RefreshAll: an order with no POs costs nothing.
	if err := RefreshAll(db); err != nil {
		t.Fatal(err)
	}
	if f := figures(t, db, other); f.Total != 0 || sheetQty(t, db, 20) != 0 {
		t.Fatalf("no POs: %+v", f)
	}
	if f := figures(t, db, fabric); !near(f.Total, 99) {
		t.Fatalf("RefreshAll agrees with RefreshOrderBook, got %+v", f)
	}

	// A second run writes nothing.
	var writes int
	cb := "count_updates"
	if err := db.Callback().Update().After("gorm:update").Register(cb, func(*gorm.DB) { writes++ }); err != nil {
		t.Fatal(err)
	}
	if err := RefreshAll(db); err != nil {
		t.Fatal(err)
	}
	if writes != 0 {
		t.Fatalf("second RefreshAll made %d writes", writes)
	}
}
