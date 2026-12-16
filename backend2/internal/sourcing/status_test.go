package sourcing

import "testing"

// fullWoven is a woven fabric line with every item field filled.
func fullWoven() statusInputs {
	return statusInputs{
		Category: "fabric",
		Extra: map[string]any{
			"fiberComposition": "100% Cotton", "countWarp": "40S", "countWeft": "40S",
			"epi": "120", "ppi": "80", "cuttableWidth": "58", "dyeType": "Solid",
		},
		TotalReq: 5000, Gsm: "180", FinishType: "Peach", ShrinkageLength: 3,
		Source: "Nominated", Um: "YDS",
	}
}

func TestStatusPercent(t *testing.T) {
	knit := fullWoven()
	knit.Extra = map[string]any{
		"fabricCategory": "Knit Fabric Types", "fiberComposition": "Cotton",
		"cuttableWidth": "60", "dyeType": "Yarn Dyed",
	}
	knit.YarnCount = 30

	trim := statusInputs{
		Category: "trim", Extra: map[string]any{"construction": "Vislon", "texFinish": "Matte"},
		TotalReq: 10, Gsm: "40", Source: "Non-Nominated", Um: "PCS",
	}

	revision := trim
	revision.Category = "revision_new"
	revision.Extra = map[string]any{"revisionCategory": "trim", "construction": "Vislon", "texFinish": "Matte"}

	for _, tc := range []struct {
		name string
		in   statusInputs
		want int
	}{
		{"empty woven fabric", statusInputs{Category: "fabric"}, 0},
		// The 6 fields with no source yet always count as blank.
		{"woven fabric, 5 of 19", statusInputs{
			Category: "fabric", TotalReq: 1, Source: "Nominated", Um: "MTR", Gsm: "180",
			Extra: map[string]any{"dyeType": "Solid"},
		}, 26},
		{"full woven fabric: 13 of 19", fullWoven(), 13 * 100 / 19},
		{"full knit fabric: 10 of 16", knit, 10 * 100 / 16},
		{"full trim: 6 of 12", trim, 50},
		{"revision_new scored as its section", revision, 50},
		{"packing, 3 of 10", statusInputs{Category: "packing", TotalReq: 1, Source: "x", Um: "PCS"}, 30},
		{"other, 3 of 9", statusInputs{Category: "other", TotalReq: 1, Source: "x", Um: "PCS"}, 33},
		{"unknown category scored as other", statusInputs{Category: "", TotalReq: 1, Source: "x", Um: "PCS"}, 33},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if got := StatusPercent(tc.in); got != tc.want {
				t.Errorf("StatusPercent = %d, want %d", got, tc.want)
			}
		})
	}
}

func TestFieldsFor(t *testing.T) {
	for _, tc := range []struct {
		category string
		extra    map[string]any
		want     int
	}{
		{"fabric", nil, 19},
		{"Fabric", map[string]any{"fabricCategory": "Woven"}, 19},
		{"fabric", map[string]any{"fabricCategory": "Knit"}, 16},
		{"trim", nil, 12},
		{"packing", nil, 10},
		{"mis", nil, 9},
		{"other", nil, 9},
		{"revision_new", map[string]any{"revisionCategory": "fabric"}, 19},
		{"revision_new", map[string]any{"revisionCategory": "operational"}, 9},
		{"revision_new", nil, 9},
	} {
		if got := len(fieldsFor(tc.category, tc.extra)); got != tc.want {
			t.Errorf("fieldsFor(%q, %v) has %d fields, want %d", tc.category, tc.extra, got, tc.want)
		}
	}
}

func TestFilled(t *testing.T) {
	for _, tc := range []struct {
		name  string
		field statusField
		in    statusInputs
		want  bool
	}{
		{"Quantity", fieldQuantity, statusInputs{TotalReq: 5000}, true},
		{"Quantity zero", fieldQuantity, statusInputs{Um: "MTR"}, false},
		{"GSM from gsmBeforeWash", fieldGsm, statusInputs{Extra: map[string]any{"gsmBeforeWash": "200"}}, true},
		{"GSM blank", fieldGsm, statusInputs{Gsm: "  "}, false},
		{"Finish Type from texFinish", fieldFinishType, statusInputs{Extra: map[string]any{"texFinish": "Matte"}}, true},
		{"Construction from EPI only", fieldConstruction, statusInputs{Extra: map[string]any{"epi": "120"}}, true},
		{"Construction from text", fieldConstruction, statusInputs{Extra: map[string]any{"construction": "Twill"}}, true},
		{"Construction blank", fieldConstruction, statusInputs{Extra: map[string]any{"epi": " ", "ppi": ""}}, false},
		{"Yarn Count from warp", fieldYarnCount, statusInputs{Extra: map[string]any{"countWarp": "40S"}}, true},
		{"Yarn Count from column", fieldYarnCount, statusInputs{YarnCount: 30}, true},
		{"Shrinkage width only", fieldShrinkage, statusInputs{ShrinkageWidth: -2}, true},
		{"Shrinkage zero", fieldShrinkage, statusInputs{}, false},
		{"numeric Extra value", fieldCuttableWidth, statusInputs{Extra: map[string]any{"cuttableWidth": 58.0}}, true},
		{"zero numeric Extra value", fieldCuttableWidth, statusInputs{Extra: map[string]any{"cuttableWidth": 0.0}}, false},
		{"no source yet: Payment Terms", fieldPaymentTerms, fullWoven(), false},
		{"no source yet: Note", fieldNote, fullWoven(), false},
	} {
		if got := filled(tc.field, tc.in); got != tc.want {
			t.Errorf("%s: filled = %v, want %v", tc.name, got, tc.want)
		}
	}
}

