package controllers

import (
	"fmt"
	"net/http"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/httpx"
	"backend2/models"
)

// Suppliers' PIs on the staff side. Not every supplier issues its PI in the
// Supplier Portal: some take the order in their own ERP, some email the PI.
// A merchandiser enters those here, for a line that is ready for booking
// (materials_booking_controller.go) and one of its approved suppliers, with
// the booking they are for or without any.
//
//	GET  /supplier-pis/awaiting   what a PI can be entered for
//	POST /supplier-pis            enters a PI; it is submitted at once
//	GET  /supplier-pis/:id        a submitted PI, from either side
//
// The PI's own price and qty are kept even when they differ from the approved
// price or go over what is left: the PI says what it says, and the difference
// is shown to whoever reads it.

// MountStaffPis registers the staff side of the PIs.
func MountStaffPis(protected gin.IRoutes) {
	protected.GET("/supplier-pis/awaiting", GetAwaitingPis)
	protected.POST("/supplier-pis", PostStaffPi)
	protected.GET("/supplier-pis/:id", GetSupplierPi)
}

// awaitingPiRow is a booking without a PI, or (BookingID 0) what is left to
// book of a line with one of its approved suppliers.
type awaitingPiRow struct {
	ItemID        uint    `json:"itemId"`
	SupplierID    uint    `json:"supplierId"`
	SupplierName  string  `json:"supplierName"`
	BookingID     uint    `json:"bookingId"`
	BookingNo     string  `json:"bookingNo"`
	BookingDate   string  `json:"bookingDate"`
	DeliveryDate  string  `json:"deliveryDate"`
	PaymentTerm   string  `json:"paymentTerm"`
	Buyer         string  `json:"buyer"`
	Style         string  `json:"style"`
	CsNumber      string  `json:"csNumber"`
	Usn           string  `json:"usn"`
	ItemName      string  `json:"itemName"`
	Category      string  `json:"category"`
	Unit          string  `json:"unit"`
	Currency      string  `json:"currency"`
	ApprovedPrice float64 `json:"approvedPrice"`
	// Qty is the booking's, or the supplier's share of the line's balance.
	Qty float64 `json:"qty"`
}

// GetAwaitingPis lists the lines on the cost sheets the caller may see. A
// booking on a PI the supplier is still drafting is left out.
func GetAwaitingPis(c *gin.Context) {
	sheetIDs, ok := visibleCostSheetIDs(c)
	if !ok {
		return
	}
	rows, err := materialsBookingRows(config.DB, sheetIDs, nil, true)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	var taken []uint
	if err := config.DB.Model(&models.SupplierPILine{}).Where("material_booking_id IS NOT NULL").
		Pluck("material_booking_id", &taken).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	hasPi := map[uint]bool{}
	for _, id := range taken {
		hasPi[id] = true
	}

	out := []awaitingPiRow{}
	for _, r := range rows {
		for _, s := range r.Suppliers {
			base := awaitingPiRow{
				ItemID: r.ItemID, SupplierID: s.SupplierID, SupplierName: s.SupplierName,
				Buyer: r.Buyer, Style: r.Style, CsNumber: r.CsNumber, Usn: r.Usn, ItemName: r.ItemName,
				Category: r.Category, Unit: r.Unit, Currency: r.Currency, ApprovedPrice: s.ApprovedPrice,
			}
			left := s.AwardedQty
			for _, b := range r.Bookings {
				if b.SupplierID != s.SupplierID || b.Status == models.MaterialBookingStatusSupplierRejected {
					continue
				}
				left -= b.Qty
				if hasPi[b.ID] {
					continue
				}
				row := base
				row.BookingID, row.BookingNo, row.BookingDate = b.ID, b.BookingNo, b.CreatedAt
				row.DeliveryDate, row.PaymentTerm = b.DeliveryDate, b.PaymentTerm
				row.Qty, row.ApprovedPrice = b.Qty, b.UnitPrice
				out = append(out, row)
			}
			for _, pi := range r.DirectPis {
				if pi.SupplierID == s.SupplierID {
					left -= pi.Qty
				}
			}
			if r.BalanceQty > 1e-4 {
				base.Qty = roundPi(r.BalanceQty)
				if left > 0 && left < r.BalanceQty {
					base.Qty = roundPi(left)
				}
				out = append(out, base)
			}
		}
	}
	httpx.OK(c, out)
}

