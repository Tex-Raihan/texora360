package models

import (
	"testing"

	"backend2/internal/platform/testutil"

	"github.com/stretchr/testify/require"
	"gorm.io/datatypes"
	"gorm.io/gorm"
)

func TestApproveStuckDraftPos(t *testing.T) {
	db := testutil.SetupDB(t, &Buyer{}, &OrderBook{}, &PoOrderBook{})
	raw := db.Session(&gorm.Session{SkipHooks: true})

	buyer := &Buyer{BuyerName: "Acme"}
	require.NoError(t, raw.Create(buyer).Error)
	submitted := &OrderBook{StyleNum: "STY-1", BuyerID: buyer.ID, OrderNo: "G26-57", Status: "30_order_submitted"}
	draftOrder := &OrderBook{StyleNum: "STY-2", BuyerID: buyer.ID, Status: "20_order_draft"}
	require.NoError(t, raw.Create(submitted).Error)
	require.NoError(t, raw.Create(draftOrder).Error)

	zeroSizes := datatypes.JSON(`[{"colour":"Red","size":"S","qty":0,"orderQty":5600},{"colour":"Red","size":"M","qty":0,"orderQty":5600}]`)
	partial := datatypes.JSON(`[{"colour":"Red","size":"S","qty":40,"orderQty":100},{"colour":"Red","size":"M","qty":0,"orderQty":100}]`)
	mk := func(order *OrderBook, fob float64, m datatypes.JSON) *PoOrderBook {
		po := validPoOrderBook()
		po.OrderBookID, po.BuyerID, po.PoFob, po.Matrix, po.Status = order.ID, buyer.ID, fob, m, PoStatusDraft
		require.NoError(t, raw.Create(po).Error)
		return po
	}
	stuck := mk(submitted, 5, zeroSizes)
	badSizes := mk(submitted, 5, partial)
	noFob := mk(submitted, 0, zeroSizes)
	onDraftOrder := mk(draftOrder, 5, zeroSizes)

	n, err := ApproveStuckDraftPos(db)
	require.NoError(t, err)
	require.Equal(t, 1, n)

	status := func(po *PoOrderBook) string {
		var got PoOrderBook
		require.NoError(t, db.Select("status").First(&got, po.ID).Error)
		return got.Status
	}
	require.Equal(t, PoStatusApproved, status(stuck))
	require.Equal(t, PoStatusDraft, status(badSizes))
	require.Equal(t, PoStatusDraft, status(noFob))
	require.Equal(t, PoStatusDraft, status(onDraftOrder))

	// Idempotent.
	n, err = ApproveStuckDraftPos(db)
	require.NoError(t, err)
	require.Equal(t, 0, n)
}
