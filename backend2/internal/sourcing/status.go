package sourcing

import (
	"encoding/json"
	"strconv"
	"strings"
)

// status.go is a line's Status: how much of its sourcing spec — the fields
// the USN Pool's Status popup lists — is filled in, as a whole percent.
//
// Every field is read from the item (its columns, or keys of its Extra).
// Test Requirement and Certificate Requirement also count as filled once
// the line's buyer has a requirement for it (attachBuyerRequirements: a
// testing requirement for its category and brand, a certificate
// requirement for its brand). Payment Terms, Delivery Date, Delivery
// Address and Note have no source yet: they are always blank, and count as
// unfilled, until one is decided. A line is scored only against
// the fields its category has: a trim has no warp/weft counts, so they
// don't count against it.

// statusField is one field of the Status popup.
type statusField int

const (
	fieldQuantity statusField = iota
	fieldCompositions
	fieldCountWarp
	fieldCountWeft
	fieldConstruction
	fieldGsm
	fieldCuttableWidth
	fieldDyeType
	fieldFinishType
	fieldShrinkage
	fieldSource
	fieldYarnCount
	fieldUm
	fieldTestRequirement
	fieldCertificateRequirement
	fieldPaymentTerms
	fieldDeliveryDate
	fieldDeliveryAddress
	fieldNote
	fieldCategory
	fieldType
	fieldItemName
	fieldDescription
	fieldDevSupplier
	fieldLoopLength
	fieldGauge
	fieldGsmAfterWash
	fieldEpi
	fieldPpi
	fieldHeight
	fieldWidth
	fieldBaseUnit
	fieldTexFinish
	fieldGsmBeforeWash
	fieldShrinkageLength
	fieldShrinkageWidth
	fieldConsumption
	fieldWastage
	fieldPrice
	fieldItemPhoto
)

// sharedFields are the popup fields every category has that the item's
// own Add popup doesn't: the requirements (from the item or its buyer) and
// the delivery fields, which have no source yet (always blank).
var sharedFields = []statusField{
	fieldTestRequirement, fieldCertificateRequirement, fieldPaymentTerms,
	fieldDeliveryDate, fieldDeliveryAddress, fieldNote,
}

// plainFields is a popup list with none of the shared fields: the category
// popups list only what their own Add popup has.
func plainFields(fields ...statusField) []statusField { return fields }

func withShared(fields ...statusField) []statusField {
	return append(fields, sharedFields...)
}

// categoryFields are the fields each category is scored against, and what the
// USN Pool's Status popup lists (Line.Status).
var categoryFields = map[string][]statusField{
	// Woven fabric: every field of the popup.
	"fabric": withShared(fieldQuantity, fieldCompositions, fieldCountWarp, fieldCountWeft,
		fieldConstruction, fieldGsm, fieldCuttableWidth, fieldDyeType, fieldFinishType,
		fieldShrinkage, fieldSource, fieldYarnCount, fieldUm),
	// Knit fabric has no warp/weft counts and no EPI/PPI construction.
	"fabric_knit": withShared(fieldQuantity, fieldCompositions, fieldGsm, fieldCuttableWidth,
		fieldDyeType, fieldFinishType, fieldShrinkage, fieldSource, fieldYarnCount, fieldUm),
	// Stitching trims.
	"trim": withShared(fieldQuantity, fieldConstruction, fieldGsm, fieldFinishType, fieldSource, fieldUm),
	// Finishing & packing trims.
	"packing": withShared(fieldQuantity, fieldGsm, fieldSource, fieldUm),
	// Value addition and other charges.
	"mis":   withShared(fieldQuantity, fieldSource, fieldUm),
	"other": withShared(fieldQuantity, fieldSource, fieldUm),
}

