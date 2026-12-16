package dto

import "backend2/models"

// BuyerCostingDefaultsDTO is GET /buyers/:id/costing-defaults (#1852):
// what a cost sheet takes from its buyer for one order (brand, factory,
// day). See models.PickCostingCharges / models.PickPaymentTerm for the
// rules.
type BuyerCostingDefaultsDTO struct {
	BuyerID uint `json:"buyerId"`
	// Label is the buyer's label as stored (comma-separated choices).
	Label string `json:"label"`

	// PayTerm is the one-line Payment Term ("TT 60 days · from Invoice
	// date · FOB"), "" when the payer has no payment terms. PaymentTerm is
	// the row it was read from, PaymentTermsFrom the entity that supplies
	// it (the buyer's payer).
	PayTerm          string                   `json:"payTerm"`
	PaymentTerm      *models.BuyerPaymentTerm `json:"paymentTerm"`
	PaymentTermsFrom BuyerEntityRefDTO        `json:"paymentTermsFrom"`

	// CommercialPercent / BuyingCommissionPercent: percentages of FOB (3
	// means 3%), null when no percentage charge of that kind applies.
	CommercialPercent       *float64 `json:"commercialPercent"`
	BuyingCommissionPercent *float64 `json:"buyingCommissionPercent"`

	// Charges: every buyer charge that applies to the order. Those not
	// used for a % field (testing, inspection, per-piece amounts, ...)
	// are shown to the merchant for reference.
	Charges []BuyerCostingChargeDTO `json:"charges"`
}

// BuyerCostingChargeDTO is one buyer charge as the cost sheet sees it.
type BuyerCostingChargeDTO struct {
	ID          uint              `json:"id"`
	ChargeType  string            `json:"chargeType"`
	Kind        models.ChargeKind `json:"kind"`
	Rate        float64           `json:"rate"`
	Currency    string            `json:"currency"`
	ChargeBasis string            `json:"chargeBasis"`
	Brand       string            `json:"brand"`
	Factory     string            `json:"factory"`
	ValidFrom   string            `json:"validFrom"`
	ValidUntil  string            `json:"validUntil"`
	// AppliedAs is the cost sheet field this charge fills
	// ("commercialPercent" or "buyingCommissionPercent"), "" when it is
	// for reference only.
	AppliedAs string `json:"appliedAs"`
}

// ToBuyerCostingDefaults builds the defaults of buyer (charges, label) and
// payer (payment terms) for the order f.
func ToBuyerCostingDefaults(buyer, payer *models.Buyer, f models.CostingFor) BuyerCostingDefaultsDTO {
	term := models.PickPaymentTerm(payer.PaymentTerms, f.Factory)
	picked := models.PickCostingCharges(buyer.OtherCharges, f)
	out := BuyerCostingDefaultsDTO{
		BuyerID:          buyer.ID,
		Label:            buyer.Label,
		PayTerm:          models.FormatPaymentTerm(term),
		PaymentTerm:      term,
		PaymentTermsFrom: ToBuyerEntityRef(payer),
		Charges:          []BuyerCostingChargeDTO{},
	}
	if c := picked.Commercial; c != nil {
		rate := c.Rate
		out.CommercialPercent = &rate
	}
	if c := picked.BuyingCommission; c != nil {
		rate := c.Rate
		out.BuyingCommissionPercent = &rate
	}
	for _, c := range picked.Applicable {
		applied := ""
		switch {
		case picked.Commercial != nil && c.ID == picked.Commercial.ID:
			applied = "commercialPercent"
		case picked.BuyingCommission != nil && c.ID == picked.BuyingCommission.ID:
			applied = "buyingCommissionPercent"
		}
		out.Charges = append(out.Charges, BuyerCostingChargeDTO{
			ID: c.ID, ChargeType: c.ChargeType, Kind: models.ClassifyCharge(c.ChargeType),
			Rate: c.Rate, Currency: c.Currency, ChargeBasis: c.ChargeBasis,
			Brand: c.Brand, Factory: c.Factory, ValidFrom: c.ValidFrom, ValidUntil: c.ValidUntil,
			AppliedAs: applied,
		})
	}
	return out
}
