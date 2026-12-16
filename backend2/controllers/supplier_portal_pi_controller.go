package controllers

import (
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"net/http"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"gorm.io/datatypes"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/httpx"
	"backend2/internal/platform/listquery"
	"backend2/models"
)

// Supplier Portal: the PIs a supplier issues for the bookings it confirmed
// (models/supplier_pi.go). A supplier only ever reaches its own.
//
//	GET  /supplier-portal/pi-submissions/list       its confirmed bookings, each with its PI (listquery)
//	GET  /supplier-portal/pi-submissions/bookings   confirmed bookings still without a PI
//	POST /supplier-portal/pi-submissions            saves a new PI: a draft, or submitted with "submit": true
//	GET  /supplier-portal/pi-submissions/:id
//	PUT  /supplier-portal/pi-submissions/:id        saves (and may submit) a draft, or a PI that was returned
//
// Staff read a submitted PI at GET /supplier-pis/:id, and enter one that came
// outside the portal at POST /supplier-pis (staff_pi_controller.go).

// A booking's PI stage, as the supplier sees it.
const (
	portalPiPending   = "Pending PI"
	portalPiDraft     = "Draft"
	portalPiSubmitted = "Submitted"
	portalPiReturned  = "Returned"
	portalPiApproved  = "Approved"
)

// portalPiStatus is a PI's status for its supplier, which is not told whose
// desk it is on. The return of a PI staff entered (receivedVia) is theirs to
// deal with, so that one still reads Submitted.
func portalPiStatus(status, receivedVia string) string {
	switch status {
	case "":
		return portalPiPending
	case models.SupplierPIStatusDraft:
		return portalPiDraft
	case models.SupplierPIStatusApproved:
		return portalPiApproved
	case models.SupplierPIStatusReturned:
		if receivedVia == "" {
			return portalPiReturned
		}
	}
	return portalPiSubmitted
}

// MountPortalPis registers the supplier's PIs on the portal group.
func MountPortalPis(portal gin.IRoutes) {
	listquery.Mount(portal, "/pi-submissions/list", portalPiListSpec, "PI Submissions", loadPortalPiList)
	portal.GET("/pi-submissions/bookings", GetMyPiBookings)
	portal.POST("/pi-submissions", PostMyPi)
	portal.GET("/pi-submissions/:id", GetMyPi)
	portal.PUT("/pi-submissions/:id", PutMyPi)
}

// ── The list ────────────────────────────────────────────────────────────

// portalPiRow is one confirmed booking with the PI it is on, if any.
type portalPiRow struct {
	// ID is the booking's id, PiID its PI's (null without one).
	ID           uint    `json:"id"`
	PiID         *uint   `json:"piId"`
	PiNumber     string  `json:"piNumber"`
	BookingID    string  `json:"bookingId"` // the booking's number
	Buyer        string  `json:"buyer"`
	Category     string  `json:"category"`
	ItemName     string  `json:"itemName"`
	Factory      string  `json:"factory"`
	Quantity     float64 `json:"quantity"`
	Unit         string  `json:"unit"`
	BookingDate  string  `json:"bookingDate"`
	RequiredDate string  `json:"requiredDate"`
	// DueDays is how many days are left until the Required Date (0 once it
	// has passed); null when the booking has no Required Date.
	DueDays  *int   `json:"dueDays"`
	PiStatus string `json:"piStatus"`
}