// popupFields are the fields of each category's own Add popup, which the USN
// popup lists everywhere except the USN Pool (Line.CategoryStatus). They do
// not count towards the Status percent.
var popupFields = map[string][]statusField{
	// Woven fabric: the fields of the Add Fabric popup.
	"fabric": plainFields(fieldCategory, fieldType, fieldCompositions,
		fieldCountWarp, fieldCountWeft, fieldEpi, fieldPpi, fieldGsmBeforeWash, fieldGsmAfterWash,
		fieldCuttableWidth, fieldDyeType, fieldFinishType, fieldShrinkageLength, fieldShrinkageWidth,
		fieldDevSupplier, fieldSource, fieldConsumption, fieldUm, fieldWastage, fieldPrice,
		fieldItemPhoto),
	// Knit fabric: loop length and gauge instead of the woven counts.
	"fabric_knit": plainFields(fieldCategory, fieldType, fieldCompositions,
		fieldLoopLength, fieldGauge, fieldGsmBeforeWash, fieldGsmAfterWash,
		fieldCuttableWidth, fieldDyeType, fieldFinishType, fieldShrinkageLength, fieldShrinkageWidth,
		fieldDevSupplier, fieldSource, fieldConsumption, fieldUm, fieldWastage, fieldPrice,
		fieldItemPhoto),
	// Stitching trims.
	"trim": plainFields(fieldCategory, fieldType, fieldConstruction,
		fieldTexFinish, fieldItemName, fieldDescription, fieldHeight, fieldWidth,
		fieldGsm, fieldConsumption, fieldUm, fieldBaseUnit, fieldWastage, fieldPrice,
		fieldSource, fieldDevSupplier, fieldItemPhoto),
	// Finishing & packing trims: the same popup as stitching trims.
	"packing": plainFields(fieldCategory, fieldType, fieldConstruction,
		fieldTexFinish, fieldItemName, fieldDescription, fieldHeight, fieldWidth,
		fieldGsm, fieldConsumption, fieldUm, fieldBaseUnit, fieldWastage, fieldPrice,
		fieldSource, fieldDevSupplier, fieldItemPhoto),
	// Value addition and other charges.
	"mis": plainFields(fieldItemName, fieldDescription, fieldConsumption,
		fieldPrice, fieldWastage, fieldSource, fieldUm),
	"other": plainFields(fieldItemName, fieldDescription, fieldConsumption,
		fieldPrice, fieldWastage, fieldSource, fieldUm),
}

// leftColumn is the popup fields in the left column (the item's own spec);
// every other field sits in the right column.
var leftColumn = map[statusField]bool{
	fieldQuantity: true, fieldCategory: true, fieldType: true, fieldCompositions: true,
	fieldCountWarp: true, fieldCountWeft: true, fieldEpi: true, fieldPpi: true,
	fieldLoopLength: true, fieldGauge: true, fieldConstruction: true, fieldTexFinish: true,
	fieldItemName: true, fieldDescription: true, fieldHeight: true, fieldWidth: true,
	fieldGsm: true, fieldGsmAfterWash: true, fieldCuttableWidth: true, fieldDyeType: true,
	fieldFinishType: true, fieldShrinkage: true, fieldGsmBeforeWash: true,
	fieldShrinkageLength: true, fieldShrinkageWidth: true,
}

// knitFabricCategories are the Add Fabric popup's knit categories (the
// fabric's Extra.fabricCategory), lowercased.
var knitFabricCategories = map[string]bool{"knit": true, "knit fabric types": true}

// statusInputs is the item data a line's Status reads.
type statusInputs struct {
	Category string
	// Extra is the item's Extra, parsed; nil when it has none.
	Extra map[string]any

	TotalReq        float64
	Gsm             string
	FinishType      string
	ShrinkageLength float64
	ShrinkageWidth  float64
	Source          string
	YarnCount       float64
	Um              string

	ItemType        string
	ItemName        string
	Description     string
	DevelopSupplier string
	LoopLength      float64
	Gauge           float64
	Consumption     float64
	Wastage         float64
	Price           float64
	ItemImage       string

	// BuyerTests and BuyerCertificates are the line's buyer's testing and
	// certificate requirements for it (attachBuyerRequirements, #1853).
	BuyerTests        []string
	BuyerCertificates []string
}

// fieldsFor is the fields a line of category is scored against. A Revision
// Log "Add New Item" line is scored as the section it was added to.
func fieldsFor(category string, extra map[string]any) []statusField {
	return categoryFields[statusCategoryKey(category, extra)]
}

