package models

import (
	"encoding/json"
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/internal/platform/testutil"
)

// TestPoOrderBook_Validate_MatrixWithoutSizeOK: a PO on an "Add size later"
// order books colour-wise only, so its entries carry an empty size.
func TestPoOrderBook_Validate_MatrixWithoutSizeOK(t *testing.T) {
	o := validPoOrderBook()
	o.Matrix = datatypes.JSON(`[{"colour":"Navy","size":"","qty":500,"orderQty":500}]`)
	require.NoError(t, o.Validate())
}

func validPoOrderBook() *PoOrderBook {
	return &PoOrderBook{
		OrderBookID: 1,
		BuyerID:     1,
		BuyerName:   "Acme", // set directly here — Validate() alone doesn't run applyBuyer
		PoNumber:    "PO-001",
	}
}

func TestPoOrderBook_Validate_MinimalOK(t *testing.T) {
	o := validPoOrderBook()
	require.NoError(t, o.Validate())
}

func TestPoOrderBook_Validate_PcdAfterShipDateRejected(t *testing.T) {
	o := validPoOrderBook()
	o.Pcd = "2026-04-11"
	o.ShipDate = "2026-04-10"

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "pcd")
}

func TestPoOrderBook_Validate_AllowsPcdBeforeOrOnShipDateIncludingPast(t *testing.T) {
	for _, pcd := range []string{"2020-04-09", "2020-04-10"} {
		t.Run(pcd, func(t *testing.T) {
			o := validPoOrderBook()
			o.Pcd = pcd
			o.ShipDate = "2020-04-10"
			require.NoError(t, o.Validate())
		})
	}
}

func TestPoOrderBook_Validate_RejectsImpossibleCalendarDate(t *testing.T) {
	o := validPoOrderBook()
	o.Pcd = "2026-02-30"

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "pcd")
}

func TestPoOrderBook_Validate_RequiresOrderBookID(t *testing.T) {
	o := validPoOrderBook()
	o.OrderBookID = 0

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "PoOrderBook.OrderBookID")
}

func TestPoOrderBook_Validate_MatrixValidEntries(t *testing.T) {
	o := validPoOrderBook()
	o.Matrix = datatypes.JSON(`[{"colour":"Red","size":"M","qty":120},{"colour":"Blue","size":"L","qty":80}]`)
	require.NoError(t, o.Validate())
}

func TestPoOrderBook_Validate_MatrixOrderQtyRoundTrips(t *testing.T) {
	o := validPoOrderBook()
	o.Matrix = datatypes.JSON(`[{"colour":"Red","size":"M","qty":120,"orderQty":360}]`)
	require.NoError(t, o.Validate())

	var entries []PoOrderBookMatrixEntry
	require.NoError(t, json.Unmarshal(o.Matrix, &entries))
	require.Len(t, entries, 1)
	require.Equal(t, 360, entries[0].OrderQty)
}

func TestPoOrderBook_Validate_MatrixNegativeOrderQty(t *testing.T) {
	o := validPoOrderBook()
	o.Matrix = datatypes.JSON(`[{"colour":"Red","size":"M","qty":120,"orderQty":-5}]`)

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "matrix[0].PoOrderBookMatrixEntry.OrderQty")
}

func TestPoOrderBook_Validate_MatrixMissingColour(t *testing.T) {
	o := validPoOrderBook()
	o.Matrix = datatypes.JSON(`[{"size":"M","qty":120}]`)

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "matrix[0].PoOrderBookMatrixEntry.Colour")
}

func TestPoOrderBook_Validate_MatrixNegativeQty(t *testing.T) {
	o := validPoOrderBook()
	o.Matrix = datatypes.JSON(`[{"colour":"Red","size":"M","qty":-5}]`)

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "matrix[0].PoOrderBookMatrixEntry.Qty")
}

func TestPoOrderBook_Validate_MatrixMalformedJSON(t *testing.T) {
	o := validPoOrderBook()
	o.Matrix = datatypes.JSON(`not json`)

	err := o.Validate()
	require.Error(t, err)
}

func TestPoOrderBook_Validate_EmptyMatrixOK(t *testing.T) {
	o := validPoOrderBook()
	require.NoError(t, o.Validate())
}

// TestPoOrderBook_Create_RejectsUnknownOrderBookID exercises
// verifyOrderBookExists via the real BeforeCreate hook (Validate() alone
// can't catch this — struct tags only confirm OrderBookID is a positive
// number, not that it references a real row).
func TestPoOrderBook_Create_RejectsUnknownOrderBookID(t *testing.T) {
	db := testutil.SetupDB(t, &OrderBook{}, &PoOrderBook{})

	o := validPoOrderBook()
	o.OrderBookID = 999 // no such OrderBook row exists

	err := db.Create(o).Error
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "orderBookId")
}

func TestPoOrderBook_Create_AcceptsExistingOrderBookID(t *testing.T) {
	db := testutil.SetupDB(t, append(BuyerModels(), &OrderBook{}, &PoOrderBook{})...)

	buyer := activeBuyer("Acme")
	require.NoError(t, db.Session(&gorm.Session{SkipHooks: true}).Create(buyer).Error)

	order := &OrderBook{StyleNum: "STY-1", BuyerID: buyer.ID}
	require.NoError(t, db.Session(&gorm.Session{SkipHooks: true}).Create(order).Error)

	o := validPoOrderBook()
	o.OrderBookID = order.ID
	o.BuyerID = buyer.ID

	require.NoError(t, db.Create(o).Error)
}
