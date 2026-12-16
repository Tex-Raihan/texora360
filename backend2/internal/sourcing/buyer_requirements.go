package sourcing

import (
	"fmt"
	"sort"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// buyer_requirements.go is what a bid's items carry from their buyer to
// the suppliers bidding on them (Buyer Profile spec §2 and §6, #1853):
//
//   - the buyer's documents shared with suppliers (Buyer Manual, Test
//     Manual, ...), for the item's brand or all brands, in their effective
//     revision. An event keeps the revisions it went live with
//     (SnapshotBidDocuments), so a later Buyer Profile update doesn't
//     silently replace them;
//   - the buyer's testing requirements whose item category is the item's
//     Material Master category, for its brand or all brands;
//   - the buyer's certificate requirements, for its brand or all brands.
//
// An item reaches its buyer through its cost sheet (cost_sheets.buyer_id)
// and its brand through the sheet's order (a sheet with no order: its
// label, the brand it was costed for). A sheet with no buyer id (a
// legacy free-text buyer) carries nothing.

// bidItem is one item as its buyer's requirements are matched on.
type bidItem struct {
	ItemID   uint
	Category string
	Extra    *string
	BuyerID  *uint
	Brand    string
}

// itemBrandColumn is an item's brand: its order's, or for a sheet with no
// order the sheet's label.
const itemBrandColumn = "COALESCE(NULLIF(ob.brand, ''), cs.label, '')"

// bidItems loads itemIDs' categories, buyers and brands.
func bidItems(db *gorm.DB, itemIDs []uint) ([]bidItem, error) {
	var out []bidItem
	if len(itemIDs) == 0 {
		return out, nil
	}
	err := lines(db).Where("i.id IN ?", itemIDs).
		Select("i.id AS item_id, i.category, i.extra, cs.buyer_id, " + itemBrandColumn + " AS brand").
		Order("i.id ASC").Scan(&out).Error
	return out, err
}

// sameName compares names ignoring case and surrounding spaces.
func sameName(a, b string) bool {
	return strings.EqualFold(strings.TrimSpace(a), strings.TrimSpace(b))
}

// forBrand reports whether a row for brand (empty: all brands) applies to
// an item of itemBrand.
func forBrand(brand, itemBrand string) bool {
	return strings.TrimSpace(brand) == "" || sameName(brand, itemBrand)
}

// itemCategories are the names a testing requirement's item category may
// use for an item of category with extra: its Material Master category
// (Extra.trimCategory, e.g. "Zipper"), its fabric category, its section's
// label (e.g. "Fabric", "Stitching Trims") and the section itself (e.g.
// "trim"). A Revision Log "Add New Item" line is the section it was added
// to.
func itemCategories(category string, extra map[string]any) []string {
	if category == string(models.ItemCategoryRevisionNew) || category == string(models.ItemCategoryRevision) {
		category = extraText(extra, "revisionCategory")
	}
	var out []string
	for _, c := range []string{
		extraText(extra, "trimCategory"), extraText(extra, "fabricCategory"),
		SectionLabel(category), category,
	} {
		if strings.TrimSpace(c) != "" {
			out = append(out, c)
		}
	}
	return out
}

// reqTarget is an item as a requirement row is matched against it.
type reqTarget struct {
	BuyerID    uint
	Brand      string
	Categories []string
}

// target is it as requirements match it; ok is false for an item whose
// sheet has no buyer id.
func (it bidItem) target() (reqTarget, bool) {
	if it.BuyerID == nil {
		return reqTarget{}, false
	}
	return reqTarget{BuyerID: *it.BuyerID, Brand: it.Brand, Categories: itemCategories(it.Category, parseExtra(it.Extra))}, true
}

// buyerIDsOf is the distinct buyers of items, ascending.
func buyerIDsOf(items []bidItem) []uint {
	seen := map[uint]bool{}
	var ids []uint
	for _, it := range items {
		if it.BuyerID != nil && !seen[*it.BuyerID] {
			seen[*it.BuyerID] = true
			ids = append(ids, *it.BuyerID)
		}
	}
	sort.Slice(ids, func(i, j int) bool { return ids[i] < ids[j] })
	return ids
}

// anyItemOf reports whether some item of buyerID matches ok.
func anyItemOf(items []bidItem, buyerID uint, ok func(bidItem) bool) bool {
	for _, it := range items {
		if it.BuyerID != nil && *it.BuyerID == buyerID && ok(it) {
			return true
		}
	}
	return false
}

// joinTrimmed joins the parts, trimmed, that aren't blank with sep.
func joinTrimmed(sep string, parts ...string) string {
	var kept []string
	for _, p := range parts {
		if p = strings.TrimSpace(p); p != "" {
			kept = append(kept, p)
		}
	}
	return strings.Join(kept, sep)
}

// testApplies reports whether testing requirement t is one for it: its
// buyer's, for its brand or all brands, and for one of its categories.
func testApplies(t models.BuyerTestingRequirement, it reqTarget) bool {
	if t.BuyerID != it.BuyerID || !forBrand(t.Brand, it.Brand) {
		return false
	}
	for _, c := range it.Categories {
		if sameName(c, t.ItemCategory) {
			return true
		}
	}
	return false
}

// certApplies reports whether certificate requirement c is one for it: its
// buyer's, named, and for its brand or all brands.
func certApplies(c models.BuyerCertificateRequirement, it reqTarget) bool {
	return c.BuyerID == it.BuyerID && strings.TrimSpace(c.Requirement) != "" && forBrand(c.Brand, it.Brand)
}

// testText is t as one line: "Tensile strength (Fabric): ≥ 15 N · Bulk ·
// SGS".
func testText(t models.BuyerTestingRequirement) string {
	name := joinTrimmed(" ", t.TestSpecimen, "("+strings.TrimSpace(t.ItemCategory)+")")
	if strings.TrimSpace(t.TestSpecimen) == "" {
		name = strings.TrimSpace(t.ItemCategory) + " testing"
	}
	return joinTrimmed(": ", name, joinTrimmed(" · ", t.AcceptanceCriteria, t.StageFrequency, t.Lab))
}

// certText is c as one line: "OEKO-TEX: Class 1".
func certText(c models.BuyerCertificateRequirement) string {
	return joinTrimmed(": ", c.Requirement, c.RequiredCondition)
}

// buyerRequirements is some buyers' testing and certificate requirement
// rows, by buyer and then in the buyer form's row order.
type buyerRequirements struct {
	tests []models.BuyerTestingRequirement
	certs []models.BuyerCertificateRequirement
}

// loadBuyerRequirements loads buyerIDs' requirement rows; none for none.
func loadBuyerRequirements(db *gorm.DB, buyerIDs []uint) (buyerRequirements, error) {
	var r buyerRequirements
	if len(buyerIDs) == 0 {
		return r, nil
	}
	if err := db.Where("buyer_id IN ?", buyerIDs).Order("buyer_id ASC, id ASC").Find(&r.tests).Error; err != nil {
		return r, err
	}
	err := db.Where("buyer_id IN ?", buyerIDs).Order("buyer_id ASC, id ASC").Find(&r.certs).Error
	return r, err
}

// BidRequirements is what the supplier portal lists under Test Requirement
// and Certificate Requirement: one line per requirement, in the buyer
// form's row order.
type BidRequirements struct {
	Tests        []string
	Certificates []string
}

// match is the requirements r holds for any of targets, each listed once.
func (r buyerRequirements) match(targets ...reqTarget) BidRequirements {
	out := BidRequirements{Tests: []string{}, Certificates: []string{}}
	seen := map[string]bool{}
	add := func(list *[]string, s string) {
		if s != "" && !seen[strings.ToLower(s)] {
			seen[strings.ToLower(s)] = true
			*list = append(*list, s)
		}
	}
	for _, t := range r.tests {
		for _, it := range targets {
			if testApplies(t, it) {
				add(&out.Tests, testText(t))
				break
			}
		}
	}
	for _, c := range r.certs {
		for _, it := range targets {
			if certApplies(c, it) {
				add(&out.Certificates, certText(c))
				break
			}
		}
	}
	return out
}

// LoadBidRequirements resolves itemIDs' testing and certificate
// requirements.
func LoadBidRequirements(db *gorm.DB, itemIDs []uint) (BidRequirements, error) {
	items, err := bidItems(db, itemIDs)
	if err != nil {
		return BidRequirements{Tests: []string{}, Certificates: []string{}}, err
	}
	var targets []reqTarget
	for _, it := range items {
		if t, ok := it.target(); ok {
			targets = append(targets, t)
		}
	}
	r, err := loadBuyerRequirements(db, buyerIDsOf(items))
	if err != nil {
		return BidRequirements{Tests: []string{}, Certificates: []string{}}, err
	}
	return r.match(targets...), nil
}

// attachBuyerRequirements fills lines' Test Requirement and Certificate
// Requirement from their buyers' requirements (#1853), and rescores their
// StatusPercent with them: the USN Pool's Status popup counts those fields
// filled once the buyer has a requirement for the line. A line whose sheet
// has no buyer id keeps what its item records.
func attachBuyerRequirements(db *gorm.DB, lines []*Line) error {
	// Every reader of lines comes through here, so the nomination class
	// (verified or not, nomination.go) is filled in with the requirements.
	if err := attachNominations(db, lines); err != nil {
		return err
	}
	seen := map[uint]bool{}
	var buyers []uint
	for _, l := range lines {
		if l.buyerID != nil && !seen[*l.buyerID] {
			seen[*l.buyerID] = true
			buyers = append(buyers, *l.buyerID)
		}
	}
	if len(buyers) == 0 {
		return nil
	}
	sort.Slice(buyers, func(i, j int) bool { return buyers[i] < buyers[j] })
	r, err := loadBuyerRequirements(db, buyers)
	if err != nil {
		return err
	}
	for _, l := range lines {
		if l.buyerID == nil {
			continue
		}
		m := r.match(reqTarget{BuyerID: *l.buyerID, Brand: l.brand, Categories: itemCategories(l.status.Category, l.status.Extra)})
		l.status.BuyerTests, l.status.BuyerCertificates = m.Tests, m.Certificates
		l.StatusPercent = StatusPercent(l.status)
	}
	return nil
}

// attachBuyerRequirementsTo is attachBuyerRequirements over a slice.
func attachBuyerRequirementsTo(db *gorm.DB, lines []Line) error {
	ptrs := make([]*Line, len(lines))
	for i := range lines {
		ptrs[i] = &lines[i]
	}
	return attachBuyerRequirements(db, ptrs)
}

// BidDocument is one buyer document on a bid.
type BidDocument struct {
	BuyerID         uint
	BuyerDocumentID uint
	DocType         string
	Title           string
	Brand           string
	DocVersion      string
	EffectiveDate   string
	FileURL         string
}

// Name is the document as the portal lists it: "Buyer Manual: Nordic QA
// Manual (v3)". Type, title and version, whichever are set.
func (d BidDocument) Name() string {
	name := joinTrimmed(": ", d.DocType, d.Title)
	if name == "" {
		name = "Buyer document"
	}
	if v := strings.TrimSpace(d.DocVersion); v != "" {
		name += " (v" + strings.TrimPrefix(strings.TrimPrefix(v, "v"), "V") + ")"
	}
	return name
}

// docKey is what makes two buyer document rows revisions of one document.
func docKey(d models.BuyerDocument) string {
	return fmt.Sprintf("%d|%s|%s|%s", d.BuyerID,
		strings.ToLower(strings.TrimSpace(d.DocType)),
		strings.ToLower(strings.TrimSpace(d.Title)),
		strings.ToLower(strings.TrimSpace(d.Brand)))
}

// currentBidDocuments resolves itemIDs' buyer documents as they stand on
// day (YYYY-MM-DD): shared with suppliers, with a file, for an item's brand
// or all brands, and in force (no effective date, or one on or before
// day). Of several revisions of one document (same buyer, type, title and
// brand) the latest effective one is taken, the latest entered on a tie.
func currentBidDocuments(db *gorm.DB, itemIDs []uint, day string) ([]BidDocument, error) {
	out := []BidDocument{}
	items, err := bidItems(db, itemIDs)
	if err != nil {
		return out, err
	}
	buyers := buyerIDsOf(items)
	if len(buyers) == 0 {
		return out, nil
	}
	var docs []models.BuyerDocument
	if err := db.Where("buyer_id IN ? AND share_with_suppliers = ?", buyers, true).
		Order("buyer_id ASC, id ASC").Find(&docs).Error; err != nil {
		return out, err
	}
	latest := map[string]models.BuyerDocument{}
	var order []string
	for _, d := range docs {
		if strings.TrimSpace(d.FileURL) == "" || (d.EffectiveDate != "" && d.EffectiveDate > day) {
			continue
		}
		if !anyItemOf(items, d.BuyerID, func(it bidItem) bool { return forBrand(d.Brand, it.Brand) }) {
			continue
		}
		k := docKey(d)
		prev, ok := latest[k]
		if !ok {
			order = append(order, k)
		}
		if !ok || d.EffectiveDate >= prev.EffectiveDate {
			latest[k] = d
		}
	}
	for _, k := range order {
		d := latest[k]
		out = append(out, BidDocument{
			BuyerID: d.BuyerID, BuyerDocumentID: d.ID, DocType: d.DocType, Title: d.Title,
			Brand: d.Brand, DocVersion: d.DocVersion, EffectiveDate: d.EffectiveDate, FileURL: d.FileURL,
		})
	}
	return out, nil
}

// eventItemIDs is event eventID's items.
func eventItemIDs(db *gorm.DB, eventID uint) ([]uint, error) {
	var ids []uint
	err := db.Model(&models.BiddingEventItem{}).Where("bidding_event_id = ?", eventID).
		Order("id ASC").Pluck("item_id", &ids).Error
	return ids, err
}

// SnapshotBidDocuments records the buyer documents event e goes live with,
// once: an event already snapshotted keeps what it has. Call when the event
// goes live, after its lines are reserved. It sets e.DocumentsSnapshotAt
// as well, so a later Save of e keeps it.
func SnapshotBidDocuments(tx *gorm.DB, e *models.BiddingEvent, now time.Time) error {
	if e.DocumentsSnapshotAt != nil {
		return nil
	}
	itemIDs, err := eventItemIDs(tx, e.ID)
	if err != nil {
		return err
	}
	docs, err := currentBidDocuments(tx, itemIDs, now.Format("2006-01-02"))
	if err != nil {
		return err
	}
	for _, d := range docs {
		row := models.BiddingEventDocument{
			BiddingEventID: e.ID, BuyerID: d.BuyerID, BuyerDocumentID: d.BuyerDocumentID,
			DocType: d.DocType, Title: d.Title, Brand: d.Brand, DocVersion: d.DocVersion,
			EffectiveDate: d.EffectiveDate, FileURL: d.FileURL,
		}
		row.OUId, row.OUGid = e.OUId, e.OUGid
		if err := tx.Create(&row).Error; err != nil {
			return err
		}
	}
	if err := tx.Model(&models.BiddingEvent{}).Where("id = ?", e.ID).
		UpdateColumn("documents_snapshot_at", now).Error; err != nil {
		return err
	}
	e.DocumentsSnapshotAt = &now
	return nil
}

// ClearBidDocuments forgets the documents event e went live with, when it
// goes back to a draft: its next launch takes the revisions then in force.
func ClearBidDocuments(tx *gorm.DB, e *models.BiddingEvent) error {
	if err := tx.Where("bidding_event_id = ?", e.ID).Delete(&models.BiddingEventDocument{}).Error; err != nil {
		return err
	}
	if err := tx.Model(&models.BiddingEvent{}).Where("id = ?", e.ID).
		UpdateColumn("documents_snapshot_at", nil).Error; err != nil {
		return err
	}
	e.DocumentsSnapshotAt = nil
	return nil
}

// LoadBidDocuments is the buyer documents event e shows its suppliers:
// those it went live with, or, before it has, the ones now in force for
// its items (itemIDs).
func LoadBidDocuments(db *gorm.DB, e *models.BiddingEvent, itemIDs []uint, now time.Time) ([]BidDocument, error) {
	if e.DocumentsSnapshotAt == nil {
		return currentBidDocuments(db, itemIDs, now.Format("2006-01-02"))
	}
	var rows []models.BiddingEventDocument
	if err := db.Where("bidding_event_id = ?", e.ID).Order("id ASC").Find(&rows).Error; err != nil {
		return nil, err
	}
	out := make([]BidDocument, 0, len(rows))
	for _, r := range rows {
		out = append(out, BidDocument{
			BuyerID: r.BuyerID, BuyerDocumentID: r.BuyerDocumentID, DocType: r.DocType, Title: r.Title,
			Brand: r.Brand, DocVersion: r.DocVersion, EffectiveDate: r.EffectiveDate, FileURL: r.FileURL,
		})
	}
	return out, nil
}
