package models

import (
	"testing"

	"github.com/stretchr/testify/require"
)

func newCostSheet(buyerID uint) *CostSheet {
	cs := &CostSheet{Order: Order{Buyer: "typed name", Style: "S-1"}}
	if buyerID != 0 {
		cs.BuyerID = &buyerID
	}
	return cs
}

// #1852: a standalone (development) cost sheet is costed for a selectable
// buyer from the master; the buyer name comes from the master.
func TestCostSheet_StandaloneBuyerRules(t *testing.T) {
	db := setupOrderRulesDB(t)
	ready := seedTestBuyer(t, db, activeBuyer("Ready Co"))
	draft := activeBuyer("Draft Co")
	draft.Status = BuyerStatusDraft
	seedTestBuyer(t, db, draft)

	cs := newCostSheet(ready.ID)
	require.NoError(t, db.Create(cs).Error)
	require.Equal(t, "Ready Co", cs.Buyer)
	var stored CostSheet
	require.NoError(t, db.First(&stored, cs.ID).Error)
	require.Equal(t, "Ready Co", stored.Buyer)
	require.Equal(t, ready.ID, *stored.BuyerID)

	requireTag(t, db.Create(newCostSheet(draft.ID)).Error, "buyerId", BuyerNotSelectableTag)
	requireTag(t, db.Create(newCostSheet(999999)).Error, "buyerId", "exists")

	// Saved once, the sheet stays editable after its buyer becomes Inactive...
	setStatus(t, db, ready, BuyerStatusInactive)
	cs.Season = "SS27"
	require.NoError(t, db.Save(cs).Error)
	// ...but can't be moved to a buyer that isn't selectable.
	cs.BuyerID = &draft.ID
	requireTag(t, db.Save(cs).Error, "buyerId", BuyerNotSelectableTag)
}

// A save that leaves BuyerID out keeps the stored buyer: a sheet can't drop
// back to a free-text buyer.
func TestCostSheet_KeepsStoredBuyer(t *testing.T) {
	db := setupOrderRulesDB(t)
	ready := seedTestBuyer(t, db, activeBuyer("Ready Co"))
	cs := newCostSheet(ready.ID)
	require.NoError(t, db.Create(cs).Error)

	cs.BuyerID = nil
	cs.Buyer = "Something Else"
	require.NoError(t, db.Save(cs).Error)
	var stored CostSheet
	require.NoError(t, db.First(&stored, cs.ID).Error)
	require.NotNil(t, stored.BuyerID)
	require.Equal(t, ready.ID, *stored.BuyerID)
	require.Equal(t, "Ready Co", stored.Buyer)
}

// Sheets from before buyer ids keep their free-text buyer and stay editable.
func TestCostSheet_LegacyFreeTextBuyer(t *testing.T) {
	db := setupOrderRulesDB(t)
	cs := newCostSheet(0)
	require.NoError(t, db.Create(cs).Error)
	require.Nil(t, cs.BuyerID)
	require.Equal(t, "typed name", cs.Buyer)
	cs.Season = "AW27"
	require.NoError(t, db.Save(cs).Error)
}

// An order's sheet takes the order's buyer as it is (the order was checked
// when it was booked), even a buyer that is no longer selectable.
func TestCostSheet_OrderSheetTakesAnyBuyer(t *testing.T) {
	db := setupOrderRulesDB(t)
	draft := activeBuyer("Draft Co")
	draft.Status = BuyerStatusDraft
	seedTestBuyer(t, db, draft)
	orderID := uint(42)
	cs := newCostSheet(draft.ID)
	cs.Buyer = "Draft Co" // applyOrderToCostSheet copies it from the order
	cs.OrderBookID = &orderID
	require.NoError(t, db.Create(cs).Error)
	require.Equal(t, "Draft Co", cs.Buyer)
}

