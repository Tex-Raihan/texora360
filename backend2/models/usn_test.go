package models

import (
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/datatypes"

	"backend2/internal/platform/testutil"
)

// A usn carries its cost sheet's CS number, not the sheet's database id:
// sheet 2 numbered G26-44 issues F44-…; a sheet whose number isn't
// written or readable yet falls back to its own id.
func TestUsnNumber_FromCsNumber(t *testing.T) {
	db := testutil.SetupDB(t, &CostSheet{})
	require.NoError(t, db.Exec("INSERT INTO cost_sheets (id, order_no) VALUES (2, 'G26-44'), (3, ''), (4, 'DRAFT')").Error)

	for _, tc := range []struct {
		costSheetID uint
		want        string
	}{
		{2, "44"}, // numbered from its order
		{3, "3"},  // no number written yet
		{4, "4"},  // a number with no digits to take
		{9, "9"},  // no such sheet
	} {
		got, err := usnNumber(db, tc.costSheetID)
		require.NoError(t, err)
		require.Equal(t, tc.want, got, "cost sheet %d", tc.costSheetID)
	}

	number, err := usnNumber(db, 2)
	require.NoError(t, err)
	require.Regexp(t, `^F44-[A-Z2-9]{8}$`, newUsn(ItemCategoryFabric, number))
	require.Regexp(t, `^RN44-[A-Z2-9]{8}$`, newUsn(ItemCategoryRevisionNew, number))
}

// A Revision Log "Add New Item" row is tagged with the section it was
// created for, not with revision_new: a new fabric is F44-…, a new
// packing trim P44-…. Only a row that names no usable section falls back
// to RN44-…, and no other category is affected.
func TestUsnCategory_NewItemTakesItsSection(t *testing.T) {
	for _, tc := range []struct {
		name string
		item Item
		want ItemCategory
	}{
		{
			name: "new fabric",
			item: Item{Category: ItemCategoryRevisionNew, Revision: true,
				Extra: datatypes.JSON(`{"revisionCategory":"fabric"}`)},
			want: ItemCategoryFabric,
		},
		{
			name: "new packing trim",
			item: Item{Category: ItemCategoryRevisionNew, Revision: true,
				Extra: datatypes.JSON(`{"revisionCategory":"packing"}`)},
			want: ItemCategoryPacking,
		},
		{
			name: "operational breakdown is not a section here",
			item: Item{Category: ItemCategoryRevisionNew, Revision: true,
				Extra: datatypes.JSON(`{"revisionCategory":"operational"}`)},
			want: ItemCategoryRevisionNew,
		},
		{
			name: "no section named",
			item: Item{Category: ItemCategoryRevisionNew, Revision: true},
			want: ItemCategoryRevisionNew,
		},
		{
			name: "a change to an existing line keeps its own category",
			item: Item{Category: ItemCategoryRevisionOld,
				Extra: datatypes.JSON(`{"changesUsn":"F44-ABCDEFGH"}`)},
			want: ItemCategoryRevisionOld,
		},
		{
			name: "an ordinary line is untouched",
			item: Item{Category: ItemCategoryTrim},
			want: ItemCategoryTrim,
		},
	} {
		t.Run(tc.name, func(t *testing.T) {
			require.Equal(t, tc.want, tc.item.UsnCategory())
		})
	}

	fabric := Item{Category: ItemCategoryRevisionNew, Revision: true,
		Extra: datatypes.JSON(`{"revisionCategory":"fabric"}`)}
	require.Regexp(t, `^F44-[A-Z2-9]{8}$`, newUsn(fabric.UsnCategory(), "44"))
}