type staffPiRequest struct {
	piFields
	SupplierID   uint   `json:"supplierId"`
	ReceivedVia  string `json:"receivedVia"`
	ReceivedDate string `json:"receivedDate"`
	Lines        []struct {
		ItemID     uint    `json:"itemId"`
		BookingID  uint    `json:"bookingId"` // 0 without one
		PiItemName string  `json:"piItemName"`
		Qty        float64 `json:"qty"`
		Value      float64 `json:"value"`
	} `json:"lines"`
}

func (r *staffPiRequest) check() error {
	if err := r.piFields.check(piRequireBasics); err != nil {
		return err
	}
	if r.ReceivedDate = strings.TrimSpace(r.ReceivedDate); r.ReceivedDate == "" {
		return piInvalid("PI receive date is required")
	}
	if _, err := time.Parse(time.DateOnly, r.ReceivedDate); err != nil {
		return piInvalid("PI receive date must be a date (YYYY-MM-DD)")
	}
	switch {
	case !slices.Contains([]string{models.SupplierPIViaEmail, models.SupplierPIViaSupplierERP, models.SupplierPIViaOther}, r.ReceivedVia):
		return piInvalid("select how the PI was received")
	case r.ReceivedDate < r.PiDate:
		return piInvalid("PI receive date can't be before the PI date")
	case r.SupplierID == 0:
		return piInvalid("select a supplier")
	case len(r.Lines) == 0:
		return piInvalid("add at least one item")
	case len(r.Lines) > maxPiLines:
		return piInvalid("a PI can have at most %d items", maxPiLines)
	}
	seen := map[string]bool{}
	for i := range r.Lines {
		l := &r.Lines[i]
		key := fmt.Sprintf("%d/%d", l.ItemID, l.BookingID)
		if seen[key] {
			return piInvalid("an item is on this PI twice")
		}
		seen[key] = true
		l.PiItemName = strings.TrimSpace(l.PiItemName)
		if utf8.RuneCountInString(l.PiItemName) > 200 {
			return piInvalid("an item's name as per PI can be at most 200 characters")
		}
		l.Qty, l.Value = roundPi(l.Qty), roundPi(l.Value)
		if l.Qty <= 0 || l.Value <= 0 || l.Qty > 1e12 || l.Value > 1e12 {
			return piInvalid("enter the PI qty and value of every item")
		}
	}
	return nil
}

// PostStaffPi enters a PI received outside the portal.
func PostStaffPi(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var req staffPiRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if err := req.check(); err != nil {
		writePiError(c, err)
		return
	}
	sheetIDs, ok := visibleCostSheetIDs(c)
	if !ok {
		return
	}
	rows, err := materialsBookingRows(config.DB, sheetIDs, nil, true)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	byItem := map[uint]materialsBookingRow{}
	for _, r := range rows {
		byItem[r.ItemID] = r
	}
	var pi models.SupplierPI
	err = config.DB.Transaction(func(tx *gorm.DB) error {
		var err error
		pi, err = storeStaffPi(tx, claims, byItem, req)
		return err
	})
	if err != nil {
		writePiError(c, err)
		return
	}
	writeSupplierPi(c, http.StatusCreated, pi)
}