// statusCategoryLabels are the labels a category's Add popup words differently from
// statusLabels: fabric calls UM "Unit" and its composition "Fiber Composition",
// a trim calls it "UOM" and its construction just "Construction".
var statusCategoryLabels = map[string]map[statusField]string{
	"fabric":      {fieldCompositions: "Fiber Composition", fieldUm: "Unit"},
	"fabric_knit": {fieldCompositions: "Fiber Composition", fieldUm: "Unit"},
	"trim":        {fieldConstruction: "Construction", fieldUm: "UOM"},
	"packing":     {fieldConstruction: "Construction", fieldUm: "UOM"},
}

// statusCategoryKey is the categoryFields key a line of category is scored as.
func statusCategoryKey(category string, extra map[string]any) string {
	category = strings.ToLower(strings.TrimSpace(category))
	if category == "revision_new" || category == "revision" {
		category = strings.ToLower(extraText(extra, "revisionCategory"))
		if _, ok := categoryFields[category]; !ok {
			category = "other"
		}
	}
	if category == "fabric" && knitFabricCategories[strings.ToLower(extraText(extra, "fabricCategory"))] {
		category = "fabric_knit"
	}
	if _, ok := categoryFields[category]; ok {
		return category
	}
	return "other"
}

// filled reports whether f is filled in on in: text that isn't blank, a
// number that isn't 0 (0 means not recorded).
func filled(f statusField, in statusInputs) bool {
	text := func(s string) bool { return strings.TrimSpace(s) != "" }
	extra := func(keys ...string) bool {
		for _, k := range keys {
			if extraSet(in.Extra, k) {
				return true
			}
		}
		return false
	}
	switch f {
	case fieldQuantity:
		return in.TotalReq != 0
	case fieldCompositions:
		return extra("fiberComposition")
	case fieldCountWarp:
		return extra("countWarp")
	case fieldCountWeft:
		return extra("countWeft")
	case fieldConstruction:
		return extra("epi", "ppi", "construction")
	case fieldGsm:
		return text(in.Gsm) || extra("gsmBeforeWash")
	case fieldCuttableWidth:
		return extra("cuttableWidth")
	case fieldDyeType:
		return extra("dyeType")
	case fieldFinishType:
		return text(in.FinishType) || extra("texFinish")
	case fieldShrinkage:
		return in.ShrinkageLength != 0 || in.ShrinkageWidth != 0
	case fieldSource:
		return text(in.Source)
	case fieldYarnCount:
		return in.YarnCount != 0 || extra("countWarp", "countWeft")
	case fieldUm:
		return text(in.Um)
	case fieldTestRequirement:
		return extra("testRequirement") || len(in.BuyerTests) > 0
	case fieldCertificateRequirement:
		return extra("certificateRequirement") || len(in.BuyerCertificates) > 0
	case fieldPaymentTerms:
		return extra("paymentTerms")
	case fieldDeliveryDate:
		return extra("deliveryDate")
	case fieldDeliveryAddress:
		return extra("deliveryAddress")
	case fieldNote:
		return extra("note")
	case fieldCategory:
		return extra("fabricCategory", "trimCategory")
	case fieldType:
		return text(in.ItemType)
	case fieldItemName:
		return text(in.ItemName)
	case fieldDescription:
		return text(in.Description)
	case fieldDevSupplier:
		return text(in.DevelopSupplier)
	case fieldLoopLength:
		return in.LoopLength != 0
	case fieldGauge:
		return in.Gauge != 0
	case fieldGsmAfterWash:
		// A fabric's Gsm column holds its GSM AW.
		return text(in.Gsm) || extra("gsmAfterWash")
	case fieldGsmBeforeWash:
		return extra("gsmBeforeWash")
	case fieldShrinkageLength:
		return in.ShrinkageLength != 0
	case fieldShrinkageWidth:
		return in.ShrinkageWidth != 0
	case fieldConsumption:
		return in.Consumption != 0
	case fieldWastage:
		return in.Wastage != 0
	case fieldPrice:
		return in.Price != 0
	case fieldItemPhoto:
		return text(in.ItemImage)
	case fieldEpi:
		return extra("epi")
	case fieldPpi:
		return extra("ppi")
	case fieldHeight:
		return extra("height")
	case fieldWidth:
		return extra("width")
	case fieldBaseUnit:
		return extra("baseUnit")
	case fieldTexFinish:
		return extra("texFinish")
	}
	return false
}

