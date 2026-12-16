package sourcing

import (
	"testing"

	"gorm.io/gorm"

	"backend2/internal/platform/testutil"
	"backend2/models"
)

func TestPaymentTerms(t *testing.T) {
	db := testutil.SetupDB(t, &models.BiddingEventItem{}, &models.Item{}, &models.CostSheet{},
		&models.OrderBook{}, &models.Buyer{}, &models.BuyerPaymentTerm{})
	raw := db.Session(&gorm.Session{SkipHooks: true})
	exec := func(sql string, args ...any) {
		t.Helper()
		if err := raw.Exec(sql, args...).Error; err != nil {
			t.Fatal(err)
		}
	}
	check := func(want string) {
		t.Helper()
		got, err := PaymentTerms(db, 1)
		if err != nil {
			t.Fatal(err)
		}
		if got != want {
			t.Fatalf("payment terms = %q, want %q", got, want)
		}
	}
	line := func(id int, payTerm string) {
		exec(`INSERT INTO cost_sheets (id, buyer_id, pay_team) VALUES (?, 1, ?)`, id, payTerm)
		exec(`INSERT INTO items (id, cost_sheet_id, category) VALUES (?, ?, 'fabric')`, id, id)
		exec(`INSERT INTO bidding_event_items (bidding_event_id, item_id) VALUES (1, ?)`, id)
	}

	check("") // no lines

	exec(`INSERT INTO buyers (id) VALUES (1)`)
	line(1, "Wire Transfer (TT)")
	line(2, "Wire Transfer (TT)")
	check("Wire Transfer (TT)") // the sheets' own term, once

	line(3, "")
	check("Wire Transfer (TT)") // the buyer has no term to fill in

	exec(`INSERT INTO buyer_payment_terms (id, buyer_id, payment_terms) VALUES (1, 1, 'LC at sight')`)
	check("Wire Transfer (TT), LC at sight") // a sheet with none takes the buyer's
}
