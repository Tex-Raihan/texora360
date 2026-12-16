package sourcing

import (
	"errors"
	"fmt"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// bidding.go is Launch Bidding's side of the pool: a bidding event
// (models.BiddingEvent) reserves USN lines — whole open groups, or single
// pool lines — from the moment it is saved, a draft included. Reserved
// lines leave the pool and their groups lock (status bidding); cancelling
// or deleting the event releases them again.

var (
	// ErrNotInPool: a picked line is not in the pool (its sheet is not
	// CEO-approved, or it is in a group or another event already).
	ErrNotInPool = errors.New("a picked USN is not in the USN Pool: it is in a group or another bidding event already, or its cost sheet is not CEO-approved")
	// ErrGroupNotOpen: a picked group is out to bid already.
	ErrGroupNotOpen = errors.New("a picked group is out to bid already")
	// ErrLastLine: removing the line would leave the event empty.
	ErrLastLine = errors.New("this is the event's last USN; delete or cancel the event instead")
)

// Reserve puts the lines of groupIDs and the pool lines itemIDs in event
// eventID, inside the caller's transaction, locking the groups. stamp fills
// each new row's ownership and audit names. Another event reserving the
// same line at once fails on the one-event-per-line index
// (gorm.ErrDuplicatedKey).
func Reserve(tx *gorm.DB, eventID uint, itemIDs, groupIDs []uint, stamp func(*models.BaseModel)) error {
	add := func(itemID uint, groupID *uint) error {
		row := models.BiddingEventItem{BiddingEventID: eventID, ItemID: itemID, ItemGroupID: groupID}
		stamp(&row.BaseModel)
		return tx.Create(&row).Error
	}
	for _, gid := range distinct(groupIDs) {
		var group models.ItemGroup
		if err := tx.First(&group, gid).Error; err != nil {
			return err
		}
		if group.Status != models.ItemGroupStatusOpen {
			return ErrGroupNotOpen
		}
		if err := tx.Model(&group).UpdateColumn("status", models.ItemGroupStatusBidding).Error; err != nil {
			return err
		}
		var members []models.ItemGroupMember
		if err := tx.Where("item_group_id = ?", gid).Order("id ASC").Find(&members).Error; err != nil {
			return err
		}
		for _, m := range members {
			if err := add(m.ItemID, &group.ID); err != nil {
				return err
			}
		}
	}
	for _, id := range distinct(itemIDs) {
		line, err := PoolLine(tx, id)
		if err != nil {
			return err
		}
		if line == nil {
			return ErrNotInPool
		}
		if err := add(id, nil); err != nil {
			return err
		}
	}
	return nil
}

// UpdateEventItemSourcingStatus moves only the sourcing status of every item
// held by eventID. Item.Status belongs to independent workflows (for example
// a UNS query), so bidding must never overwrite it. However, if Status shows
// an outdated verification or query status and the sourcing has moved to a
// later stage, Status is updated to match and verification is cleared.
func UpdateEventItemSourcingStatus(tx *gorm.DB, eventID uint, status string) error {
	// First, update sourcing_status for all items in the event
	if err := tx.Model(&models.Item{}).
		Where("id IN (?)", tx.Model(&models.BiddingEventItem{}).
			Select("item_id").Where("bidding_event_id = ?", eventID)).
		UpdateColumn("sourcing_status", status).Error; err != nil {
		return err
	}

	// Then, for items where Status is an outdated verification/query status,
	// update it to reflect the current sourcing stage
	return updateOutdatedItemStatuses(tx, eventID, status)
}

// updateOutdatedItemStatuses checks if any items in the event have outdated
// Status values (from verification or query workflows) and updates them to
// match the current sourcing stage. It also clears verification status when
// moving to a later stage.
func updateOutdatedItemStatuses(tx *gorm.DB, eventID uint, currentSourcingStatus string) error {
	// Status codes that are outdated/early in the workflow
	outdatedStatuses := []string{
		models.ItemStatusForVerification, // 6410_uns_verify_requested
		models.ItemStatusUnsQuery,        // 700_uns_query
		models.ItemStatusPending,         // when previously verified
	}

	var items []models.Item
	if err := tx.Where("id IN (?) AND status IN (?)",
		tx.Model(&models.BiddingEventItem{}).
			Select("item_id").Where("bidding_event_id = ?", eventID),
		outdatedStatuses).
		Find(&items).Error; err != nil {
		return err
	}

	now := time.Now()
	for _, item := range items {
		// Check if this is a later sourcing stage that supersedes the old status
		if shouldUpdateItemStatus(item.Status, currentSourcingStatus) {
			updates := map[string]any{
				"status":     currentSourcingStatus,
				"updated_at": now,
			}

			// Clear verification status if it was set
			if item.VerifyStatus != "" {
				updates["verify_status"] = ""
				updates["verify_requested_at"] = nil
				updates["verify_requested_by"] = ""
				updates["verify_prev_status"] = ""
			}

			// This workflow-owned partial update must skip Item.BeforeUpdate:
			// the model above is only a query target, not a loaded item for
			// full-field validation. updated_at is explicitly supplied above.
			if err := tx.Model(&models.Item{}).Where("id = ?", item.ID).
				UpdateColumns(updates).Error; err != nil {
				return err
			}
		}
	}

	return nil
}

// shouldUpdateItemStatus checks if newStatus represents a later stage than oldStatus
// in the sourcing workflow, so an outdated status should be updated.
func shouldUpdateItemStatus(oldStatus, newStatus string) bool {
	// Mapping of statuses to their workflow stage order (higher = later)
	statusOrder := map[string]int{
		models.ItemStatusForVerification:     1,  // "for verification"
		models.ItemStatusUnsQuery:            1,  // "700_uns_query"
		models.ItemStatusPending:             2,  // "pending"
		models.BiddingStatusDraft:            3,  // "6200_bid_draft"
		models.BiddingStatusScheduled:        4,  // "6210_bid_scheduled"
		models.BiddingStatusLive:             5,  // "6220_bid_live"
		models.BiddingStatusClosed:           6,  // "6230_bid_closed"
		models.BiddingStatusCancelled:        7,  // "6240_bid_cancelled"
		models.BidQuotationStatusNone:        8,  // "6300_bq_bid_completed"
		models.BidQuotationStatusDraft:       9,  // "6310_bq_draft"
		models.BidQuotationStatusSentBack:    10, // "6315_bq_sent_back"
		models.BidQuotationStatusAuditReview: 11, // "6320_bq_audit_review"
		models.BidQuotationStatusCeoReview:   12, // "6330_bq_ceo_review"
		models.BidQuotationStatusApproved:    13, // "6340_bq_approved"
	}

	oldOrder := statusOrder[oldStatus]
	newOrder := statusOrder[newStatus]

	return oldOrder > 0 && newOrder > 0 && newOrder > oldOrder
}

// ClearItemSourcingStatus removes a bid stage when one line is released from
// an event. Its other workflow status remains untouched.
func ClearItemSourcingStatus(tx *gorm.DB, itemID uint) error {
	return tx.Model(&models.Item{}).Where("id = ?", itemID).
		UpdateColumn("sourcing_status", "").Error
}

// Release takes every line out of event eventID: pool lines go back to the
// pool, and each locked group opens again. When another open group with the
// same key was started meanwhile, the released group's lines join that one
// instead (one open group per key) and the released group is removed.
func Release(tx *gorm.DB, eventID uint) error {
	var rows []models.BiddingEventItem
	if err := tx.Where("bidding_event_id = ?", eventID).Find(&rows).Error; err != nil {
		return err
	}
	if len(rows) == 0 {
		return nil
	}
	if err := tx.Where("bidding_event_id = ?", eventID).Delete(&models.BiddingEventItem{}).Error; err != nil {
		return err
	}
	var groupIDs []uint
	for _, r := range rows {
		if r.ItemGroupID != nil {
			groupIDs = append(groupIDs, *r.ItemGroupID)
		}
	}
	survivor := map[uint]uint{}
	for _, gid := range distinct(groupIDs) {
		sid, err := reopenGroup(tx, gid)
		if err != nil {
			return err
		}
		survivor[gid] = sid
	}
	// The suppliers added to a group before it went to bid are the event's
	// offers now; hand them back so the reopened group still has them.
	return ReturnOffersToGroups(tx, eventID, rows, survivor)
}

// reopenGroup opens a released group again and answers the id of the group its
// lines are in now: its own, or the open one it was merged into. 0 when the
// group no longer exists.
func reopenGroup(tx *gorm.DB, groupID uint) (uint, error) {
	var group models.ItemGroup
	err := tx.First(&group, groupID).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return 0, nil // emptied and removed while out to bid
	}
	if err != nil {
		return 0, err
	}
	if group.Status == models.ItemGroupStatusOpen {
		return group.ID, nil
	}
	// The open group with the same whole key (rule.go): kind, buyer and
	// suppliers too, not only the item.
	open, err := FindOpenGroup(tx, GroupKeyOf(group), group.ID)
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return group.ID, tx.Model(&group).UpdateColumn("status", models.ItemGroupStatusOpen).Error
	}
	if err != nil {
		return 0, err
	}
	if err := tx.Model(&models.ItemGroupMember{}).Where("item_group_id = ?", group.ID).
		UpdateColumn("item_group_id", open.ID).Error; err != nil {
		return 0, err
	}
	return open.ID, tx.Delete(&group).Error
}