// StatusPercent is the share of in's fields that are filled, as a whole
// percent rounded down — so 100 only once every field is filled.
func StatusPercent(in statusInputs) int {
	fields := fieldsFor(in.Category, in.Extra)
	if len(fields) == 0 {
		return 0
	}
	n := 0
	for _, f := range fields {
		if filled(f, in) {
			n++
		}
	}
	return n * 100 / len(fields)
}

// parseExtra is an item's Extra as a map; nil when it is empty or not a
// JSON object.
func parseExtra(extra *string) map[string]any {
	if extra == nil || strings.TrimSpace(*extra) == "" {
		return nil
	}
	var m map[string]any
	if json.Unmarshal([]byte(*extra), &m) != nil {
		return nil
	}
	return m
}

// extraText is extra[key] as trimmed text; "" when it is missing or not a
// string.
func extraText(extra map[string]any, key string) string {
	s, _ := extra[key].(string)
	return strings.TrimSpace(s)
}

// extraSet reports whether extra[key] is filled in: a string that isn't
// blank, or a number that isn't 0.
func extraSet(extra map[string]any, key string) bool {
	switch v := extra[key].(type) {
	case string:
		return strings.TrimSpace(v) != ""
	case float64:
		return v != 0
	}
	return false
}

// ── The Status popup ───────────────────────────────────────────────────

// StatusField is one row of the Status popup: its label and the item's
// value, empty when nothing is recorded (Filled is then false).
type StatusField struct {
	Key    string `json:"key"`
	Label  string `json:"label"`
	Value  string `json:"value"`
	Filled bool   `json:"filled"`
	// Side is the popup column the field sits in: "left" is the item's own
	// spec, "right" how it is sourced and delivered.
	Side string `json:"side"`
}

// StatusDetail is a line's Status popup: the fields of its category, in
// the order the popup lists them, and how many of them are filled.
type StatusDetail struct {
	ItemID   uint          `json:"itemId"`
	CsNumber string        `json:"csNumber"`
	Usn      string        `json:"usn"`
	ItemName string        `json:"itemName"`
	Percent  int           `json:"percent"`
	Fields   []StatusField `json:"fields"`
}

// WithPriceText returns the popup detail with its Price field written by
// PriceText, so the popup shows four decimals for the price while the
// line's other amounts keep two (see PriceText).
func (d StatusDetail) WithPriceText(price float64) StatusDetail {
	for i := range d.Fields {
		if d.Fields[i].Key == statusKeys[fieldPrice] {
			d.Fields[i].Value = PriceText(price)
		}
	}
	return d
}

// statusKeys and statusLabels name each field for the popup.
var statusKeys = map[statusField]string{
	fieldQuantity: "quantity", fieldCompositions: "compositions",
	fieldCountWarp: "countWarp", fieldCountWeft: "countWeft",
	fieldConstruction: "construction", fieldGsm: "gsm",
	fieldCuttableWidth: "cuttableWidth", fieldDyeType: "dyeType",
	fieldFinishType: "finishType", fieldShrinkage: "shrinkage",
	fieldSource: "source", fieldYarnCount: "yarnCount", fieldUm: "um",
	fieldTestRequirement: "testRequirement", fieldCertificateRequirement: "certificateRequirement",
	fieldPaymentTerms: "paymentTerms", fieldDeliveryDate: "deliveryDate",
	fieldDeliveryAddress: "deliveryAddress", fieldNote: "note",
	fieldCategory: "category", fieldType: "type", fieldItemName: "itemName",
	fieldDescription: "description", fieldDevSupplier: "developSupplier",
	fieldLoopLength: "loopLength", fieldGauge: "gauge", fieldGsmAfterWash: "gsmAfterWash",
	fieldEpi: "epi", fieldPpi: "ppi", fieldHeight: "height", fieldWidth: "width",
	fieldBaseUnit: "baseUnit", fieldTexFinish: "texFinish",
	fieldGsmBeforeWash: "gsmBeforeWash", fieldShrinkageLength: "shrinkageLength",
	fieldShrinkageWidth: "shrinkageWidth", fieldConsumption: "consumption",
	fieldWastage: "wastage", fieldPrice: "price", fieldItemPhoto: "itemPhoto",
}

