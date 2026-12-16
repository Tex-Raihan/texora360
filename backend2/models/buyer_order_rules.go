package models

import (
	"errors"
	"fmt"
	"strings"

	"gorm.io/gorm"
)

// buyer_order_rules.go: which buyer an order, PO or projection may be booked
// against. Only a selectable buyer (Active and set up, see BuyerSetup) may be
// chosen for a new booking or when a booking's buyer changes. A booking that
// already exists stays editable after its buyer becomes Inactive.

// BuyerNotSelectableTag is the validation tag of a refused buyer.
const BuyerNotSelectableTag = "buyer_not_selectable"

// BuyerNotInListTag is the validation tag of a brand or currency that is not
// one of the buyer's own.
const BuyerNotInListTag = "oneof_buyer"

// PoOrderBuyerTag is the validation tag of a PO whose buyer isn't its
// order's buyer (PoOrderBook.applyBuyer).
const PoOrderBuyerTag = "order_buyer"

// DefaultOrderCurrency is the currency an order is in when none is given.
const DefaultOrderCurrency = "USD"

// BuyerPayerReady reports whether b's payer entity is usable: b itself, or
// another buyer that is Active.
func BuyerPayerReady(db *gorm.DB, b *Buyer) bool {
	payer := b.PayerID()
	if payer == 0 || payer == b.ID {
		return true
	}
	var status string
	if err := db.Session(&gorm.Session{NewDB: true}).Model(&Buyer{}).
		Select("status").Where("id = ?", payer).Take(&status).Error; err != nil {
		return false
	}
	return NormalizeBuyerStatus(status) == BuyerStatusActive
}

func buyerNotFoundError() error {
	return &ValidationErrors{Errors: []FieldValidationError{{
		Field: "buyerId", Tag: "exists", Message: "buyer not found",
	}}}
}

// BuyerNotSelectableMessage says why b can't be booked against.
func BuyerNotSelectableMessage(b *Buyer) string {
	status := NormalizeBuyerStatus(b.Status)
	if status == BuyerStatusActive {
		return fmt.Sprintf("buyer %q is Active but its setup is incomplete: finish it before booking orders", b.BuyerName)
	}
	return fmt.Sprintf("buyer %q is %s: finish its setup and activate it before booking orders",
		b.BuyerName, BuyerStatusLabel(status))
}

// CheckBuyerSelectable returns a 422 buyer_not_selectable error unless b, which
// must have its grids loaded, is selectable.
func CheckBuyerSelectable(db *gorm.DB, b *Buyer) error {
	if BuyerSetup(b, BuyerPayerReady(db, b)).Selectable {
		return nil
	}
	return &ValidationErrors{Errors: []FieldValidationError{{
		Field: "buyerId", Tag: BuyerNotSelectableTag, Message: BuyerNotSelectableMessage(b),
	}}}
}

// LoadOrderBuyer loads buyer id with every grid and refuses it unless it is
// selectable. The buyer is returned with the error when it exists but is
// not selectable.
func LoadOrderBuyer(db *gorm.DB, id uint) (*Buyer, error) {
	var b Buyer
	err := PreloadBuyerGrids(db.Session(&gorm.Session{NewDB: true})).First(&b, id).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, buyerNotFoundError()
	}
	if err != nil {
		return nil, err
	}
	return &b, CheckBuyerSelectable(db, &b)
}

// loadBuyerLists loads buyer id with only its brands and currencies, for
// checking an order's brand and currency without the selectable check.
func loadBuyerLists(db *gorm.DB, id uint) (*Buyer, error) {
	var b Buyer
	err := db.Session(&gorm.Session{NewDB: true}).
		Preload("Brands").Preload("Currencies").First(&b, id).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, buyerNotFoundError()
	}
	if err != nil {
		return nil, err
	}
	return &b, nil
}

// lookupBuyerName is the plain buyer_name lookup used when no rule applies.
func lookupBuyerName(db *gorm.DB, id uint) (string, error) {
	var name string
	if err := db.Session(&gorm.Session{NewDB: true}).Model(&Buyer{}).
		Select("buyer_name").Where("id = ?", id).Scan(&name).Error; err != nil {
		return "", err
	}
	if name == "" {
		return "", buyerNotFoundError()
	}
	return name, nil
}

// storedBuyerID is the buyer_id stored for row id of table, and whether a
// row was found.
func storedBuyerID(db *gorm.DB, table string, id uint) (uint, bool, error) {
	var prev struct{ BuyerID uint }
	err := db.Session(&gorm.Session{NewDB: true}).Table(table).
		Select("buyer_id").Where("id = ?", id).Take(&prev).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return 0, false, nil
	}
	return prev.BuyerID, err == nil, err
}

