package sourcing

import (
	"fmt"
	"math"
	"sort"
	"strings"
	"unicode"

	"gorm.io/gorm"

	"backend2/models"
)

// group_candidates.go is a group's "Add Item" list: every pending pool line
// of the group's category, the best matches for the group first, so
// Sourcing can add a line by force even when it doesn't share the group's
// key (rule.go). A line of another category is never added to the group.

// How a pool line matches a group, best first.
const (
	// MatchExact: the group's key — category, item name and, for a
	// nominated group, supplier. The line joins without question.
	MatchExact = "exact"
	// MatchSameItem: the same category and item name, but another source
	// or supplier.
	MatchSameItem = "same_item"
	// MatchSameCategory: the same category, another item.
	MatchSameCategory = "same_category"
	// MatchOtherCategory: another category. Never listed, and never added
	// (AddItemToGroup refuses it, even by force).
	MatchOtherCategory = "other_category"
)

// Candidate is a pool line offered to a group, with how well it matches.
//   - MatchPercent ranks the list: 100 exact, 90 the same item from another
//     source or supplier, 20-80 another item of the category (by how alike
//     the item names are), 0-20 another category.
//   - Differences says, for anything short of exact, what differs from the
//     group, for Sourcing to confirm before adding it by force.
//   - UnitMismatch: the line's unit differs from the group's (GroupUnit),
//     so it can't be added — the group's quantities are added up in one
//     unit.
type Candidate struct {
	Line
	MatchPercent int      `json:"matchPercent"`
	MatchLevel   string   `json:"matchLevel"`
	Differences  []string `json:"differences"`
	UnitMismatch bool     `json:"unitMismatch"`
	GroupUnit    string   `json:"groupUnit"`
}

// GroupUnit is the unit group's quantities are counted in: its first
// line's, as the group's Gross shows it ("" for a group with no lines).
func GroupUnit(db *gorm.DB, groupID uint) (string, error) {
	lines, err := GroupLines(db, []uint{groupID})
	if err != nil {
		return "", err
	}
	if members := lines[groupID]; len(members) > 0 {
		return strings.TrimSpace(members[0].Unit), nil
	}
	return "", nil
}

// GroupCandidates is one page of the pool lines of group's category
// (narrowed by search), the best matches for group first; within a match,
// newest cost sheet first. total is how many lines there are in all.
//
// buyers keeps only lines of those buyers (a partial user); nil: any.
func GroupCandidates(db *gorm.DB, group models.ItemGroup, groupUnit, search string, page, pageSize int, buyers *[]uint) ([]Candidate, int64, error) {
	var rows []lineRow
	if err := poolQuery(db, Filter{Search: search, Category: group.Category, Buyers: buyers}).
		Select(lineColumns).Order("cs.id DESC, i.id ASC").Scan(&rows).Error; err != nil {
		return nil, 0, err
	}
	// A line's key depends on its nomination kind: classify every row
	// before matching it.
	lines := toLines(rows)
	if err := attachNominationsTo(db, lines); err != nil {
		return nil, 0, err
	}
	all := make([]Candidate, 0, len(lines))
	for _, l := range lines {
		all = append(all, MatchGroup(l, group, groupUnit))
	}
	// Stable, so lines of one match keep the query's newest-first order.
	sort.SliceStable(all, func(i, j int) bool { return all[i].MatchPercent > all[j].MatchPercent })

	total := int64(len(all))
	start := min((page-1)*pageSize, len(all))
	out := all[start:min(start+pageSize, len(all))]
	pageLines := make([]Line, len(out))
	for i := range out {
		pageLines[i] = out[i].Line
	}
	if err := attachPoolDetails(db, pageLines); err != nil {
		return nil, 0, err
	}
	for i := range out {
		out[i].Line = pageLines[i]
	}
	return out, total, nil
}

// MatchGroup is how line matches group, whose quantities are in groupUnit.
func MatchGroup(line Line, group models.ItemGroup, groupUnit string) Candidate {
	c := Candidate{Line: line, GroupUnit: groupUnit, Differences: []string{}}
	sameCategory := line.Category == group.Category
	sameName := models.ItemGroupNameKey(line.ItemName) == group.ItemNameKey
	key, keyOK := line.Key()
	want := GroupKeyOf(group)
	switch {
	case keyOK && key == want:
		c.MatchLevel, c.MatchPercent = MatchExact, 100
	case sameCategory && sameName:
		c.MatchLevel, c.MatchPercent = MatchSameItem, 90
		// A nominated group is one buyer's (Buyer > Item).
		if want.BuyerID != 0 && (!keyOK || key.BuyerID != want.BuyerID) {
			c.Differences = append(c.Differences, fmt.Sprintf("Buyer: %s (group: %s)", line.Buyer, group.BuyerName))
		}
		if !keyOK || key.Kind != want.Kind || key.SupplierKey != want.SupplierKey {
			c.Differences = append(c.Differences, fmt.Sprintf("Source: %s (group: %s)",
				sourceLabel(line.Nominated, line.Supplier), sourceLabel(group.Nominated, group.SupplierName)))
		}
	case sameCategory:
		c.MatchLevel = MatchSameCategory
		c.MatchPercent = 20 + int(math.Round(60*nameSimilarity(line.ItemName, group.ItemName)))
		c.Differences = append(c.Differences, fmt.Sprintf("Item name: %s (group: %s)", line.ItemName, group.ItemName))
	default:
		c.MatchLevel = MatchOtherCategory
		c.MatchPercent = int(math.Round(20 * nameSimilarity(line.ItemName, group.ItemName)))
		c.Differences = append(c.Differences,
			fmt.Sprintf("Category: %s (group: %s)", categoryLabel(line.Category), categoryLabel(group.Category)),
			fmt.Sprintf("Item name: %s (group: %s)", line.ItemName, group.ItemName))
	}
	if unitDiffers(line.Unit, groupUnit) {
		c.UnitMismatch = true
		c.Differences = append(c.Differences, fmt.Sprintf("Unit: %s (group: %s)",
			strings.TrimSpace(line.Unit), strings.TrimSpace(groupUnit)))
	}
	return c
}

// unitDiffers: the group counts in a unit and the line's is another one,
// ignoring case and surrounding spaces.
func unitDiffers(unit, groupUnit string) bool {
	g := strings.ToLower(strings.TrimSpace(groupUnit))
	return g != "" && strings.ToLower(strings.TrimSpace(unit)) != g
}

// sourceLabel is a line's or group's source as the pages show it:
// "Nominated – ABC Ltd" or "Non-nominated".
func sourceLabel(nominated bool, supplier string) string {
	if !nominated {
		return "Non-nominated"
	}
	if s := strings.TrimSpace(supplier); s != "" {
		return "Nominated – " + s
	}
	return "Nominated"
}

// nameSimilarity is how alike two item names are, 0-1: the share of their
// distinct words (lowercased, split on anything not a letter or digit) the
// two have in common.
func nameSimilarity(a, b string) float64 {
	wa, wb := nameWords(a), nameWords(b)
	if len(wa) == 0 || len(wb) == 0 {
		return 0
	}
	shared := 0
	for w := range wa {
		if wb[w] {
			shared++
		}
	}
	return float64(shared) / float64(len(wa)+len(wb)-shared)
}

func nameWords(s string) map[string]bool {
	words := map[string]bool{}
	for _, w := range strings.FieldsFunc(strings.ToLower(s), func(r rune) bool {
		return !unicode.IsLetter(r) && !unicode.IsDigit(r)
	}) {
		words[w] = true
	}
	return words
}
