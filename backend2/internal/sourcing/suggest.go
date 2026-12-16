package sourcing

import (
	"sort"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
	"backend2/models"
)

// suggest.go fills Launch Bidding's "System Suggest Suppliers" popup
// (Quotation Overview → System Invited Supplier): the approved internal and external
// suppliers in the Item Category of one of the event's lines (configMatches,
// the ones launching invites by itself) — those who dealt in the event's
// items before ("repeat"), then all of them. The suppliers the lines' buyers
// nominate for them come first (#1853e): a nomination suggests, it doesn't
// restrict, so any of the others may still be invited.
// Ticking some and pressing "Add Now" invites
// them (POST /bidding-events/:id/invites).

const (
	// RepeatFromBid marks a repeat supplier who offered on an earlier
	// bidding event for one of the items.
	RepeatFromBid = "bid"
	// RepeatFromQuotation marks a repeat supplier with a price quotation
	// for one of the items.
	RepeatFromQuotation = "quotation"

	// RepeatSuggestionLimit caps the repeat list.
	RepeatSuggestionLimit = 50
)

// SuggestedSupplier is one row of the popup.
type SuggestedSupplier struct {
	SupplierID   uint   `json:"supplierId"`
	SupplierName string `json:"supplierName"`
	Country      string `json:"country"`
	// Rating is always nil for now: suppliers are not rated yet.
	Rating *float64 `json:"rating"`
	// Categories are the supplier's Business Configuration item categories
	// as the cost sheet names them (Fabric, Stitching Trims, ...), and
	// ItemNames its item names, each once.
	Categories []string `json:"categories"`
	ItemNames  []string `json:"itemNames"`
	// MatchesItems: a Business Configuration row is in the Item Category of
	// one of the event's lines. Every row the popup lists does now.
	MatchesItems bool `json:"matchesItems"`
	// Invited: already invited to this event.
	Invited bool `json:"invited"`
	// Nominated: a nominated line's buyer nominates the supplier for it.
	Nominated bool `json:"nominated"`

	// Repeat rows only: where the supplier dealt in the items before
	// (RepeatFromBid, RepeatFromQuotation), and the latest such price and
	// date (a bid's negotiated price if set, else its offer price; a
	// quotation's approved price — nil when it has none).
	RepeatFrom     []string   `json:"repeatFrom,omitempty"`
	LastOfferPrice *float64   `json:"lastOfferPrice,omitempty"`
	LastOfferAt    *time.Time `json:"lastOfferAt,omitempty"`
}

// SupplierSuggestions is the popup's sections: the nominated suppliers,
// the repeat ones, and a page of all of them. Mode is the lines' invite
// mode (invite_mode.go): for InviteModeNominatedOnly Nominated is who the
// system invites (the buyer profile's suppliers), for InviteModePick All
// is what Sourcing ticks from.
type SupplierSuggestions struct {
	Mode      string                          `json:"mode"`
	Nominated []SuggestedSupplier             `json:"nominated"`
	Repeat    []SuggestedSupplier             `json:"repeat"`
	All       dbmodel.Page[SuggestedSupplier] `json:"all"`
}

// SuggestSuppliers answers the popup for event eventID, from the approved
// internal and external suppliers whose Business Configuration is in the Item Category of
// one of its lines: those who offered on another bidding event, or have a
// price quotation, for one of its items (same category and item name,
// ignoring case and spacing), latest first, at most RepeatSuggestionLimit;
// and one page of all of them, by name. search narrows both by supplier name.
func SuggestSuppliers(db *gorm.DB, eventID uint, search string, page, pageSize int) (SupplierSuggestions, error) {
	out := SupplierSuggestions{Repeat: []SuggestedSupplier{}}
	wanted, err := eventPairs(db, eventID)
	if err != nil {
		return out, err
	}
	lines, err := eventItems(db, eventID)
	if err != nil {
		return out, err
	}
	ids, err := eventItemIDs(db, eventID)
	if err != nil {
		return out, err
	}
	return suggest(db, wanted, lines, ids, eventID, search, page, pageSize)
}

// SuggestSuppliersForGroup answers the same popup for Item's Groups group
// groupID, before it is made a bid: the suggestions are worked out from the
// USNs in the group, and nobody shows as already invited (a group has no
// event to invite to yet; the page keeps the picks until it saves the bid).
func SuggestSuppliersForGroup(db *gorm.DB, groupID uint, search string, page, pageSize int) (SupplierSuggestions, error) {
	out := SupplierSuggestions{Repeat: []SuggestedSupplier{}}
	wanted, err := groupPairs(db, groupID)
	if err != nil {
		return out, err
	}
	lines, err := groupItems(db, groupID)
	if err != nil {
		return out, err
	}
	ids, err := groupItemIDs(db, groupID)
	if err != nil {
		return out, err
	}
	return suggest(db, wanted, lines, ids, 0, search, page, pageSize)
}

