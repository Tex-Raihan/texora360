package models

import (
	"encoding/json"
	"strings"
	"testing"

	"github.com/google/uuid"
	"github.com/stretchr/testify/require"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

func nomination(id, supplier uint, name, scope, brand, validity string) BuyerNominatedItem {
	n := BuyerNominatedItem{ItemCategory: scope, Brand: brand, ValidityDate: validity, SupplierName: name}
	n.ID = id
	n.NominatedSupplierID = &supplier
	return n
}

// #1853 / spec §7: a specific category before a material group before ALL,
// a specific brand before all brands within each; same-priority rows naming
// different suppliers make the line multiple nominated.
func TestPickNomination(t *testing.T) {
	zipper := NominationTarget{Section: ItemCategoryTrim, Categories: []string{"Zipper"}, Brand: "Kids", Date: "2026-12-01"}
	cases := []struct {
		name     string
		rows     []BuyerNominatedItem
		target   NominationTarget
		want     string // the single nominated supplier; "" none
		multiple string // the multiple nominated ones, |-joined
	}{
		{"nothing covers it", []BuyerNominatedItem{nomination(1, 1, "Fab Co", "All Fabric", "", "")}, zipper, "", ""},
		{"ALL covers any material", []BuyerNominatedItem{nomination(1, 1, "Any Co", "ALL", "", "")}, zipper, "Any Co", ""},
		{"a group beats ALL", []BuyerNominatedItem{
			nomination(1, 1, "Any Co", "ALL", "", ""),
			nomination(2, 2, "Trim Co", "All Stitching Trims", "", ""),
		}, zipper, "Trim Co", ""},
		{"a category beats a group, even for all brands", []BuyerNominatedItem{
			nomination(1, 2, "Trim Co", "All Stitching Trims", "Kids", ""),
			nomination(2, 3, "Zip Co", "zipper", "", ""),
		}, zipper, "Zip Co", ""},
		{"a specific brand beats all brands in one scope", []BuyerNominatedItem{
			nomination(1, 3, "Zip Co", "Zipper", "", ""),
			nomination(2, 4, "Kids Zip", "Zipper", "kids", ""),
		}, zipper, "Kids Zip", ""},
		{"another brand's row doesn't apply", []BuyerNominatedItem{
			nomination(1, 3, "Zip Co", "Zipper", "", ""),
			nomination(2, 4, "Men Zip", "Zipper", "Men", ""),
		}, zipper, "Zip Co", ""},
		{"an expired row doesn't apply", []BuyerNominatedItem{
			nomination(1, 1, "Any Co", "ALL", "", ""),
			nomination(2, 3, "Old Zip", "Zipper", "", "2026-11-30"),
		}, zipper, "Any Co", ""},
		{"valid through its last day", []BuyerNominatedItem{nomination(1, 3, "Zip Co", "Zipper", "", "2026-12-01")}, zipper, "Zip Co", ""},
		{"a group for another section doesn't apply", []BuyerNominatedItem{nomination(1, 5, "Box Co", "All Finishing & Packing Trims", "", "")}, zipper, "", ""},
		{"two suppliers for one scope: multiple", []BuyerNominatedItem{
			nomination(1, 3, "Zip Co", "Zipper", "", ""),
			nomination(2, 6, "Other Zip", "Zipper", "", ""),
			nomination(3, 3, "Zip Co", "zipper", "", ""),
		}, zipper, "", "Zip Co|Other Zip"},
		{"a group's suppliers by any of its names", []BuyerNominatedItem{
			nomination(1, 1, "Fab A", "All Fabric", "", ""),
			nomination(2, 2, "Fab B", "fabric", "", ""),
		}, NominationTarget{Section: ItemCategoryFabric, Categories: []string{"Woven Fabric"}}, "", "Fab A|Fab B"},
		{"multiple for all brands, single for the brand", []BuyerNominatedItem{
			nomination(1, 3, "Zip Co", "Zipper", "", ""),
			nomination(2, 6, "Other Zip", "Zipper", "", ""),
			nomination(3, 4, "Kids Zip", "Zipper", "Kids", ""),
		}, zipper, "Kids Zip", ""},
		{"a lower multiple doesn't matter", []BuyerNominatedItem{
			nomination(1, 1, "Any Co", "ALL", "", ""),
			nomination(2, 7, "Any Two", "ALL", "", ""),
			nomination(3, 3, "Zip Co", "Zipper", "", ""),
		}, zipper, "Zip Co", ""},
		{"the same supplier twice is single", []BuyerNominatedItem{
			nomination(1, 3, "Zip Co", "Zipper", "", ""),
			nomination(2, 3, "Zip Co", "Zipper", "", ""),
		}, zipper, "Zip Co", ""},
		{"the old placeholder 'Fabric' is All Fabric", []BuyerNominatedItem{nomination(1, 1, "Fab Co", "Fabric", "", "")},
			NominationTarget{Section: ItemCategoryFabric, Categories: []string{"Woven Fabric"}}, "Fab Co", ""},
		{"Other Charge lines take no nomination", []BuyerNominatedItem{nomination(1, 1, "Any Co", "ALL", "", "")},
			NominationTarget{Section: ItemCategoryOther}, "", ""},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			p, ok := PickNomination(c.rows, c.target)
			require.Equal(t, c.want != "" || c.multiple != "", ok)
			require.Equal(t, c.want, p.SupplierName)
			var names []string
			for _, s := range p.Suppliers {
				names = append(names, s.SupplierName)
			}
			switch {
			case c.multiple != "":
				require.Equal(t, NominationMultiple, p.Type)
				require.Equal(t, c.multiple, strings.Join(names, "|"))
				require.False(t, p.Picked())
			case c.want != "":
				require.Equal(t, NominationSingle, p.Type)
				require.Equal(t, []string{c.want}, names)
				require.True(t, p.Picked())
			default:
				require.Empty(t, p.Type)
				require.Empty(t, names)
			}
		})
	}
}

