package models

import (
	"encoding/json"
	"strings"
	"time"

	"gorm.io/gorm"
)

// buyer_nomination_change.go: the change history of a buyer's nominated
// items, and the review flags a change raises (#1918, spec §7).
//
// A nomination change applies to new decisions only: a cost sheet line takes
// a nomination when it is saved with no Source (applyNomination), so lines
// that already have one keep it. What a change can leave behind is open
// bids and issued PIs on lines the old nomination gave its supplier to:
// those are flagged, and stay flagged until someone reviews them.

// What happened to a nominated item.
const (
	NominationChangeAdded   = "added"
	NominationChangeChanged = "changed"
	NominationChangeRemoved = "removed"
)

// Where a nomination change was made: the buyer's Nominated items grid or
// the supplier's Buyer Nominations grid.
const (
	NominationViaBuyer    = "buyer"
	NominationViaSupplier = "supplier"
)

// What a review flag points at.
const (
	NominationReviewBid = "bid"
	NominationReviewPI  = "pi"
)

// BuyerNominationChange is one change to one of a buyer's nominated items:
// who made it, when, from which page, and the supplier, scope (Item /
// process), brand and validity before and after. It takes effect on the
// day it is saved (EffectiveDate), for lines saved from then on.
type BuyerNominationChange struct {
	ID        uint      `json:"id" gorm:"primaryKey"`
	CreatedAt time.Time `json:"createdAt"`

	BuyerID      uint   `json:"buyerId" gorm:"not null;index"`
	NominationID uint   `json:"nominationId" gorm:"index"`
	Action       string `json:"action" gorm:"size:20;not null"`
	Via          string `json:"via" gorm:"size:20"`

	OldSupplierID   *uint  `json:"oldSupplierId"`
	OldSupplierName string `json:"oldSupplierName"`
	OldItemCategory string `json:"oldItemCategory"`
	OldBrand        string `json:"oldBrand"`
	OldValidityDate string `json:"oldValidityDate"`

	NewSupplierID   *uint  `json:"newSupplierId"`
	NewSupplierName string `json:"newSupplierName"`
	NewItemCategory string `json:"newItemCategory"`
	NewBrand        string `json:"newBrand"`
	NewValidityDate string `json:"newValidityDate"`

	ChangedByName string `json:"changedByName"`
	ChangedByRole string `json:"changedByRole"`
	// EffectiveDate (YYYY-MM-DD) is the day the change was saved: new
	// lines take it from then on.
	EffectiveDate string `json:"effectiveDate" gorm:"size:10"`
}

func (BuyerNominationChange) TableName() string { return "buyer_nomination_changes" }

// NominationReviewFlag is an open bid or an issued PI on a cost sheet line
// that a changed or removed nomination had given its supplier to. It is
// open until someone reviews it.
type NominationReviewFlag struct {
	ID        uint      `json:"id" gorm:"primaryKey"`
	CreatedAt time.Time `json:"createdAt"`
	UpdatedAt time.Time `json:"updatedAt"`

	BuyerID  uint   `json:"buyerId" gorm:"not null;index"`
	ChangeID uint   `json:"changeId" gorm:"not null;index"`
	Kind     string `json:"kind" gorm:"size:10;not null"`

	// The bid (Kind bid) or the PI row (Kind pi).
	BiddingEventID *uint  `json:"biddingEventId,omitempty" gorm:"index"`
	BidCode        string `json:"bidCode,omitempty"`
	BidStatus      string `json:"bidStatus,omitempty"`
	PIID           *uint  `json:"piId,omitempty" gorm:"column:pi_id;index"`
	PINumber       string `json:"piNumber,omitempty" gorm:"column:pi_number"`
	PISupplierName string `json:"piSupplierName,omitempty" gorm:"column:pi_supplier_name"`

	// The cost sheet line.
	ItemID   uint   `json:"itemId" gorm:"not null;index"`
	USN      string `json:"usn"`
	ItemName string `json:"itemName"`
	CSNumber string `json:"csNumber"`

	ReviewedAt     *time.Time `json:"reviewedAt"`
	ReviewedByName string     `json:"reviewedByName"`
	ReviewedByRole string     `json:"reviewedByRole"`
	ReviewNote     string     `json:"reviewNote"`
}

func (NominationReviewFlag) TableName() string { return "nomination_review_flags" }

// NominationActor is who saved a nomination change, and from where.
type NominationActor struct {
	Name, Role, Via string
}

