package models

import (
	"strings"
	"testing"

	"gorm.io/datatypes"
)

func TestPoApprovalProblem(t *testing.T) {
	sized := datatypes.JSON(`[{"colour":"Red","size":"S","qty":40,"orderQty":100},{"colour":"Red","size":"M","qty":60,"orderQty":100}]`)
	zeroSizes := datatypes.JSON(`[{"colour":"Red","size":"S","qty":0,"orderQty":6800},{"colour":"Red","size":"M","qty":0,"orderQty":6800}]`)
	partial := datatypes.JSON(`[{"colour":"Red","size":"S","qty":40,"orderQty":100},{"colour":"Red","size":"M","qty":0,"orderQty":100}]`)
	sizeLater := datatypes.JSON(`[{"colour":"Red","size":"","qty":500,"orderQty":500}]`)
	for _, tc := range []struct {
		name   string
		fob    float64
		matrix datatypes.JSON
		want   string // substring of the problem, "" when approvable
	}{
		{"complete", 5, sized, ""},
		{"size later has no breakdown yet", 5, sizeLater, ""},
		{"FOB 0", 0, sized, "PO FOB"},
		{"no qty", 5, datatypes.JSON(`[]`), "PO qty"},
		{"order qty only, sizes all 0", 5, zeroSizes, ""},
		{"partial breakdown not adding up", 5, partial, "size breakdown for Red"},
	} {
		got := PoApprovalProblem(tc.fob, tc.matrix)
		if (tc.want == "") != (got == "") || !strings.Contains(got, tc.want) {
			t.Errorf("%s: got %q, want %q", tc.name, got, tc.want)
		}
	}
}
