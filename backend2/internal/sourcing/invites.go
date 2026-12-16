package sourcing

import (
	"encoding/json"
	"strings"

	"gorm.io/gorm"

	"backend2/models"
)

// invites.go is who a bidding event is sent to (models.BiddingInvite).
// Launching an event invites every approved supplier whose Business
// Configuration has the Item Category (cost sheet section) of one of its
// lines — the item name, sub-category and type don't matter (configMatches);
// staff can invite more (internal suppliers included); and a supplier is
// invited when their offer is recorded.

// matchKey normalises a category or item name for matching: lower case,
// runs of spaces collapsed, outer spaces dropped.
func matchKey(s string) string {
	return strings.ToLower(strings.Join(strings.Fields(s), " "))
}

// sectionLabels maps a cost sheet section's display name to the code a
// line carries (models.ItemCategory*). The supplier forms save the code,
// but a label typed or imported elsewhere still matches.
var sectionLabels = map[string]string{
	"fabric":                      string(models.ItemCategoryFabric),
	"stitching trims":             string(models.ItemCategoryTrim),
	"stitching trim":              string(models.ItemCategoryTrim),
	"finishing & packing trims":   string(models.ItemCategoryPacking),
	"finishing and packing trims": string(models.ItemCategoryPacking),
	"packing":                     string(models.ItemCategoryPacking),
	"value addition":              string(models.ItemCategoryMis),
	"other charge":                string(models.ItemCategoryOther),
	"other charges":               string(models.ItemCategoryOther),
}

// categoryKey is matchKey for an item category, with section labels
// turned into their codes.
func categoryKey(s string) string {
	k := matchKey(s)
	if code, ok := sectionLabels[k]; ok {
		return code
	}
	return k
}

// itemPair is a line's (or a Business Configuration row's) item category
// and item name, as categoryKey / matchKey see them.
type itemPair struct{ category, name string }

func pairOf(category, name string) itemPair {
	return itemPair{categoryKey(category), matchKey(name)}
}

// eventPairs is the (category, item name) pairs of event eventID's lines.
func eventPairs(db *gorm.DB, eventID uint) (map[itemPair]bool, error) {
	byEvent, err := EventLines(db, []uint{eventID})
	if err != nil {
		return nil, err
	}
	wanted := map[itemPair]bool{}
	for _, l := range byEvent[eventID] {
		if p := pairOf(l.Category, l.ItemName); p.category != "" && p.name != "" {
			wanted[p] = true
		}
	}
	return wanted, nil
}

// lineSection is one line as a Business Configuration row is matched
// against it: its cost sheet section (categoryKey'd). A supplier is matched on
// the section alone (configMatches).
type lineSection struct {
	section string

	// The line's nomination (#1853e): whether its Source is Nominated, the
	// suppliers its buyer nominates for it (Extra.nominatedSupplierIds,
	// set from the buyer's Nominated items) and its Develop Supplier (the
	// nominated supplier of a line saved before those ids were kept).
	nominated    bool
	nominatedIDs []uint
	supplier     string
}

// eventItems is event eventID's lines as lineSection. A Revision Log new
// item (revision_new) counts under the section it was raised for.
func eventItems(db *gorm.DB, eventID uint) ([]lineSection, error) {
	return itemSections(db.Table("bidding_event_items AS b").
		Joins("JOIN items AS i ON i.id = b.item_id").
		Where("b.bidding_event_id = ? AND b.deleted_at IS NULL", eventID))
}

// groupItems is the USNs now in Item's Groups group groupID as lineSection:
// what eventItems is for a bid that has not been made yet.
func groupItems(db *gorm.DB, groupID uint) ([]lineSection, error) {
	return itemSections(db.Table("item_group_members AS b").
		Joins("JOIN items AS i ON i.id = b.item_id").
		Where("b.item_group_id = ? AND b.deleted_at IS NULL", groupID))
}

// groupPairs is the (category, item name) pairs of group groupID's USNs.
func groupPairs(db *gorm.DB, groupID uint) (map[itemPair]bool, error) {
	var rows []struct {
		Category string
		ItemName string
	}
	if err := db.Table("item_group_members AS b").
		Select("i.category AS category, i.item_name AS item_name").
		Joins("JOIN items AS i ON i.id = b.item_id").
		Where("b.item_group_id = ? AND b.deleted_at IS NULL", groupID).
		Scan(&rows).Error; err != nil {
		return nil, err
	}
	wanted := map[itemPair]bool{}
	for _, r := range rows {
		if p := pairOf(r.Category, r.ItemName); p.category != "" && p.name != "" {
			wanted[p] = true
		}
	}
	return wanted, nil
}

// usnItems is the pool USNs itemIDs as lineSection: what eventItems is for a
// bid that has not been made yet.
func usnItems(db *gorm.DB, itemIDs []uint) ([]lineSection, error) {
	return itemSections(db.Table("items AS i").Where("i.id IN ?", itemIDs))
}