var portalPiListSpec = listquery.RowSpec[portalPiRow]{
	Columns: []listquery.RowColumn[portalPiRow]{
		{Key: "piNumber", Label: "PI Number", Get: func(r portalPiRow) any { return r.PiNumber }},
		{Key: "bookingId", Label: "Booking ID", Get: func(r portalPiRow) any { return r.BookingID }},
		{Key: "buyer", Label: "Buyer", Get: func(r portalPiRow) any { return r.Buyer }},
		{Key: "category", Label: "Category", Get: func(r portalPiRow) any { return r.Category }},
		{Key: "itemName", Label: "Item Name", Get: func(r portalPiRow) any { return r.ItemName }},
		{Key: "factory", Label: "Factory", Get: func(r portalPiRow) any { return r.Factory }},
		{Key: "quantity", Label: "Booking Qty", Type: listquery.Number, Get: func(r portalPiRow) any { return r.Quantity }},
		{Key: "bookingDate", Label: "Booking Date", Type: listquery.Date, Get: func(r portalPiRow) any { return r.BookingDate }},
		{Key: "requiredDate", Label: "Required Date", Type: listquery.Date, Get: func(r portalPiRow) any { return r.RequiredDate }},
		{Key: "dueDays", Label: "Due Day", Type: listquery.Number, Get: func(r portalPiRow) any {
			if r.DueDays == nil {
				return nil
			}
			return *r.DueDays
		}},
		{Key: "piStatus", Label: "Status", Get: func(r portalPiRow) any { return r.PiStatus }},
	},
	SearchKeys: []string{"piNumber", "bookingId", "buyer", "category", "itemName", "factory"},
}

// portalDueDays is the days left from today until raw (a date or RFC 3339
// time), 0 once past; nil when raw is not a date.
func portalDueDays(raw string, now time.Time) *int {
	raw = strings.TrimSpace(raw)
	day, err := time.Parse(time.DateOnly, raw)
	if err != nil {
		t, err2 := time.Parse(time.RFC3339, raw)
		if err2 != nil {
			return nil
		}
		day = t
	}
	due := time.Date(day.Year(), day.Month(), day.Day(), 0, 0, 0, 0, time.UTC)
	today := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, time.UTC)
	days := max(int(due.Sub(today).Hours()/24), 0)
	return &days
}

func loadPortalPiList(c *gin.Context, _ bool) ([]portalPiRow, bool) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return nil, false
	}
	bookings, err := portalBookingRows(config.DB, me.ID, nil)
	if err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	now := time.Now()
	out := []portalPiRow{}
	for _, b := range bookings {
		if b.Status != portalBookingConfirmed {
			continue
		}
		out = append(out, portalPiRow{
			ID: b.ID, PiID: b.PiID, PiNumber: b.PiNumber, BookingID: b.BookingNo, Buyer: b.Buyer,
			Category: b.Category, ItemName: b.ItemName, Factory: b.Factory, Quantity: b.Qty, Unit: b.Unit,
			BookingDate: b.BookedAt.Format(time.RFC3339), RequiredDate: b.DeliveryDate,
			DueDays: portalDueDays(b.DeliveryDate, now), PiStatus: b.PiStatus,
		})
	}
	return out, true
}

// GetMyPiBookings is the confirmed bookings no PI (draft included) is for.
func GetMyPiBookings(c *gin.Context) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	bookings, err := portalBookingRows(config.DB, me.ID, nil)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out := []supplierPiLine{}
	for _, b := range bookings {
		if b.Status == portalBookingConfirmed && b.PiID == nil {
			out = append(out, supplierPiLine{
				BookingID: b.ID, BookingNo: b.BookingNo, ItemName: b.ItemName, Usn: b.Usn, Buyer: b.Buyer,
				BookingQty: b.Qty, Unit: b.Unit, UnitPrice: b.UnitPrice, Currency: b.Currency,
				PaymentTerm: b.PaymentTerm, RequiredDate: b.DeliveryDate, Qty: b.Qty, Value: b.Value,
			})
		}
	}
	httpx.OK(c, out)
}

// ── One PI ──────────────────────────────────────────────────────────────

