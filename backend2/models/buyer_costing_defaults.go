package models

import (
	"sort"
	"strings"
)

// Buyer costing defaults (#1852): what a cost sheet takes from its buyer
// when it is opened for an order. Pay term from the payer's payment terms,
// Commercial + Finance % and Buying Commission % from the buyer's "Other
// client-specific charges", matched by charge type.
//
// The client wants Charge type to stay a free-text input, so a charge is
// classified by keyword (ClassifyCharge). Only a rate whose basis is a
// percentage (or not given) fills a % field: a per-piece or per-order
// amount is never read as a percentage (spec §4) and is shown to the
// merchant as a note instead.

// ChargeKind is what a buyer charge stands for on a cost sheet.
type ChargeKind string

const (
	ChargeKindBuyingCommission ChargeKind = "buyingCommission"
	ChargeKindCommercial       ChargeKind = "commercialFinance"
	ChargeKindTesting          ChargeKind = "testing"
	ChargeKindInspection       ChargeKind = "inspection"
	ChargeKindOther            ChargeKind = "other"
)

// ClassifyCharge reads a free-text charge type: "Buying commission",
// "Agent commission %" -> buying commission; "Commercial & finance",
// "Finance charge" -> commercial and finance; "Testing fee", "Lab test" ->
// testing; "Inspection fee", "Third-party inspection" -> inspection;
// anything else -> other. Case is ignored.
func ClassifyCharge(chargeType string) ChargeKind {
	t := strings.ToLower(chargeType)
	switch {
	case strings.Contains(t, "commission"):
		return ChargeKindBuyingCommission
	case strings.Contains(t, "commercial"), strings.Contains(t, "finance"):
		return ChargeKindCommercial
	case strings.Contains(t, "test"):
		return ChargeKindTesting
	case strings.Contains(t, "inspect"):
		return ChargeKindInspection
	}
	return ChargeKindOther
}

// IsPercentBasis reports whether a charge basis means the rate is a
// percentage: "% of value", "Percent of FOB", or no basis given (the
// buyer form's commission and commercial rates are percentages unless
// said otherwise).
func IsPercentBasis(basis string) bool {
	b := strings.ToLower(strings.TrimSpace(basis))
	return b == "" || strings.Contains(b, "%") || strings.Contains(b, "percent")
}

// CostingFor is the order a cost sheet is costed for: its brand and
// factory names, and the day the defaults are read (YYYY-MM-DD).
type CostingFor struct {
	Brand   string
	Factory string
	Date    string
}

// sameText compares two names ignoring case and surrounding spaces.
func sameText(a, b string) bool {
	return strings.EqualFold(strings.TrimSpace(a), strings.TrimSpace(b))
}

// appliesTo reports whether c applies to the order: no brand or the
// order's brand, no factory or the order's factory, and valid on the day
// (ValidFrom/ValidUntil are ISO dates, so they compare as text).
func (c *BuyerOtherCharge) appliesTo(f CostingFor) bool {
	if strings.TrimSpace(c.Brand) != "" && !sameText(c.Brand, f.Brand) {
		return false
	}
	if strings.TrimSpace(c.Factory) != "" && !sameText(c.Factory, f.Factory) {
		return false
	}
	if f.Date != "" {
		if c.ValidFrom != "" && f.Date < c.ValidFrom {
			return false
		}
		if c.ValidUntil != "" && f.Date > c.ValidUntil {
			return false
		}
	}
	return true
}

// specificity ranks a charge: one for the order's brand and factory beats
// one for the brand only, which beats one for the factory only, which
// beats a general one.
func (c *BuyerOtherCharge) specificity() int {
	n := 0
	if strings.TrimSpace(c.Brand) != "" {
		n += 2
	}
	if strings.TrimSpace(c.Factory) != "" {
		n++
	}
	return n
}

// CostingCharges is a buyer's charges that apply to an order, with the
// one picked for each % field.
type CostingCharges struct {
	// Applicable: every charge that applies to the order, most specific
	// first, then in the order they were entered (row id).
	Applicable []BuyerOtherCharge
	// Commercial and BuyingCommission: the charge picked for that % field,
	// nil when none applies with a percentage basis.
	Commercial       *BuyerOtherCharge
	BuyingCommission *BuyerOtherCharge
}

// PickCostingCharges selects, from a buyer's charges, those that apply to
// the order and the most specific percentage charge of each % kind.
func PickCostingCharges(charges []BuyerOtherCharge, f CostingFor) CostingCharges {
	var out CostingCharges
	for _, c := range charges {
		if c.appliesTo(f) {
			out.Applicable = append(out.Applicable, c)
		}
	}
	sort.SliceStable(out.Applicable, func(i, j int) bool {
		a, b := &out.Applicable[i], &out.Applicable[j]
		if a.specificity() != b.specificity() {
			return a.specificity() > b.specificity()
		}
		return a.ID < b.ID
	})
	for i := range out.Applicable {
		c := &out.Applicable[i]
		if !IsPercentBasis(c.ChargeBasis) {
			continue
		}
		switch ClassifyCharge(c.ChargeType) {
		case ChargeKindCommercial:
			if out.Commercial == nil {
				out.Commercial = c
			}
		case ChargeKindBuyingCommission:
			if out.BuyingCommission == nil {
				out.BuyingCommission = c
			}
		}
	}
	return out
}

// PickPaymentTerm is the payment term a cost sheet uses: the one for the
// order's factory, else the first with no factory, else the first. Nil
// when there are none.
func PickPaymentTerm(terms []BuyerPaymentTerm, factory string) *BuyerPaymentTerm {
	var general *BuyerPaymentTerm
	for i := range terms {
		t := &terms[i]
		if strings.TrimSpace(t.Factory) == "" {
			if general == nil {
				general = t
			}
			continue
		}
		if factory != "" && sameText(t.Factory, factory) {
			return t
		}
	}
	if general != nil {
		return general
	}
	if len(terms) > 0 {
		return &terms[0]
	}
	return nil
}

// FormatPaymentTerm is the cost sheet's one-line Payment Term, as the
// Buyer Order Context panel shows it: "TT 60 days · from Invoice date ·
// FOB". Empty parts are left out.
func FormatPaymentTerm(t *BuyerPaymentTerm) string {
	if t == nil {
		return ""
	}
	var parts []string
	if s := strings.TrimSpace(t.PaymentTerms); s != "" {
		parts = append(parts, s)
	}
	if s := strings.TrimSpace(t.CountDaysFrom); s != "" {
		parts = append(parts, "from "+s)
	}
	if s := strings.TrimSpace(t.Incoterm); s != "" {
		parts = append(parts, s)
	}
	return strings.Join(parts, " · ")
}
