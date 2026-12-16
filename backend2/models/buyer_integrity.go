package models

import (
	"errors"
	"fmt"
	"strings"

	"gorm.io/gorm"
)

// buyer_integrity.go keeps the records that point at a buyer consistent
// with it (#1856): a buyer still in use can't be deleted, a rename reaches
// the copies of its name, and the credit exposure is worked out from the
// payer's open POs.

// BuyerReference is one kind of record that still points at a buyer.
type BuyerReference struct {
	// Kind: orders, pos, projections, cost_sheets or buyers (another buyer
	// pays or is billed through this one).
	Kind  string `json:"kind"`
	Label string `json:"label"`
	Count int64  `json:"count"`
}

// BuyerReferences lists what still points at buyer id: orders (as buyer,
// payer or bill-to), POs, order projections, cost sheets, and other
// buyers that pay or are billed through it. Deleted rows don't count.
func BuyerReferences(tx *gorm.DB, id uint) ([]BuyerReference, error) {
	db := tx.Session(&gorm.Session{NewDB: true})
	checks := []struct {
		kind, one, many string
		model           any
		where           string
		args            []any
	}{
		{"orders", "order", "orders", &OrderBook{},
			"buyer_id = ? OR payer_buyer_id = ? OR bill_to_buyer_id = ?", []any{id, id, id}},
		{"pos", "PO", "POs", &PoOrderBook{}, "buyer_id = ?", []any{id}},
		{"projections", "order projection", "order projections", &OrderProjection{}, "buyer_id = ?", []any{id}},
		{"cost_sheets", "cost sheet", "cost sheets", &CostSheet{}, "buyer_id = ?", []any{id}},
		{"buyers", "buyer paying or billed through it", "buyers paying or billed through it", &Buyer{},
			"id <> ? AND (payer_buyer_id = ? OR bill_to_buyer_id = ?)", []any{id, id, id}},
	}
	var out []BuyerReference
	for _, c := range checks {
		var n int64
		if err := db.Model(c.model).Where(c.where, c.args...).Count(&n).Error; err != nil {
			return nil, err
		}
		if n == 0 {
			continue
		}
		label := c.many
		if n == 1 {
			label = c.one
		}
		out = append(out, BuyerReference{Kind: c.kind, Label: fmt.Sprintf("%d %s", n, label), Count: n})
	}
	return out, nil
}

// BuyerInUseMessage says why a buyer with refs can't be deleted.
func BuyerInUseMessage(refs []BuyerReference) string {
	parts := make([]string, len(refs))
	for i, r := range refs {
		parts[i] = r.Label
	}
	return "this buyer can't be deleted while " + strings.Join(parts, ", ") +
		" still use it; keep it Inactive instead"
}

// noteRename runs in BeforeUpdate: it marks b as renamed when the name
// being saved differs from the stored one, so AfterUpdate carries it to
// the copies. A partial update without a name, or one with no id, is
// left alone.
func (b *Buyer) noteRename(tx *gorm.DB) error {
	b.renamed = false
	if b.ID == 0 || strings.TrimSpace(b.BuyerName) == "" {
		return nil
	}
	var stored struct{ BuyerName string }
	err := tx.Session(&gorm.Session{NewDB: true}).Model(&Buyer{}).
		Select("buyer_name").Where("id = ?", b.ID).Take(&stored).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil
	}
	if err != nil {
		return err
	}
	b.renamed = stored.BuyerName != b.BuyerName
	return nil
}

// AfterUpdate carries a rename to the copies of the buyer's name, in the
// same transaction as the buyer save.
func (b *Buyer) AfterUpdate(tx *gorm.DB) error {
	if !b.renamed {
		return nil
	}
	b.renamed = false
	return SyncBuyerNameCopies(tx, b.ID, b.BuyerName)
}