// supplierPiLine is one booking on a PI (or one that can go on it, when
// Qty is the whole booking).
type supplierPiLine struct {
	ItemID       uint    `json:"itemId"`
	BookingID    uint    `json:"bookingId"`
	BookingNo    string  `json:"bookingNo"`
	ItemName     string  `json:"itemName"`
	Usn          string  `json:"usn"`
	Buyer        string  `json:"buyer"`
	BookingQty   float64 `json:"bookingQty"`
	Unit         string  `json:"unit"`
	UnitPrice    float64 `json:"unitPrice"`
	Currency     string  `json:"currency"`
	PaymentTerm  string  `json:"paymentTerm"`
	RequiredDate string  `json:"requiredDate"`
	Qty          float64 `json:"qty"`
	Value        float64 `json:"value"`
	// On a saved PI's lines only.
	PiItemName    string  `json:"piItemName"`
	ApprovedPrice float64 `json:"approvedPrice"`
	// OverRequiredQty is how far all that is booked or on a PI goes over
	// what the item needs. For staff only.
	OverRequiredQty float64 `json:"overRequiredQty"`
}

type supplierPiJSON struct {
	ID           uint                        `json:"id"`
	SupplierID   uint                        `json:"supplierId"`
	PiNumber     string                      `json:"piNumber"`
	SupplierName string                      `json:"supplierName"`
	Status       string                      `json:"status"`
	PiDate       string                      `json:"piDate"`
	ValidUntil   string                      `json:"validUntil"`
	DeliveryDate string                      `json:"deliveryDate"`
	PaymentTerm  string                      `json:"paymentTerm"`
	Currency     string                      `json:"currency"`
	Terms        string                      `json:"terms"`
	Remarks      string                      `json:"remarks"`
	Charges      []models.SupplierPICharge   `json:"charges"`
	Documents    []models.SupplierPIDocument `json:"documents"`
	Lines        []supplierPiLine            `json:"lines"`
	LinesValue   float64                     `json:"linesValue"`
	ChargesValue float64                     `json:"chargesValue"`
	TotalValue   float64                     `json:"totalValue"`
	SubmittedAt  *time.Time                  `json:"submittedAt"`
	// How and when a PI a merchandiser entered (EnteredBy) came in; "" on
	// one from the portal.
	ReceivedVia  string `json:"receivedVia"`
	ReceivedDate string `json:"receivedDate"`
	EnteredBy    string `json:"enteredBy"`
	// ReturnReason is why a Returned PI was returned.
	ReturnReason string `json:"returnReason"`
	// For staff only (supplier_pi_approval_controller.go).
	*supplierPiReview
}

// writeSupplierPi answers pi as its supplier sees it.
func writeSupplierPi(c *gin.Context, status int, pi models.SupplierPI) {
	out, err := supplierPiView(config.DB, pi)
	if err == nil && out.Status == portalPiReturned {
		out.ReturnReason, err = piReturnReason(config.DB, pi.ID)
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(status, out)
}

func supplierPiView(db *gorm.DB, pi models.SupplierPI) (supplierPiJSON, error) {
	out := supplierPiJSON{
		ID: pi.ID, SupplierID: pi.SupplierID, PiNumber: pi.PINumber, SupplierName: pi.SupplierName,
		Status: portalPiStatus(pi.Status, pi.ReceivedVia),
		PiDate: pi.PIDate, ValidUntil: pi.ValidUntil, DeliveryDate: pi.DeliveryDate,
		PaymentTerm: pi.PaymentTerm, Currency: pi.Currency, Terms: pi.Terms, Remarks: pi.Remarks,
		Charges: pi.Charges, Documents: pi.Documents, Lines: []supplierPiLine{},
		LinesValue: pi.LinesValue, ChargesValue: pi.ChargesValue, TotalValue: pi.TotalValue,
		SubmittedAt: pi.SubmittedAt, ReceivedVia: pi.ReceivedVia, ReceivedDate: pi.ReceivedDate,
	}
	if pi.ReceivedVia != "" {
		out.EnteredBy = pi.CreatedByName
	}
	if out.Charges == nil {
		out.Charges = []models.SupplierPICharge{}
	}
	if out.Documents == nil {
		out.Documents = []models.SupplierPIDocument{}
	}
	err := db.Table("supplier_pi_lines AS l").
		Select(`l.item_id, COALESCE(b.id, 0) AS booking_id, COALESCE(b.booking_no, '') AS booking_no,
			item.item_name, item.usn, sheet.buyer, COALESCE(b.qty, 0) AS booking_qty,
			COALESCE(b.unit, item.um) AS unit, l.unit_price, ? AS currency,
			COALESCE(b.payment_term, '') AS payment_term, COALESCE(b.delivery_date, '') AS required_date,
			l.qty, l.value, l.pi_item_name, l.approved_price`, pi.Currency).
		Joins("LEFT JOIN material_bookings AS b ON b.id = l.material_booking_id").
		Joins("JOIN items AS item ON item.id = l.item_id").
		Joins("JOIN cost_sheets AS sheet ON sheet.id = item.cost_sheet_id").
		Where("l.supplier_pi_id = ?", pi.ID).Order("l.id").Scan(&out.Lines).Error
	return out, err
}

// supplierPiParam is the PI's :id; a 400 is written when it is not one.
func supplierPiParam(c *gin.Context) (uint, bool) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 32)
	if err != nil || id == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "id must be a positive integer")
		return 0, false
	}
	return uint(id), true
}

