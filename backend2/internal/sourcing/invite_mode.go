package sourcing

import (
	"errors"
	"sort"

	"gorm.io/gorm"

	"backend2/models"
)

// invite_mode.go: who a bid goes out to follows its lines' nominations
// (nomination.go):
//
//   - every line verified (the buyer profile nominates the supplier):
//     InviteModeNominatedOnly — only the buyer profile's suppliers are
//     invited, by the system;
//   - any line non-verified (nominated on the cost sheet only):
//     InviteModePick — nobody is invited by the system; Sourcing ticks the
//     suggested suppliers to invite, and the bid can't go out until at
//     least one is invited (CheckInvitees);
//   - otherwise InviteModeMatching — every supplier dealing in the lines'
//     categories, as before.
//
// Source's Add Supplier stays open to every supplier in each mode.
const (
	InviteModeMatching      = "matching"
	InviteModeNominatedOnly = "nominated_only"
	InviteModePick          = "pick"
)

// ErrNoInvitees: a bid of non-verified nominated lines with nobody invited.
var ErrNoInvitees = errors.New("tick at least one suggested supplier: this bid's USNs are nominated but not verified, so nobody is invited automatically")

// classifiedLines is the lines itemIDs, classified (attachNominations).
func classifiedLines(db *gorm.DB, itemIDs []uint) ([]Line, error) {
	if len(itemIDs) == 0 {
		return nil, nil
	}
	var rows []lineRow
	if err := lines(db).Where("i.id IN ?", itemIDs).
		Select(lineColumns).Scan(&rows).Error; err != nil {
		return nil, err
	}
	out := toLines(rows)
	if err := attachNominationsTo(db, out); err != nil {
		return nil, err
	}
	return out, nil
}

// inviteModeOf is the invite mode of lines, and for InviteModeNominatedOnly
// the buyer profile's suppliers for them (sorted).
func inviteModeOf(lines []Line) (string, []uint) {
	if len(lines) == 0 {
		return InviteModeMatching, nil
	}
	ids := map[uint]bool{}
	for _, l := range lines {
		switch l.NominationKind {
		case NominationNonVerified:
			return InviteModePick, nil
		case NominationVerified:
			for _, id := range l.NominatedSupplierIDs {
				ids[id] = true
			}
		default:
			// A non-nominated line among verified ones: its category's
			// suppliers are invited as before.
			return InviteModeMatching, nil
		}
	}
	out := make([]uint, 0, len(ids))
	for id := range ids {
		out = append(out, id)
	}
	sort.Slice(out, func(i, j int) bool { return out[i] < out[j] })
	return InviteModeNominatedOnly, out
}

// InviteModeForItems is the invite mode of the lines itemIDs, and for
// InviteModeNominatedOnly the buyer profile's suppliers for them.
func InviteModeForItems(db *gorm.DB, itemIDs []uint) (string, []uint, error) {
	ls, err := classifiedLines(db, itemIDs)
	if err != nil {
		return "", nil, err
	}
	mode, ids := inviteModeOf(ls)
	return mode, ids, nil
}

// groupItemIDs is the USNs in group groupID.
func groupItemIDs(db *gorm.DB, groupID uint) ([]uint, error) {
	var ids []uint
	err := db.Table("item_group_members").
		Where("item_group_id = ? AND deleted_at IS NULL", groupID).
		Order("item_id ASC").Pluck("item_id", &ids).Error
	return ids, err
}

// EventInviteMode is event eventID's invite mode (and buyer profile
// suppliers, for InviteModeNominatedOnly).
func EventInviteMode(db *gorm.DB, eventID uint) (string, []uint, error) {
	ids, err := eventItemIDs(db, eventID)
	if err != nil {
		return "", nil, err
	}
	return InviteModeForItems(db, ids)
}

// activeSupplierRefs is the active suppliers among ids, by id.
func activeSupplierRefs(db *gorm.DB, ids []uint) ([]supplierRef, error) {
	if len(ids) == 0 {
		return nil, nil
	}
	var out []supplierRef
	err := activeSuppliers(db, "").Where("id IN ?", ids).
		Select("id AS supplier_id", "supplier_name").Order("id ASC").Scan(&out).Error
	return out, err
}

// CheckInvitees answers ErrNoInvitees when event eventID is a bid of
// non-verified lines (InviteModePick) that nobody is invited to: it can't
// go out (be launched or scheduled) yet.
func CheckInvitees(db *gorm.DB, eventID uint) error {
	mode, _, err := EventInviteMode(db, eventID)
	if err != nil || mode != InviteModePick {
		return err
	}
	var n int64
	if err := db.Model(&models.BiddingInvite{}).Where("bidding_event_id = ?", eventID).Count(&n).Error; err != nil {
		return err
	}
	if n == 0 {
		return ErrNoInvitees
	}
	return nil
}