// nominationDB is a buyer with nominations, an active and an inactive
// supplier, and a cost sheet for the buyer's brand Kids.
func nominationDB(t *testing.T) (db *gorm.DB, sheet, legacySheet uint, zipCo, anyCo uint) {
	t.Helper()
	db = setupOrderRulesDB(t)
	require.NoError(t, db.AutoMigrate(&Item{}, &Supplier{}))
	raw := db.Session(&gorm.Session{SkipHooks: true})
	b := seedTestBuyer(t, db, activeBuyer("Nordic"))
	supplier := func(name, status string) uint {
		s := Supplier{SupplierName: name, Status: status}
		require.NoError(t, raw.Create(&s).Error)
		return s.ID
	}
	zipCo, anyCo = supplier("Zip Co", SupplierStatusActive), supplier("Any Co", SupplierStatusActive)
	gone := supplier("Gone Co", SupplierStatusDraft)
	for _, n := range []BuyerNominatedItem{
		nomination(0, anyCo, "Any Co", "ALL", "", ""),
		nomination(0, zipCo, "Zip Co", "Zipper", "Kids", ""),
		// A brand-specific button nomination whose supplier left the
		// approved list: the ALL row applies instead.
		nomination(0, gone, "Gone Co", "Button", "Kids", ""),
		// Snaps: Zip Co and Any Co both, multiple nominated.
		nomination(0, zipCo, "Zip Co", "Snap", "", ""),
		nomination(0, anyCo, "Any Co", "Snap", "", ""),
	} {
		n.BuyerID = b.ID
		require.NoError(t, raw.Create(&n).Error)
	}
	cs := CostSheet{BuyerID: &b.ID, PublicID: uuid.New(), Order: Order{Label: "Kids"}}
	require.NoError(t, raw.Create(&cs).Error)
	legacy := CostSheet{PublicID: uuid.New(), Order: Order{Label: "Kids"}}
	require.NoError(t, raw.Create(&legacy).Error)
	return db, cs.ID, legacy.ID, zipCo, anyCo
}

func extraOf(t *testing.T, it *Item) map[string]any {
	t.Helper()
	m := map[string]any{}
	if len(it.Extra) > 0 {
		require.NoError(t, json.Unmarshal(it.Extra, &m))
	}
	return m
}