// Changing an order's buyer moves its cost sheet too, unless the sheet is
// approved (a frozen record).
func TestOrderBook_BuyerChangeMovesItsCostSheets(t *testing.T) {
	db := setupOrderRulesDB(t)
	first := seedTestBuyer(t, db, activeBuyer("First"))
	second := seedTestBuyer(t, db, activeBuyer("Second"))
	order := draftOrder(first.ID)
	require.NoError(t, db.Create(order).Error)
	other := draftOrder(first.ID)
	require.NoError(t, db.Create(other).Error)

	open := newCostSheet(first.ID)
	open.Buyer = "First"
	open.OrderBookID = &order.ID
	require.NoError(t, db.Create(open).Error)
	approved := newCostSheet(first.ID)
	approved.Buyer = "First"
	approved.OrderBookID = &other.ID
	approved.Status = CostSheetStatusApproved
	require.NoError(t, db.Create(approved).Error)
	openF := newFeasibility(open.ID, "")
	require.NoError(t, db.Create(openF).Error)
	frozenF := newFeasibility(approved.ID, "")
	require.NoError(t, db.Create(frozenF).Error)

	order.BuyerID = second.ID
	order.Brand = ""
	require.NoError(t, db.Save(order).Error)
	other.BuyerID = second.ID
	other.Brand = ""
	require.NoError(t, db.Save(other).Error)

	var moved, frozen CostSheet
	require.NoError(t, db.First(&moved, open.ID).Error)
	require.Equal(t, second.ID, *moved.BuyerID)
	require.Equal(t, "Second", moved.Buyer)
	require.NoError(t, db.First(&frozen, approved.ID).Error)
	require.Equal(t, first.ID, *frozen.BuyerID)
	require.Equal(t, "First", frozen.Buyer)

	// Their feasibility follows the sheet.
	var movedF, frozenFeas FeasibilityModel
	require.NoError(t, db.First(&movedF, openF.ID).Error)
	require.Equal(t, second.ID, *movedF.BuyerID)
	require.Equal(t, "Second", movedF.Buyer)
	require.NoError(t, db.First(&frozenFeas, frozenF.ID).Error)
	require.Equal(t, first.ID, *frozenFeas.BuyerID)
	require.Equal(t, "First", frozenFeas.Buyer)
}

func newFeasibility(costSheetID uint, buyer string) *FeasibilityModel {
	return &FeasibilityModel{CostSheetID: costSheetID, Buyer: buyer, Style: "S-1"}
}

// #1852: a feasibility stores its cost sheet's buyer, whatever buyer is
// sent; a legacy sheet with no buyer id keeps the free text.
func TestFeasibility_TakesItsCostSheetsBuyer(t *testing.T) {
	db := setupOrderRulesDB(t)
	ready := seedTestBuyer(t, db, activeBuyer("Ready Co"))
	cs := newCostSheet(ready.ID)
	require.NoError(t, db.Create(cs).Error)

	f := newFeasibility(cs.ID, "typed")
	require.NoError(t, db.Create(f).Error)
	require.NotNil(t, f.BuyerID)
	require.Equal(t, ready.ID, *f.BuyerID)
	require.Equal(t, "Ready Co", f.Buyer)
	f.Buyer, f.BuyerID = "typed again", nil
	require.NoError(t, db.Save(f).Error)
	var stored FeasibilityModel
	require.NoError(t, db.First(&stored, f.ID).Error)
	require.Equal(t, ready.ID, *stored.BuyerID)
	require.Equal(t, "Ready Co", stored.Buyer)

	legacy := newCostSheet(0)
	require.NoError(t, db.Create(legacy).Error)
	kept := newFeasibility(legacy.ID, "Free Text Co")
	require.NoError(t, db.Create(kept).Error)
	require.Nil(t, kept.BuyerID)
	require.Equal(t, "Free Text Co", kept.Buyer)
	legacy2 := newCostSheet(0) // one feasibility per sheet
	require.NoError(t, db.Create(legacy2).Error)
	filled := newFeasibility(legacy2.ID, "")
	require.NoError(t, db.Create(filled).Error)
	require.Equal(t, "typed name", filled.Buyer, "an empty buyer takes the sheet's name")
}

// A standalone sheet moved to another buyer moves its feasibility too.
func TestCostSheet_BuyerChangeMovesItsFeasibility(t *testing.T) {
	db := setupOrderRulesDB(t)
	first := seedTestBuyer(t, db, activeBuyer("First"))
	second := seedTestBuyer(t, db, activeBuyer("Second"))
	cs := newCostSheet(first.ID)
	require.NoError(t, db.Create(cs).Error)
	f := newFeasibility(cs.ID, "")
	require.NoError(t, db.Create(f).Error)

	cs.BuyerID = &second.ID
	require.NoError(t, db.Save(cs).Error)
	var moved FeasibilityModel
	require.NoError(t, db.First(&moved, f.ID).Error)
	require.Equal(t, second.ID, *moved.BuyerID)
	require.Equal(t, "Second", moved.Buyer)
}