// storeStaffPi saves req as a submitted PI. rows are the lines the caller may
// enter one for, by item.
func storeStaffPi(tx *gorm.DB, claims *authn.Claims, rows map[uint]materialsBookingRow, req staffPiRequest) (models.SupplierPI, error) {
	var pi models.SupplierPI
	lines := make([]models.SupplierPILine, len(req.Lines))
	items := map[uint]piItem{}
	bookingIDs := []uint{}
	linesValue := 0.0
	for i, l := range req.Lines {
		row, ok := rows[l.ItemID]
		if !ok {
			return pi, piInvalid("an item on this PI has no approved price or CAD approval yet")
		}
		at := slices.IndexFunc(row.Suppliers, func(s materialsBookingSupplier) bool { return s.SupplierID == req.SupplierID })
		if at < 0 {
			return pi, piInvalid("the supplier is not approved for %s", row.ItemName)
		}
		supplier := row.Suppliers[at]
		if i == 0 {
			pi.SupplierID, pi.SupplierName, pi.Currency = supplier.SupplierID, supplier.SupplierName, row.Currency
		} else if row.Currency != pi.Currency {
			return pi, piInvalid("all items on a PI must have the same currency")
		}
		lines[i] = models.SupplierPILine{ItemID: l.ItemID, PIItemName: l.PiItemName, Qty: l.Qty, Value: l.Value,
			UnitPrice: roundPi(l.Value / l.Qty), ApprovedPrice: supplier.ApprovedPrice}
		if l.BookingID != 0 {
			b := slices.IndexFunc(row.Bookings, func(b materialsBookingEntry) bool {
				return b.ID == l.BookingID && b.SupplierID == req.SupplierID
			})
			if b < 0 {
				return pi, piInvalid("the booking selected for %s is not this supplier's", row.ItemName)
			}
			id := l.BookingID
			lines[i].MaterialBookingID, lines[i].ApprovedPrice = &id, row.Bookings[b].UnitPrice
			bookingIDs = append(bookingIDs, id)
		}
		items[l.ItemID] = piItem{Usn: row.Usn, OrderNo: row.CsNumber, Unit: row.Unit}
		linesValue += l.Value
	}
	if err := acceptBookings(tx, bookingIDs); err != nil {
		return pi, err
	}
	if err := checkPiNumberFree(tx, req.SupplierID, req.PiNumber, 0); err != nil {
		return pi, err
	}
	if err := checkPiDocuments(tx, claims.UserID, req.Documents); err != nil {
		return pi, err
	}

	now := time.Now()
	req.piFields.fill(&pi, linesValue)
	pi.Status, pi.SubmittedAt = models.SupplierPIStatusSubmitted, &now
	pi.ReceivedVia, pi.ReceivedDate = req.ReceivedVia, req.ReceivedDate
	pi.OUId, pi.OUName, pi.OUGid = claims.UserID, claims.Name, claims.GroupID
	pi.CreatedByName, pi.CreatedByRole = claims.Name, claims.Role
	pi.UpdatedByName, pi.UpdatedByRole = claims.Name, claims.Role
	if err := tx.Create(&pi).Error; err != nil {
		return pi, err
	}
	for i := range lines {
		lines[i].SupplierPIID = pi.ID
	}
	if err := tx.Create(&lines).Error; err != nil {
		return pi, err
	}
	return pi, recordSupplierPi(tx, claims, pi, lines, items)
}

// acceptBookings readies bookings for a PI staff enter: none may be rejected
// or on a PI already, and one still waiting on the supplier is confirmed, as
// the supplier's PI is its answer.
func acceptBookings(tx *gorm.DB, ids []uint) error {
	if len(ids) == 0 {
		return nil
	}
	var bookings []models.MaterialBooking
	if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id IN ?", ids).
		Order("id").Find(&bookings).Error; err != nil {
		return err
	}
	for _, b := range bookings {
		if b.Status == models.MaterialBookingStatusSupplierRejected {
			return piConflict("booking_rejected", "the supplier rejected %s", b.BookingNo)
		}
	}
	if err := checkBookingsFree(tx, ids, 0); err != nil {
		return err
	}
	return tx.Model(&models.MaterialBooking{}).
		Where("id IN ? AND status = ?", ids, models.MaterialBookingStatusWaitingSupplier).
		UpdateColumns(map[string]any{"status": models.MaterialBookingStatusBooked, "responded_at": time.Now()}).Error
}