// GetMyPi is one of the supplier's PIs.
func GetMyPi(c *gin.Context) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	id, ok := supplierPiParam(c)
	if !ok {
		return
	}
	var pi models.SupplierPI
	if err := config.DB.Where("id = ? AND supplier_id = ?", id, me.ID).Take(&pi).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if pi.ReceivedVia != "" {
		pi.Remarks = "" // the merchandiser's own note
	}
	writeSupplierPi(c, http.StatusOK, pi)
}

// GetSupplierPi is a submitted PI for staff; a draft is its supplier's
// own business, so it is a 404 here.
func GetSupplierPi(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	id, ok := supplierPiParam(c)
	if !ok {
		return
	}
	var pi models.SupplierPI
	if err := config.DB.Where("id = ? AND status <> ?", id, models.SupplierPIStatusDraft).Take(&pi).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	writeStaffPi(c, http.StatusOK, pi)
}

// ── Saving ──────────────────────────────────────────────────────────────

const (
	maxPiLines     = 200
	maxPiCharges   = 20
	maxPiDocuments = 10
)

// piFields is what a PI holds besides its lines.
type piFields struct {
	PiNumber     string                      `json:"piNumber"`
	PiDate       string                      `json:"piDate"`
	ValidUntil   string                      `json:"validUntil"`
	DeliveryDate string                      `json:"deliveryDate"`
	PaymentTerm  string                      `json:"paymentTerm"`
	Terms        string                      `json:"terms"`
	Remarks      string                      `json:"remarks"`
	Charges      []models.SupplierPICharge   `json:"charges"`
	Documents    []models.SupplierPIDocument `json:"documents"`
}

type supplierPiRequest struct {
	piFields
	Submit bool `json:"submit"`
	Lines  []struct {
		BookingID uint    `json:"bookingId"`
		Qty       float64 `json:"qty"`
	} `json:"lines"`
}

// piRefusal is why a PI can't be saved, for the supplier to read.
type piRefusal struct {
	status        int
	code, message string
}

func (e *piRefusal) Error() string { return e.message }

func piInvalid(format string, args ...any) error {
	return &piRefusal{http.StatusUnprocessableEntity, "invalid_pi", fmt.Sprintf(format, args...)}
}

func piConflict(code, format string, args ...any) error {
	return &piRefusal{http.StatusConflict, code, fmt.Sprintf(format, args...)}
}

// piRequired is how much of a PI must be filled in.
type piRequired int

const (
	piRequireNothing piRequired = iota // a draft: it may be incomplete, but not wrong
	piRequireBasics                    // entered by staff: what every PI document has
	piRequireAll                       // sent by the supplier
)