// RecordNominationChanges compares a set of nominated items before and
// after a save (matched by id), stores a change for each one added,
// removed, or given another supplier, scope, brand or validity, and flags
// the open bids and issued PIs that a changed or removed row's old
// nomination covered. A row moved to another buyer is removed from the
// one and added to the other.
func RecordNominationChanges(tx *gorm.DB, before, after []BuyerNominatedItem, actor NominationActor) error {
	db := tx.Session(&gorm.Session{NewDB: true})
	now := time.Now()
	today := now.Format("2006-01-02")
	afterByID := make(map[uint]BuyerNominatedItem, len(after))
	for _, n := range after {
		afterByID[n.ID] = n
	}
	beforeByID := make(map[uint]bool, len(before))

	record := func(buyerID, nominationID uint, action string, old, next *BuyerNominatedItem) error {
		ch := BuyerNominationChange{
			CreatedAt: now, BuyerID: buyerID, NominationID: nominationID, Action: action, Via: actor.Via,
			ChangedByName: actor.Name, ChangedByRole: actor.Role, EffectiveDate: today,
		}
		if old != nil {
			ch.OldSupplierID, ch.OldSupplierName = old.NominatedSupplierID, old.SupplierName
			ch.OldItemCategory, ch.OldBrand, ch.OldValidityDate = old.ItemCategory, old.Brand, old.ValidityDate
		}
		if next != nil {
			ch.NewSupplierID, ch.NewSupplierName = next.NominatedSupplierID, next.SupplierName
			ch.NewItemCategory, ch.NewBrand, ch.NewValidityDate = next.ItemCategory, next.Brand, next.ValidityDate
		}
		if err := db.Create(&ch).Error; err != nil {
			return err
		}
		// The old nomination no longer stands as it was: what it decided
		// is up for review. A new validity alone changes nothing decided.
		if old != nil && (next == nil || nominationCoverChanged(*old, *next)) {
			return flagNominationReviews(db, ch, *old)
		}
		return nil
	}

	for i := range before {
		old := before[i]
		beforeByID[old.ID] = true
		cur, ok := afterByID[old.ID]
		switch {
		case !ok:
			if err := record(old.BuyerID, old.ID, NominationChangeRemoved, &old, nil); err != nil {
				return err
			}
		case cur.BuyerID != old.BuyerID:
			if err := record(old.BuyerID, old.ID, NominationChangeRemoved, &old, nil); err != nil {
				return err
			}
			if err := record(cur.BuyerID, cur.ID, NominationChangeAdded, nil, &cur); err != nil {
				return err
			}
		case nominationCoverChanged(old, cur) || old.ValidityDate != cur.ValidityDate:
			if err := record(cur.BuyerID, cur.ID, NominationChangeChanged, &old, &cur); err != nil {
				return err
			}
		}
	}
	for i := range after {
		cur := after[i]
		if !beforeByID[cur.ID] {
			if err := record(cur.BuyerID, cur.ID, NominationChangeAdded, nil, &cur); err != nil {
				return err
			}
		}
	}
	return nil
}

// nominationCoverChanged: b names another supplier, scope or brand than a.
func nominationCoverChanged(a, b BuyerNominatedItem) bool {
	return nominationSupplier(a) != nominationSupplier(b) ||
		NominationShareKey(0, a.ItemCategory, a.Brand) != NominationShareKey(0, b.ItemCategory, b.Brand)
}

func nominationSupplier(n BuyerNominatedItem) uint {
	if n.NominatedSupplierID == nil {
		return 0
	}
	return *n.NominatedSupplierID
}

// Bids still open to change.
var nominationOpenBidStatuses = []string{BiddingStatusDraft, BiddingStatusScheduled, BiddingStatusLive}

// flagNominationReviews flags, for change ch, the open bids and the issued
// PIs on the lines old gave its supplier to. A bid or PI already flagged
// for a line and not yet reviewed is not flagged twice.
func flagNominationReviews(db *gorm.DB, ch BuyerNominationChange, old BuyerNominatedItem) error {
	lines, err := nominationCoveredLines(db, old)
	if err != nil || len(lines) == 0 {
		return err
	}
	ids := make([]uint, 0, len(lines))
	byID := make(map[uint]nominationLine, len(lines))
	for _, l := range lines {
		ids = append(ids, l.ID)
		byID[l.ID] = l
	}

	var flags []NominationReviewFlag
	var bids []struct {
		ItemID         uint
		BiddingEventID uint
		Code           string
		Status         string
	}
	if err := db.Table("bidding_event_items AS b").
		Select("b.item_id AS item_id, e.id AS bidding_event_id, e.code AS code, e.status AS status").
		Joins("JOIN bidding_events AS e ON e.id = b.bidding_event_id AND e.deleted_at IS NULL").
		Where("b.deleted_at IS NULL AND b.item_id IN ? AND e.status IN ?", ids, nominationOpenBidStatuses).
		Order("e.id ASC, b.item_id ASC").Scan(&bids).Error; err != nil {
		return err
	}
	for _, b := range bids {
		eventID := b.BiddingEventID
		f := byID[b.ItemID].flag(ch, NominationReviewBid)
		f.BiddingEventID, f.BidCode, f.BidStatus = &eventID, b.Code, b.Status
		flags = append(flags, f)
	}
	var pis []struct {
		ID           uint
		ItemID       uint
		PINumber     string
		SupplierName string
	}
	if err := db.Table("pi").
		Select("id, item_id, pi_number, supplier_name").
		Where("deleted_at IS NULL AND item_id IN ?", ids).
		Order("id ASC").Scan(&pis).Error; err != nil {
		return err
	}
	for _, p := range pis {
		piID := p.ID
		f := byID[p.ItemID].flag(ch, NominationReviewPI)
		f.PIID, f.PINumber, f.PISupplierName = &piID, p.PINumber, p.SupplierName
		flags = append(flags, f)
	}

	for i := range flags {
		f := &flags[i]
		q := db.Model(&NominationReviewFlag{}).
			Where("reviewed_at IS NULL AND kind = ? AND item_id = ?", f.Kind, f.ItemID)
		if f.Kind == NominationReviewBid {
			q = q.Where("bidding_event_id = ?", *f.BiddingEventID)
		} else {
			q = q.Where("pi_id = ?", *f.PIID)
		}
		var open int64
		if err := q.Count(&open).Error; err != nil {
			return err
		}
		if open > 0 {
			continue
		}
		if err := db.Create(f).Error; err != nil {
			return err
		}
	}
	return nil
}

