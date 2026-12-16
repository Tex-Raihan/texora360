package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
	"regexp"
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authz"
	"backend2/internal/rbac"
	"backend2/models"
)

type materialsBookingRowJSON struct {
	ItemID                uint     `json:"itemId"`
	BookingID             string   `json:"bookingId"`
	BookingCount          int      `json:"bookingCount"`
	Buyer                 string   `json:"buyer"`
	Style                 string   `json:"style"`
	CsNumber              string   `json:"csNumber"`
	Usn                   string   `json:"usn"`
	ItemName              string   `json:"itemName"`
	Source                string   `json:"source"`
	ApprovedSupplier      string   `json:"approvedSupplier"`
	ApprovedSupplierCount int      `json:"approvedSupplierCount"`
	ApprovedPrice         *float64 `json:"approvedPrice"`
	ApprovedPriceLabel    string   `json:"approvedPriceLabel"`
	RequiredQty           float64  `json:"requiredQty"`
	BookingQty            float64  `json:"bookingQty"`
	BalanceQty            float64  `json:"balanceQty"`
	Status                string   `json:"status"`
	Bookings              []struct {
		BookingNo string `json:"bookingNo"`
	} `json:"bookings"`
}

func TestMaterialsBooking_ListAndCreate(t *testing.T) {
	router, issuer, _, event, _ := portalBidSetup(t)
	require.NoError(t, config.DB.AutoMigrate(&models.FabricReview{}, &models.TrimsReview{}, &models.MaterialBooking{}))
	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer), authz.DenyRole(rbac.RoleSupplier))
	controllers.MountMaterialsBooking(staff)

	// Order qty 1000.
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET qty = 1000, style = 'H83003' WHERE id = 1`).Error)

	var fabric models.Item
	require.NoError(t, config.DB.Where("usn = ?", "F1-AAAA").First(&fabric).Error)
	require.NoError(t, config.DB.Exec(`UPDATE items SET yy = 1.5, wastage = 5, source = 'Nominated' WHERE id = ?`, fabric.ID).Error)
	trim := seedLine(t, 1, "trim", "T1-BBBB", "Button", 0, 0.5, true)
	require.NoError(t, config.DB.Exec(`UPDATE items SET yy = 2, wastage = 3 WHERE id = ?`, trim).Error)
	noCad := seedLine(t, 1, "fabric", "F1-CCCC", "Lining", 0, 1, true)

	// CAD approved the fabric (1.2 consumption, 10% wastage) and the trim
	// (costed consumption and wastage); not the lining.
	now := time.Now()
	cons, waste := 1.2, 10.0
	require.NoError(t, config.DB.Create(&models.FabricReview{ItemID: fabric.ID, CostSheetID: 1, SubmittedAt: &now,
		Status: models.ReviewStatusCadApproved, ApprovedConsumption: &cons, Wastage: &waste}).Error)
	require.NoError(t, config.DB.Create(&models.TrimsReview{ItemID: trim, CostSheetID: 1, Approved: true,
		SubmittedAt: &now, Status: models.ReviewStatusCadApproved}).Error)

	// The CEO approved the price: the fabric with two suppliers, the trim
	// and the lining with one.
	quotation := models.BidQuotation{BiddingEventID: event.ID, Code: "PQ-0001",
		Status: models.BidQuotationStatusApproved, Currency: "USD", ApprovedAt: &now}
	require.NoError(t, config.DB.Create(&quotation).Error)
	for _, a := range []models.BidQuotationAward{
		{ItemID: fabric.ID, SupplierID: 1, SupplierName: "Etasia", Qty: 700, ApprovedPrice: 1.5},
		{ItemID: fabric.ID, SupplierID: 2, SupplierName: "Tropical", Qty: 620, ApprovedPrice: 1.8},
		{ItemID: trim, SupplierID: 1, SupplierName: "Etasia", Qty: 2060, ApprovedPrice: 0.5},
		{ItemID: noCad, SupplierID: 1, SupplierName: "Etasia", Qty: 10, ApprovedPrice: 1},
	} {
		a.BidQuotationID, a.Value = quotation.ID, a.Qty*a.ApprovedPrice
		require.NoError(t, config.DB.Create(&a).Error)
	}

	list := func() map[string]materialsBookingRowJSON {
		t.Helper()
		page := serverList[materialsBookingRowJSON](t, router, issuer, "/materials-bookings/items/list",
			url.Values{"scope": {"all"}})
		out := map[string]materialsBookingRowJSON{}
		for _, r := range page.Items {
			out[r.Usn] = r
		}
		return out
	}
	rows := list()
	require.Len(t, rows, 2, "the line CAD has not approved is not listed")

	f := rows["F1-AAAA"]
	assert.Equal(t, "Acme", f.Buyer)
	assert.Equal(t, "H83003", f.Style)
	assert.Equal(t, "G26-1", f.CsNumber)
	assert.Equal(t, "Nominated", f.Source)
	assert.Equal(t, "02", f.ApprovedSupplier)
	assert.Equal(t, 2, f.ApprovedSupplierCount)
	assert.Nil(t, f.ApprovedPrice)
	assert.Equal(t, "02", f.ApprovedPriceLabel)
	assert.InDelta(t, 1320, f.RequiredQty, 1e-6) // 1000 × 1.2 + 10%
	assert.InDelta(t, 1320, f.BalanceQty, 1e-6)
	assert.Equal(t, "", f.BookingID)
	assert.Equal(t, "Waiting for Booking", f.Status)

	tr := rows["T1-BBBB"]
	assert.Equal(t, "Etasia", tr.ApprovedSupplier)
	require.NotNil(t, tr.ApprovedPrice)
	assert.InDelta(t, 0.5, *tr.ApprovedPrice, 1e-9)
	assert.InDelta(t, 2060, tr.RequiredQty, 1e-6) // 1000 × 2 + 3%

	book := func(body map[string]any, want int) {
		t.Helper()
		sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, "/materials-bookings?scope=all", body), want)
	}
	// One booking: its own BKN number, saved.
	book(map[string]any{"itemId": trim, "supplierId": 1, "qty": 1000, "deliveryDate": "2027-01-15"}, http.StatusCreated)
	tr = list()["T1-BBBB"]
	assert.Regexp(t, regexp.MustCompile(`^BKN-\d{4}$`), tr.BookingID)
	assert.InDelta(t, 1000, tr.BookingQty, 1e-6)
	assert.InDelta(t, 1060, tr.BalanceQty, 1e-6)
	assert.Equal(t, "Waiting Supplier", tr.Status)
	var saved models.MaterialBooking
	require.NoError(t, config.DB.Where("item_id = ?", trim).First(&saved).Error)
	assert.Equal(t, tr.BookingID, saved.BookingNo)
	assert.InDelta(t, 500, saved.Value, 1e-6)

	// More than the balance, or a supplier the line was not awarded to.
	book(map[string]any{"itemId": trim, "supplierId": 1, "qty": 1061}, http.StatusUnprocessableEntity)
	book(map[string]any{"itemId": trim, "supplierId": 2, "qty": 10}, http.StatusUnprocessableEntity)
	// A line not ready for booking.
	book(map[string]any{"itemId": noCad, "supplierId": 1, "qty": 1}, http.StatusNotFound)

	// Several bookings: Booked-<count>.
	book(map[string]any{"itemId": fabric.ID, "supplierId": 1, "qty": 700}, http.StatusCreated)
	book(map[string]any{"itemId": fabric.ID, "supplierId": 2, "qty": 620}, http.StatusCreated)
	f = list()["F1-AAAA"]
	assert.Equal(t, "Booked-02", f.BookingID)
	assert.InDelta(t, 0, f.BalanceQty, 1e-6)

	// The supplier confirms both: Booked.
	require.NoError(t, config.DB.Model(&models.MaterialBooking{}).Where("item_id = ?", fabric.ID).
		UpdateColumn("status", models.MaterialBookingStatusBooked).Error)
	assert.Equal(t, "Booked", list()["F1-AAAA"].Status)

	// The line's detail lists each booking.
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet,
		fmt.Sprintf("/materials-bookings/items/%d?scope=all", fabric.ID), nil), http.StatusOK)
	var detail materialsBookingRowJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &detail))
	require.Len(t, detail.Bookings, 2)
	assert.NotEqual(t, detail.Bookings[0].BookingNo, detail.Bookings[1].BookingNo)

	// The Status column filters on the server.
	page := serverList[materialsBookingRowJSON](t, router, issuer, "/materials-bookings/items/list", url.Values{
		"scope": {"all"}, "filters": {`[{"col":"status","values":["Booked"]}]`},
	})
	require.Len(t, page.Items, 1)
	assert.Equal(t, "F1-AAAA", page.Items[0].Usn)
}

func TestMaterialBookingIDLabel(t *testing.T) {
	assert.Equal(t, "", models.MaterialBookingIDLabel(nil))
	assert.Equal(t, "BKN-4512", models.MaterialBookingIDLabel([]string{"BKN-4512"}))
	assert.Equal(t, "Booked-04", models.MaterialBookingIDLabel([]string{"a", "b", "c", "d"}))
}
