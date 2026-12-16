package models

import (
	"errors"
	"strings"
	"testing"
)

func row(category, sub, itemType, name string) SupplierBusinessConfig {
	return SupplierBusinessConfig{ItemCategory: category, ItemSubCategory: sub, ItemType: itemType, ItemName: name}
}

func TestBusinessConfigsOverlap(t *testing.T) {
	cases := []struct {
		name string
		a, b SupplierBusinessConfig
		want bool
	}{
		{"same sub and type, any case and spacing",
			row("trim", "Main Label", "Woven", "Woven Main Label"), row("trim", " main  label ", "woven", "x"), true},
		{"different types",
			row("trim", "Zipper", "Metal", "Metal Zipper"), row("trim", "Zipper", "Nylon Coil", "Nylon Coil Zipper"), false},
		{"any against a specific type",
			row("trim", "Zipper", "", "Zipper"), row("trim", "Zipper", "Metal", "Metal Zipper"), true},
		{"a specific type against any",
			row("trim", "Zipper", "Metal", "Metal Zipper"), row("trim", "Zipper", "Any", "Zipper"), true},
		{"another sub-category",
			row("packing", "Hanger", "", "Hanger"), row("packing", "Hanger Clip", "", "Hanger Clip"), false},
		{"another category",
			row("trim", "Elastic", "", "Elastic"), row("packing", "Elastic", "", "Elastic"), false},
		{"rows saved before families go by name",
			row("mis", "", "", "WASH"), row("mis", "", "", " wash "), true},
		{"a family row and an old named row don't meet",
			row("mis", "Wash", "", "Wash"), row("mis", "", "", "Wash"), false},
	}
	for _, tc := range cases {
		if got := BusinessConfigsOverlap(&tc.a, &tc.b); got != tc.want {
			t.Errorf("%s: overlap = %v, want %v", tc.name, got, tc.want)
		}
	}
}

func TestValidateBusinessConfigs_NamesTheRows(t *testing.T) {
	rows := []SupplierBusinessConfig{
		row("packing", "Hang Tag String", "", "Hang Tag String"),
		row("trim", "Zipper", "Metal", "Metal Zipper"),
		row("packing", "Hanger", "", "Hanger"),
		row("trim", "Zipper", "", "Zipper"),
	}
	err := ValidateBusinessConfigs(rows)
	if !errors.Is(err, ErrDuplicateBusinessConfig) {
		t.Fatalf("err = %v, want ErrDuplicateBusinessConfig", err)
	}
	if !strings.Contains(err.Error(), "row 4 repeats row 2") {
		t.Errorf("err = %q, want it to name rows 4 and 2", err)
	}
	if err := ValidateBusinessConfigs(rows[:3]); err != nil {
		t.Errorf("distinct rows: err = %v", err)
	}
}
