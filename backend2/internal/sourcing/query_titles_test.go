package sourcing

import (
	"slices"
	"testing"
)

func TestQueryTitles_FollowTheCategoryPopup(t *testing.T) {
	trim := QueryTitles("trim", nil)
	if len(trim) == 0 || trim[0] != "Category" {
		t.Fatalf("trim titles start with the popup's first field: %v", trim)
	}
	for _, want := range []string{"Construction", "Tex / Finish Type", "Height", "Width", "UOM", "Wastage%"} {
		if !slices.Contains(trim, want) {
			t.Errorf("trim titles miss %q: %v", want, trim)
		}
	}
	for _, unwanted := range []string{"Item Photo", "Item Name","Fabric Construction", "Cuttable Width (Inch)", "UM"} {
		if slices.Contains(trim, unwanted) {
			t.Errorf("trim titles must not list %q: %v", unwanted, trim)
		}
	}

	mis := QueryTitles("mis", []byte(`not json`))
	if !slices.Equal(mis, []string{"Item Name", "Description", "Consumption", "Price", "Wastage%", "Source", "UM"}) {
		t.Errorf("value addition titles: %v", mis)
	}

	// A master-list Value Addition line is edited in the trim popup.
	if got := QueryTitles("mis", []byte(`{"trimCategory":"Wash"}`)); !slices.Equal(got, QueryTitles("trim", nil)) {
		t.Errorf("master-list value addition as trim: %v", got)
	}

	// A Revision Log line reads as the section it was added to.
	if got := QueryTitles("revision_new", []byte(`{"revisionCategory":"packing"}`)); !slices.Equal(got, QueryTitles("packing", nil)) {
		t.Errorf("revision line as packing: %v", got)
	}
	// A knit fabric has loop length and gauge, not the woven counts.
	knit := QueryTitles("fabric", []byte(`{"fabricCategory":"Knit"}`))
	if !slices.Contains(knit, "Loop Length") || slices.Contains(knit, "Count Warp") {
		t.Errorf("knit titles: %v", knit)
	}
}