// SuggestSuppliersForItems answers the same popup for pool USNs itemIDs that
// are not in a bid yet (Launch Bidding opened from the USN Pool): worked out
// from those USNs, nobody shown as already invited.
func SuggestSuppliersForItems(db *gorm.DB, itemIDs []uint, search string, page, pageSize int) (SupplierSuggestions, error) {
	out := SupplierSuggestions{Repeat: []SuggestedSupplier{}}
	wanted, err := usnPairs(db, itemIDs)
	if err != nil {
		return out, err
	}
	lines, err := usnItems(db, itemIDs)
	if err != nil {
		return out, err
	}
	return suggest(db, wanted, lines, itemIDs, 0, search, page, pageSize)
}

// suggest is the popup's two sections for items described by wanted (their
// category and item name pairs) and lines (their cost sheet
// sections), itemIDs being those items. eventID is the bidding event they
// belong to, so its own offers do not count as earlier dealings and its
// invites show ticked; 0 for items with no event yet.
func suggest(db *gorm.DB, wanted map[itemPair]bool, lines []lineSection, itemIDs []uint, eventID uint, search string, page, pageSize int) (SupplierSuggestions, error) {
	out := SupplierSuggestions{Nominated: []SuggestedSupplier{}, Repeat: []SuggestedSupplier{}}
	mode, buyerSuppliers, err := InviteModeForItems(db, itemIDs)
	if err != nil {
		return out, err
	}
	out.Mode = mode
	// The approved internal and external suppliers in the items' categories: the only
	// ones the popup lists.
	matches, err := matchingSuppliers(db, lines, "")
	if err != nil {
		return out, err
	}
	matching := make(map[uint]bool, len(matches))
	matchIDs := make([]uint, len(matches))
	for i, m := range matches {
		matching[m.SupplierID] = true
		matchIDs[i] = m.SupplierID
	}

	// The suppliers the lines' nominations name, first, by name. Like every
	// row here they deal in the items' categories (the invitation email
	// goes to no one else).
	named, err := nominatedSupplierIDs(db, lines)
	if err != nil {
		return out, err
	}
	nominated := make(map[uint]bool, len(named))
	nominatedIDs := make([]uint, 0, len(named))
	if mode == InviteModeNominatedOnly {
		// Verified lines: the buyer profile's suppliers are the ones
		// invited, whatever their Business Configuration.
		for _, id := range buyerSuppliers {
			nominated[id] = true
			nominatedIDs = append(nominatedIDs, id)
		}
	} else {
		for id := range named {
			if matching[id] {
				nominated[id] = true
				nominatedIDs = append(nominatedIDs, id)
			}
		}
	}
	if len(nominatedIDs) > 0 {
		var suppliers []models.Supplier
		if err := activeSuppliers(db, search).Where("id IN ?", nominatedIDs).
			Select("id", "supplier_name", "country").
			Order("LOWER(supplier_name) ASC, id ASC").Find(&suppliers).Error; err != nil {
			return out, err
		}
		for _, s := range suppliers {
			out.Nominated = append(out.Nominated, suggestedOf(s))
		}
	}

	// Repeat suppliers.
	history, err := repeatHistory(db, eventID, wanted)
	if err != nil {
		return out, err
	}
	ids := make([]uint, 0, len(history))
	for id := range history {
		if matching[id] {
			ids = append(ids, id)
		}
	}
	if len(ids) > 0 {
		var suppliers []models.Supplier
		if err := activeSuppliers(db, search).Where("id IN ?", ids).
			Select("id", "supplier_name", "country").Find(&suppliers).Error; err != nil {
			return out, err
		}
		for _, s := range suppliers {
			h := history[s.ID]
			row := suggestedOf(s)
			row.RepeatFrom = h.sources()
			row.LastOfferPrice = h.price
			at := h.at
			row.LastOfferAt = &at
			out.Repeat = append(out.Repeat, row)
		}
		sort.SliceStable(out.Repeat, func(i, j int) bool {
			a, b := out.Repeat[i], out.Repeat[j]
			if !a.LastOfferAt.Equal(*b.LastOfferAt) {
				return a.LastOfferAt.After(*b.LastOfferAt)
			}
			return strings.ToLower(a.SupplierName) < strings.ToLower(b.SupplierName)
		})
		if len(out.Repeat) > RepeatSuggestionLimit {
			out.Repeat = out.Repeat[:RepeatSuggestionLimit]
		}
	}

	// All of them, one page, by name.
	out.All = dbmodel.Page[SuggestedSupplier]{Items: []SuggestedSupplier{}, Page: page, PageSize: pageSize}
	if len(matchIDs) > 0 {
		if err := activeSuppliers(db, search).Where("id IN ?", matchIDs).
			Count(&out.All.TotalCount).Error; err != nil {
			return out, err
		}
		var suppliers []models.Supplier
		if err := activeSuppliers(db, search).Where("id IN ?", matchIDs).
			Select("id", "supplier_name", "country").
			Order("LOWER(supplier_name) ASC, id ASC").
			Offset((page - 1) * pageSize).Limit(pageSize).Find(&suppliers).Error; err != nil {
			return out, err
		}
		for _, s := range suppliers {
			out.All.Items = append(out.All.Items, suggestedOf(s))
		}
	}

	if err := decorate(db, eventID, matching, nominated, out.Nominated, out.Repeat, out.All.Items); err != nil {
		return out, err
	}
	return out, nil
}