// nominationLine is a cost sheet line as a nomination change reads it.
type nominationLine struct {
	ID              uint
	Category        string
	USN             string
	ItemName        string
	Source          string
	DevelopSupplier string
	Extra           string
	CSNumber        string
	Label           string
	OrderBookID     *uint
}

func (l nominationLine) flag(ch BuyerNominationChange, kind string) NominationReviewFlag {
	return NominationReviewFlag{
		BuyerID: ch.BuyerID, ChangeID: ch.ID, Kind: kind,
		ItemID: l.ID, USN: l.USN, ItemName: l.ItemName, CSNumber: l.CSNumber,
	}
}

// isNominatedSource is sourcing.IsNominated (which models can't import).
func isNominatedSource(source string) bool {
	return strings.NewReplacer(" ", "", "-", "", "_", "").Replace(strings.ToLower(source)) == "nominated"
}

// nominationCoveredLines is the buyer's Nominated cost sheet lines that row
// n covers (its scope and brand, whatever its validity) and that took its
// supplier (nominationLineTook).
func nominationCoveredLines(db *gorm.DB, n BuyerNominatedItem) ([]nominationLine, error) {
	if n.NominatedSupplierID == nil {
		return nil, nil
	}
	var rows []nominationLine
	if err := db.Table("items AS i").
		Select(`i.id AS id, i.category AS category, i.usn AS usn, i.item_name AS item_name,
			COALESCE(i.source, '') AS source, COALESCE(i.develop_supplier, '') AS develop_supplier,
			COALESCE(CAST(i.extra AS TEXT), '') AS extra, COALESCE(s.order_no, '') AS cs_number,
			COALESCE(s.label, '') AS label, s.order_book_id AS order_book_id`).
		Joins("JOIN cost_sheets AS s ON s.id = i.cost_sheet_id AND s.deleted_at IS NULL").
		Where("i.deleted_at IS NULL AND s.buyer_id = ?", n.BuyerID).
		Order("i.id ASC").Scan(&rows).Error; err != nil {
		return nil, err
	}
	brands := map[uint]string{}
	var orderIDs []uint
	for _, r := range rows {
		if r.OrderBookID != nil && isNominatedSource(r.Source) {
			orderIDs = append(orderIDs, *r.OrderBookID)
		}
	}
	if len(orderIDs) > 0 {
		var orders []struct {
			ID    uint
			Brand string
		}
		if err := db.Table("orderbook").Select("id, brand").Where("id IN ?", orderIDs).
			Scan(&orders).Error; err != nil {
			return nil, err
		}
		for _, o := range orders {
			brands[o.ID] = o.Brand
		}
	}

	supplierID := *n.NominatedSupplierID
	var out []nominationLine
	for _, r := range rows {
		if !isNominatedSource(r.Source) {
			continue
		}
		extra := map[string]any{}
		if r.Extra != "" {
			_ = json.Unmarshal([]byte(r.Extra), &extra)
		}
		brand := r.Label
		if r.OrderBookID != nil && strings.TrimSpace(brands[*r.OrderBookID]) != "" {
			brand = brands[*r.OrderBookID]
		}
		if n.rank(NominationTargetOf(ItemCategory(r.Category), extra, brand, "")) == 0 {
			continue
		}
		if nominationLineTook(r, extra, n, supplierID) {
			out = append(out, r)
		}
	}
	return out, nil
}

// nominationLineTook: line r (with extra) took row n's supplier supplierID.
// The line says so, most surely first: the supplier a single nomination
// picked (nominatedSupplierId), else its Develop Supplier by name, else,
// with none picked yet, the supplier among a multiple nomination's
// candidates (nominatedSupplierIds).
func nominationLineTook(r nominationLine, extra map[string]any, n BuyerNominatedItem, supplierID uint) bool {
	if id, ok := extra["nominatedSupplierId"].(float64); ok && id > 0 {
		return uint(id) == supplierID
	}
	develop, _ := extra["developSupplier"].(string)
	if d := nominationKey(r.DevelopSupplier); d != "" {
		develop = d
	}
	if d := nominationKey(develop); d != "" {
		return d == nominationKey(n.SupplierName)
	}
	ids, _ := extra["nominatedSupplierIds"].([]any)
	for _, v := range ids {
		if id, ok := v.(float64); ok && uint(id) == supplierID {
			return true
		}
	}
	return false
}