// check trims the fields and checks all that needs no database.
func (r *piFields) check(need piRequired) error {
	for _, f := range []struct {
		label    string
		value    *string
		max      int
		required bool
	}{
		{"PI number", &r.PiNumber, 50, need >= piRequireBasics},
		{"Payment term", &r.PaymentTerm, 100, need >= piRequireBasics},
		{"Term & Condition", &r.Terms, 10000, need == piRequireAll},
		{"Remarks", &r.Remarks, 2000, false},
	} {
		*f.value = strings.TrimSpace(*f.value)
		if f.required && *f.value == "" {
			return piInvalid("%s is required", f.label)
		}
		if utf8.RuneCountInString(*f.value) > f.max {
			return piInvalid("%s can be at most %d characters", f.label, f.max)
		}
	}
	for _, f := range []struct {
		label    string
		value    *string
		required bool
	}{
		{"PI date", &r.PiDate, need >= piRequireBasics},
		{"Valid until", &r.ValidUntil, need == piRequireAll},
		{"Delivery date", &r.DeliveryDate, need == piRequireAll},
	} {
		*f.value = strings.TrimSpace(*f.value)
		if *f.value == "" {
			if f.required {
				return piInvalid("%s is required", f.label)
			}
			continue
		}
		if _, err := time.Parse(time.DateOnly, *f.value); err != nil {
			return piInvalid("%s must be a date (YYYY-MM-DD)", f.label)
		}
		// YYYY-MM-DD compares as text.
		if r.PiDate != "" && *f.value < r.PiDate {
			return piInvalid("%s can't be before the PI date", f.label)
		}
	}

	switch {
	case len(r.Charges) > maxPiCharges:
		return piInvalid("a PI can have at most %d additional charges", maxPiCharges)
	case len(r.Documents) > maxPiDocuments:
		return piInvalid("a PI can have at most %d documents", maxPiDocuments)
	}
	for i := range r.Charges {
		ch := &r.Charges[i]
		ch.Name, ch.Amount = strings.TrimSpace(ch.Name), math.Round(ch.Amount*100)/100
		switch {
		case ch.Amount < 0 || ch.Amount > 1e12:
			return piInvalid("a charge's value is not valid")
		case utf8.RuneCountInString(ch.Name) > 100:
			return piInvalid("a charge's name can be at most 100 characters")
		case need >= piRequireBasics && (ch.Name == "" || ch.Amount == 0):
			return piInvalid("every additional charge needs a name and a value")
		}
	}
	for i := range r.Documents {
		d := &r.Documents[i]
		if d.Name = strings.TrimSpace(d.Name); d.Name == "" || utf8.RuneCountInString(d.Name) > 255 {
			return piInvalid("a document's name is not valid")
		}
	}
	return nil
}

// check is piFields' check and the lines'.
func (r *supplierPiRequest) check() error {
	need := piRequireNothing
	if r.Submit {
		need = piRequireAll
	}
	if err := r.piFields.check(need); err != nil {
		return err
	}
	switch {
	case len(r.Lines) == 0:
		return piInvalid("select at least one booking")
	case len(r.Lines) > maxPiLines:
		return piInvalid("a PI can have at most %d bookings", maxPiLines)
	}
	seen := map[uint]bool{}
	for i := range r.Lines {
		l := &r.Lines[i]
		if seen[l.BookingID] {
			return piInvalid("a booking is on this PI twice")
		}
		seen[l.BookingID] = true
		l.Qty = roundPi(l.Qty)
	}
	return nil
}

// roundPi is v at the 4 decimals quantities and values are stored with.
func roundPi(v float64) float64 { return math.Round(v*1e4) / 1e4 }

// PostMyPi saves a new PI.
func PostMyPi(c *gin.Context) { saveMyPi(c, 0) }

// PutMyPi saves a draft, or a returned PI, again.
func PutMyPi(c *gin.Context) {
	if id, ok := supplierPiParam(c); ok {
		saveMyPi(c, id)
	}
}