func TestParseExtra(t *testing.T) {
	s := func(v string) *string { return &v }
	if parseExtra(nil) != nil || parseExtra(s("")) != nil || parseExtra(s("[1]")) != nil || parseExtra(s("{bad")) != nil {
		t.Error("parseExtra of empty, non-object or invalid JSON should be nil")
	}
	if m := parseExtra(s(`{"dyeType":" Solid "}`)); extraText(m, "dyeType") != "Solid" {
		t.Errorf("extraText = %q, want Solid", extraText(m, "dyeType"))
	}
}


func TestPriceText(t *testing.T) {
	for _, tc := range []struct {
		in   float64
		want string
	}{
		{2.3425, "2.3425"},
		{2.34, "2.3400"},
		{5000, "5,000.0000"},
		{0, ""},
	} {
		if got := PriceText(tc.in); got != tc.want {
			t.Errorf("PriceText(%v) = %q, want %q", tc.in, got, tc.want)
		}
	}
	d := Line{status: fullWoven()}.Status()
	d.Fields = append(d.Fields, StatusField{Key: "price", Value: "5.00"})
	got := d.WithPriceText(2.3425)
	for _, f := range got.Fields {
		if f.Key == "price" && f.Value != "2.3425" {
			t.Errorf("Price = %q, want 2.3425", f.Value)
		}
	}
}

// TestLineStatus: the Status popup lists the fields of the line's
// category, in order, with the item's values.
func TestLineStatus(t *testing.T) {
	in := fullWoven()
	in.YarnCount = 0
	in.ShrinkageWidth = 2
	l := Line{ItemID: 7, CsNumber: "G26-585", Usn: "F591-ERYYT6", ItemName: "Main Fabric", status: in}
	l.StatusPercent = StatusPercent(in)

	got := l.Status()
	if got.ItemID != 7 || got.Usn != "F591-ERYYT6" || got.Percent != l.StatusPercent {
		t.Fatalf("Status header = %+v", got)
	}
	if len(got.Fields) != 19 {
		t.Fatalf("got %d fields, want 19", len(got.Fields))
	}
	if got.Fields[0].Key != "quantity" || got.Fields[0].Side != "left" {
		t.Errorf("first field = %+v, want quantity on the left", got.Fields[0])
	}
	byKey := map[string]StatusField{}
	for _, f := range got.Fields {
		byKey[f.Key] = f
	}
	for _, tc := range []struct{ key, value, side string }{
		{"quantity", "5,000.00 YDS", "left"},
		{"compositions", "100% Cotton", "left"},
		{"countWarp", "WARP: 40S", "left"},
		{"construction", "EPI: 120, PPI: 80", "left"},
		{"gsm", "180", "left"},
		{"shrinkage", "Length: 3.00, Width: 2.00", "left"},
		{"source", "Nominated", "right"},
		{"yarnCount", "WARP: 40S, WEFT: 40S", "right"},
		{"um", "YDS", "right"},
	} {
		f := byKey[tc.key]
		if f.Value != tc.value || f.Side != tc.side || !f.Filled {
			t.Errorf("%s = %+v, want %q on the %s, filled", tc.key, f, tc.value, tc.side)
		}
	}
	// The fields with no source yet are blank and count as unfilled.
	for _, key := range []string{"testRequirement", "paymentTerms", "deliveryDate", "note"} {
		if f := byKey[key]; f.Value != "" || f.Filled || f.Label == "" {
			t.Errorf("%s = %+v, want a labelled blank", key, f)
		}
	}
	// A trim is scored, and listed, only against the fields it has.
	trim := Line{status: statusInputs{Category: "trim", TotalReq: 10, Um: "PCS"}}
	if len(trim.Status().Fields) != 12 {
		t.Errorf("trim got %d fields, want 12", len(trim.Status().Fields))
	}
}