// usnPairs is the (category, item name) pairs of the pool USNs itemIDs.
func usnPairs(db *gorm.DB, itemIDs []uint) (map[itemPair]bool, error) {
	var rows []struct {
		Category string
		ItemName string
	}
	if err := db.Table("items AS i").
		Select("i.category AS category, i.item_name AS item_name").
		Where("i.id IN ?", itemIDs).
		Scan(&rows).Error; err != nil {
		return nil, err
	}
	wanted := map[itemPair]bool{}
	for _, r := range rows {
		if p := pairOf(r.Category, r.ItemName); p.category != "" && p.name != "" {
			wanted[p] = true
		}
	}
	return wanted, nil
}

// itemSections reads the items in q (a query whose items table is aliased i)
// as lineSection.
func itemSections(q *gorm.DB) ([]lineSection, error) {
	var rows []struct {
		Category             string
		RevisionCategory     string
		Source               string
		DevelopSupplier      string
		ExtraDevelopSupplier string
		NominatedSupplierIDs string
	}
	if err := q.
		Select(`i.category AS category,
			COALESCE(i.extra->>'revisionCategory', '') AS revision_category,
			COALESCE(i.source, '') AS source,
			COALESCE(i.develop_supplier, '') AS develop_supplier,
			COALESCE(i.extra->>'developSupplier', '') AS extra_develop_supplier,
			COALESCE(i.extra->>'nominatedSupplierIds', '') AS nominated_supplier_ids`).
		Scan(&rows).Error; err != nil {
		return nil, err
	}
	out := make([]lineSection, 0, len(rows))
	for _, r := range rows {
		section := categoryKey(r.Category)
		if section == string(models.ItemCategoryRevisionNew) {
			section = categoryKey(r.RevisionCategory)
		}
		if section == "" {
			continue
		}
		line := lineSection{section: section, nominated: IsNominated(r.Source)}
		if line.nominated {
			supplier := strings.TrimSpace(r.DevelopSupplier)
			if supplier == "" {
				supplier = strings.TrimSpace(r.ExtraDevelopSupplier)
			}
			line.supplier = supplier
			// Unreadable ids count as none: the Develop Supplier stands in.
			_ = json.Unmarshal([]byte(r.NominatedSupplierIDs), &line.nominatedIDs)
		}
		out = append(out, line)
	}
	return out, nil
}

// businessRow is a Business Configuration row as configMatches reads it.
type businessRow struct {
	SupplierID   uint
	SupplierName string
	ItemCategory string
}

// configMatches reports whether Business Configuration row cfg covers line
// l: the same Item Category (cost sheet section), code or label alike. The
// sub-category, type and item name are not compared — a supplier that deals
// in a category is sent every bid of that category.
func configMatches(cfg businessRow, l lineSection) bool {
	return categoryKey(cfg.ItemCategory) == l.section
}

// supplierRef names a supplier.
type supplierRef struct {
	SupplierID   uint
	SupplierName string
}

// matchingSuppliers is every active (CEO-approved) supplier with a Business
// Configuration row in the category of one of lines (configMatches), by id;
// only those of supplierType (models.SupplierType*) when it is set.
func matchingSuppliers(db *gorm.DB, lines []lineSection, supplierType string) ([]supplierRef, error) {
	if len(lines) == 0 {
		return nil, nil
	}
	q := db.Table("supplier_business_configs AS b").
		Select("b.supplier_id, s.supplier_name, b.item_category").
		Joins("JOIN suppliers AS s ON s.id = b.supplier_id AND s.deleted_at IS NULL").
		Where("b.deleted_at IS NULL AND s.status = ?", models.SupplierStatusActive)
	if supplierType != "" {
		q = q.Where("s.supplier_type = ?", supplierType)
	}
	var rows []businessRow
	if err := q.Order("b.supplier_id ASC").Scan(&rows).Error; err != nil {
		return nil, err
	}
	var out []supplierRef
	seen := map[uint]bool{}
	for _, r := range rows {
		if seen[r.SupplierID] {
			continue
		}
		for _, l := range lines {
			if configMatches(r, l) {
				seen[r.SupplierID] = true
				out = append(out, supplierRef{r.SupplierID, r.SupplierName})
				break
			}
		}
	}
	return out, nil
}

// SuppliersForItems is the ids of the active (CEO-approved) suppliers with a
// Business Configuration row in the Item Category of one of items itemIDs
// (configMatches), in id order; only those of supplierType
// (models.SupplierType*) when it is set. Source's manual Add Supplier picker
// lists these.
func SuppliersForItems(db *gorm.DB, itemIDs []uint, supplierType string) ([]uint, error) {
	if len(itemIDs) == 0 {
		return nil, nil
	}
	lines, err := usnItems(db, itemIDs)
	if err != nil {
		return nil, err
	}
	matches, err := matchingSuppliers(db, lines, supplierType)
	if err != nil {
		return nil, err
	}
	ids := make([]uint, 0, len(matches))
	for _, m := range matches {
		ids = append(ids, m.SupplierID)
	}
	return ids, nil
}

