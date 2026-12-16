package sourcing

import (
	"sort"
	"strings"

	"gorm.io/gorm"

	"backend2/models"
)

// nomination.go classifies a nominated pool line by whether its buyer's
// profile backs the nomination (the client's USN Pool rule):
//
//   - verified: the supplier is nominated both on the cost sheet (Source
//     Nominated, its Develop Supplier) and in the buyer profile's Nominated
//     items for the line's item. A multiple nomination whose supplier is
//     not picked yet is verified too: bidding picks among the buyer's
//     suppliers. Its (S)/(M) is the buyer profile's supplier count.
//   - non_verified: Source Nominated, but the buyer profile doesn't
//     nominate that supplier for the item (or nothing at all, or the sheet
//     has only a free-text buyer). It goes through Verify Request.
//   - non_nominated: any other Source.
//
// It is worked out when the line is read, so a buyer profile change shows
// at once, and a merchant-typed nomination the profile backs is verified.

// A line's NominationKind.
const (
	NominationNonNominated = "non_nominated"
	NominationVerified     = "verified"
	NominationNonVerified  = "non_verified"
)

// nominationInfo is what classify needs of a line.
type nominationInfo struct {
	Nominated bool
	Category  string
	Extra     map[string]any
	Brand     string
	// Supplier is the line's Develop Supplier (lineSupplier).
	Supplier string
}

// nominationResult is a line's class, its (S)/(M) and the buyer-form
// suppliers (verified lines only).
type nominationResult struct {
	Kind        string
	Type        string
	SupplierIDs []uint
}

// classifyNomination classifies info against its buyer's nominations rows
// (models.LoadBuyerNominations; nil for a legacy free-text buyer) on date.
func classifyNomination(info nominationInfo, rows []models.BuyerNominatedItem, date string) nominationResult {
	if !info.Nominated {
		return nominationResult{Kind: NominationNonNominated}
	}
	out := nominationResult{Kind: NominationNonVerified}
	if len(rows) == 0 {
		return out
	}
	pick, ok := models.PickNomination(rows,
		models.NominationTargetOf(models.ItemCategory(info.Category), info.Extra, info.Brand, date))
	if !ok {
		return out
	}
	if !nominationBacksSupplier(pick, info) {
		return out
	}
	ids := pick.SupplierIDs()
	sort.Slice(ids, func(i, j int) bool { return ids[i] < ids[j] })
	return nominationResult{Kind: NominationVerified, Type: pick.Type, SupplierIDs: ids}
}

// nominationBacksSupplier reports whether pick names the line's supplier:
// by the supplier id the cost sheet stamped (Extra.nominatedSupplierId),
// else by name, ignoring case. A multiple nomination with no supplier
// picked yet is backed as a whole.
func nominationBacksSupplier(pick models.NominationPick, info nominationInfo) bool {
	supplier := strings.ToLower(strings.TrimSpace(info.Supplier))
	if supplier == "" {
		return pick.Type == models.NominationMultiple
	}
	stamped := extraUint(info.Extra["nominatedSupplierId"])
	for _, s := range pick.Suppliers {
		if stamped != 0 && s.SupplierID == stamped {
			return true
		}
		if strings.ToLower(strings.TrimSpace(s.SupplierName)) == supplier {
			return true
		}
	}
	return false
}

// extraUint reads a JSON number (float64 once decoded) as an id.
func extraUint(v any) uint {
	switch n := v.(type) {
	case float64:
		if n > 0 {
			return uint(n)
		}
	case int:
		if n > 0 {
			return uint(n)
		}
	case uint:
		return n
	}
	return 0
}

// attachNominations classifies lines (NominationKind, NominationType,
// NominatedSupplierIDs) and sets their group key (rule.go), loading each
// buyer's nominations once. A line already classified is left as it is.
func attachNominations(db *gorm.DB, lines []*Line) error {
	byBuyer := map[uint][]models.BuyerNominatedItem{}
	date := now().Format("2006-01-02")
	for _, l := range lines {
		if l.classified {
			continue
		}
		var rows []models.BuyerNominatedItem
		if l.Nominated && l.buyerID != nil {
			id := *l.buyerID
			cached, ok := byBuyer[id]
			if !ok {
				loaded, err := models.LoadBuyerNominations(db, id)
				if err != nil {
					return err
				}
				byBuyer[id], cached = loaded, loaded
			}
			rows = cached
		}
		r := classifyNomination(nominationInfo{
			Nominated: l.Nominated, Category: l.Category, Extra: l.status.Extra,
			Brand: l.brand, Supplier: l.Supplier,
		}, rows, date)
		l.NominationKind, l.NominationType = r.Kind, r.Type
		l.NominatedSupplierIDs = r.SupplierIDs
		if l.NominatedSupplierIDs == nil {
			l.NominatedSupplierIDs = []uint{}
		}
		l.key, l.keyOK = lineKey(l)
		l.classified = true
	}
	return nil
}

// attachNominationsTo is attachNominations over a slice.
func attachNominationsTo(db *gorm.DB, lines []Line) error {
	ptrs := make([]*Line, len(lines))
	for i := range lines {
		ptrs[i] = &lines[i]
	}
	return attachNominations(db, ptrs)
}