// RemoveLine takes line itemID out of event eventID and puts it back in the
// pool — out of its group too, as Item's Groups' remove does, removing a
// group it leaves empty — and drops the supplier offers made for it. The
// event's last line can't be removed (ErrLastLine).
func RemoveLine(tx *gorm.DB, eventID, itemID uint) error {
	var row models.BiddingEventItem
	if err := tx.Where("bidding_event_id = ? AND item_id = ?", eventID, itemID).First(&row).Error; err != nil {
		return err
	}
	var left int64
	if err := tx.Model(&models.BiddingEventItem{}).Where("bidding_event_id = ?", eventID).Count(&left).Error; err != nil {
		return err
	}
	if left <= 1 {
		return ErrLastLine
	}
	if err := tx.Delete(&row).Error; err != nil {
		return err
	}
	if err := ClearItemSourcingStatus(tx, itemID); err != nil {
		return err
	}
	if err := tx.Where("bidding_event_id = ? AND item_id = ?", eventID, itemID).Delete(&models.BiddingOffer{}).Error; err != nil {
		return err
	}
	if row.ItemGroupID == nil {
		return nil
	}
	gid := *row.ItemGroupID
	if err := tx.Where("item_group_id = ? AND item_id = ?", gid, itemID).Delete(&models.ItemGroupMember{}).Error; err != nil {
		return err
	}
	var members int64
	if err := tx.Model(&models.ItemGroupMember{}).Where("item_group_id = ?", gid).Count(&members).Error; err != nil {
		return err
	}
	if members == 0 {
		return tx.Delete(&models.ItemGroup{}, gid).Error
	}
	return nil
}

