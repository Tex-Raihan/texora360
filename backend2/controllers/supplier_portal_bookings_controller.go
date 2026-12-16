package controllers

import (
	"net/http"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/internal/platform/listquery"
	"backend2/internal/sourcing"
	"backend2/models"
)

// Supplier Portal: the material bookings the merchandiser made with the
// signed-in supplier (controllers/materials_booking_controller.go), which
// it confirms or rejects. A supplier only ever reaches its own bookings.
//
//	GET  /supplier-portal/material-bookings/list         (listquery: /values, /export too)
//	GET  /supplier-portal/material-bookings/:id
//	POST /supplier-portal/material-bookings/:id/confirm
//	POST /supplier-portal/material-bookings/:id/reject   {"reason": "..."}
//
// /supplier-portal/bookings/list is a different, older list: the supplier's
// approved prices.

// The booking statuses, as the supplier sees them.
const (
	portalBookingWaiting   = "Waiting for Confirmation"
	portalBookingConfirmed = "Confirmed"
	portalBookingRejected  = "Rejected"
)

const maxBookingRejectReason = 500

// portalBookingRow is one booking as its supplier sees it.
type portalBookingRow struct {
	ID               uint       `json:"id"`
	BookingNo        string     `json:"bookingNo"`
	BidID            string     `json:"bidId"`
	Buyer            string     `json:"buyer"`
	Style            string     `json:"style"`
	Factory          string     `json:"factory"`
	Category         string     `json:"category"`
	Usn              string     `json:"usn"`
	ItemName         string     `json:"itemName"`
	Qty              float64    `json:"qty"`
	Unit             string     `json:"unit"`
	UnitPrice        float64    `json:"unitPrice"`
	Value            float64    `json:"value"`
	Currency         string     `json:"currency"`
	PaymentTerm      string     `json:"paymentTerm"`
	DeliveryLocation string     `json:"deliveryLocation"`
	PartialDelivery  string     `json:"partialDelivery"`
	TransportMode    string     `json:"transportMode"`
	DeliveryDate     string     `json:"deliveryDate"`
	BookedAt         time.Time  `json:"bookedAt"`
	Status           string     `json:"status"`
	RejectReason     string     `json:"rejectReason"`
	RespondedAt      *time.Time `json:"respondedAt"`
	// The PI the booking is on (supplier_portal_pi_controller.go), if any.
	PiID          *uint      `json:"piId"`
	PiNumber      string     `json:"piNumber"`
	PiStatus      string     `json:"piStatus"`
	PiReceivedVia string     `json:"-"`
	PiSubmittedAt *time.Time `json:"piSubmittedAt"`
}

var portalMaterialBookingListSpec = listquery.RowSpec[portalBookingRow]{
	Columns: []listquery.RowColumn[portalBookingRow]{
		{Key: "bookingNo", Label: "Booking ID", Get: func(r portalBookingRow) any { return r.BookingNo }},
		{Key: "bidId", Label: "Reference Bid ID", Get: func(r portalBookingRow) any { return r.BidID }},
		{Key: "buyer", Label: "Buyer", Get: func(r portalBookingRow) any { return r.Buyer }},
		{Key: "itemName", Label: "Item Name", Get: func(r portalBookingRow) any { return r.ItemName }},
		{Key: "factory", Label: "Factory", Get: func(r portalBookingRow) any { return r.Factory }},
		{Key: "bookedAt", Label: "Booking Date", Type: listquery.Date, Get: func(r portalBookingRow) any { return r.BookedAt.Format(time.RFC3339) }},
		{Key: "qty", Label: "Booking Qty", Type: listquery.Number, Get: func(r portalBookingRow) any { return r.Qty }},
		{Key: "unit", Label: "UM", Get: func(r portalBookingRow) any { return r.Unit }},
		{Key: "deliveryDate", Label: "Delivery Date", Type: listquery.Date, Get: func(r portalBookingRow) any { return r.DeliveryDate }},
		{Key: "status", Label: "Status", Get: func(r portalBookingRow) any { return r.Status }},
	},
	SearchKeys: []string{"bookingNo", "bidId", "buyer", "itemName", "factory", "status"},
}

// MountPortalMaterialBookings registers the supplier's bookings on the
// portal group.
func MountPortalMaterialBookings(portal gin.IRoutes) {
	listquery.Mount(portal, "/material-bookings/list", portalMaterialBookingListSpec, "Bookings",
		func(c *gin.Context, _ bool) ([]portalBookingRow, bool) {
			_, me, ok := loadPortalBidder(c)
			if !ok {
				return nil, false
			}
			rows, err := portalBookingRows(config.DB, me.ID, nil)
			if err != nil {
				writeServiceError(c, err)
				return nil, false
			}
			return rows, true
		})
	portal.GET("/material-bookings/:id", GetMyMaterialBooking)
	portal.POST("/material-bookings/:id/confirm", ConfirmMyMaterialBooking)
	portal.POST("/material-bookings/:id/reject", RejectMyMaterialBooking)
}