func saveMyPi(c *gin.Context, id uint) {
	claims, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	var req supplierPiRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	var pi models.SupplierPI
	err := req.check()
	if err == nil {
		err = config.DB.Transaction(func(tx *gorm.DB) error {
			var err error
			pi, err = storeSupplierPi(tx, claims, me, id, req)
			return err
		})
	}
	switch {
	case err != nil:
		writePiError(c, err)
	case id == 0:
		writeSupplierPi(c, http.StatusCreated, pi)
	default:
		writeSupplierPi(c, http.StatusOK, pi)
	}
}

// writePiError answers why a PI was not saved.
func writePiError(c *gin.Context, err error) {
	var refusal *piRefusal
	switch {
	case errors.As(err, &refusal):
		httpx.Fail(c, refusal.status, refusal.code, refusal.message)
	case errors.Is(err, gorm.ErrDuplicatedKey):
		// Lost a race with another save: the checks passed for both.
		httpx.Fail(c, http.StatusConflict, "pi_conflict",
			"this PI number or one of its bookings was just used on another PI")
	default:
		writeServiceError(c, err)
	}
}

// piBooking is a booking going on a PI, with what its PI record needs.
type piBooking struct {
	models.MaterialBooking
	Usn     string
	OrderNo string
}

// storeSupplierPi saves req as PI id (a new one when 0) in tx.
func storeSupplierPi(tx *gorm.DB, claims *authn.Claims, me portalBidder, id uint, req supplierPiRequest) (models.SupplierPI, error) {
	var pi models.SupplierPI
	if id != 0 {
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND supplier_id = ?", id, me.ID).Take(&pi).Error; err != nil {
			return pi, err
		}
		returned := pi.Status == models.SupplierPIStatusReturned && pi.ReceivedVia == ""
		if pi.Status != models.SupplierPIStatusDraft && !returned {
			return pi, piConflict("already_submitted", "this PI has already been sent")
		}
	}

	ids := make([]uint, len(req.Lines))
	for i, l := range req.Lines {
		ids[i] = l.BookingID
	}
	var rows []piBooking
	if err := tx.Table("material_bookings AS b").
		Select("b.*, item.usn AS usn, sheet.order_no AS order_no").
		Joins("JOIN items AS item ON item.id = b.item_id").
		Joins("JOIN cost_sheets AS sheet ON sheet.id = b.cost_sheet_id").
		Where("b.deleted_at IS NULL AND b.supplier_id = ? AND b.status = ? AND b.id IN ?",
			me.ID, models.MaterialBookingStatusBooked, ids).
		Scan(&rows).Error; err != nil {
		return pi, err
	}
	if len(rows) != len(ids) {
		return pi, piInvalid("a PI can only be issued for bookings you have confirmed")
	}
	bookings := map[uint]piBooking{}
	for _, b := range rows {
		bookings[b.ID] = b
	}

	if err := checkBookingsFree(tx, ids, id); err != nil {
		return pi, err
	}

	lines := make([]models.SupplierPILine, len(req.Lines))
	currency, linesValue := rows[0].Currency, 0.0
	for i, l := range req.Lines {
		b := bookings[l.BookingID]
		switch {
		case b.Currency != currency:
			return pi, piInvalid("all bookings on a PI must have the same currency")
		case l.Qty < 0 || (req.Submit && l.Qty == 0):
			return pi, piInvalid("enter the PI qty of %s", b.BookingNo)
		case l.Qty > b.Qty:
			return pi, piInvalid("the PI qty of %s can't be more than the booked %s %s", b.BookingNo, noticeQty(b.Qty), b.Unit)
		}
		lines[i] = models.SupplierPILine{ItemID: b.ItemID, MaterialBookingID: &b.ID, Qty: l.Qty,
			UnitPrice: b.UnitPrice, ApprovedPrice: b.UnitPrice, Value: roundPi(l.Qty * b.UnitPrice)}
		linesValue += lines[i].Value
	}

	if err := checkPiNumberFree(tx, me.ID, req.PiNumber, id); err != nil {
		return pi, err
	}
	if err := checkPiDocuments(tx, claims.UserID, req.Documents, pi.Documents); err != nil {
		return pi, err
	}

	pi.SupplierID, pi.SupplierName, pi.Currency = me.ID, me.Name, currency
	req.piFields.fill(&pi, linesValue)
	pi.UpdatedByName, pi.UpdatedByRole = claims.Name, claims.Role
	if req.Submit {
		submitPi(&pi)
	} else if id == 0 {
		pi.Status = models.SupplierPIStatusDraft
	}
	if id == 0 {
		pi.OUId, pi.OUName, pi.OUGid = claims.UserID, claims.Name, claims.GroupID
		pi.CreatedByName, pi.CreatedByRole = claims.Name, claims.Role
	} else if err := tx.Where("supplier_pi_id = ?", id).Delete(&models.SupplierPILine{}).Error; err != nil {
		return pi, err
	}
	if err := tx.Save(&pi).Error; err != nil {
		return pi, err
	}
	for i := range lines {
		lines[i].SupplierPIID = pi.ID
	}
	if err := tx.Create(&lines).Error; err != nil {
		return pi, err
	}
	if req.Submit {
		items := map[uint]piItem{}
		for _, b := range rows {
			items[b.ItemID] = piItem{Usn: b.Usn, OrderNo: b.OrderNo, Unit: b.Unit}
		}
		return pi, recordSupplierPi(tx, claims, pi, lines, items)
	}
	return pi, nil
}

