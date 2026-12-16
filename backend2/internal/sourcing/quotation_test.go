package sourcing

import (
	"errors"
	"strings"
	"testing"

	"backend2/models"
)

func TestValidateAwards(t *testing.T) {
	lines := []EventLine{
		{Line: Line{ItemID: 1, Usn: "F1-A", Qty: 10}},
		{Line: Line{ItemID: 2, Usn: "T1-B", Qty: 100}},
	}
	one, two := uint(1), uint(2)
	offers := []models.BiddingOffer{
		{BaseModel: models.BaseModel{ID: 11}, ItemID: &one, SupplierID: 7, SupplierName: "Etasia"},
		{BaseModel: models.BaseModel{ID: 12}, ItemID: &one, SupplierID: 8, SupplierName: "Delta"},
		{BaseModel: models.BaseModel{ID: 13}, SupplierID: 9, SupplierName: "Whole Co"}, // whole event
		{BaseModel: models.BaseModel{ID: 14}, ItemID: &two, SupplierID: 7, SupplierName: "Etasia"},
	}
	offer := func(id uint) *uint { return &id }
	split := []AwardInput{
		{ItemID: 1, SupplierID: 7, OfferID: offer(11), Qty: 6, ApprovedPrice: 1.5},
		{ItemID: 1, SupplierID: 8, Qty: 4, ApprovedPrice: 1.8},
		{ItemID: 2, SupplierID: 9, OfferID: offer(13), Qty: 60, ApprovedPrice: 0.09},
		{ItemID: 2, SupplierID: 7, Qty: 40.0004, ApprovedPrice: 0.1}, // within the rounding tolerance
	}

	names, err := ValidateAwards(lines, offers, split, true)
	if err != nil {
		t.Fatalf("a full split is valid: %v", err)
	}
	if names[9] != "Whole Co" || names[8] != "Delta" {
		t.Fatalf("names = %v", names)
	}
	if _, err := ValidateAwards(lines, offers, split[:2], false); err != nil {
		t.Fatalf("a draft may leave a line unawarded: %v", err)
	}

	for name, tc := range map[string]struct {
		awards   []AwardInput
		complete bool
		want     string
	}{
		"line left out on submit":  {split[:2], true, "T1-B: 0 of its required 100"},
		"part of a line on submit": {split[:3], true, "T1-B: 60 of its required 100"},
		"too much, even in a draft": {
			[]AwardInput{{ItemID: 1, SupplierID: 7, Qty: 11, ApprovedPrice: 1}}, false, "more than its required 10"},
		"no offer for the line": {
			[]AwardInput{{ItemID: 2, SupplierID: 8, Qty: 1, ApprovedPrice: 1}}, false, "supplier 8 has no offer"},
		"another supplier's offer": {
			[]AwardInput{{ItemID: 1, SupplierID: 7, OfferID: offer(12), Qty: 1, ApprovedPrice: 1}}, false, "offer 12 is not"},
		"not a line": {
			[]AwardInput{{ItemID: 3, SupplierID: 7, Qty: 1, ApprovedPrice: 1}}, false, "not a line of this bid"},
		"zero price": {
			[]AwardInput{{ItemID: 1, SupplierID: 7, Qty: 1}}, false, "above zero"},
		"same supplier twice": {
			[]AwardInput{{ItemID: 1, SupplierID: 7, Qty: 1, ApprovedPrice: 1}, {ItemID: 1, SupplierID: 7, Qty: 1, ApprovedPrice: 1}}, false, "twice"},
	} {
		_, err := ValidateAwards(lines, offers, tc.awards, tc.complete)
		if err == nil || !errors.Is(err, ErrInvalidAwards) || !strings.Contains(err.Error(), tc.want) {
			t.Errorf("%s: err = %v, want it to mention %q", name, err, tc.want)
		}
	}
}

func TestSectionLabel(t *testing.T) {
	for in, want := range map[string]string{
		"fabric": "Fabric", "trim": "Stitching Trims", "packing": "Finishing & Packing Trims",
		"mis": "Value Addition", "other": "Other Charge", "Stitching Trims": "Stitching Trims", "odd": "odd",
	} {
		if got := SectionLabel(in); got != want {
			t.Errorf("SectionLabel(%q) = %q, want %q", in, got, want)
		}
	}
}