// portalBookingRows is supplierID's bookings (only booking id when set),
// newest first.
func portalBookingRows(db *gorm.DB, supplierID uint, id *uint) ([]portalBookingRow, error) {
	rows := []portalBookingRow{}
	query := db.Table("material_bookings AS b").
		Select(`b.id, b.booking_no, event.code AS bid_id, sheet.buyer, sheet.style, orderbook.factory,
			item.category, item.usn, item.item_name, b.qty, b.unit, b.unit_price, b.value, b.currency,
			b.payment_term, b.delivery_location, b.partial_delivery, b.transport_mode, b.delivery_date,
			b.created_at AS booked_at, b.status, b.reject_reason, b.responded_at,
			spi.id AS pi_id, COALESCE(spi.pi_number, '') AS pi_number, COALESCE(spi.status, '') AS pi_status,
			COALESCE(spi.received_via, '') AS pi_received_via,
			spi.submitted_at AS pi_submitted_at`).
		Joins("JOIN items AS item ON item.id = b.item_id").
		Joins("JOIN cost_sheets AS sheet ON sheet.id = b.cost_sheet_id").
		Joins("LEFT JOIN orderbook AS orderbook ON orderbook.id = sheet.order_book_id").
		Joins("LEFT JOIN bid_quotation_awards AS award ON award.id = b.bid_quotation_award_id").
		Joins("LEFT JOIN bid_quotations AS quotation ON quotation.id = award.bid_quotation_id").
		Joins("LEFT JOIN bidding_events AS event ON event.id = quotation.bidding_event_id").
		Joins("LEFT JOIN supplier_pi_lines AS pi_line ON pi_line.material_booking_id = b.id").
		Joins("LEFT JOIN supplier_pis AS spi ON spi.id = pi_line.supplier_pi_id").
		Where("b.deleted_at IS NULL AND b.supplier_id = ?", supplierID).
		Order("b.created_at DESC, b.id DESC")
	if id != nil {
		query = query.Where("b.id = ?", *id)
	}
	if err := query.Scan(&rows).Error; err != nil {
		return nil, err
	}
	for i := range rows {
		rows[i].Category = sourcing.SectionLabel(rows[i].Category)
		rows[i].PiStatus = portalPiStatus(rows[i].PiStatus, rows[i].PiReceivedVia)
		switch rows[i].Status {
		case models.MaterialBookingStatusWaitingSupplier:
			rows[i].Status = portalBookingWaiting
		case models.MaterialBookingStatusBooked:
			rows[i].Status = portalBookingConfirmed
		case models.MaterialBookingStatusSupplierRejected:
			rows[i].Status = portalBookingRejected
		}
	}
	return rows, nil
}

// myMaterialBooking is the supplier's booking :id; a 404 is written when it
// does not exist or is another supplier's.
func myMaterialBooking(c *gin.Context, supplierID uint) (portalBookingRow, bool) {
	raw, err := strconv.ParseUint(c.Param("id"), 10, 32)
	if err != nil || raw == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "id must be a positive integer")
		return portalBookingRow{}, false
	}
	id := uint(raw)
	rows, err := portalBookingRows(config.DB, supplierID, &id)
	if err != nil {
		writeServiceError(c, err)
		return portalBookingRow{}, false
	}
	if len(rows) == 0 {
		httpx.Fail(c, http.StatusNotFound, "not_found", "booking not found")
		return portalBookingRow{}, false
	}
	return rows[0], true
}

// GetMyMaterialBooking is one of the supplier's bookings.
func GetMyMaterialBooking(c *gin.Context) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	if row, ok := myMaterialBooking(c, me.ID); ok {
		httpx.OK(c, row)
	}
}

// ConfirmMyMaterialBooking accepts a waiting booking.
func ConfirmMyMaterialBooking(c *gin.Context) {
	answerMyMaterialBooking(c, models.MaterialBookingStatusBooked, "")
}

// RejectMyMaterialBooking turns a waiting booking down, with a reason for
// the merchandiser. Its qty goes back to the line's balance.
func RejectMyMaterialBooking(c *gin.Context) {
	var req struct {
		Reason string `json:"reason"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	reason := strings.TrimSpace(req.Reason)
	switch {
	case reason == "":
		httpx.Fail(c, http.StatusBadRequest, "reason_required", "a reason is required to reject a booking")
		return
	case utf8.RuneCountInString(reason) > maxBookingRejectReason:
		httpx.Fail(c, http.StatusBadRequest, "reason_too_long", "the reason can be at most 500 characters")
		return
	}
	answerMyMaterialBooking(c, models.MaterialBookingStatusSupplierRejected, reason)
}

// answerMyMaterialBooking moves a waiting booking to status. The status is
// checked by the UPDATE itself, so of two answers at once only one lands.
func answerMyMaterialBooking(c *gin.Context, status, reason string) {
	claims, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	row, ok := myMaterialBooking(c, me.ID)
	if !ok {
		return
	}
	now := time.Now()
	// UpdateColumns: the model's BeforeUpdate hook validates a whole booking.
	result := config.DB.Model(&models.MaterialBooking{}).
		Where("id = ? AND supplier_id = ? AND status = ?", row.ID, me.ID, models.MaterialBookingStatusWaitingSupplier).
		UpdateColumns(map[string]any{
			"status": status, "reject_reason": reason, "responded_at": now,
			"updated_at": now, "updated_by_name": claims.Name, "updated_by_role": claims.Role,
			"version": gorm.Expr("version + 1"),
		})
	if result.Error != nil {
		writeServiceError(c, result.Error)
		return
	}
	if result.RowsAffected == 0 {
		httpx.Fail(c, http.StatusConflict, "already_answered", "this booking has already been confirmed or rejected")
		return
	}
	if row, ok = myMaterialBooking(c, me.ID); ok {
		httpx.OK(c, row)
	}
}