// fill puts the fields on pi, with its totals from the lines' value.
func (r *piFields) fill(pi *models.SupplierPI, linesValue float64) {
	chargesValue := 0.0
	for _, ch := range r.Charges {
		chargesValue += ch.Amount
	}
	pi.PINumber, pi.PaymentTerm = r.PiNumber, r.PaymentTerm
	pi.PIDate, pi.ValidUntil, pi.DeliveryDate = r.PiDate, r.ValidUntil, r.DeliveryDate
	pi.Charges, pi.Documents, pi.Terms, pi.Remarks = r.Charges, r.Documents, r.Terms, r.Remarks
	pi.LinesValue, pi.ChargesValue = roundPi(linesValue), roundPi(chargesValue)
	pi.TotalValue = roundPi(linesValue + chargesValue)
}

// checkBookingsFree refuses bookings that are on a PI other than piID.
func checkBookingsFree(tx *gorm.DB, bookingIDs []uint, piID uint) error {
	var taken []string
	if err := tx.Table("supplier_pi_lines AS l").
		Joins("JOIN material_bookings AS b ON b.id = l.material_booking_id").
		Where("l.material_booking_id IN ? AND l.supplier_pi_id <> ?", bookingIDs, piID).
		Order("b.booking_no").Pluck("b.booking_no", &taken).Error; err != nil {
		return err
	}
	if len(taken) > 0 {
		return piConflict("booking_has_pi", "%s already has a PI", strings.Join(taken, ", "))
	}
	return nil
}

// checkPiNumberFree refuses a number another of the supplier's PIs has.
func checkPiNumberFree(tx *gorm.DB, supplierID uint, number string, piID uint) error {
	if number == "" {
		return nil
	}
	var count int64
	if err := tx.Model(&models.SupplierPI{}).
		Where("supplier_id = ? AND lower(pi_number) = lower(?) AND id <> ?", supplierID, number, piID).
		Count(&count).Error; err != nil {
		return err
	}
	if count > 0 {
		return piConflict("pi_number_taken", "there is already a PI with the number %s from this supplier", number)
	}
	return nil
}

// checkPiDocuments refuses a file that userID did not upload, unless the PI
// had it already: staff open these links, so a supplier can't put any address
// it likes there.
func checkPiDocuments(tx *gorm.DB, userID uint, docs, had []models.SupplierPIDocument) error {
	urls := map[string]bool{}
	for _, d := range docs {
		urls[d.URL] = true
	}
	for _, d := range had {
		delete(urls, d.URL)
	}
	if len(urls) == 0 {
		return nil
	}
	list := make([]string, 0, len(urls))
	for u := range urls {
		list = append(list, u)
	}
	var found int64
	if err := tx.Model(&models.Uploader{}).Where("ou_id = ? AND file_path IN ?", userID, list).
		Distinct("file_path").Count(&found).Error; err != nil {
		return err
	}
	if int(found) != len(urls) {
		return piInvalid("upload the documents again")
	}
	return nil
}

