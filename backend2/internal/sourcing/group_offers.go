package sourcing

import (
	"errors"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// group_offers.go is the supplier side of an Item's Groups group before it is
// bid: offers saved against the group (models.GroupOffer), priced like an
// event's, and moved onto the event when the group is saved as a draft,
// scheduled or launched.

// ErrGroupOfferItem: an offer names a USN that is not in the group.
var ErrGroupOfferItem = errors.New("the offer's USN is not in this group")

// GroupOffers is every offer held for each of groupIDs, priced and ranked
// against that group's lines, keyed by group.
func GroupOffers(db *gorm.DB, groupIDs []uint) (map[uint][]OfferView, error) {
	out := map[uint][]OfferView{}
	if len(groupIDs) == 0 {
		return out, nil
	}
	var rows []models.GroupOffer
	if err := db.Where("item_group_id IN ?", groupIDs).Order("id ASC").Find(&rows).Error; err != nil {
		return nil, err
	}
	byGroup := map[uint][]models.BiddingOffer{}
	for i := range rows {
		byGroup[rows[i].ItemGroupID] = append(byGroup[rows[i].ItemGroupID], rows[i].AsOffer())
	}
	lines, err := GroupLines(db, groupIDs)
	if err != nil {
		return nil, err
	}
	for gid, offers := range byGroup {
		eventLines := make([]EventLine, 0, len(lines[gid]))
		for _, l := range lines[gid] {
			id := gid
			eventLines = append(eventLines, EventLine{Line: l, ItemGroupID: &id})
		}
		out[gid] = PriceOffers(offers, eventLines)
	}
	return out, nil
}

// CheckGroupOffer is whether offer o may be saved for group groupID: its USN
// (if any) is one of the group's lines, and its supplier has no other offer
// for the same USN. o.ID is skipped, so an edit does not clash with itself.
func CheckGroupOffer(tx *gorm.DB, groupID uint, o *models.GroupOffer) error {
	if o.ItemID != nil {
		var n int64
		if err := tx.Model(&models.ItemGroupMember{}).
			Where("item_group_id = ? AND item_id = ?", groupID, *o.ItemID).Count(&n).Error; err != nil {
			return err
		}
		if n == 0 {
			return ErrGroupOfferItem
		}
	}
	q := tx.Model(&models.GroupOffer{}).
		Where("item_group_id = ? AND supplier_id = ? AND id <> ?", groupID, o.SupplierID, o.ID)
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

// DropGroupOffers deletes the offers held for group groupID (those for USN
// itemID only when it is not 0), as when that USN leaves the group.
func DropGroupOffers(tx *gorm.DB, groupID, itemID uint) error {
	q := tx.Where("item_group_id = ?", groupID)
	if itemID != 0 {
		q = q.Where("item_id = ?", itemID)
	}
	return q.Delete(&models.GroupOffer{}).Error
}

// ReturnOffersToGroups is MoveGroupOffers the other way round, for an event
// that gives its lines up (cancelled, or a draft deleted): the supplier
// offers it holds for lines that came from a group go back onto that group,
// so the reopened group still has its suppliers. rows are the event's lines
// (read before they were released); survivor says which group each of them
// ended up in once reopened (0: the group is gone). An offer for a whole
// group (no USN) goes back to the event's only group; one for a single pool
// line has no group and stays with the cancelled event (see HeldOffers).
func ReturnOffersToGroups(tx *gorm.DB, eventID uint, rows []models.BiddingEventItem, survivor map[uint]uint) error {
	groupOfItem := map[uint]uint{}
	var groups []uint
	for _, r := range rows {
		if r.ItemGroupID != nil {
			groupOfItem[r.ItemID] = *r.ItemGroupID
			groups = append(groups, *r.ItemGroupID)
		}
	}
	groups = distinct(groups)
	if len(groups) == 0 {
		return nil
	}
	var offers []models.BiddingOffer
	if err := tx.Where("bidding_event_id = ?", eventID).Order("id ASC").Find(&offers).Error; err != nil {
		return err
	}
	var moved []uint
	for _, o := range offers {
		var from uint
		if o.ItemID != nil {
			from = groupOfItem[*o.ItemID]
		} else if len(groups) == 1 {
			from = groups[0]
		}
		gid := survivor[from]
		if from == 0 || gid == 0 {
			continue
		}
		// The group may already hold this supplier for the USN (it was merged
		// into one that does): keep that one.
		q := tx.Model(&models.GroupOffer{}).Where("item_group_id = ? AND supplier_id = ?", gid, o.SupplierID)
		if o.ItemID == nil {
			q = q.Where("item_id IS NULL")
		} else {
			q = q.Where("item_id = ?", *o.ItemID)
		}
		var have int64
		if err := q.Count(&have).Error; err != nil {
			return err
		}
		if have == 0 {
			held := models.GroupOffer{
				BaseModel: models.BaseModel{
					OUId: o.OUId, OUName: o.OUName, OUGid: o.OUGid,
					Visibility:    true,
					CreatedByName: o.CreatedByName, CreatedByRole: o.CreatedByRole,
				},
				ItemGroupID: gid, ItemID: o.ItemID,
				SupplierID: o.SupplierID, SupplierName: o.SupplierName,
				OfferDate: o.OfferDate, OfferPrice: o.OfferPrice, NegotiatedPrice: o.NegotiatedPrice,
				Capacity: o.Capacity, DeliveryDate: o.DeliveryDate,
				MaterialFileURL: o.MaterialFileURL, DataSheetURL: o.DataSheetURL,
				QuotationURL: o.QuotationURL, Comment: o.Comment,
			}
			if err := tx.Create(&held).Error; err != nil {
				return err
			}
		}
		moved = append(moved, o.ID)
	}
	if len(moved) == 0 {
		return nil
	}
	// The group holds them now; the event keeps no second copy.
	for _, id := range moved {
		if err := dropOffer(tx, id); err != nil {
			return err
		}
	}
	return nil
}

// MoveGroupOffers moves the offers held for groupIDs onto event e, which now
// holds those groups' lines: each becomes an offer of the event (its supplier
// invited, its price on record) and the held copy is deleted.
func MoveGroupOffers(tx *gorm.DB, e *models.BiddingEvent, groupIDs []uint, stamp func(*models.BaseModel), byName, byRole string, at time.Time) error {
	groupIDs = distinct(groupIDs)
	if len(groupIDs) == 0 {
		return nil
	}
	var held []models.GroupOffer
	if err := tx.Where("item_group_id IN ?", groupIDs).Order("id ASC").Find(&held).Error; err != nil {
		return err
	}
	if len(held) == 0 {
		return nil
	}
	for i := range held {
		o := held[i].AsOffer()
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
	}
	return tx.Where("item_group_id IN ?", groupIDs).Delete(&models.GroupOffer{}).Error
}