// nominatedSupplierIDs is the active suppliers the nominated lines'
// nominations name: a line's Extra.nominatedSupplierIds (the buyer's
// nominated suppliers for it, one or several), else, for a line saved
// before those were kept, its Develop Supplier, by name (ignoring case).
func nominatedSupplierIDs(db *gorm.DB, lines []lineSection) (map[uint]bool, error) {
	ids := map[uint]bool{}
	names := map[string]bool{}
	for _, l := range lines {
		if !l.nominated {
			continue
		}
		for _, id := range l.nominatedIDs {
			ids[id] = true
		}
		if len(l.nominatedIDs) == 0 && l.supplier != "" {
			names[strings.ToLower(l.supplier)] = true
		}
	}
	out := map[uint]bool{}
	if len(ids) == 0 && len(names) == 0 {
		return out, nil
	}
	idList := make([]uint, 0, len(ids))
	for id := range ids {
		idList = append(idList, id)
	}
	nameList := make([]string, 0, len(names))
	for n := range names {
		nameList = append(nameList, n)
	}
	q := activeSuppliers(db, "")
	switch {
	case len(idList) > 0 && len(nameList) > 0:
		q = q.Where("id IN ? OR LOWER(TRIM(supplier_name)) IN ?", idList, nameList)
	case len(idList) > 0:
		q = q.Where("id IN ?", idList)
	default:
		q = q.Where("LOWER(TRIM(supplier_name)) IN ?", nameList)
	}
	var found []uint
	if err := q.Pluck("id", &found).Error; err != nil {
		return nil, err
	}
	for _, id := range found {
		out[id] = true
	}
	return out, nil
}

// activeSuppliers is the active suppliers whose name contains search,
// ignoring case.
func activeSuppliers(db *gorm.DB, search string) *gorm.DB {
	q := db.Model(&models.Supplier{}).Where("status = ?", models.SupplierStatusActive)
	if s := strings.ToLower(strings.TrimSpace(search)); s != "" {
		q = q.Where("LOWER(supplier_name) LIKE ?", "%"+s+"%")
	}
	return q
}

func suggestedOf(s models.Supplier) SuggestedSupplier {
	return SuggestedSupplier{
		SupplierID: s.ID, SupplierName: s.SupplierName, Country: s.Country,
		Categories: []string{}, ItemNames: []string{},
	}
}

// repeatInfo is one supplier's dealings in the items before: where, and
// the latest price and date.
type repeatInfo struct {
	bid, quotation bool
	price          *float64
	at             time.Time
}

func (h *repeatInfo) sources() []string {
	var out []string
	if h.bid {
		out = append(out, RepeatFromBid)
	}
	if h.quotation {
		out = append(out, RepeatFromQuotation)
	}
	return out
}

// note records one dealing at price (nil: none) on at, keeping the latest.
func (h *repeatInfo) note(price *float64, at time.Time) {
	if h.at.IsZero() || at.After(h.at) {
		h.at, h.price = at, price
	}
}

