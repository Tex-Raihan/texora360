package sourcing

import (
	"testing"

	"gorm.io/gorm"

	"backend2/internal/platform/testutil"
	"backend2/models"
)

func TestDeliveryDate(t *testing.T) {
	db := testutil.SetupDB(t, &models.BiddingEvent{}, &models.BiddingEventItem{},
		&models.Item{}, &models.CostSheet{}, &models.PoOrderBook{})
	raw := db.Session(&gorm.Session{SkipHooks: true})
	exec := func(sql string, args ...any) {
		t.Helper()
		if err := raw.Exec(sql, args...).Error; err != nil {
			t.Fatal(err)
		}
	}
	e := models.BiddingEvent{Source: models.BiddingSourceItemGroups, Status: models.BiddingStatusDraft, Currency: "USD", BiddingDays: 3}
	if err := raw.Create(&e).Error; err != nil {
		t.Fatal(err)
	}
	// The event is a group of two styles, each with its own order.
	for _, id := range []int{1, 2} {
		exec(`INSERT INTO cost_sheets (id, order_book_id, pcddate) VALUES (?, ?, '2027-03-01')`, id, id)
		exec(`INSERT INTO items (id, cost_sheet_id, category) VALUES (?, ?, 'fabric')`, id, id)
		exec(`INSERT INTO bidding_event_items (bidding_event_id, item_id) VALUES (?, ?)`, e.ID, id)
	}
	po := func(id, order int, pcd, status string) {
		exec(`INSERT INTO po_orderbook (id, order_book_id, pcd, status) VALUES (?, ?, ?, ?)`, id, order, pcd, status)
	}
	check := func(want string) {
		t.Helper()
		var stored models.BiddingEvent
		if err := db.First(&stored, e.ID).Error; err != nil {
			t.Fatal(err)
		}
		got, err := DeliveryDate(db, &stored)
		if err != nil {
			t.Fatal(err)
		}
		if got != want {
			t.Fatalf("delivery date = %q, want %q", got, want)
		}
	}

	check("2027-02-22") // no PO yet: the cost sheets' own PCD date

	po(1, 1, "2027-01-25", models.PoStatusApproved)
	po(2, 2, "2027-02-10", models.PoStatusApproved)
	po(3, 2, "2027-01-20", models.PoStatusDraft)
	po(4, 1, "2027-01-01", models.PoStatusCancelled)
	po(5, 1, "", models.PoStatusApproved)
	check("2027-01-13") // the earliest live PCD of both styles

	exec(`UPDATE po_orderbook SET pcd = '2027-01-15' WHERE id = 3`)
	check("2027-01-08") // follows the Order Breakdown until the bid is live

	if err := SnapshotDeliveryDate(db, &e); err != nil {
		t.Fatal(err)
	}
	exec(`UPDATE po_orderbook SET pcd = '2027-04-01'`)
	check("2027-01-08") // fixed once live
}
