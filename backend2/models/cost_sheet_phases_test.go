package models

import (
	"encoding/json"
	"testing"
)

func TestCostSheetPhasesWithData(t *testing.T) {
	orderBookID := uint(7)
	cases := []struct {
		name  string
		sheet CostSheet
		want  string
	}{
		{"created from an order book has Phase 1", CostSheet{OrderBookID: &orderBookID}, "[1]"},
		{"no order book has no phase", CostSheet{}, "[]"},
	}
	for _, tc := range cases {
		got, err := json.Marshal(tc.sheet.PhasesWithData())
		if err != nil {
			t.Fatal(err)
		}
		if string(got) != tc.want {
			t.Errorf("%s: got %s, want %s", tc.name, got, tc.want)
		}
	}
}
