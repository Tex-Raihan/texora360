package models

import (
	"encoding/json"
	"errors"
	"sort"
	"strconv"
	"strings"
	"time"

	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// buyer_nomination.go is how a buyer's Nominated items pick the supplier
// for a cost sheet line (Buyer Profile spec §7, #1853). The buyer's grid is
// the source of truth: a line its sheet's buyer nominates a supplier for
// starts as Source "Nominated" with that supplier, which the merchandiser
// may still change (a nomination suggests; it does not restrict). When the
// buyer nominates several suppliers for it (multiple nomination, #1853f),
// the line starts as "Nominated" with no supplier, and the merchandiser
// picks one of them.
//
// A nomination's Item / process is its material scope:
//
//   - a specific item category: the line's Material Master category
//     (Extra.trimCategory, e.g. "Zipper") or fabric category
//     (Extra.fabricCategory, e.g. "Woven Fabric");
//   - a material group: All Fabric, All Stitching Trims or All Finishing &
//     Packing Trims, covering every line of that section, including
//     categories added to the Item Master later;
//   - ALL: every material line (an Other Charge line is a charge, which no
//     nomination covers).
//
// Its Brand is one brand, or empty for all of them, and its Validity the
// last day it applies (empty: open-ended).
//
// The matching order: a specific category before a material group before
// ALL, and within each, a specific brand before all brands. Rows at the
// same, highest, priority naming different suppliers make the line
// multiple nominated: each of those suppliers is nominated for it.

// The material scopes a nomination may name besides a specific category.
const (
	NominationScopeAll                      = "ALL"
	NominationScopeAllFabric                = "All Fabric"
	NominationScopeAllStitchingTrims        = "All Stitching Trims"
	NominationScopeAllFinishingPackingTrims = "All Finishing & Packing Trims"
)

// NominationGroupScopes are the material groups, in the buyer form's order.
var NominationGroupScopes = []string{
	NominationScopeAll, NominationScopeAllFabric,
	NominationScopeAllStitchingTrims, NominationScopeAllFinishingPackingTrims,
}

// nominationGroups maps a material group's name (and the older names the
// buyer form's placeholder list used) to the cost sheet section it covers;
// "" is ALL.
var nominationGroups = map[string]ItemCategory{
	"all": "", "all items": "",
	"all fabric": ItemCategoryFabric, "all fabrics": ItemCategoryFabric, "fabric": ItemCategoryFabric,
	"all stitching trims": ItemCategoryTrim, "stitching trims": ItemCategoryTrim,
	"trim": ItemCategoryTrim, "trims": ItemCategoryTrim,
	"all finishing & packing trims": ItemCategoryPacking, "finishing & packing trims": ItemCategoryPacking,
	"packing": ItemCategoryPacking,
}

// Priorities of a nomination's scope (doubled; +1 for a specific brand).
const (
	nominationRankAll = iota + 1
	nominationRankGroup
	nominationRankCategory
)

// NominationTarget is a cost sheet line as nominations are matched to it.
type NominationTarget struct {
	// Section is the line's cost sheet section (fabric, trim, packing,
	// mis, other); a Revision Log "Add New Item" line's is the section it
	// was added to.
	Section ItemCategory
	// Categories are its specific category names: its Material Master
	// category and fabric category.
	Categories []string
	Brand      string
	// Date is the day (YYYY-MM-DD) the nomination must still be valid on.
	Date string
}

// NominationTargetOf is the target for a line of category with extra, of
// brand, on date.
func NominationTargetOf(category ItemCategory, extra map[string]any, brand, date string) NominationTarget {
	text := func(key string) string {
		s, _ := extra[key].(string)
		return strings.TrimSpace(s)
	}
	section := category
	if category == ItemCategoryRevisionNew || category == ItemCategoryRevision {
		section = ItemCategory(strings.ToLower(text("revisionCategory")))
	}
	t := NominationTarget{Section: section, Brand: brand, Date: date}
	for _, c := range []string{text("trimCategory"), text("fabricCategory")} {
		if c != "" {
			t.Categories = append(t.Categories, c)
		}
	}
	return t
}

// nominationKey is a name compared ignoring case and spaces around it.
func nominationKey(s string) string { return strings.ToLower(strings.TrimSpace(s)) }

// rank is how closely row n covers t; 0 when it doesn't.
func (n BuyerNominatedItem) rank(t NominationTarget) int {
	// Other Charge lines are charges, not materials: no nomination covers them.
	if t.Section == ItemCategoryOther {
		return 0
	}
	if b := strings.TrimSpace(n.Brand); b != "" && !strings.EqualFold(b, strings.TrimSpace(t.Brand)) {
		return 0
	}
	if n.ValidityDate != "" && t.Date != "" && n.ValidityDate < t.Date {
		return 0
	}
	scope := nominationKey(n.ItemCategory)
	r := 0
	if section, ok := nominationGroups[scope]; ok {
		switch {
		case section == "":
			r = nominationRankAll
		case section == t.Section:
			r = nominationRankGroup
		}
	} else {
		for _, c := range t.Categories {
			if nominationKey(c) == scope {
				r = nominationRankCategory
			}
		}
	}
	if r == 0 {
		return 0
	}
	r *= 2
	if strings.TrimSpace(n.Brand) != "" {
		r++
	}
	return r
}

// NominationCandidate is one supplier a line's nominations name, by the
// first row naming it.
type NominationCandidate struct {
	NominationID uint   `json:"nominationId"`
	SupplierID   uint   `json:"supplierId"`
	SupplierName string `json:"supplierName"`
}

// NominationPick is what a buyer's nominations say for a line: one
// nominated supplier (single), or the suppliers rows at the same priority
// name (multiple), of which the merchandiser picks one.
type NominationPick struct {
	// Type is NominationSingle or NominationMultiple; "" when no row
	// covers the line.
	Type string `json:"type"`
	// NominationID, SupplierID and SupplierName are the single nominated
	// supplier and the row naming it; zero when multiple.
	NominationID uint   `json:"nominationId"`
	SupplierID   uint   `json:"supplierId"`
	SupplierName string `json:"supplierName"`
	// Suppliers are every supplier nominated for the line (the one, when
	// single), in the order of their rows.
	Suppliers []NominationCandidate `json:"suppliers"`
}

// Picked reports whether a single supplier was picked.
func (p NominationPick) Picked() bool { return p.SupplierID != 0 }

// SupplierIDs are the nominated suppliers' ids.
func (p NominationPick) SupplierIDs() []uint {
	ids := make([]uint, 0, len(p.Suppliers))
	for _, s := range p.Suppliers {
		ids = append(ids, s.SupplierID)
	}
	return ids
}

// PickNomination is rows' nomination for t: the suppliers the rows of the
// highest priority (see the order above) name, one (single) or more
// (multiple). ok is false when no row covers t.
func PickNomination(rows []BuyerNominatedItem, t NominationTarget) (p NominationPick, ok bool) {
	best := 0
	var top []BuyerNominatedItem
	for _, n := range rows {
		if n.NominatedSupplierID == nil {
			continue
		}
		switch r := n.rank(t); {
		case r > best:
			best, top = r, []BuyerNominatedItem{n}
		case r == best && r > 0:
			top = append(top, n)
		}
	}
	if best == 0 {
		return p, false
	}
	sort.Slice(top, func(i, j int) bool { return top[i].ID < top[j].ID })
	seen := map[uint]bool{}
	for _, n := range top {
		id := *n.NominatedSupplierID
		if !seen[id] {
			seen[id] = true
			p.Suppliers = append(p.Suppliers, NominationCandidate{NominationID: n.ID, SupplierID: id, SupplierName: n.SupplierName})
		}
	}
	p.Type = NominationType(len(p.Suppliers))
	if len(p.Suppliers) == 1 {
		one := p.Suppliers[0]
		p.NominationID, p.SupplierID, p.SupplierName = one.NominationID, one.SupplierID, one.SupplierName
	}
	return p, true
}

// Whether a buyer + item + brand has one nominated supplier or several
// (NominationShareKey, CountNominatedSuppliers).
const (
	NominationSingle   = "single"
	NominationMultiple = "multiple"
)

// NominationShareKey is what rows at the same matching priority share: the
// same buyer, the same scope (a material group by any of its names) and the
// same brand ("" for all brands). Rows of one key naming different
// suppliers make the item multiple nominated (PickNomination's top rows).
func NominationShareKey(buyerID uint, itemCategory, brand string) string {
	scope := nominationKey(itemCategory)
	if section, ok := nominationGroups[scope]; ok {
		scope = "group:" + string(section)
	} else {
		scope = "item:" + scope
	}
	return strconv.FormatUint(uint64(buyerID), 10) + "|" + scope + "|" + nominationKey(brand)
}

// NominationLive reports whether a row still nominates on date (YYYY-MM-DD):
// it names a supplier and its validity hasn't passed.
func NominationLive(n BuyerNominatedItem, date string) bool {
	return n.NominatedSupplierID != nil && (n.ValidityDate == "" || n.ValidityDate >= date)
}

// CountNominatedSuppliers is, per NominationShareKey, how many different
// suppliers rows nominate. Callers pass the live rows of approved suppliers.
func CountNominatedSuppliers(rows []BuyerNominatedItem) map[string]int {
	seen := map[string]map[uint]bool{}
	for _, n := range rows {
		if n.NominatedSupplierID == nil {
			continue
		}
		key := NominationShareKey(n.BuyerID, n.ItemCategory, n.Brand)
		if seen[key] == nil {
			seen[key] = map[uint]bool{}
		}
		seen[key][*n.NominatedSupplierID] = true
	}
	out := make(map[string]int, len(seen))
	for key, ids := range seen {
		out[key] = len(ids)
	}
	return out
}

// NominationType is "single" for one supplier, "multiple" for more, and ""
// for none.
func NominationType(count int) string {
	switch {
	case count == 1:
		return NominationSingle
	case count > 1:
		return NominationMultiple
	}
	return ""
}

// LoadBuyerNominations is buyerID's nominated items whose supplier is
// still on the approved supplier list, carrying its current name.
func LoadBuyerNominations(tx *gorm.DB, buyerID uint) ([]BuyerNominatedItem, error) {
	db := tx.Session(&gorm.Session{NewDB: true})
	var rows []BuyerNominatedItem
	if err := db.Where("buyer_id = ? AND nominated_supplier_id IS NOT NULL", buyerID).
		Order("id ASC").Find(&rows).Error; err != nil {
		return nil, err
	}
	if len(rows) == 0 {
		return rows, nil
	}
	ids := make([]uint, 0, len(rows))
	for _, n := range rows {
		ids = append(ids, *n.NominatedSupplierID)
	}
	var suppliers []Supplier
	if err := db.Select("id", "supplier_name").Where("id IN ? AND status = ?", ids, SupplierStatusActive).
		Find(&suppliers).Error; err != nil {
		return nil, err
	}
	names := make(map[uint]string, len(suppliers))
	for _, s := range suppliers {
		names[s.ID] = s.SupplierName
	}
	kept := rows[:0]
	for _, n := range rows {
		if name, ok := names[*n.NominatedSupplierID]; ok {
			n.SupplierName = name
			kept = append(kept, n)
		}
	}
	return kept, nil
}

// SourceNominated is the Source a nominated line carries (the cost sheet's
// Source dropdown).
const SourceNominated = "Nominated"

// applyNomination gives a line saved with no Source its sheet's buyer's
// nomination (#1853): Source "Nominated" and Extra.nominationType (single
// or multiple) and Extra.nominatedSupplierIds (the suppliers nominated for
// it). A single nominated line also takes the supplier as its Develop
// Supplier (and, on the sections that keep it there, in
// Extra.developSupplier), and the row in Extra.nominationId /
// nominatedSupplierId; a multiple nominated one keeps its Develop Supplier
// (empty, for the merchandiser to pick one of them). A line with a Source
// keeps it: the merchandiser's choice wins. Lines of a sheet with no buyer
// id, revision_old rows (they copy a line already on the sheet) and lines
// no nomination covers are left as they are.
func (i *Item) applyNomination(tx *gorm.DB) error {
	if strings.TrimSpace(i.Source) != "" || i.Category == ItemCategoryRevisionOld || i.CostSheetID == 0 {
		return nil
	}
	db := tx.Session(&gorm.Session{NewDB: true})
	var sheet struct {
		BuyerID     *uint
		OrderBookID *uint
		Label       string
	}
	err := db.Table("cost_sheets").Select("buyer_id", "order_book_id", "label").
		Where("id = ?", i.CostSheetID).Take(&sheet).Error
	if errors.Is(err, gorm.ErrRecordNotFound) || (err == nil && sheet.BuyerID == nil) {
		return nil
	}
	if err != nil {
		return err
	}
	brand := sheet.Label
	if sheet.OrderBookID != nil {
		var orderBrand string
		if err := db.Table("orderbook").Select("brand").Where("id = ?", *sheet.OrderBookID).
			Scan(&orderBrand).Error; err != nil {
			return err
		}
		if strings.TrimSpace(orderBrand) != "" {
			brand = orderBrand
		}
	}
	rows, err := LoadBuyerNominations(db, *sheet.BuyerID)
	if err != nil || len(rows) == 0 {
		return err
	}
	extra := map[string]any{}
	if len(i.Extra) > 0 {
		if json.Unmarshal(i.Extra, &extra) != nil {
			extra = map[string]any{}
		}
	}
	pick, ok := PickNomination(rows, NominationTargetOf(i.Category, extra, brand, time.Now().Format("2006-01-02")))
	if !ok {
		return nil
	}
	i.Source = SourceNominated
	extra["nominationType"] = pick.Type
	extra["nominatedSupplierIds"] = pick.SupplierIDs()
	if pick.Picked() {
		if strings.TrimSpace(i.DevelopSupplier) == "" {
			i.DevelopSupplier = pick.SupplierName
		}
		if s, _ := extra["developSupplier"].(string); i.Category != ItemCategoryFabric && strings.TrimSpace(s) == "" {
			extra["developSupplier"] = pick.SupplierName
		}
		extra["nominationId"] = pick.NominationID
		extra["nominatedSupplierId"] = pick.SupplierID
	}
	raw, err := json.Marshal(extra)
	if err != nil {
		return err
	}
	i.Extra = datatypes.JSON(raw)
	return nil
}