var statusLabels = map[statusField]string{
	fieldQuantity: "Quantity", fieldCompositions: "Compositions",
	fieldCountWarp: "Count Warp", fieldCountWeft: "Count Weft",
	fieldConstruction: "Fabric Construction", fieldGsm: "GSM",
	fieldCuttableWidth: "Cuttable Width (Inch)", fieldDyeType: "Dye Type",
	fieldFinishType: "Finish Type", fieldShrinkage: "Shrinkage",
	fieldSource: "Source", fieldYarnCount: "Yarn Count", fieldUm: "UM",
	fieldTestRequirement: "Test Requirement", fieldCertificateRequirement: "Certificate Requirement",
	fieldPaymentTerms: "Payment Terms", fieldDeliveryDate: "Delivery Date",
	fieldDeliveryAddress: "Delivery Address", fieldNote: "Note",
	fieldCategory: "Category", fieldType: "Type", fieldItemName: "Item Name",
	fieldDescription: "Description", fieldDevSupplier: "Developer Supplier",
	fieldLoopLength: "Loop Length", fieldGauge: "Gauge", fieldGsmAfterWash: "GSM AW",
	fieldEpi: "EPI", fieldPpi: "PPI", fieldHeight: "Height", fieldWidth: "Width",
	fieldBaseUnit: "Base Unit", fieldTexFinish: "Tex / Finish Type",
	fieldGsmBeforeWash: "GSM BW", fieldShrinkageLength: "Shrinkage Length",
	fieldShrinkageWidth: "Shrinkage Width", fieldConsumption: "Consumption",
	fieldWastage: "Wastage%", fieldPrice: "Price", fieldItemPhoto: "Item Photo",
}

// Status is the line's Status popup: every field its category is scored
// against, with the value the item records for it. The USN Pool's popup.
func (l Line) Status() StatusDetail {
	fields := fieldsFor(l.status.Category, l.status.Extra)
	out := make([]StatusField, 0, len(fields))
	for _, f := range fields {
		side := "right"
		if f < fieldSource {
			side = "left"
		}
		out = append(out, StatusField{
			Key:    statusKeys[f],
			Label:  statusLabels[f],
			Value:  statusValue(f, l.status),
			Filled: filled(f, l.status),
			Side:   side,
		})
	}
	return StatusDetail{
		ItemID: l.ItemID, CsNumber: l.CsNumber, Usn: l.Usn, ItemName: l.ItemName,
		Percent: l.StatusPercent, Fields: out,
	}
}

// CategoryStatus is the line's USN popup as its category's own Add popup
// words it: the fields of popupFields, with the item's value for each. Used
// everywhere a USN opens the popup except the USN Pool.
func (l Line) CategoryStatus() StatusDetail {
	key := statusCategoryKey(l.status.Category, l.status.Extra)
	fields := popupFields[key]
	out := make([]StatusField, 0, len(fields))
	for _, f := range fields {
		side := "right"
		if leftColumn[f] {
			side = "left"
		}
		label := statusLabels[f]
		if own, ok := statusCategoryLabels[key][f]; ok {
			label = own
		}
		out = append(out, StatusField{
			Key:    statusKeys[f],
			Label:  label,
			Value:  popupValue(f, l.status),
			Filled: filled(f, l.status),
			Side:   side,
		})
	}
	return StatusDetail{
		ItemID: l.ItemID, CsNumber: l.CsNumber, Usn: l.Usn, ItemName: l.ItemName,
		Percent: l.StatusPercent, Fields: out,
	}
}

