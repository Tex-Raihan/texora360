package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/listquery"
	"backend2/internal/rbac"
	"backend2/models"
)

type portalPiJSON struct {
	ID       uint   `json:"id"`
	PiNumber string `json:"piNumber"`
	Status   string `json:"status"`
	Currency string `json:"currency"`
	Lines    []struct {
		BookingNo string  `json:"bookingNo"`
		Usn       string  `json:"usn"`
		Qty       float64 `json:"qty"`
		Value     float64 `json:"value"`
	} `json:"lines"`
	Documents    []models.SupplierPIDocument `json:"documents"`
	LinesValue   float64                     `json:"linesValue"`
	ChargesValue float64                     `json:"chargesValue"`
	TotalValue   float64                     `json:"totalValue"`
	SubmittedAt  *string                     `json:"submittedAt"`
}

func TestSupplierPortalPis(t *testing.T) {
	router, issuer, _, event, asSupplier := portalBidSetup(t)
	require.NoError(t, config.DB.AutoMigrate(&models.Uploader{}, &models.FabricReview{}, &models.TrimsReview{}))
	portal := router.Group("/supplier-portal")
	portal.Use(authz.StrictAuthMiddleware(issuer), authz.RequireRole(rbac.RoleSupplier))
	controllers.MountPortalPis(portal)
	controllers.MountPortalMaterialBookings(portal)
	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer), authz.DenyRole(rbac.RoleSupplier))
	controllers.MountStaffPis(staff)

	var item models.Item
	require.NoError(t, config.DB.Where("usn = ?", "F1-AAAA").First(&item).Error)
	button := seedLine(t, 1, "trim", "T1-BBBB", "Button", 10, 0.5, true)
	quotation := models.BidQuotation{BiddingEventID: event.ID, Code: "PQ-0001",
		Status: models.BidQuotationStatusApproved, Currency: "USD"}
	require.NoError(t, config.DB.Create(&quotation).Error)
	award := models.BidQuotationAward{BidQuotationID: quotation.ID, ItemID: item.ID, SupplierID: 1,
		SupplierName: "Etasia", Qty: 10, ApprovedPrice: 1.5, Value: 15}
	require.NoError(t, config.DB.Create(&award).Error)
	book := func(no string, itemID, supplier uint, status, currency string) uint {
		b := models.MaterialBooking{BookingNo: no, ItemID: itemID, CostSheetID: 1, BidQuotationAwardID: award.ID,
			SupplierID: supplier, Status: status, Qty: 4, UnitPrice: 1.5, Value: 6, Currency: currency, Unit: "MTR",
			PaymentTerm: "LC 90 days", DeliveryDate: "2027-01-15"}
		require.NoError(t, config.DB.Create(&b).Error)
		return b.ID
	}
	const booked = models.MaterialBookingStatusBooked
	first := book("BKN-1001", item.ID, 1, booked, "USD")
	second := book("BKN-1002", item.ID, 1, booked, "USD") // the same item again
	third := book("BKN-1003", button, 1, booked, "USD")
	euro := book("BKN-1004", button, 1, booked, "EUR")
	waiting := book("BKN-1005", item.ID, 1, models.MaterialBookingStatusWaitingSupplier, "USD")
	others := book("BKN-2001", item.ID, 2, booked, "USD")

	type line = map[string]any
	body := func(number string, submit bool, change map[string]any, lines ...line) map[string]any {
		b := map[string]any{"submit": submit, "piNumber": number, "piDate": "2026-12-16", "validUntil": "2027-01-16",
			"deliveryDate": "2027-01-10", "paymentTerm": "LC 90 days", "terms": "As agreed", "lines": lines}
		for k, v := range change {
			b[k] = v
		}
		return b
	}
	send := func(method, path string, b map[string]any, status int) portalPiJSON {
		t.Helper()
		w := sapDo(t, router, asSupplier(etasiaUser, method, "/supplier-portal/pi-submissions"+path, b), status)
		var pi portalPiJSON
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &pi))
		return pi
	}
	path := func(id uint) string { return fmt.Sprintf("/%d", id) }
	list := func(query url.Values) listquery.Page[map[string]any] {
		t.Helper()
		w := sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, "/supplier-portal/pi-submissions/list?"+query.Encode(), nil), http.StatusOK)
		var page listquery.Page[map[string]any]
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
		return page
	}
	statuses := func() map[string]string {
		out := map[string]string{}
		for _, r := range list(url.Values{}).Items {
			out[r["bookingId"].(string)] = r["piStatus"].(string)
		}
		return out
	}
	full := func(id uint) line { return line{"bookingId": id, "qty": 4} }

	// Only its own confirmed bookings are listed.
	assert.Equal(t, map[string]string{"BKN-1001": "Pending PI", "BKN-1002": "Pending PI",
		"BKN-1003": "Pending PI", "BKN-1004": "Pending PI"}, statuses())

	// Refused, whatever else is right.
	for name, tc := range map[string]map[string]any{
		"no lines":          body("PI-1", true, nil),
		"no number":         body(" ", true, nil, full(first)),
		"no terms":          body("PI-1", true, map[string]any{"terms": ""}, full(first)),
		"no date":           body("PI-1", true, map[string]any{"piDate": ""}, full(first)),
		"bad date":          body("PI-1", false, map[string]any{"piDate": "16/12/2026"}, full(first)),
		"expired":           body("PI-1", true, map[string]any{"validUntil": "2026-12-01"}, full(first)),
		"too much":          body("PI-1", true, nil, line{"bookingId": first, "qty": 4.5}),
		"no qty":            body("PI-1", true, nil, line{"bookingId": first, "qty": 0}),
		"negative qty":      body("PI-1", false, nil, line{"bookingId": first, "qty": -1}),
		"twice":             body("PI-1", true, nil, full(first), full(first)),
		"two currencies":    body("PI-1", true, nil, full(first), full(euro)),
		"not confirmed":     body("PI-1", true, nil, full(waiting)),
		"another's booking": body("PI-1", true, nil, full(others)),
		"unnamed charge":    body("PI-1", true, map[string]any{"charges": []line{{"amount": 5}}}, full(first)),
		"foreign document": body("PI-1", true, map[string]any{"documents": []line{
			{"name": "PI.pdf", "url": "https://evil.example/x"}}}, full(first)),
	} {
		t.Run(name, func(t *testing.T) { send(http.MethodPost, "", tc, http.StatusUnprocessableEntity) })
	}
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, "/supplier-portal/pi-submissions", body("PI-1", true, nil, full(first))), http.StatusForbidden)
	assert.Equal(t, "Pending PI", statuses()["BKN-1001"])

	// A draft may be incomplete. It holds its booking, and staff don't see it.
	draft := send(http.MethodPost, "", map[string]any{"lines": []line{{"bookingId": first, "qty": 0}}}, http.StatusCreated)
	assert.Equal(t, "Draft", draft.Status)
	assert.Equal(t, "Draft", statuses()["BKN-1001"])
	send(http.MethodPost, "", body("PI-9", true, nil, full(first)), http.StatusConflict)
	staffGet := fmt.Sprintf("/supplier-pis/%d", draft.ID)
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, staffGet, nil), http.StatusNotFound)
	var records []models.PI
	require.NoError(t, config.DB.Find(&records).Error)
	assert.Empty(t, records)
	// Nor does another supplier, who can't change it either.
	sapDo(t, router, asSupplier(tropicalUser, http.MethodGet, "/supplier-portal/pi-submissions"+path(draft.ID), nil), http.StatusNotFound)
	sapDo(t, router, asSupplier(tropicalUser, http.MethodPut, "/supplier-portal/pi-submissions"+path(draft.ID), body("X", true, nil, full(others))), http.StatusNotFound)

	// Submitted as a bulk PI, with a charge and a document it uploaded.
	upload := models.Uploader{FilePath: "https://files.example/pi.pdf", FileName: "pi.pdf"}
	upload.OUId = etasiaUser
	require.NoError(t, config.DB.Create(&upload).Error)
	sent := send(http.MethodPut, path(draft.ID), body("PI-100", true, map[string]any{
		"charges":   []line{{"name": "Freight", "amount": 2.5}},
		"documents": []line{{"name": "pi.pdf", "url": upload.FilePath}},
	}, full(first), line{"bookingId": second, "qty": 2}, full(third)), http.StatusOK)
	assert.Equal(t, draft.ID, sent.ID)
	assert.Equal(t, "Submitted", sent.Status)
	assert.Equal(t, "USD", sent.Currency)
	assert.NotNil(t, sent.SubmittedAt)
	assert.Equal(t, []float64{15, 2.5, 17.5}, []float64{sent.LinesValue, sent.ChargesValue, sent.TotalValue})
	require.Len(t, sent.Lines, 3)
	assert.Equal(t, 3.0, sent.Lines[1].Value)
	require.Len(t, sent.Documents, 1)
	assert.Equal(t, map[string]string{"BKN-1001": "Submitted", "BKN-1002": "Submitted",
		"BKN-1003": "Submitted", "BKN-1004": "Pending PI"}, statuses())

	// Filtered on the server.
	page := list(url.Values{"filters": {`[{"col":"piStatus","values":["Pending PI"]}]`}})
	require.Len(t, page.Items, 1)
	assert.EqualValues(t, 4, page.UnfilteredCount)

	// Sent once.
	send(http.MethodPut, path(draft.ID), body("PI-101", false, nil, full(first)), http.StatusConflict)
	// Its number is taken, whatever the case.
	send(http.MethodPost, "", body("pi-100", false, nil, full(euro)), http.StatusConflict)

	// Staff see it in PI Management, one record per item.
	type record struct {
		PiNumber     string  `json:"piNumber"`
		Usn          string  `json:"usn"`
		Qty          float64 `json:"qty"`
		Value        float64 `json:"value"`
		Status       string  `json:"status"`
		SupplierPiID uint    `json:"supplierPiId"`
	}
	pis := serverList[record](t, router, issuer, "/pis/list", url.Values{"sort": {"usn"}})
	assert.ElementsMatch(t, []record{
		{"PI-100", "F1-AAAA", 6, 9, "Pending Audit", sent.ID},
		{"PI-100", "T1-BBBB", 4, 6, "Pending Audit", sent.ID},
	}, pis.Items)
	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, staffGet, nil), http.StatusOK)
	var seen portalPiJSON
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &seen))
	assert.Equal(t, "Pending Audit", seen.Status)
	seen.Status = sent.Status
	assert.Equal(t, sent, seen)

	// Another supplier's same number on the same item can't be recorded; the
	// save leaves nothing behind.
	sapDo(t, router, asSupplier(tropicalUser, http.MethodPost, "/supplier-portal/pi-submissions", body("PI-100", true, nil, full(others))), http.StatusConflict)
	var count int64
	require.NoError(t, config.DB.Model(&models.SupplierPI{}).Count(&count).Error)
	assert.EqualValues(t, 1, count)
	require.NoError(t, config.DB.Model(&models.SupplierPILine{}).Count(&count).Error)
	assert.EqualValues(t, 3, count)

	// What is left to issue a PI for.
	w = sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, "/supplier-portal/pi-submissions/bookings", nil), http.StatusOK)
	var left []map[string]any
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &left))
	require.Len(t, left, 1)
	assert.Equal(t, "BKN-1004", left[0]["bookingNo"])

	// Audit passes it on, the CEO returns it with a reason.
	decide := func(role, decision string, revision int, comment string, status int) {
		t.Helper()
		sapDo(t, router, authedRequest(issuer, 9, role, http.MethodPost, staffGet+"/"+decision,
			line{"revision": revision, "comment": comment}), status)
	}
	decide("Audit", "audit/approve", 1, "internal", http.StatusOK)
	assert.Equal(t, "Submitted", statuses()["BKN-1001"], "its supplier is not told of the stages")
	send(http.MethodPut, path(draft.ID), body("PI-100", true, nil, full(first)), http.StatusConflict)
	decide("CEO", "ceo/return", 1, "Wrong bank", http.StatusOK)
	assert.Equal(t, "Returned", statuses()["BKN-1001"])
	returned := func() map[string]any {
		t.Helper()
		w := sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, "/supplier-portal/pi-submissions"+path(draft.ID), nil), http.StatusOK)
		var pi map[string]any
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &pi))
		return pi
	}()
	assert.Equal(t, "Wrong bank", returned["returnReason"])
	assert.NotContains(t, returned, "steps", "the approvers' names and comments are the staff's")

	// The supplier works on it, then sends it again: without the third
	// booking, which is free again, and under a new number.
	saved := send(http.MethodPut, path(draft.ID), body("PI-100A", false, nil, full(first), full(second)), http.StatusOK)
	assert.Equal(t, "Returned", saved.Status)
	decide("Audit", "audit/approve", 1, "", http.StatusConflict)
	again := send(http.MethodPut, path(draft.ID), body("PI-100A", true, map[string]any{
		"documents": []line{{"name": "pi.pdf", "url": upload.FilePath}}}, full(first), full(second)), http.StatusOK)
	assert.Equal(t, "Submitted", again.Status)
	assert.Equal(t, "Pending PI", statuses()["BKN-1003"])
	pis = serverList[record](t, router, issuer, "/pis/list", url.Values{})
	assert.Equal(t, []record{{"PI-100A", "F1-AAAA", 8, 12, "Pending Audit", sent.ID}}, pis.Items)
	decide("Audit", "audit/approve", 1, "", http.StatusConflict) // not what Audit saw
	decide("Audit", "audit/approve", 2, "", http.StatusOK)
	decide("CEO", "ceo/approve", 2, "", http.StatusOK)
	assert.Equal(t, "Approved", statuses()["BKN-1001"])
	send(http.MethodPut, path(draft.ID), body("PI-100A", true, nil, full(first)), http.StatusConflict)
}