// InviteMatching invites to event e the suppliers its lines' invite mode
// (invite_mode.go) names: for verified lines only the buyer profile's
// active suppliers; for non-verified ones nobody (Sourcing ticks them);
// otherwise every active (CEO-approved) internal or external supplier with
// a Business Configuration row in the category of one of the event's lines
// (configMatches). Suppliers already invited are left as they are. It
// answers how many invites it added.
func InviteMatching(tx *gorm.DB, e *models.BiddingEvent) (int, error) {
	mode, nominated, err := EventInviteMode(tx, e.ID)
	if err != nil {
		return 0, err
	}
	var matches []supplierRef
	switch mode {
	case InviteModePick:
		return 0, nil
	case InviteModeNominatedOnly:
		if matches, err = activeSupplierRefs(tx, nominated); err != nil {
			return 0, err
		}
	default:
		lines, err := eventItems(tx, e.ID)
		if err != nil {
			return 0, err
		}
		if matches, err = matchingSuppliers(tx, lines, ""); err != nil {
			return 0, err
		}
	}
	added := 0
	for _, r := range matches {
		ok, err := EnsureInvite(tx, e, r.SupplierID, r.SupplierName, models.BiddingInviteSourceSystem, "System", "")
		if err != nil {
			return added, err
		}
		if ok {
			added++
		}
	}
	return added, nil
}

// EnsureInvite invites supplier supplierID to event e unless they are
// invited already, answering whether it added the invite. The invite takes
// the event's ownership stamp (so its comment thread follows the event's
// visibility); byName / byRole say who added it.
func EnsureInvite(tx *gorm.DB, e *models.BiddingEvent, supplierID uint, supplierName, source, byName, byRole string) (bool, error) {
	var n int64
	if err := tx.Model(&models.BiddingInvite{}).
		Where("bidding_event_id = ? AND supplier_id = ?", e.ID, supplierID).Count(&n).Error; err != nil {
		return false, err
	}
	if n > 0 {
		return false, nil
	}
	row := models.BiddingInvite{
		BiddingEventID: e.ID, SupplierID: supplierID, SupplierName: supplierName, Source: source,
	}
	row.OUId, row.OUName, row.OUGid = e.OUId, e.OUName, e.OUGid
	row.Visibility = true
	row.CreatedByName, row.CreatedByRole = byName, byRole
	row.UpdatedByName, row.UpdatedByRole = byName, byRole
	if err := tx.Create(&row).Error; err != nil {
		return false, err
	}
	return true, nil
}

// InviteCounts is how many suppliers each of eventIDs has invited.
func InviteCounts(db *gorm.DB, eventIDs []uint) (map[uint]int, error) {
	out := map[uint]int{}
	if len(eventIDs) == 0 {
		return out, nil
	}
	var rows []struct {
		BiddingEventID uint
		N              int
	}
	if err := db.Model(&models.BiddingInvite{}).
		Select("bidding_event_id, COUNT(*) AS n").
		Where("bidding_event_id IN ?", eventIDs).
		Group("bidding_event_id").Scan(&rows).Error; err != nil {
		return nil, err
	}
	for _, r := range rows {
		out[r.BiddingEventID] = r.N
	}
	return out, nil
}

// ResponseCounts is how many distinct suppliers explicitly responded to each
// event by accepting the invitation in the supplier portal. Adding a supplier
// or recording/submitting an offer does not count as that response.
func ResponseCounts(db *gorm.DB, eventIDs []uint) (map[uint]int, error) {
	out := map[uint]int{}
	if len(eventIDs) == 0 {
		return out, nil
	}
	var rows []struct {
		BiddingEventID uint
		N              int
	}
	if err := db.Model(&models.BiddingInvite{}).
		Select("bidding_event_id, COUNT(DISTINCT supplier_id) AS n").
		Where("bidding_event_id IN ? AND accepted_at IS NOT NULL", eventIDs).
		Group("bidding_event_id").Scan(&rows).Error; err != nil {
		return nil, err
	}
	for _, r := range rows {
		out[r.BiddingEventID] = r.N
	}
	return out, nil
}

// EventInvites is every invite of event eventID, in the order they were
// made.
func EventInvites(db *gorm.DB, eventID uint) ([]models.BiddingInvite, error) {
	var out []models.BiddingInvite
	err := db.Where("bidding_event_id = ?", eventID).Order("id ASC").Find(&out).Error
	return out, err
}