// piItem is what a PI record holds of its item.
type piItem struct{ Usn, OrderNo, Unit string }

// submitPi puts pi in Audit's queue.
func submitPi(pi *models.SupplierPI) {
	now := time.Now()
	pi.Status, pi.SubmittedAt = models.SupplierPIStatusSubmitted, &now
	pi.Revision++
}

// recordSupplierPi notes the submission and writes the PI's models.PI
// records, in place of those of an earlier submission. There is one per item:
// two lines of one item are one record, as that table allows.
func recordSupplierPi(tx *gorm.DB, claims *authn.Claims, pi models.SupplierPI, lines []models.SupplierPILine, items map[uint]piItem) error {
	if err := addPiStep(tx, claims, pi.ID, models.SupplierPIActionSubmit, "", *pi.SubmittedAt); err != nil {
		return err
	}
	// For good: the table's unique index counts soft-deleted records too.
	if err := tx.Unscoped().Where("pi_id = ? AND supplier_id = ?", pi.ID, pi.SupplierID).
		Delete(&models.PI{}).Error; err != nil {
		return err
	}
	urls := make([]string, len(pi.Documents))
	for i, d := range pi.Documents {
		urls[i] = d.URL
	}
	images, err := json.Marshal(urls)
	if err != nil {
		return err
	}
	byItem := map[uint]*models.PI{}
	var order []uint
	for _, l := range lines {
		item := items[l.ItemID]
		rec := byItem[l.ItemID]
		if rec == nil {
			usn := item.Usn
			if usn == "" {
				usn = "-" // required there
			}
			usns, _ := json.Marshal([]string{usn})
			orders, _ := json.Marshal([]string{item.OrderNo})
			rec = &models.PI{
				SupplierID: &pi.SupplierID, ItemID: l.ItemID, PIID: pi.ID, PINumber: pi.PINumber, USNValue: usn,
				SupplierName: pi.SupplierName, UM: item.Unit, Currency: pi.Currency, ApprovedPrice: l.ApprovedPrice,
				ReceiveDate: pi.PIDate, SubmitDate: pi.SubmittedAt.Format(time.RFC3339), Term: pi.PaymentTerm,
				Status: "submitted", UserName: claims.Name, UserRole: claims.Role, PIComment: pi.Remarks,
				OrderNo: datatypes.JSON(orders), USN: datatypes.JSON(usns), ImagePaths: datatypes.JSON(images),
			}
			if pi.ReceivedVia != "" {
				rec.ReceiveDate, rec.MerchantUserName = pi.ReceivedDate, claims.Name
			}
			rec.OUId, rec.OUName, rec.OUGid = claims.UserID, claims.Name, claims.GroupID
			rec.CreatedByName, rec.CreatedByRole = claims.Name, claims.Role
			byItem[l.ItemID] = rec
			order = append(order, l.ItemID)
		}
		rec.AllPIQty = roundPi(rec.AllPIQty + l.Qty)
		rec.AllPiValue = roundPi(rec.AllPiValue + l.Value)
	}
	for _, itemID := range order {
		rec := byItem[itemID]
		// The table's unique index spans every supplier and deleted records.
		var count int64
		if err := tx.Unscoped().Model(&models.PI{}).
			Where("pi_number = ? AND item_id = ? AND usn_value = ?", rec.PINumber, rec.ItemID, rec.USNValue).
			Count(&count).Error; err != nil {
			return err
		}
		if count > 0 {
			return piConflict("pi_number_taken", "the PI number %s is already used for %s", rec.PINumber, rec.USNValue)
		}
		if err := tx.Create(rec).Error; err != nil {
			return err
		}
	}
	return nil
}
