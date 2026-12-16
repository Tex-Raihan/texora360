package sourcing

import (
	"slices"
	"strings"

	"gorm.io/gorm"

	"backend2/models"
)

// PaymentTerms is the Payment Term of event eventID: the one on the cost
// sheet of each line, or for a sheet with none stored the buyer's term, as
// the cost sheet page shows it. Differing terms are comma-separated; "" when
// there is none.
func PaymentTerms(db *gorm.DB, eventID uint) (string, error) {
	var sheets []struct {
		PayTeam string
		BuyerID *uint
		Factory string
	}
	if err := db.Table("bidding_event_items AS b").
		Select("COALESCE(cs.pay_team, '') AS pay_team, cs.buyer_id, COALESCE(ob.factory, '') AS factory").
		Joins("JOIN items AS i ON i.id = b.item_id AND i.deleted_at IS NULL").
		Joins("JOIN cost_sheets AS cs ON cs.id = i.cost_sheet_id AND cs.deleted_at IS NULL").
		Joins("LEFT JOIN orderbook AS ob ON ob.id = cs.order_book_id AND ob.deleted_at IS NULL").
		Where("b.bidding_event_id = ? AND b.deleted_at IS NULL", eventID).
		Order("b.id").
		Scan(&sheets).Error; err != nil {
		return "", err
	}

	var terms []string
	for _, s := range sheets {
		term := strings.TrimSpace(s.PayTeam)
		if term == "" && s.BuyerID != nil {
			var err error
			if term, err = buyerPaymentTerm(db, *s.BuyerID, s.Factory); err != nil {
				return "", err
			}
		}
		if term != "" && !slices.Contains(terms, term) {
			terms = append(terms, term)
		}
	}
	return strings.Join(terms, ", "), nil
}

// buyerPaymentTerm is buyer buyerID's one-line Payment Term for an order of
// factory, taken from its payer.
func buyerPaymentTerm(db *gorm.DB, buyerID uint, factory string) (string, error) {
	var buyer models.Buyer
	if err := db.Where("id = ?", buyerID).Limit(1).Find(&buyer).Error; err != nil || buyer.ID == 0 {
		return "", err
	}
	var rows []models.BuyerPaymentTerm
	if err := db.Where("buyer_id = ?", buyer.PayerID()).Order("id").Find(&rows).Error; err != nil {
		return "", err
	}
	return models.FormatPaymentTerm(models.PickPaymentTerm(rows, factory)), nil
}
