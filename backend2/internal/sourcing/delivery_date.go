package sourcing

import (
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// delivery_date.go is the Delivery Date a bid asks its suppliers for: the
// earliest PCD date in the Order Breakdown (the order's POs) of every cost
// sheet its lines come from, less deliveryLeadDays. It has nothing to do
// with the bid deadline, which only closes the bidding.
//
// It follows the Order Breakdown until the bid goes live, which fixes it on
// the event (BiddingEvent.DeliveryDate) so suppliers, bookings and PIs keep
// the date the bid went out with.

// deliveryLeadDays is how many calendar days before the PCD date materials
// have to be delivered.
const deliveryLeadDays = 7

// computeDeliveryDate is event eventID's Delivery Date (YYYY-MM-DD) from the
// Order Breakdowns as they are now; "" when none of its lines has a PCD date.
// A cost sheet with no PO PCD date gives its own PCD date.
func computeDeliveryDate(db *gorm.DB, eventID uint) (string, error) {
	var rows []struct {
		CostSheetID uint
		SheetPcd    string
		PoPcd       string
	}
	if err := db.Table("bidding_event_items AS b").
		Select("cs.id AS cost_sheet_id, COALESCE(cs.pcddate, '') AS sheet_pcd, COALESCE(po.pcd, '') AS po_pcd").
		Joins("JOIN items AS i ON i.id = b.item_id AND i.deleted_at IS NULL").
		Joins("JOIN cost_sheets AS cs ON cs.id = i.cost_sheet_id AND cs.deleted_at IS NULL").
		Joins("LEFT JOIN po_orderbook AS po ON po.order_book_id = cs.order_book_id AND po.deleted_at IS NULL AND "+models.PoVisibleSQL("po")).
		Where("b.bidding_event_id = ? AND b.deleted_at IS NULL", eventID).
		Scan(&rows).Error; err != nil {
		return "", err
	}

	var earliest time.Time
	keep := func(raw string) bool {
		d, ok := ParsePCD(raw, time.UTC)
		if ok && (earliest.IsZero() || d.Before(earliest)) {
			earliest = d
		}
		return ok
	}
	hasPoPcd := map[uint]bool{}
	for _, r := range rows {
		if keep(r.PoPcd) {
			hasPoPcd[r.CostSheetID] = true
		}
	}
	for _, r := range rows {
		if !hasPoPcd[r.CostSheetID] {
			keep(r.SheetPcd)
		}
	}
	if earliest.IsZero() {
		return "", nil
	}
	return earliest.AddDate(0, 0, -deliveryLeadDays).Format(time.DateOnly), nil
}

// DeliveryDate is event e's Delivery Date (YYYY-MM-DD, "" when unknown): the
// one fixed when it went live, else worked out now.
func DeliveryDate(db *gorm.DB, e *models.BiddingEvent) (string, error) {
	if e.DeliveryDate != "" {
		return e.DeliveryDate, nil
	}
	return computeDeliveryDate(db, e.ID)
}

// SnapshotDeliveryDate fixes event e's Delivery Date as it goes live. Call
// after its lines are reserved. It sets e.DeliveryDate as well, so a later
// Save of e keeps it.
func SnapshotDeliveryDate(tx *gorm.DB, e *models.BiddingEvent) error {
	date, err := computeDeliveryDate(tx, e.ID)
	if err != nil {
		return err
	}
	if err := tx.Model(&models.BiddingEvent{}).Where("id = ?", e.ID).
		UpdateColumn("delivery_date", date).Error; err != nil {
		return err
	}
	e.DeliveryDate = date
	return nil
}