// QueryTitles are the Title options of a line's "Add query" dropdown on the
// Consumption Control review pages: the labels of its category's own Add
// popup (popupFields), in the popup's order and worded as that popup words
// them. extra is the item's Extra JSON (nil or invalid reads as none), which
// decides a knit fabric and a Revision Log line's section. The item photo is
// left out: it is not a value to query.
func QueryTitles(category string, extra []byte) []string {
	var m map[string]any
	if len(extra) > 0 {
		_ = json.Unmarshal(extra, &m)
	}
	key := statusCategoryKey(category, m)
	// A Value Addition line picked from the material master list (it has a
	// Category) is edited in the trim popup, not the old typed-name one.
	if key == "mis" && extraText(m, "trimCategory") != "" {
		key = "trim"
	}
	fields := popupFields[key]
	out := make([]string, 0, len(fields))
	for _, f := range fields {
		if f == fieldItemPhoto {
			continue
		}
		// A trim's Item Name is built from its other fields, never edited.
		if f == fieldItemName && (key == "trim" || key == "packing") {
			continue
		}
		label := statusLabels[f]
		if own, ok := statusCategoryLabels[key][f]; ok {
			label = own
		}
		out = append(out, label)
	}
	return out
}

// popupValue is statusValue as the category popups show it: the counts as
// entered in the Add Fabric popup ("40S"), without the USN Pool's "WARP: "
// prefix.
func popupValue(f statusField, in statusInputs) string {
	switch f {
	case fieldCountWarp:
		return extraValue(in.Extra, "countWarp")
	case fieldCountWeft:
		return extraValue(in.Extra, "countWeft")
	}
	return statusValue(f, in)
}

// statusValue is what the popup shows for f; "" when the item records
// nothing for it (the popup then shows a dash).
func statusValue(f statusField, in statusInputs) string {
	ex := func(key string) string { return extraValue(in.Extra, key) }
	switch f {
	case fieldQuantity:
		if in.TotalReq == 0 {
			return ""
		}
		return joinParts(" ", amount(in.TotalReq), strings.TrimSpace(in.Um))
	case fieldCompositions:
		return ex("fiberComposition")
	case fieldCountWarp:
		return labelled("WARP", ex("countWarp"))
	case fieldCountWeft:
		return labelled("WEFT", ex("countWeft"))
	case fieldConstruction:
		epi, ppi := labelled("EPI", ex("epi")), labelled("PPI", ex("ppi"))
		if epi == "" && ppi == "" {
			return ex("construction")
		}
		return joinParts(", ", epi, ppi)
	case fieldGsm:
		return firstText(in.Gsm, ex("gsmBeforeWash"))
	case fieldCuttableWidth:
		return ex("cuttableWidth")
	case fieldDyeType:
		return ex("dyeType")
	case fieldFinishType:
		return firstText(in.FinishType, ex("texFinish"))
	case fieldShrinkage:
		if in.ShrinkageLength == 0 && in.ShrinkageWidth == 0 {
			return ""
		}
		return joinParts(", ",
			labelled("Length", amount(in.ShrinkageLength)),
			labelled("Width", amount(in.ShrinkageWidth)))
	case fieldSource:
		return strings.TrimSpace(in.Source)
	case fieldYarnCount:
		if in.YarnCount != 0 {
			return amount(in.YarnCount)
		}
		return joinParts(", ", labelled("WARP", ex("countWarp")), labelled("WEFT", ex("countWeft")))
	case fieldUm:
		return strings.TrimSpace(in.Um)
	case fieldTestRequirement:
		return requirementsText(ex("testRequirement"), in.BuyerTests)
	case fieldCertificateRequirement:
		return requirementsText(ex("certificateRequirement"), in.BuyerCertificates)
	case fieldPaymentTerms:
		return ex("paymentTerms")
	case fieldDeliveryDate:
		return ex("deliveryDate")
	case fieldDeliveryAddress:
		return ex("deliveryAddress")
	case fieldNote:
		return ex("note")
	case fieldCategory:
		return firstText(ex("fabricCategory"), ex("trimCategory"))
	case fieldType:
		return strings.TrimSpace(in.ItemType)
	case fieldItemName:
		return strings.TrimSpace(in.ItemName)
	case fieldDescription:
		return strings.TrimSpace(in.Description)
	case fieldDevSupplier:
		return strings.TrimSpace(in.DevelopSupplier)
	case fieldLoopLength:
		return amountOrBlank(in.LoopLength)
	case fieldGauge:
		return amountOrBlank(in.Gauge)
	case fieldGsmAfterWash:
		return firstText(in.Gsm, ex("gsmAfterWash"))
	case fieldGsmBeforeWash:
		return ex("gsmBeforeWash")
	case fieldShrinkageLength:
		return amountOrBlank(in.ShrinkageLength)
	case fieldShrinkageWidth:
		return amountOrBlank(in.ShrinkageWidth)
	case fieldConsumption:
		return amountOrBlank(in.Consumption)
	case fieldWastage:
		return amountOrBlank(in.Wastage)
	case fieldPrice:
		return amountOrBlank(in.Price)
	case fieldItemPhoto:
		return strings.TrimSpace(in.ItemImage)
	case fieldEpi:
		return ex("epi")
	case fieldPpi:
		return ex("ppi")
	case fieldHeight:
		return ex("height")
	case fieldWidth:
		return ex("width")
	case fieldBaseUnit:
		return ex("baseUnit")
	case fieldTexFinish:
		return ex("texFinish")
	}
	return ""
}

