package sourcing

import (
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/models"
)

func nominatedRow(id, supplierID uint, scope, supplier, validity string) models.BuyerNominatedItem {
	n := models.BuyerNominatedItem{ItemCategory: scope, SupplierName: supplier, ValidityDate: validity}
	n.ID = id
	n.NominatedSupplierID = &supplierID
	return n
}

func TestClassifyNomination(t *testing.T) {
	const date = "2026-12-14"
	zipper := map[string]any{"trimCategory": "Zipper"}
	line := func(supplier string, extra map[string]any) nominationInfo {
		return nominationInfo{Nominated: true, Category: string(models.ItemCategoryTrim), Extra: extra, Supplier: supplier}
	}
	single := []models.BuyerNominatedItem{nominatedRow(1, 11, "Zipper", "Zip Co", "")}
	multiple := []models.BuyerNominatedItem{
		nominatedRow(1, 11, "Zipper", "Zip Co", ""),
		nominatedRow(2, 13, "Zipper", "Other Zip", ""),
	}

	cases := []struct {
		name string
		info nominationInfo
		rows []models.BuyerNominatedItem
		want nominationResult
	}{
		{"not nominated", nominationInfo{Category: "trim", Extra: zipper}, single,
			nominationResult{Kind: NominationNonNominated}},
		{"buyer nominates the same supplier", line("zip co ", zipper), single,
			nominationResult{Kind: NominationVerified, Type: models.NominationSingle, SupplierIDs: []uint{11}}},
		{"matched by the stamped supplier id after a rename",
			line("Zip Company", map[string]any{"trimCategory": "Zipper", "nominatedSupplierId": float64(11)}), single,
			nominationResult{Kind: NominationVerified, Type: models.NominationSingle, SupplierIDs: []uint{11}}},
		{"one of several buyer suppliers", line("Other Zip", zipper), multiple,
			nominationResult{Kind: NominationVerified, Type: models.NominationMultiple, SupplierIDs: []uint{11, 13}}},
		{"multiple, none picked yet", line("", zipper), multiple,
			nominationResult{Kind: NominationVerified, Type: models.NominationMultiple, SupplierIDs: []uint{11, 13}}},
		{"single, no supplier on the sheet", line("", zipper), single,
			nominationResult{Kind: NominationNonVerified}},
		{"merchant's supplier isn't the buyer's", line("My Zip", zipper), single,
			nominationResult{Kind: NominationNonVerified}},
		{"buyer nominates nothing for the item", line("Zip Co", map[string]any{"trimCategory": "Button"}), single,
			nominationResult{Kind: NominationNonVerified}},
		{"expired nomination", line("Zip Co", zipper),
			[]models.BuyerNominatedItem{nominatedRow(1, 11, "Zipper", "Zip Co", "2026-01-01")},
			nominationResult{Kind: NominationNonVerified}},
		{"free-text buyer (no rows)", line("Zip Co", zipper), nil,
			nominationResult{Kind: NominationNonVerified}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			require.Equal(t, tc.want, classifyNomination(tc.info, tc.rows, date))
		})
	}
}