// HasBrand reports whether name is one of b's brands, ignoring case and
// surrounding spaces. b must have Brands loaded.
func (b *Buyer) HasBrand(name string) bool { return b.brandByName(name) != nil }

// brandByName is b's brand row named name (case and surrounding spaces
// ignored), or nil.
func (b *Buyer) brandByName(name string) *BuyerBrand {
	name = strings.TrimSpace(name)
	if name == "" {
		return nil
	}
	for i := range b.Brands {
		if strings.EqualFold(strings.TrimSpace(b.Brands[i].BrandName), name) {
			return &b.Brands[i]
		}
	}
	return nil
}

// brandByID is b's brand row with id, or nil.
func (b *Buyer) brandByID(id uint) *BuyerBrand {
	for i := range b.Brands {
		if b.Brands[i].ID == id {
			return &b.Brands[i]
		}
	}
	return nil
}

// resolveBrand makes a row's brand name and brand id agree with one of b's
// brands (spec §1: the order keeps the brand's identifier, not only its
// name). b must have Brands loaded. prevID and prevName are the stored
// values (nil and "" on create).
//   - A new brand id wins: it must be one of b's brands, and the name is
//     set from it.
//   - Otherwise, a kept id that is still one of b's brands is kept as it
//     is, together with the stored name, even if the brand was renamed in
//     the buyer master since.
//   - Otherwise the name decides: an empty name clears the id, and any
//     other name must be one of b's brands and sets the id.
//
// It returns the field error to report, or nil.
func resolveBrand(b *Buyer, id **uint, name *string, prevID *uint, prevName string) *FieldValidationError {
	idChanged := !sameID(*id, prevID)
	nameChanged := !strings.EqualFold(strings.TrimSpace(*name), strings.TrimSpace(prevName))
	if *id != nil && **id != 0 && (idChanged || !nameChanged) {
		if br := b.brandByID(**id); br != nil {
			if idChanged {
				*name = br.BrandName
			}
			return nil
		}
		if idChanged {
			return &FieldValidationError{
				Field: "brandId", Tag: BuyerNotInListTag,
				Message: fmt.Sprintf("brand id %d is not one of %s's brands (%s)", **id, b.BuyerName, buyerBrandNames(b)),
			}
		}
	}
	if strings.TrimSpace(*name) == "" {
		*id = nil
		return nil
	}
	br := b.brandByName(*name)
	if br == nil {
		return &FieldValidationError{
			Field: "brand", Tag: BuyerNotInListTag,
			Message: fmt.Sprintf("brand %q is not one of %s's brands (%s)", *name, b.BuyerName, buyerBrandNames(b)),
		}
	}
	brandID := br.ID
	*id = &brandID
	return nil
}

// sameID reports whether two optional ids are equal; nil equals 0.
func sameID(a, b *uint) bool {
	var x, y uint
	if a != nil {
		x = *a
	}
	if b != nil {
		y = *b
	}
	return x == y
}

// OrderCurrency is code as stored on an order: upper case, and
// DefaultOrderCurrency when empty.
func OrderCurrency(code string) string {
	code = strings.ToUpper(strings.TrimSpace(code))
	if code == "" {
		return DefaultOrderCurrency
	}
	return code
}

// AllowsCurrency reports whether an order for b may be priced in code: one
// of b's currencies, or DefaultOrderCurrency (also what an empty code means).
// b must have Currencies loaded.
func (b *Buyer) AllowsCurrency(code string) bool {
	code = OrderCurrency(code)
	if code == DefaultOrderCurrency {
		return true
	}
	for i := range b.Currencies {
		if strings.EqualFold(strings.TrimSpace(b.Currencies[i].Currency), code) {
			return true
		}
	}
	return false
}

// buyerBrandNames lists b's brand names, for error messages.
func buyerBrandNames(b *Buyer) string {
	names := make([]string, 0, len(b.Brands))
	for i := range b.Brands {
		names = append(names, b.Brands[i].BrandName)
	}
	return strings.Join(names, ", ")
}

// buyerCurrencyCodes lists the currencies an order for b may use.
func buyerCurrencyCodes(b *Buyer) string {
	codes := []string{DefaultOrderCurrency}
	for i := range b.Currencies {
		if c := OrderCurrency(b.Currencies[i].Currency); c != DefaultOrderCurrency {
			codes = append(codes, c)
		}
	}
	return strings.Join(codes, ", ")
}