// SyncBuyerNameCopies writes name into every record that copies buyer
// id's name: orders, POs, order projections, cost sheets and their
// feasibility. It writes the column only (no hooks, no version bump): the
// copy is derived, and each record's own save refreshes it the same way.
func SyncBuyerNameCopies(tx *gorm.DB, id uint, name string) error {
	db := tx.Session(&gorm.Session{NewDB: true})
	copies := []struct {
		model  any
		column string
	}{
		{&OrderBook{}, "buyer_name"},
		{&PoOrderBook{}, "buyer_name"},
		{&OrderProjection{}, "buyer_name"},
		{&CostSheet{}, "buyer"},
		{&FeasibilityModel{}, "buyer"},
	}
	for _, c := range copies {
		err := db.Model(c.model).
			Where("buyer_id = ? AND "+c.column+" <> ?", id, name).
			UpdateColumn(c.column, name).Error
		if err != nil {
			return err
		}
	}
	return nil
}

// ExposurePoStatuses are the PO statuses that don't count towards a
// payer's exposure: a draft isn't confirmed yet, and a rejected,
// superseded or cancelled PO won't be shipped.
var ExposurePoStatuses = []string{PoStatusDraft, PoStatusRejected, PoStatusSuperseded, PoStatusCancelled}

// openPoValue is the value of a payer's open POs for one order factory
// and currency.
type openPoValue struct {
	Factory  string
	Currency string
	Value    float64
}

// FillCurrentExposures works out CurrentExposure (and Headroom) for each
// of b's exposure rows from the open POs of the orders b pays for: orders
// whose payer is b, or, for an order saved before payers were kept, whose
// buyer is b. A PO counts unless it is a draft, rejected, superseded or
// cancelled (ExposurePoStatuses); its value is PoValue in its order's FOB
// currency.
//
// A row counts the POs in its currency (USD when it names none). A row
// with a factory counts only orders allocated to that factory (its
// master's short or full name, or the row's own text, ignoring case); a
// row without one counts every order.
func FillCurrentExposures(db *gorm.DB, b *Buyer) error {
	if b == nil || b.ID == 0 || len(b.Exposures) == 0 {
		return nil
	}
	var values []openPoValue
	err := db.Session(&gorm.Session{NewDB: true}).Table("po_orderbook AS po").
		Joins("JOIN orderbook ob ON ob.id = po.order_book_id AND ob.deleted_at IS NULL").
		Where("po.deleted_at IS NULL AND COALESCE(ob.payer_buyer_id, ob.buyer_id) = ?", b.ID).
		Where("COALESCE(po.status, '') NOT IN ?", ExposurePoStatuses).
		Select("COALESCE(ob.factory, '') AS factory, COALESCE(ob.fob_currency, '') AS currency, " +
			"SUM(COALESCE(po.po_value, 0)) AS value").
		Group("ob.factory, ob.fob_currency").
		Scan(&values).Error
	if err != nil {
		return err
	}

	var ids []uint
	for _, e := range b.Exposures {
		if e.FactoryID != nil {
			ids = append(ids, *e.FactoryID)
		}
	}
	masters := map[uint]Factory{}
	if len(ids) > 0 {
		var fs []Factory
		if err := db.Session(&gorm.Session{NewDB: true}).Select("id", "full_name", "short_name").
			Where("id IN ?", ids).Find(&fs).Error; err != nil {
			return err
		}
		for _, f := range fs {
			masters[f.ID] = f
		}
	}

	currency := func(c string) string {
		if c = strings.ToUpper(strings.TrimSpace(c)); c != "" {
			return c
		}
		return "USD"
	}
	for i := range b.Exposures {
		e := &b.Exposures[i]
		names := map[string]bool{}
		if k := nominationKey(e.Factory); k != "" {
			names[k] = true
		}
		if e.FactoryID != nil {
			if f, ok := masters[*e.FactoryID]; ok {
				for _, n := range []string{f.ShortName, f.FullName} {
					if k := nominationKey(n); k != "" {
						names[k] = true
					}
				}
			}
		}
		sum := 0.0
		for _, v := range values {
			if currency(v.Currency) != currency(e.Currency) {
				continue
			}
			if len(names) > 0 && !names[nominationKey(v.Factory)] {
				continue
			}
			sum += v.Value
		}
		e.CurrentExposure = roundTo(sum, 2)
		e.Headroom = roundTo(e.ExposureCap-e.CurrentExposure, 2)
	}
	return nil
}
