package models

import (
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"
)

// Buyer Profile spec §1 and its note on stable child-row identities:
// brand rows keep their id across buyer saves, and orders keep the brand's
// id as well as its name.

func reloadBrands(t *testing.T, db *gorm.DB, buyerID uint) []BuyerBrand {
	t.Helper()
	var rows []BuyerBrand
	require.NoError(t, db.Where("buyer_id = ?", buyerID).Order("id ASC").Find(&rows).Error)
	return rows
}

func TestBuyerGridReplace_KeepsRowIDs(t *testing.T) {
	db := setupOrderRulesDB(t)
	b := activeBuyer("Acme")
	b.Brands = append(b.Brands, BuyerBrand{BrandName: "Acme Men"})
	seedTestBuyer(t, db, b)
	before := reloadBrands(t, db, b.ID)
	require.Len(t, before, 2)
	kidsID := before[0].ID

	// Keep "Acme Kids" (renamed), drop "Acme Men", add "Acme Women". Rows
	// from another buyer's id are new rows, not updates.
	b.Brands = []BuyerBrand{
		{BuyerChildBase: BuyerChildBase{BaseModel: BaseModel{ID: kidsID}}, BrandName: "Acme Junior"},
		{BrandName: "Acme Women"},
	}
	require.NoError(t, ReplaceBuyerGrids(db, b, []string{"brands"}))

	after := reloadBrands(t, db, b.ID)
	require.Len(t, after, 2)
	require.Equal(t, kidsID, after[0].ID, "a kept row keeps its id")
	require.Equal(t, "Acme Junior", after[0].BrandName)
	require.Equal(t, before[0].CreatedAt.Unix(), after[0].CreatedAt.Unix(), "a kept row keeps its creation time")
	require.Equal(t, "Acme Women", after[1].BrandName)
	require.NotEqual(t, before[1].ID, after[1].ID, "a dropped row is not reused")
	require.NotZero(t, b.Brands[1].ID, "new rows hand their ids back to the buyer")
	require.Equal(t, after[1].ID, b.Brands[1].ID)

	// Saving the same rows again changes nothing about their ids.
	require.NoError(t, ReplaceBuyerGrids(db, b, nil))
	again := reloadBrands(t, db, b.ID)
	require.Equal(t, []uint{after[0].ID, after[1].ID}, []uint{again[0].ID, again[1].ID})

	// An id from another buyer is inserted as a new row of this buyer.
	other := seedTestBuyer(t, db, activeBuyer("Other"))
	otherBrand := reloadBrands(t, db, other.ID)[0]
	b.Brands = []BuyerBrand{{BuyerChildBase: BuyerChildBase{BaseModel: BaseModel{ID: otherBrand.ID}}, BrandName: "Stolen"}}
	require.NoError(t, ReplaceBuyerGrids(db, b, []string{"brands"}))
	require.Equal(t, "Acme Kids", reloadBrands(t, db, other.ID)[0].BrandName, "another buyer's row is untouched")
	mine := reloadBrands(t, db, b.ID)
	require.Len(t, mine, 1)
	require.NotEqual(t, otherBrand.ID, mine[0].ID)
}

func TestOrderBook_StoresBrandID(t *testing.T) {
	db := setupOrderRulesDB(t)
	b := activeBuyer("Acme")
	b.Brands = append(b.Brands, BuyerBrand{BrandName: "Acme Men"})
	seedTestBuyer(t, db, b)
	brands := reloadBrands(t, db, b.ID)

	// By name: the id is filled in.
	byName := draftOrder(b.ID)
	byName.Brand = " acme kids "
	require.NoError(t, db.Create(byName).Error)
	require.NotNil(t, byName.BrandID)
	require.Equal(t, brands[0].ID, *byName.BrandID)

	// By id: the name is filled in.
	byID := draftOrder(b.ID)
	byID.BrandID = &brands[1].ID
	require.NoError(t, db.Create(byID).Error)
	require.Equal(t, "Acme Men", byID.Brand)

	// An id that isn't one of the buyer's brands is refused.
	other := seedTestBuyer(t, db, activeBuyer("Other"))
	otherBrand := reloadBrands(t, db, other.ID)[0]
	wrong := draftOrder(b.ID)
	wrong.BrandID = &otherBrand.ID
	requireTag(t, db.Create(wrong).Error, "brandId", BuyerNotInListTag)

	// No brand: no id.
	none := draftOrder(b.ID)
	require.NoError(t, db.Create(none).Error)
	require.Nil(t, none.BrandID)

	// Changing the name moves the id with it; clearing it clears the id.
	byName.Brand = "Acme Men"
	require.NoError(t, db.Save(byName).Error)
	require.Equal(t, brands[1].ID, *byName.BrandID)
	byName.Brand = ""
	require.NoError(t, db.Save(byName).Error)
	require.Nil(t, byName.BrandID)
}

