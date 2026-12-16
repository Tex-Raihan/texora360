package sourcing

import (
	"encoding/json"
	"strconv"
	"strings"

	"gorm.io/gorm"

	"backend2/models"
)

// rule.go is how a pool line finds its group, by its Source on the Cost
// Details page and whether the buyer profile backs a nomination
// (nomination.go):
//
//   - non-nominated (Non-Nominated, TBA or blank): with every line of the
//     same category and item name, whatever the buyer;
//   - verified nominated: Buyer > Item > Supplier: lines of the same
//     buyer, category and item name whose buyer profile nominates the same
//     suppliers (one for (S), the same set for (M));
//   - non-verified nominated: Buyer > Item: lines of the same buyer,
//     category and item name, whatever supplier the merchant typed.
//
// A nominated line whose cost sheet has no buyer id (a legacy free-text
// buyer) has no buyer to match, so it has no key: it is "single nominated"
// and is never grouped by key.

// Group rules a Line reports in GroupRule.
const (
	RuleNonNominated    = "non_nominated"
	RuleNominated       = "nominated"
	RuleSingleNominated = "single_nominated"
)

// IsNominated reports whether a line's Source says Nominated. Spaces,
// dashes and underscores are ignored, so "Non-Nominated" and
// "Non Nominated" are not.
func IsNominated(source string) bool {
	s := strings.NewReplacer(" ", "", "-", "", "_", "").Replace(strings.ToLower(source))
	return s == "nominated"
}

// GroupKey is what lines (and groups) must share to be grouped together.
// Kind is the line's NominationKind; BuyerID is 0 for a non-nominated key;
// SupplierKey is a verified key's buyer-profile suppliers (SupplierSetKey),
// "" otherwise.
type GroupKey struct {
	Category    string
	NameKey     string
	SupplierKey string
	Kind        string
	BuyerID     uint
}

// Nominated reports whether the key is a nominated one.
func (k GroupKey) Nominated() bool { return k.Kind != NominationNonNominated }

// SupplierSetKey is the key of a set of supplier ids, sorted: "11,13".
func SupplierSetKey(ids []uint) string {
	parts := make([]string, len(ids))
	for i, id := range ids {
		parts[i] = strconv.FormatUint(uint64(id), 10)
	}
	return strings.Join(parts, ",")
}

// lineKey is a classified line's group key (see the rules above); ok is
// false for a nominated line with no buyer id, which can never be
// grouped by key.
func lineKey(l *Line) (GroupKey, bool) {
	key := GroupKey{Category: l.Category, NameKey: models.ItemGroupNameKey(l.ItemName), Kind: NominationNonNominated}
	if !l.Nominated {
		return key, true
	}
	if l.buyerID == nil || *l.buyerID == 0 {
		return GroupKey{}, false
	}
	key.BuyerID = *l.buyerID
	key.Kind = l.NominationKind
	if key.Kind == NominationVerified {
		key.SupplierKey = SupplierSetKey(l.NominatedSupplierIDs)
	} else {
		key.Kind = NominationNonVerified
	}
	return key, true
}

// GroupKeyOf is a group's key. A group saved before kinds were kept reads
// as non-nominated.
func GroupKeyOf(g models.ItemGroup) GroupKey {
	kind := g.Kind
	if kind == "" {
		kind = NominationNonNominated
	}
	return GroupKey{Category: g.Category, NameKey: g.ItemNameKey, SupplierKey: g.SupplierKey, Kind: kind, BuyerID: g.BuyerID}
}

// FindOpenGroup is the open group with key, other than exceptID (0: any);
// gorm.ErrRecordNotFound when there is none.
func FindOpenGroup(tx *gorm.DB, key GroupKey, exceptID uint) (models.ItemGroup, error) {
	var g models.ItemGroup
	q := tx.Where("category = ? AND item_name_key = ? AND supplier_key = ? AND kind = ? AND buyer_id = ? AND status = ?",
		key.Category, key.NameKey, key.SupplierKey, key.Kind, key.BuyerID, models.ItemGroupStatusOpen)
	if exceptID != 0 {
		q = q.Where("id <> ?", exceptID)
	}
	err := q.Order("id ASC").First(&g).Error
	return g, err
}

// lineSupplier is a line's Develop Supplier: the develop_supplier column
// (fabric lines), else extra.developSupplier (the simpler trim and packing
// lines keep it there).
func lineSupplier(developSupplier string, extra *string) string {
	if s := strings.TrimSpace(developSupplier); s != "" {
		return s
	}
	if extra == nil || *extra == "" {
		return ""
	}
	var fields struct {
		DevelopSupplier any `json:"developSupplier"`
	}
	if json.Unmarshal([]byte(*extra), &fields) != nil {
		return ""
	}
	s, _ := fields.DevelopSupplier.(string)
	return strings.TrimSpace(s)
}
