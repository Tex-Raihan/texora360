package dto

import (
	"testing"

	"backend2/models"
)

// The order forms send the picked brand's id, so the summary carries each
// brand's row id next to its name.
func TestToBuyerSummaryDTO_BrandOptions(t *testing.T) {
	b := models.Buyer{BuyerName: "Nordic Wear"}
	b.Brands = []models.BuyerBrand{{BrandName: "Nordic Kids"}, {BrandName: "Nordic Men"}}
	b.Brands[0].ID, b.Brands[1].ID = 7, 9

	got := ToBuyerSummaryDTO(b, true).BrandOptions
	want := []BuyerBrandOptionDTO{{ID: 7, Name: "Nordic Kids"}, {ID: 9, Name: "Nordic Men"}}
	if len(got) != len(want) {
		t.Fatalf("brandOptions = %+v, want %+v", got, want)
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("brandOptions[%d] = %+v, want %+v", i, got[i], want[i])
		}
	}

	if opts := ToBuyerSummaryDTO(models.Buyer{}, false).BrandOptions; opts == nil || len(opts) != 0 {
		t.Fatalf("a buyer without brands has an empty list, not null: %#v", opts)
	}
}