// EventLine is a line in a bidding event, with the group it went out with
// (none for a line launched straight from the pool).
type EventLine struct {
	Line
	ItemGroupID *uint  `json:"itemGroupId"`
	GroupCode   string `json:"groupCode"`
}

// EventLines is every line in each of eventIDs, keyed by event, in the
// order they were added.
func EventLines(db *gorm.DB, eventIDs []uint) (map[uint][]EventLine, error) {
	out := map[uint][]EventLine{}
	if len(eventIDs) == 0 {
		return out, nil
	}
	var rows []lineRow
	if err := lines(db).
		Joins("JOIN bidding_event_items AS b ON b.item_id = i.id AND b.deleted_at IS NULL").
		Joins("LEFT JOIN item_groups AS g ON g.id = b.item_group_id").
		Where("b.bidding_event_id IN ?", eventIDs).
		Select(lineColumns + ", COALESCE(b.item_group_id, 0) AS item_group_id, b.bidding_event_id AS bidding_event_id, COALESCE(g.code, '') AS group_code").
		Order("b.id ASC").Scan(&rows).Error; err != nil {
		return nil, err
	}
	for _, r := range rows {
		l := EventLine{Line: r.line(), GroupCode: r.GroupCode}
		if r.ItemGroupID != 0 {
			gid := r.ItemGroupID
			l.ItemGroupID = &gid
		}
		out[r.BiddingEventID] = append(out[r.BiddingEventID], l)
	}
	var all []*Line
	for id := range out {
		for i := range out[id] {
			all = append(all, &out[id][i].Line)
		}
	}
	if err := attachBuyerRequirements(db, all); err != nil {
		return nil, err
	}
	return out, nil
}

