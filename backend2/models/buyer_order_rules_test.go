package models

import (
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/internal/platform/testutil"
)

// activeBuyer is readyBuyer named name and Active: one that orders may be
// booked against (brand "Acme Kids", currencies EUR and USD).
func activeBuyer(name string) *Buyer {
	b := readyBuyer()
	b.BuyerName = name
	b.Status = BuyerStatusActive
	return b
}

func setupOrderRulesDB(t *testing.T) *gorm.DB {
	t.Helper()
	return testutil.SetupDB(t, append(BuyerModels(), &OrderBook{}, &PoOrderBook{}, &OrderProjection{}, &CostSheet{}, &FeasibilityModel{})...)
}

func seedTestBuyer(t *testing.T, db *gorm.DB, b *Buyer) *Buyer {
	t.Helper()
	require.NoError(t, db.Session(&gorm.Session{SkipHooks: true}).Create(b).Error)
	return b
}

func setStatus(t *testing.T, db *gorm.DB, b *Buyer, status string) {
	t.Helper()
	require.NoError(t, db.Model(&Buyer{}).Where("id = ?", b.ID).UpdateColumn("status", status).Error)
}

// requireTag asserts err is a 422 with tag on field.
func requireTag(t *testing.T, err error, field, tag string) {
	t.Helper()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok, "want a validation error, got %v", err)
	for _, fe := range ve.Errors {
		if fe.Field == field && fe.Tag == tag {
			return
		}
	}
	t.Fatalf("want %s/%s, got %+v", field, tag, ve.Errors)
}

func draftOrder(buyerID uint) *OrderBook {
	return &OrderBook{BuyerID: buyerID, StyleNum: "STY-1", Status: "24_new_order"}
}

func TestOrderBook_RefusesNonSelectableBuyer(t *testing.T) {
	db := setupOrderRulesDB(t)

	draft := activeBuyer("Draft Co")
	draft.Status = BuyerStatusDraft
	seedTestBuyer(t, db, draft)
	requireTag(t, db.Create(draftOrder(draft.ID)).Error, "buyerId", BuyerNotSelectableTag)

	inactive := activeBuyer("Inactive Co")
	inactive.Status = BuyerStatusInactive
	seedTestBuyer(t, db, inactive)
	requireTag(t, db.Create(draftOrder(inactive.ID)).Error, "buyerId", BuyerNotSelectableTag)

	// Active but not set up (no brands, contacts, ...).
	bare := seedTestBuyer(t, db, &Buyer{BuyerName: "Bare Co", Status: BuyerStatusActive})
	requireTag(t, db.Create(draftOrder(bare.ID)).Error, "buyerId", BuyerNotSelectableTag)

	requireTag(t, db.Create(draftOrder(999)).Error, "buyerId", "exists")
}

func TestOrderBook_StaysEditableAfterBuyerInactive(t *testing.T) {
	db := setupOrderRulesDB(t)
	buyer := seedTestBuyer(t, db, activeBuyer("Acme"))
	o := draftOrder(buyer.ID)
	o.Brand = "Acme Kids"
	o.FobCurrency = "EUR"
	require.NoError(t, db.Create(o).Error)

	setStatus(t, db, buyer, BuyerStatusInactive)
	o.Factory = "Factory B"
	require.NoError(t, db.Save(o).Error, "an existing order stays editable")

	// Moving it to another non-selectable buyer is refused.
	other := activeBuyer("Other")
	other.Status = BuyerStatusDraft
	seedTestBuyer(t, db, other)
	o.BuyerID = other.ID
	requireTag(t, db.Save(o).Error, "buyerId", BuyerNotSelectableTag)
}

func TestOrderBook_BrandAndCurrencyComeFromTheBuyer(t *testing.T) {
	db := setupOrderRulesDB(t)
	buyer := seedTestBuyer(t, db, activeBuyer("Acme"))

	bad := draftOrder(buyer.ID)
	bad.Brand = "Someone Else"
	bad.FobCurrency = "GBP"
	err := db.Create(bad).Error
	requireTag(t, err, "brand", BuyerNotInListTag)
	requireTag(t, err, "fobCurrency", BuyerNotInListTag)

	ok := draftOrder(buyer.ID)
	ok.Brand = " acme kids "
	ok.FobCurrency = "eur"
	require.NoError(t, db.Create(ok).Error)
	require.Equal(t, "EUR", ok.FobCurrency)
	require.Equal(t, DefaultOrderCurrency, ok.CmCurrency, "an empty currency means USD")

	blank := draftOrder(buyer.ID)
	require.NoError(t, db.Create(blank).Error, "an empty brand is allowed")

	// A later edit to a brand the buyer doesn't have is refused.
	ok.Brand = "Someone Else"
	requireTag(t, db.Save(ok).Error, "brand", BuyerNotInListTag)
}

