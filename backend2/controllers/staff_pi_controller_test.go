package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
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

// A merchandiser enters the PIs that come outside the portal.
func TestStaffPis(t *testing.T) {
	router, issuer, _, event, asSupplier := portalBidSetup(t)
	require.NoError(t, config.DB.AutoMigrate(&models.FabricReview{}, &models.TrimsReview{}, &models.Uploader{}))
	portal := router.Group("/supplier-portal")
	portal.Use(authz.StrictAuthMiddleware(issuer), authz.RequireRole(rbac.RoleSupplier))
	controllers.MountPortalPis(portal)
	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer), authz.DenyRole(rbac.RoleSupplier))
	controllers.MountMaterialsBooking(staff)
	controllers.MountStaffPis(staff)

	// The trim needs 1000 PCS, awarded to Etasia at 0.5. CAD has not approved
	// the lining.
	require.NoError(t, config.DB.Exec(`UPDATE cost_sheets SET qty = 1000 WHERE id = 1`).Error)
	trim := seedLine(t, 1, "trim", "T1-BBBB", "Button", 0, 0.5, true)
	require.NoError(t, config.DB.Exec(`UPDATE items SET yy = 1, wastage = 0, um = 'PCS' WHERE id = ?`, trim).Error)
	noCad := seedLine(t, 1, "trim", "T1-CCCC", "Lining", 0, 1, true)
	now := time.Now()
	require.NoError(t, config.DB.Create(&models.TrimsReview{ItemID: trim, CostSheetID: 1, Approved: true,
		SubmittedAt: &now, Status: models.ReviewStatusCadApproved}).Error)
	quotation := models.BidQuotation{BiddingEventID: event.ID, Code: "PQ-0001",
		Status: models.BidQuotationStatusApproved, Currency: "USD", ApprovedAt: &now}
	require.NoError(t, config.DB.Create(&quotation).Error)
	for _, a := range []models.BidQuotationAward{
		{ItemID: trim, SupplierID: 1, SupplierName: "Etasia", Qty: 1000, ApprovedPrice: 0.5},
		{ItemID: noCad, SupplierID: 1, SupplierName: "Etasia", Qty: 10, ApprovedPrice: 1},
	} {
		a.BidQuotationID, a.Value = quotation.ID, a.Qty*a.ApprovedPrice
		require.NoError(t, config.DB.Create(&a).Error)
	}

	do := func(method, path string, body any, status int, out any) {
		t.Helper()
		w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", method, path+"?scope=all", body), status)
		if out != nil {
			require.NoError(t, json.Unmarshal(w.Body.Bytes(), out))
		}
	}
	type waiting struct {
		ItemID     uint    `json:"itemId"`
		SupplierID uint    `json:"supplierId"`
		BookingID  uint    `json:"bookingId"`
		BookingNo  string  `json:"bookingNo"`
		Qty        float64 `json:"qty"`
	}
	awaiting := func() []waiting {
		t.Helper()
		var out []waiting
		do(http.MethodGet, "/supplier-pis/awaiting", nil, http.StatusOK, &out)
		return out
	}
	type line = map[string]any
	body := func(number string, change map[string]any, lines ...line) map[string]any {
		b := map[string]any{"supplierId": 1, "piNumber": number, "piDate": "2026-12-10", "receivedDate": "2026-12-16",
			"receivedVia": "email", "paymentTerm": "LC 90 days", "lines": lines}
		for k, v := range change {
			b[k] = v
		}
		return b
	}
	good := line{"itemId": trim, "qty": 400, "value": 200}

	assert.Equal(t, []waiting{{ItemID: trim, SupplierID: 1, Qty: 1000}}, awaiting())

	for name, tc := range map[string]map[string]any{
		"no number":      body("", nil, good),
		"no date":        body("E-1", map[string]any{"piDate": ""}, good),
		"no source":      body("E-1", map[string]any{"receivedVia": ""}, good),
		"early receipt":  body("E-1", map[string]any{"receivedDate": "2026-12-01"}, good),
		"no term":        body("E-1", map[string]any{"paymentTerm": " "}, good),
		"no supplier":    body("E-1", map[string]any{"supplierId": 0}, good),
		"wrong supplier": body("E-1", map[string]any{"supplierId": 2}, good),
		"no items":       body("E-1", nil),
		"twice":          body("E-1", nil, good, good),
		"no qty":         body("E-1", nil, line{"itemId": trim, "qty": 0, "value": 200}),
		"no value":       body("E-1", nil, line{"itemId": trim, "qty": 400}),
		"not approved":   body("E-1", nil, line{"itemId": noCad, "qty": 1, "value": 1}),
		"no booking":     body("E-1", nil, line{"itemId": trim, "bookingId": 999, "qty": 1, "value": 1}),
		"foreign document": body("E-1", map[string]any{"documents": []line{
			{"name": "PI.pdf", "url": "https://evil.example/x"}}}, good),
	} {
		t.Run(name, func(t *testing.T) {
			do(http.MethodPost, "/supplier-pis", tc, http.StatusUnprocessableEntity, nil)
		})
	}
	// A supplier can't use it.
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPost, "/supplier-pis", body("E-1", nil, good)), http.StatusForbidden)

	// Without a booking: its own price is kept next to the approved one.
	type savedPi struct {
		ID           uint    `json:"id"`
		SupplierName string  `json:"supplierName"`
		Status       string  `json:"status"`
		Currency     string  `json:"currency"`
		ReceivedVia  string  `json:"receivedVia"`
		Remarks      string  `json:"remarks"`
		TotalValue   float64 `json:"totalValue"`
		Lines        []struct {
			BookingNo     string  `json:"bookingNo"`
			Usn           string  `json:"usn"`
			Unit          string  `json:"unit"`
			PiItemName    string  `json:"piItemName"`
			Qty           float64 `json:"qty"`
			UnitPrice     float64 `json:"unitPrice"`
			ApprovedPrice float64 `json:"approvedPrice"`
		} `json:"lines"`
	}
	var pi savedPi
	do(http.MethodPost, "/supplier-pis", body("E-1", map[string]any{"charges": []line{{"name": "Freight", "amount": 5}}},
		line{"itemId": trim, "qty": 400, "value": 240, "piItemName": "Btn 18L"}), http.StatusCreated, &pi)
	assert.Equal(t, "Etasia", pi.SupplierName)
	assert.Equal(t, "Submitted", pi.Status)
	assert.Equal(t, "USD", pi.Currency)
	assert.Equal(t, "email", pi.ReceivedVia)
	assert.Equal(t, 245.0, pi.TotalValue)
	require.Len(t, pi.Lines, 1)
	l := pi.Lines[0]
	assert.Equal(t, []string{"", "T1-BBBB", "PCS", "Btn 18L"}, []string{l.BookingNo, l.Usn, l.Unit, l.PiItemName})
	assert.Equal(t, []float64{400, 0.6, 0.5}, []float64{l.Qty, l.UnitPrice, l.ApprovedPrice})
	var again savedPi
	do(http.MethodGet, fmt.Sprintf("/supplier-pis/%d", pi.ID), nil, http.StatusOK, &again)
	assert.Equal(t, pi, again)
	do(http.MethodPost, "/supplier-pis", body("e-1", nil, good), http.StatusConflict, nil)

	// It is in PI Management, and its goods no longer need booking.
	pis := serverList[map[string]any](t, router, issuer, "/pis/list", url.Values{})
	require.Len(t, pis.Items, 1)
	assert.Equal(t, "E-1", pis.Items[0]["piNumber"])
	assert.EqualValues(t, pi.ID, pis.Items[0]["supplierPiId"])
	var row struct {
		BookingQty float64 `json:"bookingQty"`
		BalanceQty float64 `json:"balanceQty"`
		Status     string  `json:"status"`
		DirectPis  []struct {
			PiNumber string  `json:"piNumber"`
			Qty      float64 `json:"qty"`
		} `json:"directPis"`
	}
	do(http.MethodGet, fmt.Sprintf("/materials-bookings/items/%d", trim), nil, http.StatusOK, &row)
	assert.Equal(t, []float64{400, 600}, []float64{row.BookingQty, row.BalanceQty})
	assert.Equal(t, "Partially Booked", row.Status)
	require.Len(t, row.DirectPis, 1)
	assert.Equal(t, "E-1", row.DirectPis[0].PiNumber)
	do(http.MethodPost, "/materials-bookings", line{"itemId": trim, "supplierId": 1, "qty": 601}, http.StatusUnprocessableEntity, nil)

	// For a booking the supplier has not answered: the PI is its answer.
	do(http.MethodPost, "/materials-bookings", line{"itemId": trim, "supplierId": 1, "qty": 500}, http.StatusCreated, nil)
	var booking models.MaterialBooking
	require.NoError(t, config.DB.First(&booking).Error)
	assert.Equal(t, []waiting{
		{ItemID: trim, SupplierID: 1, BookingID: booking.ID, BookingNo: booking.BookingNo, Qty: 500},
		{ItemID: trim, SupplierID: 1, Qty: 100},
	}, awaiting())
	onBooking := line{"itemId": trim, "bookingId": booking.ID, "qty": 500, "value": 250}
	var second savedPi
	do(http.MethodPost, "/supplier-pis", body("E-2", map[string]any{"receivedVia": "supplier_erp", "remarks": "internal"}, onBooking), http.StatusCreated, &second)
	assert.Equal(t, booking.BookingNo, second.Lines[0].BookingNo)
	require.NoError(t, config.DB.First(&booking, booking.ID).Error)
	assert.Equal(t, models.MaterialBookingStatusBooked, booking.Status)
	assert.NotNil(t, booking.RespondedAt)
	do(http.MethodPost, "/supplier-pis", body("E-3", nil, onBooking), http.StatusConflict, nil)
	assert.Equal(t, []waiting{{ItemID: trim, SupplierID: 1, Qty: 100}}, awaiting())

	// The supplier sees the PI on its booking, without the staff's note.
	w := sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, fmt.Sprintf("/supplier-portal/pi-submissions/%d", second.ID), nil), http.StatusOK)
	var theirs savedPi
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &theirs))
	assert.Equal(t, "Submitted", theirs.Status)
	assert.Empty(t, theirs.Remarks)

	// A rejected booking can't have a PI.
	do(http.MethodPost, "/materials-bookings", line{"itemId": trim, "supplierId": 1, "qty": 100}, http.StatusCreated, nil)
	var last models.MaterialBooking
	require.NoError(t, config.DB.Last(&last).Error)
	require.NoError(t, config.DB.Model(&last).UpdateColumn("status", models.MaterialBookingStatusSupplierRejected).Error)
	do(http.MethodPost, "/supplier-pis", body("E-4", nil, line{"itemId": trim, "bookingId": last.ID, "qty": 100, "value": 50}), http.StatusConflict, nil)

	// More than what is left is taken as the PI says it.
	do(http.MethodPost, "/supplier-pis", body("E-5", nil, line{"itemId": trim, "qty": 150, "value": 75}), http.StatusCreated, nil)
	do(http.MethodGet, fmt.Sprintf("/materials-bookings/items/%d", trim), nil, http.StatusOK, &row)
	assert.Equal(t, -50.0, row.BalanceQty)
	assert.Equal(t, "Booked", row.Status)
	assert.Empty(t, awaiting())
}