// repeatHistory is, by supplier, the offers on bidding events other than
// eventID and the price quotations for one of the wanted items. An offer
// for a whole event (no item) counts for each of that event's lines.
func repeatHistory(db *gorm.DB, eventID uint, wanted map[itemPair]bool) (map[uint]*repeatInfo, error) {
	out := map[uint]*repeatInfo{}
	if len(wanted) == 0 {
		return out, nil
	}
	info := func(id uint) *repeatInfo {
		h, ok := out[id]
		if !ok {
			h = &repeatInfo{}
			out[id] = h
		}
		return h
	}

	var bids []struct {
		SupplierID      uint
		Category        string
		ItemName        string
		OfferPrice      float64
		NegotiatedPrice float64
		OfferDate       *time.Time
		CreatedAt       time.Time
	}
	if err := db.Table("bidding_offers AS o").
		Select("o.supplier_id, i.category, i.item_name, o.offer_price, o.negotiated_price, o.offer_date, o.created_at").
		Joins("JOIN bidding_events AS e ON e.id = o.bidding_event_id AND e.deleted_at IS NULL").
		Joins("JOIN bidding_event_items AS b ON b.bidding_event_id = o.bidding_event_id AND b.deleted_at IS NULL AND (o.item_id IS NULL OR o.item_id = b.item_id)").
		Joins("JOIN items AS i ON i.id = b.item_id").
		Where("o.deleted_at IS NULL AND o.bidding_event_id <> ?", eventID).
		Scan(&bids).Error; err != nil {
		return nil, err
	}
	for _, r := range bids {
		if !wanted[pairOf(r.Category, r.ItemName)] {
			continue
		}
		price := r.OfferPrice
		if r.NegotiatedPrice > 0 {
			price = r.NegotiatedPrice
		}
		at := r.CreatedAt
		if r.OfferDate != nil && !r.OfferDate.IsZero() {
			at = *r.OfferDate
		}
		h := info(r.SupplierID)
		h.bid = true
		h.note(&price, at)
	}

	var quotes []struct {
		SupplierID    uint
		Category      string
		Item          string
		ApprovedPrice float64
		UpdatedAt     time.Time
	}
	if err := db.Model(&models.PriceQuotation{}).
		Select("supplier_id, category, item, approved_price, updated_at").
		Where("supplier_id > 0").
		Scan(&quotes).Error; err != nil {
		return nil, err
	}
	for _, r := range quotes {
		if !wanted[pairOf(r.Category, r.Item)] {
			continue
		}
		var price *float64
		if r.ApprovedPrice > 0 {
			p := r.ApprovedPrice
			price = &p
		}
		h := info(r.SupplierID)
		h.quotation = true
		h.note(price, r.UpdatedAt)
	}
	return out, nil
}

// categoryLabels are the cost sheet's names for the section codes.
var categoryLabels = map[string]string{
	string(models.ItemCategoryFabric):  "Fabric",
	string(models.ItemCategoryTrim):    "Stitching Trims",
	string(models.ItemCategoryPacking): "Finishing & Packing Trims",
	string(models.ItemCategoryMis):     "Value Addition",
	string(models.ItemCategoryOther):   "Other Charge",
}

// categoryLabel is a Business Configuration item category as the cost
// sheet names it; one that is not a section stays as saved.
func categoryLabel(s string) string {
	if label, ok := categoryLabels[categoryKey(s)]; ok {
		return label
	}
	return strings.TrimSpace(s)
}

// decorate sets each row's Categories, ItemNames, MatchesItems, Invited
// and Nominated (nominated holds the nominated suppliers), for all of
// lists in two reads.
func decorate(db *gorm.DB, eventID uint, matching, nominated map[uint]bool, lists ...[]SuggestedSupplier) error {
	idSet := map[uint]bool{}
	for _, list := range lists {
		for _, r := range list {
			idSet[r.SupplierID] = true
		}
	}
	if len(idSet) == 0 {
		return nil
	}
	ids := make([]uint, 0, len(idSet))
	for id := range idSet {
		ids = append(ids, id)
	}

	var configs []models.SupplierBusinessConfig
	if err := db.Select("supplier_id", "item_category", "item_name").
		Where("supplier_id IN ?", ids).Order("id ASC").Find(&configs).Error; err != nil {
		return err
	}
	categories := map[uint][]string{}
	names := map[uint][]string{}
	seenCategory := map[uint]map[string]bool{}
	seenName := map[uint]map[string]bool{}
	addOnce := func(seen map[uint]map[string]bool, to map[uint][]string, id uint, value string) {
		key := matchKey(value)
		if key == "" {
			return
		}
		if seen[id] == nil {
			seen[id] = map[string]bool{}
		}
		if !seen[id][key] {
			seen[id][key] = true
			to[id] = append(to[id], value)
		}
	}
	for _, c := range configs {
		addOnce(seenCategory, categories, c.SupplierID, categoryLabel(c.ItemCategory))
		addOnce(seenName, names, c.SupplierID, strings.TrimSpace(c.ItemName))
	}

	var invitedIDs []uint
	if err := db.Model(&models.BiddingInvite{}).
		Where("bidding_event_id = ? AND supplier_id IN ?", eventID, ids).
		Pluck("supplier_id", &invitedIDs).Error; err != nil {
		return err
	}
	invited := make(map[uint]bool, len(invitedIDs))
	for _, id := range invitedIDs {
		invited[id] = true
	}

	for _, list := range lists {
		for i := range list {
			r := &list[i]
			if c := categories[r.SupplierID]; c != nil {
				r.Categories = c
			}
			if n := names[r.SupplierID]; n != nil {
				r.ItemNames = n
			}
			r.MatchesItems = matching[r.SupplierID]
			r.Invited = invited[r.SupplierID]
			r.Nominated = nominated[r.SupplierID]
		}
	}
	return nil
}