// Advance moves bidding events along their dates as of now: a scheduled
// event whose start has come goes live (and invites its matching suppliers,
// InviteMatching), and a live event whose end has passed closes — unless it
// is paused, which holds it open until it is resumed. It answers the events
// it changed.
func Advance(db *gorm.DB, now time.Time) ([]models.BiddingEvent, error) {
	var changed []models.BiddingEvent
	step := func(from, to string, column string) error {
		var due []models.BiddingEvent
		q := db.Where("status = ? AND "+column+" <= ?", from, now)
		if from == models.BiddingStatusLive {
			q = q.Where("paused_at IS NULL")
		}
		if err := q.Find(&due).Error; err != nil {
			return err
		}
		for _, e := range due {
			updates := map[string]any{"status": to, "version": gorm.Expr("version + 1")}
			if to == models.BiddingStatusLive {
				updates["launched_at"] = now
			}
			res := db.Model(&models.BiddingEvent{}).Where("id = ? AND status = ?", e.ID, from).UpdateColumns(updates)
			if res.Error != nil {
				return res.Error
			}
			if res.RowsAffected == 0 {
				continue // moved by someone else meanwhile
			}
			if err := db.First(&e, e.ID).Error; err != nil {
				return err
			}
			if err := UpdateEventItemSourcingStatus(db, e.ID, to); err != nil {
				return err
			}
			// The server's own step in the log: a scheduled start now, a
			// close at the deadline that was reached.
			at := now
			if to == models.BiddingStatusClosed && e.EndAt != nil {
				at = *e.EndAt
			}
			if err := RecordBidLog(db, e.ID, BidStep{Status: from}, BidStepOf(&e), at, models.BidLogSystemName, ""); err != nil {
				return err
			}
			if to == models.BiddingStatusLive {
				if err := SnapshotBidDocuments(db, &e, now); err != nil {
					return err
				}
				if err := SnapshotDeliveryDate(db, &e); err != nil {
					return err
				}
				if _, err := InviteMatching(db, &e); err != nil {
					return err
				}
			}
			changed = append(changed, e)
		}
		return nil
	}
	if err := step(models.BiddingStatusScheduled, models.BiddingStatusLive, "start_at"); err != nil {
		return changed, err
	}
	if err := step(models.BiddingStatusLive, models.BiddingStatusClosed, "end_at"); err != nil {
		return changed, err
	}
	return changed, nil
}

// distinct is ids without repeats or zeros, in their first order.
func distinct(ids []uint) []uint {
	seen := map[uint]bool{}
	out := make([]uint, 0, len(ids))
	for _, id := range ids {
		if id != 0 && !seen[id] {
			seen[id] = true
			out = append(out, id)
		}
	}
	return out
}

// eventSearchLineSQL is the lines of the event bidding_events.id, with
// their item, cost sheet, order book and group, narrowed to the ones that
// match the search text (one placeholder per column).
const eventSearchLineSQL = `SELECT 1 FROM bidding_event_items AS b
	JOIN items AS i ON i.id = b.item_id AND i.deleted_at IS NULL
	JOIN cost_sheets AS cs ON cs.id = i.cost_sheet_id AND cs.deleted_at IS NULL
	LEFT JOIN orderbook AS ob ON ob.id = cs.order_book_id
	LEFT JOIN item_groups AS g ON g.id = b.item_group_id AND g.deleted_at IS NULL
	WHERE b.bidding_event_id = bidding_events.id AND b.deleted_at IS NULL
	AND (LOWER(i.usn) LIKE ? OR LOWER(i.item_name) LIKE ? OR LOWER(i.description) LIKE ?
		OR LOWER(i.category) LIKE ? OR LOWER(cs.order_no) LIKE ? OR LOWER(cs.buyer) LIKE ?
		OR LOWER(COALESCE(cs.style, '')) LIKE ? OR LOWER(COALESCE(ob.factory, '')) LIKE ?
		OR LOWER(COALESCE(g.code, '')) LIKE ? OR LOWER(COALESCE(g.item_name, '')) LIKE ?
		OR LOWER(COALESCE(g.supplier_name, '')) LIKE ? OR ` + lineSourceSQL + `)`

