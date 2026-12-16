package poextract

import (
	"testing"
	"time"
)

func TestOneMonthBefore(t *testing.T) {
	cases := map[string]string{
		"2026-11-10": "2026-10-10",
		"2026-01-15": "2025-12-15",
		"2026-03-31": "2026-02-28",
		"2028-03-30": "2028-02-29",
		"2026-07-31": "2026-06-30",
	}
	for in, want := range cases {
		ship, _ := time.Parse(dateLayout, in)
		if got := oneMonthBefore(ship).Format(dateLayout); got != want {
			t.Errorf("oneMonthBefore(%s) = %s, want %s", in, got, want)
		}
	}
}

func TestNormalize(t *testing.T) {
	r := Result{
		Sizes:   []string{" S ", "M"},
		Colours: []string{"Navy"},
		PurchaseOrders: []PurchaseOrder{
			{
				PoNumber: " PO-1 ", ShipDate: "2026-11-10", PCD: "1999-01-01",
				Lines: []Line{
					{Colour: "Navy", Size: "S", Qty: 10},
					{Colour: "Black", Size: "L", Qty: 5},
					{Colour: "Navy", Size: "M", Qty: 0},
				},
			},
			{PoNumber: "PO-2", ShipDate: "not a date"},
			{},
		},
	}
	normalize(&r, false)

	if len(r.PurchaseOrders) != 2 {
		t.Fatalf("got %d POs, want 2", len(r.PurchaseOrders))
	}
	po := r.PurchaseOrders[0]
	if po.PoNumber != "PO-1" || po.ShipDate != "2026-11-10" || po.PCD != "2026-10-10" {
		t.Errorf("unexpected PO header: %+v", po)
	}
	if len(po.Lines) != 2 {
		t.Errorf("got %d lines, want 2 (zero qty dropped)", len(po.Lines))
	}
	if r.PurchaseOrders[1].ShipDate != "" || r.PurchaseOrders[1].PCD != "" {
		t.Errorf("invalid ship date should leave both dates empty: %+v", r.PurchaseOrders[1])
	}
	if got := r.Sizes; len(got) != 3 || got[0] != "S" || got[2] != "L" {
		t.Errorf("sizes = %v", got)
	}
	if got := r.Colours; len(got) != 2 || got[1] != "Black" {
		t.Errorf("colours = %v", got)
	}
}

// TestNormalizeKeepsRepeatedColourRows: a PO with the same colour on two
// item rows (REDTAPE's RSI0077 and RSI0078, both PINK, 700/1400/1500/950/450
// each) keeps both rows separate, each with its own quantities — they are
// neither merged nor summed. Only an exact repeat (same colour, item and
// size) is folded into one line.
func TestNormalizeKeepsRepeatedColourRows(t *testing.T) {
	row := func(item, colour string) []Line {
		return []Line{
			{Colour: colour, Item: item, Size: "XS/32", Qty: 700},
			{Colour: colour, Item: item, Size: "S/34", Qty: 1400},
			{Colour: colour, Item: item, Size: "M/36", Qty: 1500},
			{Colour: colour, Item: item, Size: "L/38", Qty: 950},
			{Colour: colour, Item: item, Size: "XL/40", Qty: 450},
		}
	}
	var lines []Line
	lines = append(lines, row("RSI0076", "YELLOW")...)
	lines = append(lines, row("RSI0077", "PINK")...)
	lines = append(lines, row(" RSI0078 ", "PINK")...)
	lines = append(lines, row("RSI0079", "GREEN")...)
	// The model repeating one cell of a row is folded into that row.
	lines = append(lines, Line{Colour: "Green", Item: "rsi0079", Size: "xl/40", Qty: 50})

	r := Result{PurchaseOrders: []PurchaseOrder{{PoNumber: "42200454", Lines: lines}}}
	normalize(&r, false)

	got := map[string]int{}
	total := 0
	for _, l := range r.PurchaseOrders[0].Lines {
		got[l.Item+"|"+l.Colour+"|"+l.Size] += l.Qty
		total += l.Qty
	}
	if n := len(r.PurchaseOrders[0].Lines); n != 20 {
		t.Fatalf("got %d lines, want 20 (4 rows x 5 sizes)", n)
	}
	want := map[string]int{
		"RSI0077|PINK|S/34": 1400, "RSI0078|PINK|S/34": 1400,
		"RSI0077|PINK|XL/40": 450, "RSI0078|PINK|XL/40": 450,
		"RSI0079|GREEN|XL/40": 500,
	}
	for k, v := range want {
		if got[k] != v {
			t.Errorf("%s = %d, want %d", k, got[k], v)
		}
	}
	if total != 20050 {
		t.Errorf("total = %d, want 20050 (nothing lost)", total)
	}
	if len(r.Colours) != 3 {
		t.Errorf("colours = %v, want YELLOW, PINK, GREEN", r.Colours)
	}
}

func TestNormalizeBuyerMatch(t *testing.T) {
	cases := []struct {
		in      string
		checked bool
		want    string
	}{
		{BuyerMatch, true, BuyerMatch},
		{BuyerMismatch, true, BuyerMismatch},
		{"", true, BuyerNotFound},
		{"maybe", true, BuyerNotFound},
		{BuyerMatch, false, ""},
	}
	for _, c := range cases {
		r := Result{BuyerName: " Acme ", BuyerMatch: c.in}
		normalize(&r, c.checked)
		if r.BuyerMatch != c.want || r.BuyerName != "Acme" {
			t.Errorf("normalize(%q, %v) = %q / %q, want %q / \"Acme\"", c.in, c.checked, r.BuyerMatch, r.BuyerName, c.want)
		}
	}
}