func TestOrderBook_KeepsPayerAndBillTo(t *testing.T) {
	db := setupOrderRulesDB(t)
	payer := seedTestBuyer(t, db, activeBuyer("Acme Finance"))
	billTo := seedTestBuyer(t, db, activeBuyer("Acme Billing"))

	own := seedTestBuyer(t, db, activeBuyer("Acme"))
	o := draftOrder(own.ID)
	require.NoError(t, db.Create(o).Error)
	require.NotNil(t, o.PayerBuyerID)
	require.Equal(t, own.ID, *o.PayerBuyerID, "the buyer pays for itself by default")
	require.Equal(t, own.ID, *o.BillToBuyerID)

	group := activeBuyer("Acme Retail")
	group.PayerBuyerID, group.BillToBuyerID = &payer.ID, &billTo.ID
	seedTestBuyer(t, db, group)
	g := draftOrder(group.ID)
	require.NoError(t, db.Create(g).Error)
	var stored OrderBook
	require.NoError(t, db.First(&stored, g.ID).Error)
	require.Equal(t, payer.ID, *stored.PayerBuyerID)
	require.Equal(t, billTo.ID, *stored.BillToBuyerID)

	// Changing the order's buyer takes the new buyer's entities.
	stored.BuyerID = own.ID
	require.NoError(t, db.Save(&stored).Error)
	require.Equal(t, own.ID, *stored.PayerBuyerID)
}

func TestPoOrderBook_BuyerRules(t *testing.T) {
	db := setupOrderRulesDB(t)
	buyer := seedTestBuyer(t, db, activeBuyer("Acme"))
	order := draftOrder(buyer.ID)
	require.NoError(t, db.Create(order).Error)

	// A PO under an existing order works after the buyer is Inactive.
	setStatus(t, db, buyer, BuyerStatusInactive)
	po := &PoOrderBook{OrderBookID: order.ID, BuyerID: buyer.ID, PoNumber: "PO-1"}
	require.NoError(t, db.Create(po).Error)
	po.Destination = "Germany"
	require.NoError(t, db.Save(po).Error)

	// #1850: a PO's buyer is its order's buyer. Another buyer is refused,
	// whether it is selectable or not, on create and on update.
	draft := activeBuyer("Draft Co")
	draft.Status = BuyerStatusDraft
	seedTestBuyer(t, db, draft)
	other := &PoOrderBook{OrderBookID: order.ID, BuyerID: draft.ID, PoNumber: "PO-2"}
	requireTag(t, db.Create(other).Error, "buyerId", PoOrderBuyerTag)
	ready := seedTestBuyer(t, db, activeBuyer("Ready Co"))
	other.BuyerID = ready.ID
	requireTag(t, db.Create(other).Error, "buyerId", PoOrderBuyerTag)
	po.BuyerID = ready.ID
	requireTag(t, db.Save(po).Error, "buyerId", PoOrderBuyerTag)
}

func TestOrderBook_BuyerChangeMovesItsPOs(t *testing.T) {
	db := setupOrderRulesDB(t)
	first := seedTestBuyer(t, db, activeBuyer("First"))
	second := seedTestBuyer(t, db, activeBuyer("Second"))
	order := draftOrder(first.ID)
	require.NoError(t, db.Create(order).Error)
	po := &PoOrderBook{OrderBookID: order.ID, BuyerID: first.ID, PoNumber: "PO-1"}
	require.NoError(t, db.Create(po).Error)

	order.BuyerID = second.ID
	order.Brand = "" // the first buyer's brand isn't the second's
	require.NoError(t, db.Save(order).Error)

	var moved PoOrderBook
	require.NoError(t, db.First(&moved, po.ID).Error)
	require.Equal(t, second.ID, moved.BuyerID)
	require.Equal(t, "Second", moved.BuyerName)

	// ...so the PO stays editable.
	moved.Destination = "Germany"
	require.NoError(t, db.Save(&moved).Error)
}

func TestOrderProjection_BuyerRules(t *testing.T) {
	db := setupOrderRulesDB(t)
	buyer := seedTestBuyer(t, db, activeBuyer("Acme"))
	p := validOrderProjection()
	p.BuyerID = buyer.ID
	p.ProjectionNumber = ""
	require.NoError(t, db.Create(p).Error)

	setStatus(t, db, buyer, BuyerStatusInactive)
	p.Product = "still editable"
	require.NoError(t, db.Save(p).Error)

	q := validOrderProjection()
	q.BuyerID = buyer.ID
	q.ProjectionNumber = ""
	requireTag(t, db.Create(q).Error, "buyerId", BuyerNotSelectableTag)
}