// EventFactory narrows a query over bidding events to those holding a line
// of factory (its cost sheet's order book factory, as the USN Pool's
// Factory filter matches it). eventCol is the event id column of q, e.g.
// "bidding_events.id" or "e.id". An empty factory leaves q as it is.
func EventFactory(q *gorm.DB, eventCol, factory string) *gorm.DB {
	factory = strings.TrimSpace(factory)
	if factory == "" {
		return q
	}
	return q.Where(`EXISTS (SELECT 1 FROM bidding_event_items AS fb
		JOIN items AS fi ON fi.id = fb.item_id AND fi.deleted_at IS NULL
		JOIN cost_sheets AS fcs ON fcs.id = fi.cost_sheet_id AND fcs.deleted_at IS NULL
		JOIN orderbook AS fob ON fob.id = fcs.order_book_id
		WHERE fb.bidding_event_id = `+eventCol+` AND fb.deleted_at IS NULL AND fob.factory = ?)`, factory)
}

// EventSearch narrows a query over bidding_events to the events whose own
// code, status or launcher matches search, or that hold a group or a line
// that does: the bid's group codes and nominated suppliers, and its USNs'
// item name, description, category, CS number, buyer, style, factory,
// source and nominated supplier (its Source Type). Case is ignored. The
// figures a bid list shows (invited, responded, duration, dates) are not
// matched — they are counted or formatted on the way out, not stored as
// the text the page shows.
func EventSearch(q *gorm.DB, search string) *gorm.DB {
	search = strings.ToLower(strings.TrimSpace(search))
	if search == "" {
		return q
	}
	p := "%" + search + "%"
	return q.Where(`(LOWER(bidding_events.code) LIKE ?
		OR LOWER(COALESCE(bidding_events.created_by_name, '')) LIKE ?
		OR LOWER(bidding_events.status) LIKE ?
		OR EXISTS (`+eventSearchLineSQL+`))`,
		p, p, p, // the event's code, launcher, status
		p, p, p, p, p, p, p, p, p, p, p, p, p, p) // its lines (eventSearchLineSQL)
}

// LinesItemLabel is the lines' common item name, or "N items" when they
// differ — the Item Name a bid list shows for the whole bid. It is the
// rule describeLines uses for a quotation row, so both lists agree.
func LinesItemLabel(lines []EventLine) string {
	names := distinctList{}
	for _, l := range lines {
		names.add(l.ItemName)
	}
	switch {
	case len(names) == 1:
		return names[0]
	case len(names) > 1:
		return fmt.Sprintf("%d items", len(names))
	}
	return ""
}

// LinesSourceLabel is "Nominated", "Non-Nominated" or "Mixed" for the
// lines, the same values a quotation row's Source carries.
func LinesSourceLabel(lines []EventLine) string {
	nominated, other := false, false
	for _, l := range lines {
		if l.Nominated {
			nominated = true
		} else {
			other = true
		}
	}
	switch {
	case nominated && other:
		return "Mixed"
	case nominated:
		return "Nominated"
	case other:
		return "Non-Nominated"
	}
	return ""
}

// LinesGroupLabel names what the bid is for: its one group's code or its
// one USN, or how many of them when it has several.
func LinesGroupLabel(lines []EventLine) string {
	if len(lines) == 0 {
		return ""
	}
	groups := distinctList{}
	for _, l := range lines {
		groups.add(l.GroupCode)
	}
	if len(groups) == 1 {
		return groups[0]
	}
	if len(groups) > 1 {
		return fmt.Sprintf("%d Groups", len(groups))
	}
	if len(lines) == 1 {
		return lines[0].Usn
	}
	return fmt.Sprintf("%d USNs", len(lines))
}
