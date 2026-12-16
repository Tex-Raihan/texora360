package sourcing

import (
	"errors"
	"sort"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// offers.go is the supplier side of a bidding event: the offers Launch
// Bidding's Add Supplier popup records (models.BiddingOffer), priced
// against the event's USNs. An offer for one USN is judged on that line's
// quantity and CS value; an offer with no USN is for all of the event's
// lines at one unit price.

var (
	// ErrOfferNotLine: an offer names a USN that is not in the event.
	ErrOfferNotLine = errors.New("the offer's USN is not in this bidding event")
	// ErrOfferDuplicate: the supplier already has an offer for that USN
	// (or for the whole event).
	ErrOfferDuplicate = errors.New("this supplier already has an offer for that USN; edit or delete it instead")
	// ErrOfferClosed: the event is closed or cancelled, so its offers no
	// longer change.
	ErrOfferClosed = errors.New("offers can't change once the bidding event is closed or cancelled")
	// ErrOfferPaused: the live event is paused, so its offers don't change
	// until it is resumed.
	ErrOfferPaused = errors.New("bidding is paused; resume it to change offers")
)

// OffersOpen is whether event e still takes offer changes: a draft,
// scheduled or live event that is not paused.
func OffersOpen(e *models.BiddingEvent) bool {
	return (e.Editable() || e.Status == models.BiddingStatusLive) && !e.Paused()
}

// RecordOfferPrice adds a point to offer o's price history, as of at.
func RecordOfferPrice(tx *gorm.DB, o *models.BiddingOffer, at time.Time) error {
	p := models.BiddingOfferPrice{
		BiddingEventID: o.BiddingEventID, OfferID: o.ID,
		SupplierID: o.SupplierID, SupplierName: o.SupplierName, ItemID: o.ItemID,
		OfferPrice: o.OfferPrice, NegotiatedPrice: o.NegotiatedPrice, RecordedAt: at,
		Capacity: o.Capacity, DeliveryDate: o.DeliveryDate,
		MaterialFileURL: o.MaterialFileURL, DataSheetURL: o.DataSheetURL,
		QuotationURL: o.QuotationURL, Comment: o.Comment,
	}
	p.OUId, p.OUName, p.OUGid = o.OUId, o.OUName, o.OUGid
	p.Visibility = true
	p.CreatedByName, p.CreatedByRole = o.UpdatedByName, o.UpdatedByRole
	return tx.Create(&p).Error
}

// OfferView is an offer as Launch Bidding shows it: the offer, the USN it
// is for, and how it compares — TotalValue is UnitPrice × Qty, BudgetValue
// the CS value of the same lines, PnL CS value minus Total value (positive is a
// saving), and Rank its place among offers for the same USN, cheapest
// first.
type OfferView struct {
	models.BiddingOffer
	Usn         string  `json:"usn"`
	ItemName    string  `json:"itemName"`
	Qty         float64 `json:"qty"`
	Unit        string  `json:"unit"`
	UnitPrice   float64 `json:"unitPrice"`
	TotalValue  float64 `json:"totalValue"`
	BudgetValue float64 `json:"budgetValue"`
	PnL         float64 `json:"pnl"`
	Rank        int     `json:"rank"`
}

// EventOffers is every offer in event eventID, priced and ranked: offers
// for the whole event first, then by USN in the order the lines were
// added, each USN's offers cheapest first.
func EventOffers(db *gorm.DB, eventID uint) ([]OfferView, error) {
	var offers []models.BiddingOffer
	if err := db.Where("bidding_event_id = ?", eventID).Order("id ASC").Find(&offers).Error; err != nil {
		return nil, err
	}
	byEvent, err := EventLines(db, []uint{eventID})
	if err != nil {
		return nil, err
	}
	return PriceOffers(offers, byEvent[eventID]), nil
}

// PriceOffers prices and ranks offers against lines, as EventOffers does for an
// event: the same for the offers a group holds before it is sent out to bid.
func PriceOffers(offers []models.BiddingOffer, lines []EventLine) []OfferView {
	lineAt := map[uint]int{}
	var allQty, allBudget float64
	for i, l := range lines {
		lineAt[l.ItemID] = i
		allQty += l.Qty
		allBudget += l.TotalValue
	}

	out := make([]OfferView, len(offers))
	order := make([]int, len(offers)) // the offer's USN position; -1 = whole event
	for i, o := range offers {
		v := OfferView{BiddingOffer: o, UnitPrice: o.UnitPrice()}
		order[i] = -1
		if o.ItemID == nil {
			v.Qty, v.BudgetValue = allQty, allBudget
		} else if at, ok := lineAt[*o.ItemID]; ok {
			l := lines[at]
			order[i] = at
			v.Usn, v.ItemName, v.Unit = l.Usn, l.ItemName, l.Unit
			v.Qty, v.BudgetValue = l.Qty, l.TotalValue
		} else {
			order[i] = len(lines) // its USN left the event; last
		}
		v.TotalValue = v.UnitPrice * v.Qty
		v.PnL = v.BudgetValue - v.TotalValue
		out[i] = v
	}

	idx := make([]int, len(out))
	for i := range idx {
		idx[i] = i
	}
	sort.SliceStable(idx, func(a, b int) bool {
		x, y := idx[a], idx[b]
		if order[x] != order[y] {
			return order[x] < order[y]
		}
		return out[x].UnitPrice < out[y].UnitPrice
	})
	sorted := make([]OfferView, len(out))
	for i, j := range idx {
		sorted[i] = out[j]
	}
	for i := range sorted {
		if i > 0 && order[idx[i]] == order[idx[i-1]] {
			sorted[i].Rank = sorted[i-1].Rank + 1
		} else {
			sorted[i].Rank = 1
		}
	}
	return sorted
}

// OfferCounts is how many offers each of eventIDs has.
func OfferCounts(db *gorm.DB, eventIDs []uint) (map[uint]int, error) {
	out := map[uint]int{}
	if len(eventIDs) == 0 {
		return out, nil
	}
	var rows []struct {
		BiddingEventID uint
		N              int
	}
	if err := db.Model(&models.BiddingOffer{}).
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

// CheckOffer is whether offer o may be saved in event e: its USN (if any)
// is one of the event's lines, and its supplier has no other offer for the
// same USN. o.ID is skipped, so an edit doesn't clash with itself.
func CheckOffer(tx *gorm.DB, e *models.BiddingEvent, o *models.BiddingOffer) error {
	if o.ItemID != nil {
		var n int64
		if err := tx.Model(&models.BiddingEventItem{}).
			Where("bidding_event_id = ? AND item_id = ?", e.ID, *o.ItemID).Count(&n).Error; err != nil {
			return err
		}
		if n == 0 {
			return ErrOfferNotLine
		}
	}
	q := tx.Model(&models.BiddingOffer{}).
		Where("bidding_event_id = ? AND supplier_id = ? AND id <> ?", e.ID, o.SupplierID, o.ID)
	if o.ItemID == nil {
		q = q.Where("item_id IS NULL")
	} else {
		q = q.Where("item_id = ?", *o.ItemID)
	}
	var n int64
	if err := q.Count(&n).Error; err != nil {
		return err
	}
	if n > 0 {
		return ErrOfferDuplicate
	}
	return nil
}