func TestOrderBook_BrandIDSurvivesBrandRename(t *testing.T) {
	db := setupOrderRulesDB(t)
	b := seedTestBuyer(t, db, activeBuyer("Acme"))
	o := draftOrder(b.ID)
	o.Brand = "Acme Kids"
	o.FobCurrency = "EUR"
	require.NoError(t, db.Create(o).Error)
	brandID := *o.BrandID

	// Rename the brand in the buyer master, keeping its row.
	b.Brands = reloadBrands(t, db, b.ID)
	b.Brands[0].BrandName = "Acme Junior"
	require.NoError(t, ReplaceBuyerGrids(db, b, []string{"brands"}))

	// The order still points at the brand, and a later edit that re-checks
	// the terms doesn't trip over the old name.
	o.FobCurrency = "USD"
	require.NoError(t, db.Save(o).Error)
	require.Equal(t, brandID, *o.BrandID)
	require.Equal(t, "Acme Kids", o.Brand, "the order keeps the name it was booked under")
}

func newProjection(buyerID uint, brand string) *OrderProjection {
	return &OrderProjection{BuyerID: buyerID, Style: "STY-1", Brand: brand, OrderType: "new_order", OrderStatus: "2720_projection_in_discussion"}
}

// #1851: a projection's brand comes from its buyer's brands, as an order's.
func TestOrderProjection_BrandComesFromTheBuyer(t *testing.T) {
	db := setupOrderRulesDB(t)
	b := activeBuyer("Acme")
	b.Brands = append(b.Brands, BuyerBrand{BrandName: "Acme Men"})
	seedTestBuyer(t, db, b)
	brands := reloadBrands(t, db, b.ID)

	// By name: the id is filled in.
	p := newProjection(b.ID, "ACME KIDS")
	require.NoError(t, db.Create(p).Error)
	require.NotNil(t, p.BrandID)
	require.Equal(t, brands[0].ID, *p.BrandID)

	// By id: the name is filled in.
	byID := newProjection(b.ID, "")
	byID.BrandID = &brands[1].ID
	require.NoError(t, db.Create(byID).Error)
	require.Equal(t, "Acme Men", byID.Brand)

	// A name or id that isn't one of the buyer's brands is refused.
	requireTag(t, db.Create(newProjection(b.ID, "Someone Else")).Error, "brand", BuyerNotInListTag)
	other := seedTestBuyer(t, db, activeBuyer("Other"))
	wrong := newProjection(b.ID, "")
	wrong.BrandID = &reloadBrands(t, db, other.ID)[0].ID
	requireTag(t, db.Create(wrong).Error, "brandId", BuyerNotInListTag)
	p.Brand = "Someone Else"
	requireTag(t, db.Save(p).Error, "brand", BuyerNotInListTag)

	// No brand is fine.
	none := newProjection(b.ID, "")
	require.NoError(t, db.Create(none).Error)
	require.Nil(t, none.BrandID)

	// A projection saved before the rule with a free-text brand stays
	// editable until its brand is changed.
	legacy := newProjection(b.ID, "")
	require.NoError(t, db.Create(legacy).Error)
	require.NoError(t, db.Model(&OrderProjection{}).Where("id = ?", legacy.ID).UpdateColumn("brand", "Old Label").Error)
	require.NoError(t, db.First(legacy, legacy.ID).Error)
	legacy.OrderQty = 500
	require.NoError(t, db.Save(legacy).Error)
	require.Equal(t, "Old Label", legacy.Brand)

	// Capacity records are exempt: no buyer, or any existing buyer even a
	// Draft one, and their brand isn't checked.
	capacity := &OrderProjection{Type: OrderCapacityType, Brand: "Anything", Factory: "F1"}
	require.NoError(t, db.Create(capacity).Error)
	require.Nil(t, capacity.BrandID)
	draft := activeBuyer("Draft Co")
	draft.Status = BuyerStatusDraft
	seedTestBuyer(t, db, draft)
	reserved := &OrderProjection{Type: OrderCapacityType, BuyerID: draft.ID, Brand: "Anything", Factory: "F1"}
	require.NoError(t, db.Create(reserved).Error)
	require.Equal(t, "Draft Co", reserved.BuyerName)
	require.Nil(t, reserved.BrandID)
}
