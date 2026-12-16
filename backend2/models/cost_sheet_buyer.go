package models

import (
	"errors"

	"gorm.io/gorm"
)

// applyBuyer keeps a cost sheet's buyer_id and buyer name in step with the
// buyer master. It runs in BeforeSave, before Validate, so the name is
// filled before "buyer" is checked as required.
//
//   - A sheet that has a buyer_id keeps it: a save that leaves BuyerID out
//     (nil) gets the stored one back, so a sheet can't drop back to a
//     free-text buyer.
//   - A sheet with no buyer_id at all is a legacy free-text sheet and is
//     left as it is.
//   - A standalone sheet (no order) must name a selectable buyer when it is
//     created and whenever its buyer changes (LoadOrderBuyer, 422
//     buyer_not_selectable). Once saved it stays editable after its buyer
//     becomes Inactive, as orders do.
//   - Otherwise only the name is refreshed from the master.
//   - A sheet made from an order takes the order's buyer and name as they
//     are (applyOrderToCostSheet): the order was checked when it was
//     booked.
func (p *CostSheet) applyBuyer(tx *gorm.DB) error {
	var prev *uint
	if p.ID != 0 {
		var row struct{ BuyerID *uint }
		err := tx.Session(&gorm.Session{NewDB: true}).Model(&CostSheet{}).
			Select("buyer_id").Where("id = ?", p.ID).Take(&row).Error
		if err != nil && !errors.Is(err, gorm.ErrRecordNotFound) {
			return err
		}
		prev = row.BuyerID
	}
	if p.BuyerID != nil && *p.BuyerID == 0 {
		p.BuyerID = nil
	}
	if p.BuyerID == nil {
		if prev == nil {
			return nil
		}
		id := *prev
		p.BuyerID = &id
	}
	// An existing sheet moving to another buyer takes its feasibility
	// with it (AfterSave).
	p.buyerMoved = p.ID != 0 && (prev == nil || *prev != *p.BuyerID)
	if p.OrderBookID != nil {
		// applyOrderToCostSheet copies the buyer and its name from the
		// order, and an order's buyer change carries both here
		// (OrderBook.applyBuyer).
		return nil
	}
	if prev == nil || *prev != *p.BuyerID {
		b, err := LoadOrderBuyer(tx, *p.BuyerID)
		if err != nil {
			return err
		}
		p.Buyer = b.BuyerName
		return nil
	}
	// Unchanged: refresh the name. A buyer that has since been deleted
	// keeps the sheet's last name rather than locking the sheet.
	name, err := lookupBuyerName(tx, *p.BuyerID)
	if err != nil {
		if _, ok := AsValidationErrors(err); ok {
			return nil
		}
		return err
	}
	p.Buyer = name
	return nil
}

// AfterSave carries a buyer change to the sheet's feasibility, which
// stores its sheet's buyer (FeasibilityModel.applyBuyer). It writes the
// columns directly: the feasibility's own figures are unchanged.
func (p *CostSheet) AfterSave(tx *gorm.DB) error {
	if !p.buyerMoved {
		return nil
	}
	p.buyerMoved = false
	return tx.Session(&gorm.Session{NewDB: true}).Model(&FeasibilityModel{}).
		Where("cost_sheet_id = ?", p.ID).
		UpdateColumns(map[string]any{"buyer_id": p.BuyerID, "buyer": p.Buyer}).Error
}