// A line saved without a Source takes its buyer's nominated supplier; one
// the merchandiser gave a Source keeps it.
func TestItem_TakesBuyerNomination(t *testing.T) {
	db, sheet, legacySheet, zipCo, anyCo := nominationDB(t)
	item := func(sheetID uint, category ItemCategory, extra, source string) *Item {
		t.Helper()
		it := &Item{CostSheetID: sheetID, Category: category, ItemName: "Line", Source: source, Extra: datatypes.JSON(extra)}
		require.NoError(t, db.Create(it).Error)
		return it
	}

	zip := item(sheet, ItemCategoryTrim, `{"trimCategory":"Zipper"}`, "")
	require.Equal(t, SourceNominated, zip.Source)
	require.Equal(t, "Zip Co", zip.DevelopSupplier)
	ex := extraOf(t, zip)
	require.Equal(t, "Zip Co", ex["developSupplier"], "trims show the supplier from Extra")
	require.EqualValues(t, zipCo, ex["nominatedSupplierId"])
	require.NotZero(t, ex["nominationId"])
	var stored Item
	require.NoError(t, db.First(&stored, zip.ID).Error)
	require.Equal(t, SourceNominated, stored.Source)

	button := item(sheet, ItemCategoryTrim, `{"trimCategory":"Button"}`, "")
	require.Equal(t, "Any Co", button.DevelopSupplier, "the inactive supplier's row is skipped")
	require.EqualValues(t, anyCo, extraOf(t, button)["nominatedSupplierId"])

	require.Equal(t, NominationSingle, ex["nominationType"])
	require.Equal(t, []any{float64(zipCo)}, ex["nominatedSupplierIds"])

	// Multiple nominated: Nominated, no supplier picked; the merchandiser
	// picks one of the nominated ones.
	snap := item(sheet, ItemCategoryTrim, `{"trimCategory":"Snap"}`, "")
	require.Equal(t, SourceNominated, snap.Source)
	require.Empty(t, snap.DevelopSupplier)
	snapEx := extraOf(t, snap)
	require.Equal(t, NominationMultiple, snapEx["nominationType"])
	require.Equal(t, []any{float64(zipCo), float64(anyCo)}, snapEx["nominatedSupplierIds"])
	require.NotContains(t, snapEx, "developSupplier")
	require.NotContains(t, snapEx, "nominationId")
	picked := item(sheet, ItemCategoryTrim, `{"trimCategory":"Snap","developSupplier":"Any Co"}`, "")
	require.Equal(t, "Any Co", extraOf(t, picked)["developSupplier"], "the merchandiser's pick stays")
	require.Equal(t, SourceNominated, picked.Source)

	fabric := item(sheet, ItemCategoryFabric, `{"fabricCategory":"Woven Fabric"}`, "")
	require.Equal(t, "Any Co", fabric.DevelopSupplier)
	require.NotContains(t, extraOf(t, fabric), "developSupplier", "fabric keeps it in its column")

	chosen := item(sheet, ItemCategoryTrim, `{"trimCategory":"Zipper"}`, "Non-Nominated")
	require.Equal(t, "Non-Nominated", chosen.Source)
	require.Empty(t, chosen.DevelopSupplier)

	typed := item(sheet, ItemCategoryTrim, `{"trimCategory":"Zipper","developSupplier":"My Zip"}`, "")
	require.Equal(t, "My Zip", extraOf(t, typed)["developSupplier"], "a typed supplier stays")

	charge := item(sheet, ItemCategoryOther, `{}`, "")
	require.Empty(t, charge.Source)

	legacy := item(legacySheet, ItemCategoryTrim, `{"trimCategory":"Zipper"}`, "")
	require.Empty(t, legacy.Source, "a sheet with no buyer id takes no nomination")

	// Cleared later, the Source is filled again on save.
	require.NoError(t, db.Model(&Item{}).Where("id = ?", chosen.ID).UpdateColumn("source", "").Error)
	var cleared Item
	require.NoError(t, db.First(&cleared, chosen.ID).Error)
	require.NoError(t, db.Save(&cleared).Error)
	require.Equal(t, SourceNominated, cleared.Source)
	require.Equal(t, "Zip Co", cleared.DevelopSupplier)
}

// Rows of one buyer, scope and brand naming different suppliers make the
// item multiple nominated; a material group counts by any of its names.
func TestCountNominatedSuppliers(t *testing.T) {
	sup := func(id uint) *uint { return &id }
	rows := []BuyerNominatedItem{
		{BuyerChildBase: BuyerChildBase{BuyerID: 1}, ItemCategory: "Zipper", NominatedSupplierID: sup(10)},
		{BuyerChildBase: BuyerChildBase{BuyerID: 1}, ItemCategory: " zipper ", NominatedSupplierID: sup(11)},
		{BuyerChildBase: BuyerChildBase{BuyerID: 1}, ItemCategory: "Zipper", NominatedSupplierID: sup(10)},
		{BuyerChildBase: BuyerChildBase{BuyerID: 1}, ItemCategory: "Zipper", Brand: "Kids", NominatedSupplierID: sup(12)},
		{BuyerChildBase: BuyerChildBase{BuyerID: 2}, ItemCategory: "Zipper", NominatedSupplierID: sup(13)},
		{BuyerChildBase: BuyerChildBase{BuyerID: 1}, ItemCategory: "All Fabric", NominatedSupplierID: sup(10)},
		{BuyerChildBase: BuyerChildBase{BuyerID: 1}, ItemCategory: "fabric", NominatedSupplierID: sup(14)},
		{BuyerChildBase: BuyerChildBase{BuyerID: 1}, ItemCategory: "Button"},
	}
	counts := CountNominatedSuppliers(rows)
	require.Equal(t, 2, counts[NominationShareKey(1, "ZIPPER", "")])
	require.Equal(t, 1, counts[NominationShareKey(1, "Zipper", "kids")], "a brand's rows are their own")
	require.Equal(t, 1, counts[NominationShareKey(2, "Zipper", "")])
	require.Equal(t, 2, counts[NominationShareKey(1, "all fabrics", "")])
	require.Zero(t, counts[NominationShareKey(1, "Button", "")], "a row with no supplier nominates no one")

	require.Equal(t, NominationSingle, NominationType(1))
	require.Equal(t, NominationMultiple, NominationType(3))
	require.Empty(t, NominationType(0))

	require.True(t, NominationLive(rows[0], "2026-12-13"))
	expired := rows[0]
	expired.ValidityDate = "2026-12-12"
	require.False(t, NominationLive(expired, "2026-12-13"))
	expired.ValidityDate = "2026-12-13"
	require.True(t, NominationLive(expired, "2026-12-13"), "valid through its last day")
	require.False(t, NominationLive(rows[7], "2026-12-13"))
}
