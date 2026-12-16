package models

import (
	"testing"

	"github.com/stretchr/testify/require"
)

func TestClassifyCharge(t *testing.T) {
	for chargeType, want := range map[string]ChargeKind{
		"Buying commission":      ChargeKindBuyingCommission,
		"agent COMMISSION %":     ChargeKindBuyingCommission,
		"Commercial & finance":   ChargeKindCommercial,
		"Finance charge":         ChargeKindCommercial,
		"Testing fee":            ChargeKindTesting,
		"Lab test":               ChargeKindTesting,
		"Third-party inspection": ChargeKindInspection,
		"Handling fee":           ChargeKindOther,
		"":                       ChargeKindOther,
	} {
		require.Equal(t, want, ClassifyCharge(chargeType), chargeType)
	}
}

func TestIsPercentBasis(t *testing.T) {
	require.True(t, IsPercentBasis(""))
	require.True(t, IsPercentBasis("% of value"))
	require.True(t, IsPercentBasis("Percent of FOB"))
	require.False(t, IsPercentBasis("Per piece"))
	require.False(t, IsPercentBasis("Per order"))
}

func charge(id uint, chargeType string, rate float64, basis string) BuyerOtherCharge {
	c := BuyerOtherCharge{ChargeType: chargeType, Rate: rate, ChargeBasis: basis}
	c.ID = id
	return c
}

func TestPickCostingCharges(t *testing.T) {
	general := charge(1, "Buying commission", 5, "% of value")
	forBrand := charge(2, "Buying commission", 4, "% of value")
	forBrand.Brand = "Nordic Kids"
	otherBrand := charge(3, "Buying commission", 9, "")
	otherBrand.Brand = "Nordic Men"
	perPiece := charge(4, "Commercial & finance", 0.15, "Per piece")
	commercial := charge(5, "Commercial & finance", 3, "")
	expired := charge(6, "Commercial & finance", 7, "")
	expired.ValidUntil = "2026-01-31"
	testing := charge(7, "Testing fee", 0.2, "Per piece")
	otherFactory := charge(8, "Inspection fee", 0.1, "Per piece")
	otherFactory.Factory = "Factory B"

	got := PickCostingCharges(
		[]BuyerOtherCharge{general, forBrand, otherBrand, perPiece, commercial, expired, testing, otherFactory},
		CostingFor{Brand: " nordic kids", Factory: "Factory A", Date: "2026-12-09"},
	)

	// The brand's own commission beats the general one; another brand's
	// never applies.
	require.NotNil(t, got.BuyingCommission)
	require.Equal(t, uint(2), got.BuyingCommission.ID)
	// A per-piece amount is never read as a percentage, and an expired
	// rate doesn't apply: the plain 3% does.
	require.NotNil(t, got.Commercial)
	require.Equal(t, uint(5), got.Commercial.ID)

	var ids []uint
	for _, c := range got.Applicable {
		ids = append(ids, c.ID)
	}
	// Most specific first (the brand's), then in row order.
	require.Equal(t, []uint{2, 1, 4, 5, 7}, ids)
}

func TestPickCostingCharges_NoneApply(t *testing.T) {
	got := PickCostingCharges([]BuyerOtherCharge{charge(1, "Buying commission", 2, "Per order")}, CostingFor{})
	require.Nil(t, got.BuyingCommission)
	require.Nil(t, got.Commercial)
	require.Len(t, got.Applicable, 1)
}

func TestPickPaymentTerm(t *testing.T) {
	require.Nil(t, PickPaymentTerm(nil, "Factory A"))

	forB := BuyerPaymentTerm{Factory: "Factory B", PaymentTerms: "TT 30 days"}
	general := BuyerPaymentTerm{PaymentTerms: "TT 60 days", CountDaysFrom: "Invoice date", Incoterm: "FOB"}
	forA := BuyerPaymentTerm{Factory: "factory a", PaymentTerms: "LC at sight"}
	terms := []BuyerPaymentTerm{forB, general, forA}

	require.Equal(t, "LC at sight", PickPaymentTerm(terms, "Factory A").PaymentTerms)
	require.Equal(t, "TT 60 days", PickPaymentTerm(terms, "Factory C").PaymentTerms)
	require.Equal(t, "TT 60 days", PickPaymentTerm(terms, "").PaymentTerms)
	// Only factory terms, none for this factory: the first.
	require.Equal(t, "TT 30 days", PickPaymentTerm([]BuyerPaymentTerm{forB, forA}, "Factory C").PaymentTerms)

	require.Equal(t, "TT 60 days · from Invoice date · FOB", FormatPaymentTerm(&general))
	require.Equal(t, "LC at sight", FormatPaymentTerm(&forA))
	require.Equal(t, "", FormatPaymentTerm(nil))
}