// extraValue is extra[key] as text: a trimmed string, or a number without
// its trailing zeros; "" when it is missing or 0.
func extraValue(extra map[string]any, key string) string {
	switch v := extra[key].(type) {
	case string:
		return strings.TrimSpace(v)
	case float64:
		if v == 0 {
			return ""
		}
		return strconv.FormatFloat(v, 'f', -1, 64)
	}
	return ""
}

// amount is a figure with two decimals and thousands separators:
// 5000 -> "5,000.00".
func amount(v float64) string {
	return amountDecimals(v, 2)
}

// PriceText is the Status popup's Price with four decimals and thousands
// separators: 2.3425 -> "2.3425"; "" for 0 (0 means not recorded). The
// other amounts keep two decimals — a cost per piece carries more.
func PriceText(v float64) string {
	if v == 0 {
		return ""
	}
	return amountDecimals(v, 4)
}

// amountDecimals is a figure with decimals digits after the dot and
// thousands separators: 5000 with 4 -> "5,000.0000".
func amountDecimals(v float64, decimals int) string {
	s := strconv.FormatFloat(v, 'f', decimals, 64)
	whole, frac, _ := strings.Cut(s, ".")
	neg := strings.HasPrefix(whole, "-")
	whole = strings.TrimPrefix(whole, "-")
	var b strings.Builder
	for i, c := range whole {
		if i > 0 && (len(whole)-i)%3 == 0 {
			b.WriteByte(',')
		}
		b.WriteRune(c)
	}
	out := b.String() + "." + frac
	if neg {
		out = "-" + out
	}
	return out
}

// amountOrBlank is amount(v), or "" for 0 (0 means not recorded).
func amountOrBlank(v float64) string {
	if v == 0 {
		return ""
	}
	return amount(v)
}

// labelled is "LABEL: value", or "" without a value.
func labelled(label, value string) string {
	if value == "" {
		return ""
	}
	return label + ": " + value
}

// firstText is the first of values that isn't blank.
func firstText(values ...string) string {
	for _, v := range values {
		if v = strings.TrimSpace(v); v != "" {
			return v
		}
	}
	return ""
}

// joinParts joins the parts that aren't empty with sep.
func joinParts(sep string, parts ...string) string {
	kept := make([]string, 0, len(parts))
	for _, p := range parts {
		if p != "" {
			kept = append(kept, p)
		}
	}
	return strings.Join(kept, sep)
}

// requirementsText is a Test or Certificate Requirement as the popup shows
// it: what the item records, then its buyer's requirements, "; " between.
func requirementsText(own string, buyer []string) string {
	return joinParts("; ", append([]string{own}, buyer...)...)
}
