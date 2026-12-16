package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authz"
	"backend2/internal/rbac"
	"backend2/models"
)

func TestSupplierPortalBookings_ConfirmAndReject(t *testing.T) {
	router, issuer, _, event, asSupplier := portalBidSetup(t)
	portal := router.Group("/supplier-portal")
	portal.Use(authz.StrictAuthMiddleware(issuer), authz.RequireRole(rbac.RoleSupplier))
	controllers.MountPortalMaterialBookings(portal)

	var item models.Item
	require.NoError(t, config.DB.Where("usn = ?", "F1-AAAA").First(&item).Error)
	quotation := models.BidQuotation{BiddingEventID: event.ID, Code: "PQ-0001",
		Status: models.BidQuotationStatusApproved, Currency: "USD"}
	require.NoError(t, config.DB.Create(&quotation).Error)
	award := models.BidQuotationAward{BidQuotationID: quotation.ID, ItemID: item.ID, SupplierID: 1,
		SupplierName: "Etasia", Qty: 10, ApprovedPrice: 1.5, Value: 15}
	require.NoError(t, config.DB.Create(&award).Error)
	book := func(no string, supplier uint) uint {
		b := models.MaterialBooking{BookingNo: no, ItemID: item.ID, CostSheetID: 1, BidQuotationAwardID: award.ID,
			SupplierID: supplier, Status: models.MaterialBookingStatusWaitingSupplier,
			Qty: 4, UnitPrice: 1.5, Value: 6, Currency: "USD", Unit: "MTR", DeliveryDate: "2027-01-15"}
		require.NoError(t, config.DB.Create(&b).Error)
		return b.ID
	}
	first, second, other := book("BKN-1001", 1), book("BKN-1002", 1), book("BKN-2001", 2)

	type row struct {
		ID           uint    `json:"id"`
		BookingNo    string  `json:"bookingNo"`
		BidID        string  `json:"bidId"`
		Buyer        string  `json:"buyer"`
		Qty          float64 `json:"qty"`
		Status       string  `json:"status"`
		RejectReason string  `json:"rejectReason"`
		RespondedAt  *string `json:"respondedAt"`
	}
	path := func(id uint, action string) string {
		return fmt.Sprintf("/supplier-portal/material-bookings/%d%s", id, action)
	}
	decode := func(w *httptest.ResponseRecorder) row {
		var r row
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &r))
		return r
	}

	// Only its own bookings.
	w := sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, "/supplier-portal/material-bookings/list", nil), http.StatusOK)
	var page struct {
		Items []row `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &page))
	require.Len(t, page.Items, 2)
	for _, r := range page.Items {
		assert.NotEqual(t, "BKN-2001", r.BookingNo)
		assert.Equal(t, event.Code, r.BidID)
		assert.Equal(t, "Acme", r.Buyer)
		assert.Equal(t, "Waiting for Confirmation", r.Status)
	}
	sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, path(other, ""), nil), http.StatusNotFound)
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPost, path(other, "/confirm"), nil), http.StatusNotFound)
	// Staff tokens never reach the portal.
	sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodPost, path(first, "/confirm"), nil), http.StatusForbidden)

	// Confirmed once; a second answer is refused and changes nothing.
	confirmed := decode(sapDo(t, router, asSupplier(etasiaUser, http.MethodPost, path(first, "/confirm"), nil), http.StatusOK))
	assert.Equal(t, "Confirmed", confirmed.Status)
	assert.NotNil(t, confirmed.RespondedAt)
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPost, path(first, "/reject"), map[string]any{"reason": "late"}), http.StatusConflict)

	// Rejecting needs a reason.
	sapDo(t, router, asSupplier(etasiaUser, http.MethodPost, path(second, "/reject"), map[string]any{"reason": "  "}), http.StatusBadRequest)
	rejected := decode(sapDo(t, router, asSupplier(etasiaUser, http.MethodPost, path(second, "/reject"),
		map[string]any{"reason": "No stock"}), http.StatusOK))
	assert.Equal(t, "Rejected", rejected.Status)
	assert.Equal(t, "No stock", rejected.RejectReason)

	var saved []models.MaterialBooking
	require.NoError(t, config.DB.Order("id").Find(&saved).Error)
	assert.Equal(t, models.MaterialBookingStatusBooked, saved[0].Status)
	assert.Equal(t, models.MaterialBookingStatusSupplierRejected, saved[1].Status)
	assert.Equal(t, models.MaterialBookingStatusWaitingSupplier, saved[2].Status)

	// Each booking is in the supplier's notifications.
	w = sapDo(t, router, asSupplier(etasiaUser, http.MethodGet, "/supplier-portal/notifications", nil), http.StatusOK)
	assert.Contains(t, w.Body.String(), "BKN-1001")
	assert.NotContains(t, w.Body.String(), "BKN-2001")
}
