package models

import (
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/internal/platform/testutil"
)

func validOrderProjection() *OrderProjection {
	return &OrderProjection{
		ProjectionNumber: "PN-101",
		BuyerID:          1,
		BuyerName:        "RedTape", // set directly here — Validate() alone doesn't run applyBuyer
		Style:            "H83003",
		OrderType:        OrderProjectionTypeNewOrder,
		OrderStatus:      OrderProjectionStatusInDiscussion,
	}
}

func TestOrderProjection_Validate_MinimalOK(t *testing.T) {
	o := validOrderProjection()
	require.NoError(t, o.Validate())
}

func TestOrderProjection_Validate_RequiresProjectionNumber(t *testing.T) {
	o := validOrderProjection()
	o.ProjectionNumber = ""

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "OrderProjection.ProjectionNumber")
}

func TestOrderProjection_Validate_RequiresBuyerID(t *testing.T) {
	o := validOrderProjection()
	o.BuyerID = 0

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "OrderProjection.BuyerID")
}

func TestOrderProjection_Validate_RequiresStyle(t *testing.T) {
	o := validOrderProjection()
	o.Style = ""

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "OrderProjection.Style")
}

func TestOrderProjection_Validate_RejectsUnknownOrderType(t *testing.T) {
	o := validOrderProjection()
	o.OrderType = "not_a_real_type"

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "OrderProjection.OrderType")
}

func TestOrderProjection_Validate_RejectsUnknownOrderStatus(t *testing.T) {
	o := validOrderProjection()
	o.OrderStatus = "not_a_real_status"

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "OrderProjection.OrderStatus")
}

func TestOrderProjection_Validate_AllOrderTypesAccepted(t *testing.T) {
	for _, ot := range []OrderProjectionType{
		OrderProjectionTypeNewOrder,
		OrderProjectionTypeRepeatOrder,
		OrderProjectionTypeDevToConvertCosting,
	} {
		o := validOrderProjection()
		o.OrderType = ot
		require.NoError(t, o.Validate(), "order type %q should be valid", ot)
	}
}

func TestOrderProjection_Validate_AllOrderStatusesAccepted(t *testing.T) {
	for _, st := range []OrderProjectionStatus{
		OrderProjectionStatusDropped,
		OrderProjectionStatusInDiscussion,
		OrderProjectionStatusAwaitingPO,
	} {
		o := validOrderProjection()
		o.OrderStatus = st
		require.NoError(t, o.Validate(), "order status %q should be valid", st)
	}
}

func TestOrderProjection_Validate_RejectsNegativeQuantities(t *testing.T) {
	o := validOrderProjection()
	o.OrderQty = -1

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "OrderProjection.OrderQty")
}

func TestOrderProjection_Validate_RejectsBadDates(t *testing.T) {
	o := validOrderProjection()
	o.PcdDate = "not-a-date"

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "OrderProjection.PcdDate")
}

// TestOrderProjection_Create_RejectsUnknownBuyerID exercises applyBuyer
// via the real BeforeCreate hook (Validate() alone can't catch this —
// struct tags only confirm BuyerID is a positive number, not that it
// references a real row) — same convention as
// TestPoOrderBook_Create_RejectsUnknownOrderBookID.
func TestOrderProjection_Create_RejectsUnknownBuyerID(t *testing.T) {
	db := testutil.SetupDB(t, append(BuyerModels(), &OrderProjection{})...)

	o := validOrderProjection()
	o.BuyerID = 999 // no such Buyer row exists

	err := db.Create(o).Error
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "buyerId")
}

func TestOrderProjection_Create_AcceptsExistingBuyerID(t *testing.T) {
	db := testutil.SetupDB(t, append(BuyerModels(), &OrderProjection{})...)

	buyer := activeBuyer("RedTape")
	require.NoError(t, db.Session(&gorm.Session{SkipHooks: true}).Create(buyer).Error)

	o := validOrderProjection()
	o.BuyerID = buyer.ID

	require.NoError(t, db.Create(o).Error)
	require.Equal(t, "RedTape", o.BuyerName, "BeforeCreate must fill BuyerName from the buyers table")
}

func TestOrderProjection_Create_GeneratesProjectionNumber(t *testing.T) {
	db := testutil.SetupDB(t, append(BuyerModels(), &OrderProjection{})...)

	buyer := activeBuyer("RedTape")
	require.NoError(t, db.Session(&gorm.Session{SkipHooks: true}).Create(buyer).Error)

	o := validOrderProjection()
	o.BuyerID = buyer.ID
	o.ProjectionNumber = ""

	require.NoError(t, db.Create(o).Error)
	require.Equal(t, "PN-1", o.ProjectionNumber)

	second := validOrderProjection()
	second.BuyerID = buyer.ID
	second.ProjectionNumber = ""
	require.NoError(t, db.Create(second).Error)
	require.Equal(t, "PN-2", second.ProjectionNumber)
}
