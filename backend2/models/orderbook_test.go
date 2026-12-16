package models

import (
	"fmt"
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/internal/platform/testutil"
)

func validOrderBook() *OrderBook {
	return &OrderBook{
		BuyerID:   1,
		BuyerName: "Acme", // set directly here — Validate() alone doesn't run applyBuyer
		StyleNum:  "STY-001",
	}
}

func TestOrderBook_Validate_StyleImagesWithinCap(t *testing.T) {
	o := validOrderBook()
	o.StyleImages = datatypes.JSON(`["https://x/1.webp","https://x/2.webp"]`)
	o.StyleImageThumbnails = datatypes.JSON(`["https://x/1_thumb.webp","https://x/2_thumb.webp"]`)
	require.NoError(t, o.Validate())
}

func TestOrderBook_Validate_StyleImagesOverCap(t *testing.T) {
	o := validOrderBook()
	o.StyleImages = datatypes.JSON(`["https://x/1.webp","https://x/2.webp","https://x/3.webp"]`)
	o.StyleImageThumbnails = datatypes.JSON(`["https://x/1.webp","https://x/2.webp","https://x/3.webp"]`)

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "styleImages")
}

func TestOrderBook_Validate_MismatchedThumbnailCount(t *testing.T) {
	o := validOrderBook()
	o.StyleImages = datatypes.JSON(`["https://x/1.webp","https://x/2.webp"]`)
	o.StyleImageThumbnails = datatypes.JSON(`["https://x/1_thumb.webp"]`)

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "styleImageThumbnails")
}

func TestOrderBook_Validate_EmptyStyleImagesOK(t *testing.T) {
	o := validOrderBook()
	require.NoError(t, o.Validate())
}

func TestOrderBook_ValidateCosting_RequiresPositiveLiveValues(t *testing.T) {
	o := validOrderBook()
	o.Status = "21_order_create"

	err := o.validateCosting()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.ElementsMatch(t, []string{"fob", "smv", "cm"}, fieldsOf(ve))
}

func TestOrderBook_ValidateCosting_RequiresCMBelowFOB(t *testing.T) {
	for _, cm := range []float64{4.5, 5} {
		t.Run(fmt.Sprintf("cm_%v", cm), func(t *testing.T) {
			o := validOrderBook()
			o.Status = "21_order_create"
			o.Fob = 4.5
			o.Smv = 8
			o.Cm = cm

			err := o.validateCosting()
			require.Error(t, err)
			ve, ok := AsValidationErrors(err)
			require.True(t, ok)
			require.Contains(t, fieldsOf(ve), "cm")
		})
	}
}

func TestOrderBook_ValidateCosting_AllowsValidLiveOrder(t *testing.T) {
	o := validOrderBook()
	o.Status = "21_order_create"
	o.Fob = 4.5
	o.Smv = 8
	o.Cm = 4.49

	require.NoError(t, o.validateCosting())
}

func TestOrderBook_ValidateCosting_SkipsDraftAndConvertCosting(t *testing.T) {
	for _, status := range []string{"24_new_order", "23_convert_costing"} {
		t.Run(status, func(t *testing.T) {
			o := validOrderBook()
			o.Status = status
			require.NoError(t, o.validateCosting())
		})
	}
}

func TestOrderBook_Create_EnforcesCostingForLiveOrdersButNotDrafts(t *testing.T) {
	db := testutil.SetupDB(t, append(BuyerModels(), &OrderBook{})...)
	buyer := activeBuyer("Acme")
	require.NoError(t, db.Session(&gorm.Session{SkipHooks: true}).Create(buyer).Error)

	live := &OrderBook{
		BuyerID: buyer.ID, StyleNum: "STY-LIVE", Status: "21_order_create",
	}
	err := db.Create(live).Error
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.ElementsMatch(t, []string{"fob", "smv", "cm"}, fieldsOf(ve))

	draft := &OrderBook{
		BuyerID: buyer.ID, StyleNum: "STY-DRAFT", Status: "24_new_order",
	}
	require.NoError(t, db.Create(draft).Error)
}

func TestOrderBook_Update_ValidatesChangedSmv(t *testing.T) {
	db := testutil.SetupDB(t, append(BuyerModels(), &OrderBook{})...)
	buyer := activeBuyer("Acme")
	require.NoError(t, db.Session(&gorm.Session{SkipHooks: true}).Create(buyer).Error)

	o := &OrderBook{
		BuyerID: buyer.ID, StyleNum: "STY-001", Status: "21_order_create",
		Fob: 4.5, Smv: 8, Cm: 4,
	}
	require.NoError(t, db.Create(o).Error)

	o.Smv = 0
	err := db.Save(o).Error
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "smv")
}

func TestOrderBook_Validate_MalformedJSON(t *testing.T) {
	o := validOrderBook()
	o.StyleImages = datatypes.JSON(`not json`)

	err := o.Validate()
	require.Error(t, err)
}

// TestOrderBook_Validate_SizeLaterWithColourOK: "Add size later" — no
// sizes, at least one colour — is a valid booked order.
func TestOrderBook_Validate_SizeLaterWithColourOK(t *testing.T) {
	o := validOrderBook()
	o.SizeLater = true
	o.Colour = datatypes.JSON(`["Navy"]`)
	require.NoError(t, o.Validate())
}

// TestOrderBook_Validate_SizeLaterWithSizesRejected: an order can't be both
// size-pending and have sizes — the save that adds sizes must clear the flag.
func TestOrderBook_Validate_SizeLaterWithSizesRejected(t *testing.T) {
	o := validOrderBook()
	o.SizeLater = true
	o.Size = datatypes.JSON(`["S","M"]`)
	o.Colour = datatypes.JSON(`["Navy"]`)

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "size")
}

func TestOrderBook_Validate_SizeLaterWithoutColourRejected(t *testing.T) {
	o := validOrderBook()
	o.SizeLater = true

	err := o.Validate()
	require.Error(t, err)
	ve, ok := AsValidationErrors(err)
	require.True(t, ok)
	require.Contains(t, fieldsOf(ve), "colour")
}

func fieldsOf(ve *ValidationErrors) []string {
	fields := make([]string, 0, len(ve.Errors))
	for _, e := range ve.Errors {
		fields = append(fields, e.Field)
	}
	return fields
}
