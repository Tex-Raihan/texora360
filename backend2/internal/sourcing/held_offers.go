package sourcing

import (
	"errors"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// held_offers.go keeps a USN's suppliers when its bid is cancelled. The offers
// stay on the cancelled event; while the USN is back in the pool they are its
// "held" offers: Launch Bidding shows them, and the next bid made with the USN
// takes them over. They go only when someone deletes them.

// ErrHeldOffer: the offer is not one left behind by a cancelled bid.
var ErrHeldOffer = errors.New("this supplier offer is not held for a cancelled bid")

// heldOffers is the offers left on cancelled events for itemIDs, oldest first.
func heldOffers(db *gorm.DB, itemIDs []uint) ([]models.BiddingOffer, error) {
	itemIDs = distinct(itemIDs)
	if len(itemIDs) == 0 {
		return nil, nil
	}
	var rows []models.BiddingOffer
	err := db.
		Where("item_id IN ?", itemIDs).
		Where("bidding_event_id IN (?)",
			db.Model(&models.BiddingEvent{}).Select("id").Where("status = ?", models.BiddingStatusCancelled)).
		Order("id ASC").Find(&rows).Error
	if err != nil {
		return nil, err
	}
	return newestPerSupplierItem(rows), nil
}

// newestPerSupplierItem keeps one offer per supplier and USN — the newest —
// since a USN can be bid and cancelled more than once.
func newestPerSupplierItem(rows []models.BiddingOffer) []models.BiddingOffer {
	type key struct{ supplier, item uint }
	at := map[key]int{}
	var out []models.BiddingOffer
	for _, o := range rows {
		var item uint
		if o.ItemID != nil {
			item = *o.ItemID
		}
		k := key{o.SupplierID, item}
		if i, ok := at[k]; ok {
			out[i] = o
			continue
		}
		at[k] = len(out)
		out = append(out, o)
	}
	return out
}

// HeldOffers is the suppliers held for the pool lines itemIDs, priced and
// ranked against those lines.
func HeldOffers(db *gorm.DB, itemIDs []uint) ([]OfferView, error) {
	offers, err := heldOffers(db, itemIDs)
	if err != nil || len(offers) == 0 {
		return nil, err
	}
	var lines []EventLine
	for _, id := range distinct(itemIDs) {
		line, err := PoolLine(db, id)
		if err != nil {
			return nil, err
		}
		if line != nil {
			lines = append(lines, EventLine{Line: *line})
		}
	}
	// Only the lines that are in the pool show their suppliers: one that
	// already went to another bid keeps them with that bid.
	inPool := map[uint]bool{}
	for _, l := range lines {
		inPool[l.ItemID] = true
	}
	shown := offers[:0:0]
	for _, o := range offers {
		if o.ItemID != nil && inPool[*o.ItemID] {
			shown = append(shown, o)
		}
	}
	return PriceOffers(shown, lines), nil
}

// AdoptHeldOffers moves the suppliers held for the lines of event e onto it:
// each becomes an offer of e (its supplier invited, its price on record) and
// the held copy is deleted. Called when an event reserves its lines.
func AdoptHeldOffers(tx *gorm.DB, e *models.BiddingEvent, stamp func(*models.BaseModel), byName, byRole string, at time.Time) error {
	var rows []models.BiddingEventItem
	if err := tx.Where("bidding_event_id = ?", e.ID).Find(&rows).Error; err != nil {
		return err
	}
	itemIDs := make([]uint, 0, len(rows))
	for _, r := range rows {
		itemIDs = append(itemIDs, r.ItemID)
	}
	held, err := heldOffers(tx, itemIDs)
	if err != nil || len(held) == 0 {
		return err
	}
	for i := range held {
		old := held[i]
		o := old
		o.BaseModel = models.BaseModel{}
		o.BiddingEventID = e.ID
		stamp(&o.BaseModel)
		if err := tx.Create(&o).Error; err != nil {
			return err
		}
		if _, err := EnsureInvite(tx, e, o.SupplierID, o.SupplierName, models.BiddingInviteSourceOffer, byName, byRole); err != nil {
			return err
		}
		if err := RecordOfferPrice(tx, &o, at); err != nil {
			return err
		}
		if err := dropOffer(tx, old.ID); err != nil {
			return err
		}
	}
	// Every older copy of the same supplier and USN goes with it.
	return dropHeldCopies(tx, itemIDs, held)
}

// dropHeldCopies deletes the older cancelled-bid offers that the adopted ones
// replaced (same supplier and USN).
func dropHeldCopies(tx *gorm.DB, itemIDs []uint, adopted []models.BiddingOffer) error {
	for _, a := range adopted {
		if a.ItemID == nil {
			continue
		}
		var ids []uint
		if err := tx.Model(&models.BiddingOffer{}).
			Where("supplier_id = ? AND item_id = ?", a.SupplierID, *a.ItemID).
			Where("bidding_event_id IN (?)",
				tx.Model(&models.BiddingEvent{}).Select("id").Where("status = ?", models.BiddingStatusCancelled)).
			Pluck("id", &ids).Error; err != nil {
			return err
		}
		for _, id := range ids {
			if err := dropOffer(tx, id); err != nil {
				return err
			}
		}
	}
	return nil
}

// DropHeldOffer deletes one held offer — the supplier is removed from the USN
// for good. It must be an offer of a cancelled event.
func DropHeldOffer(tx *gorm.DB, offerID uint) error {
	var o models.BiddingOffer
	if err := tx.First(&o, offerID).Error; err != nil {
		return err
	}
	var n int64
	if err := tx.Model(&models.BiddingEvent{}).
		Where("id = ? AND status = ?", o.BiddingEventID, models.BiddingStatusCancelled).
		Count(&n).Error; err != nil {
		return err
	}
	if n == 0 {
		return ErrHeldOffer
	}
	// The same supplier's older copies for that USN go too, or they would
	// show up again in its place.
	if o.ItemID != nil {
		return dropHeldCopies(tx, []uint{*o.ItemID}, []models.BiddingOffer{o})
	}
	return dropOffer(tx, o.ID)
}

// dropOffer deletes an offer with its price history.
func dropOffer(tx *gorm.DB, id uint) error {
	if err := tx.Where("offer_id = ?", id).Delete(&models.BiddingOfferPrice{}).Error; err != nil {
		return err
	}
	return tx.Where("id = ?", id).Delete(&models.BiddingOffer{}).Error
}
