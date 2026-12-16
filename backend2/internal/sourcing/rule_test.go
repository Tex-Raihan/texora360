package sourcing

import "testing"

func TestIsNominated(t *testing.T) {
	for source, want := range map[string]bool{
		"Nominated": true, " nominated ": true, "NOMINATED": true,
		"Non-Nominated": false, "Non Nominated": false, "non_nominated": false,
		"TBA": false, "": false,
	} {
		if got := IsNominated(source); got != want {
			t.Errorf("IsNominated(%q) = %v, want %v", source, got, want)
		}
	}
}

func TestLineKey(t *testing.T) {
	buyer := func(id uint) *uint { return &id }
	line := func(name, kind string, b *uint, supplier string, ids ...uint) *Line {
		return &Line{Category: "fabric", ItemName: name, Nominated: kind != NominationNonNominated,
			NominationKind: kind, Supplier: supplier, NominatedSupplierIDs: ids, buyerID: b}
	}
	key := func(l *Line) GroupKey {
		k, ok := lineKey(l)
		if !ok {
			t.Fatalf("%+v has no key", *l)
		}
		return k
	}

	// Non-nominated: the item only, whatever the buyer or supplier.
	if a, b := key(line(" Cotton ", NominationNonNominated, buyer(1), "A")), key(line("cotton", NominationNonNominated, buyer(2), "")); a != b || a.BuyerID != 0 {
		t.Errorf("non-nominated lines of two buyers must share a key: %+v vs %+v", a, b)
	}
	// Verified: buyer, item and the buyer profile's supplier set.
	v := key(line("Cotton", NominationVerified, buyer(1), "Zip Co", 11, 13))
	if v.SupplierKey != "11,13" || v.BuyerID != 1 || v.Kind != NominationVerified {
		t.Errorf("verified key: %+v", v)
	}
	if v == key(line("Cotton", NominationVerified, buyer(2), "Zip Co", 11, 13)) {
		t.Error("another buyer's verified line must not share the key")
	}
	if v == key(line("Cotton", NominationVerified, buyer(1), "Zip Co", 11)) {
		t.Error("another supplier set must not share the key")
	}
	// Non-verified: buyer and item, whatever supplier the merchant typed.
	a := key(line("Cotton", NominationNonVerified, buyer(1), "Mill A"))
	if b := key(line("cotton", NominationNonVerified, buyer(1), "Mill B")); a != b || a.SupplierKey != "" {
		t.Errorf("non-verified lines of one buyer must share a key: %+v vs %+v", a, b)
	}
	if a == key(line("Cotton", NominationNonVerified, buyer(2), "Mill A")) {
		t.Error("another buyer's non-verified line must not share the key")
	}
	// A nominated line with no buyer id has no key.
	if _, ok := lineKey(line("Cotton", NominationNonVerified, nil, "Mill A")); ok {
		t.Error("a nominated line without a buyer id must not be groupable")
	}
}

func TestLineSupplier(t *testing.T) {
	extra := `{"developSupplier":" Mill X "}`
	if got := lineSupplier("", &extra); got != "Mill X" {
		t.Errorf("from extra: got %q", got)
	}
	if got := lineSupplier("Mill Y", &extra); got != "Mill Y" {
		t.Errorf("column wins: got %q", got)
	}
	bad := `{"developSupplier":5}`
	if got := lineSupplier("", &bad); got != "" {
		t.Errorf("non-string: got %q", got)
	}
	if got := lineSupplier("", nil); got != "" {
		t.Errorf("nil extra: got %q", got)
	}
}
