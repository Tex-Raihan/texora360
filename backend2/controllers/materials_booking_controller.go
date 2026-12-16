package controllers

import (
	"errors"
	"net/http"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/internal/platform/listquery"
	"backend2/internal/sourcing"
	"backend2/models"
)

// Materials Booking (merchandiser): one row per cost sheet line that is
// ready to be booked, with what has been booked against it so far.
//
// A line is listed once both of these hold:
//
//   - its supplier price is approved — the CEO approved a bid quotation
//     that awards it (bid_quotations.status = 6340_bq_approved), and
//   - Consumption Control (CAD) approved its consumption — a submitted
//     fabric_reviews row for a fabric line, a submitted and approved
//     trims_reviews row for a trim / packing / mis / other one.
//
// Required Qty = order qty × CAD consumption + CAD wastage, the wastage
// being CAD's wastage % of order qty × CAD consumption. Fabric lines take
// CAD's Final Consumption and wastage (the costed yy / wastage where CAD
// left one blank); the other lines are consumed as costed and take CAD's
// CCT waste. Balance Qty = Required Qty − Booking Qty, where Booking Qty
// counts every booking the supplier has not rejected, and the qty of the PIs
// staff entered without a booking (staff_pi_controller.go): those goods are
// ordered too.
//
//	GET  /materials-bookings/items/list            the page (listquery: /values, /export too)
//	GET  /materials-bookings/items/:itemId         one line's row, approved suppliers and bookings
//	POST /materials-bookings                       book a line with one approved supplier

// materialsBookingSupplier is one supplier the line's approved quotation
// awarded it to.
type materialsBookingSupplier struct {
	AwardID       uint    `json:"awardId"`
	SupplierID    uint    `json:"supplierId"`
	SupplierName  string  `json:"supplierName"`
	ApprovedPrice float64 `json:"approvedPrice"`
	AwardedQty    float64 `json:"awardedQty"`
}

// materialsBookingEntry is one booking made against a line.
type materialsBookingEntry struct {
	ID               uint    `json:"id"`
	BookingNo        string  `json:"bookingNo"`
	SupplierID       uint    `json:"supplierId"`
	SupplierName     string  `json:"supplierName"`
	Qty              float64 `json:"qty"`
	UnitPrice        float64 `json:"unitPrice"`
	Value            float64 `json:"value"`
	Currency         string  `json:"currency"`
	Unit             string  `json:"unit"`
	PaymentTerm      string  `json:"paymentTerm"`
	DeliveryLocation string  `json:"deliveryLocation"`
	PartialDelivery  string  `json:"partialDelivery"`
	TransportMode    string  `json:"transportMode"`
	DeliveryDate     string  `json:"deliveryDate"`
	Status           string  `json:"status"`
	RejectReason     string  `json:"rejectReason"`
	// The PI the supplier submitted for it, "" / null until then.
	PiNumber      string     `json:"piNumber"`
	PiStatus      string     `json:"piStatus"`
	PiSubmittedAt *time.Time `json:"piSubmittedAt"`
	CreatedByName string     `json:"createdByName"`
	CreatedAt     string     `json:"createdAt"`
}

// materialsBookingRow is one line of the Materials Booking page.
type materialsBookingRow struct {
	ItemID      uint  `json:"itemId"`
	CostSheetID uint  `json:"costSheetId"`
	OrderBookID *uint `json:"orderBookId"`
	// BookingID is "" (not booked), the one booking's BKN-… number, or
	// Booked-<count> when the line has several bookings.
	BookingID    string `json:"bookingId"`
	BookingCount int    `json:"bookingCount"`
	Buyer        string `json:"buyer"`
	Style        string `json:"style"`
	CsNumber     string `json:"csNumber"`
	Usn          string `json:"usn"`
	ItemName     string `json:"itemName"`
	Category     string `json:"category"`
	Source       string `json:"source"`
	Unit         string `json:"unit"`
	Currency     string `json:"currency"`

	// ApprovedSupplier is the supplier's name when the line was awarded to
	// one, else the count of suppliers zero-padded ("02");
	// ApprovedSupplierCount is that count.
	ApprovedSupplier      string `json:"approvedSupplier"`
	ApprovedSupplierCount int    `json:"approvedSupplierCount"`
	// ApprovedPrice is the price when every award is at the one price,
	// nil otherwise; ApprovedPriceLabel is that price or the count of
	// distinct prices ("02"); ApprovedPriceCount is that count.
	ApprovedPrice      *float64                   `json:"approvedPrice"`
	ApprovedPriceLabel string                     `json:"approvedPriceLabel"`
	ApprovedPriceCount int                        `json:"approvedPriceCount"`
	Suppliers          []materialsBookingSupplier `json:"suppliers"`

	OrderQty       float64 `json:"orderQty"`
	CadConsumption float64 `json:"cadConsumption"`
	CadWastage     float64 `json:"cadWastage"` // %
	RequiredQty    float64 `json:"requiredQty"`
	BookingQty     float64 `json:"bookingQty"`
	BalanceQty     float64 `json:"balanceQty"`
	// BalancePercent is Balance Qty as a % of Required Qty.
	BalancePercent float64 `json:"balancePercent"`

	Status     string `json:"status"`
	StatusDate string `json:"statusDate"`

	Bookings []materialsBookingEntry `json:"bookings,omitempty"`
	// DirectPis are the PIs entered for the line without a booking.
	DirectPis []materialsBookingDirectPi `json:"directPis,omitempty"`
}

// materialsBookingDirectPi is the line's share of a PI without a booking.
type materialsBookingDirectPi struct {
	ItemID       uint       `json:"-"`
	ID           uint       `json:"id"` // GET /supplier-pis/:id
	PiNumber     string     `json:"piNumber"`
	Status       string     `json:"status"`
	SupplierID   uint       `json:"supplierId"`
	SupplierName string     `json:"supplierName"`
	Qty          float64    `json:"qty"`
	Value        float64    `json:"value"`
	SubmittedAt  *time.Time `json:"submittedAt"`
}

// The row statuses, as the page shows them.
const (
	materialsBookingWaitingForBooking = "Waiting for Booking"
	materialsBookingWaitingSupplier   = "Waiting Supplier"
	materialsBookingSupplierRejected  = "Supplier Rejected"
	materialsBookingPartiallyBooked   = "Partially Booked"
	materialsBookingBooked            = "Booked"
)

var materialsBookingItemListSpec = listquery.RowSpec[materialsBookingRow]{
	Columns: []listquery.RowColumn[materialsBookingRow]{
		{Key: "bookingId", Label: "Booking ID", Get: func(r materialsBookingRow) any { return r.BookingID }},
		{Key: "buyer", Label: "Buyer", Get: func(r materialsBookingRow) any { return r.Buyer }},
		{Key: "style", Label: "Style", Get: func(r materialsBookingRow) any { return r.Style }},
		{Key: "csNumber", Label: "CS Number", Get: func(r materialsBookingRow) any { return r.CsNumber }},
		{Key: "usn", Label: "USN Number", Get: func(r materialsBookingRow) any { return r.Usn }},
		{Key: "itemName", Label: "Item Name", Get: func(r materialsBookingRow) any { return r.ItemName }},
		{Key: "category", Label: "Category", Get: func(r materialsBookingRow) any { return r.Category }},
		{Key: "source", Label: "Source", Get: func(r materialsBookingRow) any { return r.Source }},
		{Key: "approvedSupplier", Label: "Approved Supplier", Get: func(r materialsBookingRow) any { return r.ApprovedSupplier }},
		{Key: "approvedPriceLabel", Label: "Approved Price", Get: func(r materialsBookingRow) any { return r.ApprovedPriceLabel }},
		{Key: "requiredQty", Label: "Required QTY", Type: listquery.Number, Get: func(r materialsBookingRow) any { return r.RequiredQty }},
		{Key: "bookingQty", Label: "Booking QTY", Type: listquery.Number, Get: func(r materialsBookingRow) any { return r.BookingQty }},
		{Key: "balanceQty", Label: "Balance QTY", Type: listquery.Number, Get: func(r materialsBookingRow) any { return r.BalanceQty }},
		{Key: "unit", Label: "UM", Get: func(r materialsBookingRow) any { return r.Unit }},
		{Key: "status", Label: "Status", Get: func(r materialsBookingRow) any { return r.Status }},
		{Key: "statusDate", Label: "Status Date", Type: listquery.Date, Get: func(r materialsBookingRow) any { return r.StatusDate }},
	},
	SearchKeys: []string{"bookingId", "buyer", "style", "csNumber", "usn", "itemName", "source", "approvedSupplier", "status"},
}

// MountMaterialsBooking registers the Materials Booking endpoints on the
// authenticated staff group.
func MountMaterialsBooking(protected gin.IRoutes) {
	listquery.Mount(protected, "/materials-bookings/items/list", materialsBookingItemListSpec, "Materials Booking",
		loadMaterialsBookingItems)
	protected.GET("/materials-bookings/items/:itemId", GetMaterialsBookingItem)
	protected.POST("/materials-bookings", CreateMaterialsBooking)
}

// loadMaterialsBookingItems is every bookable line on the cost sheets the
// caller may see (?scope=all as on the cost sheet lists), newest sheet
// first.
func loadMaterialsBookingItems(c *gin.Context, _ bool) ([]materialsBookingRow, bool) {
	sheetIDs, ok := visibleCostSheetIDs(c)
	if !ok {
		return nil, false
	}
	rows, err := materialsBookingRows(config.DB, sheetIDs, nil, false)
	if err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	return rows, true
}

// GetMaterialsBookingItem is one bookable line with its approved suppliers
// and every booking made against it (the Booked-NN popup, the Create
// Booking page).
func GetMaterialsBookingItem(c *gin.Context) {
	itemID, err := strconv.ParseUint(c.Param("itemId"), 10, 64)
	if err != nil || itemID == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "itemId must be a positive integer")
		return
	}
	row, ok := visibleMaterialsBookingRow(c, uint(itemID))
	if !ok {
		return
	}
	httpx.OK(c, row)
}

// createMaterialsBookingRequest books Qty of ItemID with the supplier of
// the line's approved award SupplierID, at the approved price.
type createMaterialsBookingRequest struct {
	ItemID           uint    `json:"itemId"`
	SupplierID       uint    `json:"supplierId"`
	Qty              float64 `json:"qty"`
	PaymentTerm      string  `json:"paymentTerm"`
	DeliveryLocation string  `json:"deliveryLocation"`
	PartialDelivery  string  `json:"partialDelivery"`
	TransportMode    string  `json:"transportMode"`
	DeliveryDate     string  `json:"deliveryDate"`
	Remarks          string  `json:"remarks"`
}

// CreateMaterialsBooking books part or all of a line's balance with one of
// its approved suppliers and issues the booking its BKN-… number. The
// booking waits on the supplier (7100_mb_waiting_supplier). It answers 201
// with the line's row, bookings included.
func CreateMaterialsBooking(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var req createMaterialsBookingRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	req.DeliveryDate = strings.TrimSpace(req.DeliveryDate)
	switch {
	case req.ItemID == 0:
		httpx.Fail(c, http.StatusBadRequest, "item_required", "itemId is required")
		return
	case req.SupplierID == 0:
		httpx.Fail(c, http.StatusBadRequest, "supplier_required", "supplierId is required")
		return
	case req.Qty <= 0:
		httpx.Fail(c, http.StatusBadRequest, "invalid_qty", "qty must be greater than 0")
		return
	}
	if req.DeliveryDate != "" {
		if _, err := time.Parse(time.DateOnly, req.DeliveryDate); err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_delivery_date", "deliveryDate must be YYYY-MM-DD")
			return
		}
	}
	row, ok := visibleMaterialsBookingRow(c, req.ItemID)
	if !ok {
		return
	}
	idx := slices.IndexFunc(row.Suppliers, func(s materialsBookingSupplier) bool { return s.SupplierID == req.SupplierID })
	if idx < 0 {
		httpx.Fail(c, http.StatusUnprocessableEntity, "supplier_not_approved",
			"the supplier is not one of the line's approved suppliers")
		return
	}
	supplier := row.Suppliers[idx]

	var created models.MaterialBooking
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		// Serialise bookings of the one line, so two at once cannot both
		// take the same balance.
		// (Postgres only: the SQLite test database has no row locks.)
		if tx.Dialector.Name() == "postgres" {
			if err := tx.Exec("SELECT id FROM items WHERE id = ? FOR UPDATE", req.ItemID).Error; err != nil {
				return err
			}
		}
		var booked float64
		if err := tx.Model(&models.MaterialBooking{}).
			Where("item_id = ? AND status <> ?", req.ItemID, models.MaterialBookingStatusSupplierRejected).
			Select("COALESCE(SUM(qty), 0)").Scan(&booked).Error; err != nil {
			return err
		}
		direct, err := directPis(tx, []uint{req.ItemID})
		if err != nil {
			return err
		}
		for _, pi := range direct[req.ItemID] {
			booked += pi.Qty
		}
		if balance := row.RequiredQty - booked; req.Qty > balance+1e-6 {
			return errBookingOverBalance
		}
		no, err := models.NewMaterialBookingNo(tx)
		if err != nil {
			return err
		}
		created = models.MaterialBooking{
			BookingNo: no, ItemID: req.ItemID, CostSheetID: row.CostSheetID,
			BidQuotationAwardID: supplier.AwardID, SupplierID: supplier.SupplierID, SupplierName: supplier.SupplierName,
			Status: models.MaterialBookingStatusWaitingSupplier,
			Qty:    req.Qty, UnitPrice: supplier.ApprovedPrice, Value: req.Qty * supplier.ApprovedPrice,
			Currency: row.Currency, Unit: row.Unit,
			PaymentTerm: strings.TrimSpace(req.PaymentTerm), DeliveryLocation: strings.TrimSpace(req.DeliveryLocation),
			PartialDelivery: strings.TrimSpace(req.PartialDelivery), TransportMode: strings.TrimSpace(req.TransportMode),
			DeliveryDate: req.DeliveryDate, Remarks: strings.TrimSpace(req.Remarks),
		}
		created.OUId, created.OUName, created.OUGid = claims.UserID, claims.Name, claims.GroupID
		created.CreatedByName, created.CreatedByRole = claims.Name, claims.Role
		created.Visibility = true
		return tx.Create(&created).Error
	})
	if errors.Is(err, errBookingOverBalance) {
		httpx.Fail(c, http.StatusUnprocessableEntity, "qty_over_balance", err.Error())
		return
	}
	if err != nil {
		writeServiceError(c, err)
		return
	}
	updated, ok := visibleMaterialsBookingRow(c, req.ItemID)
	if !ok {
		return
	}
	httpx.Created(c, gin.H{"booking": toMaterialsBookingEntry(created), "item": updated})
}

var errBookingOverBalance = errors.New("qty is more than the line's balance qty")

// visibleMaterialsBookingRow is itemID's row with its bookings, or a 404
// written when the line is not bookable or on a sheet the caller may not
// see.
func visibleMaterialsBookingRow(c *gin.Context, itemID uint) (materialsBookingRow, bool) {
	sheetIDs, ok := visibleCostSheetIDs(c)
	if !ok {
		return materialsBookingRow{}, false
	}
	rows, err := materialsBookingRows(config.DB, sheetIDs, &itemID, true)
	if err != nil {
		writeServiceError(c, err)
		return materialsBookingRow{}, false
	}
	if len(rows) == 0 {
		httpx.Fail(c, http.StatusNotFound, "not_found",
			"the line is not ready for booking (needs CEO-approved supplier price and CAD approval)")
		return materialsBookingRow{}, false
	}
	return rows[0], true
}

// visibleCostSheetIDs is the ids of the cost sheets the caller may see.
func visibleCostSheetIDs(c *gin.Context) ([]uint, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return nil, false
	}
	query, ok := scopeCostSheetList(c, claims, config.DB.Model(&models.CostSheet{}))
	if !ok {
		return nil, false
	}
	var ids []uint
	if err := query.Pluck("cost_sheets.id", &ids).Error; err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	return ids, true
}

// materialsBookingLine is a bookable line as read from the database.
type materialsBookingLine struct {
	ItemID            uint
	CostSheetID       uint
	OrderBookID       *uint
	Usn               string
	ItemName          string
	Category          string
	Source            string
	Um                string
	Yy                float64
	Wastage           float64
	Buyer             string
	Style             string
	OrderNo           string
	OrderQty          float64
	FabricConsumption *float64
	FabricWastage     *float64
	CctWaste          *float64
}

// materialsBookingAward is an approved award of a line.
type materialsBookingAward struct {
	ID            uint
	ItemID        uint
	QuotationID   uint
	SupplierID    uint
	SupplierName  string
	Qty           float64
	ApprovedPrice float64
	Currency      string
}

// materialsBookingRows builds the rows of the lines on sheetIDs (narrowed
// to one line when itemID is set) that are ready for booking, newest sheet
// first. withBookings attaches each row's bookings.
func materialsBookingRows(db *gorm.DB, sheetIDs []uint, itemID *uint, withBookings bool) ([]materialsBookingRow, error) {
	rows := []materialsBookingRow{}
	if len(sheetIDs) == 0 {
		return rows, nil
	}
	trimsCats := []string{string(models.ItemCategoryTrim), string(models.ItemCategoryPacking),
		string(models.ItemCategoryMis), string(models.ItemCategoryOther)}
	query := db.Table("items AS item").
		Select(`item.id AS item_id, item.cost_sheet_id, sheet.order_book_id, item.usn, item.item_name,
			item.category, item.source, item.um, item.yy, item.wastage,
			sheet.buyer, sheet.style, sheet.order_no, sheet.qty AS order_qty,
			fr.approved_consumption AS fabric_consumption, fr.wastage AS fabric_wastage,
			tr.cct_waste AS cct_waste`).
		Joins("JOIN cost_sheets AS sheet ON sheet.id = item.cost_sheet_id AND sheet.deleted_at IS NULL").
		Joins("LEFT JOIN fabric_reviews AS fr ON fr.item_id = item.id").
		Joins("LEFT JOIN trims_reviews AS tr ON tr.item_id = item.id").
		Where("item.deleted_at IS NULL AND item.visibility = ? AND item.cost_sheet_id IN ?", true, sheetIDs).
		// CAD approved the consumption.
		Where(`((item.category = ? AND (fr.submitted_at IS NOT NULL OR fr.status = ?))
			OR (item.category IN ? AND tr.approved AND (tr.submitted_at IS NOT NULL OR tr.status = ?)))`,
			models.ItemCategoryFabric, models.ReviewStatusCadApproved, trimsCats, models.ReviewStatusCadApproved).
		// The CEO approved its supplier price.
		Where(`EXISTS (SELECT 1 FROM bid_quotation_awards AS award
			JOIN bid_quotations AS quotation ON quotation.id = award.bid_quotation_id AND quotation.deleted_at IS NULL
			WHERE award.item_id = item.id AND award.deleted_at IS NULL AND quotation.status = ?)`,
			models.BidQuotationStatusApproved).
		Order("item.cost_sheet_id DESC, item.id ASC")
	if itemID != nil {
		query = query.Where("item.id = ?", *itemID)
	}
	var lines []materialsBookingLine
	if err := query.Scan(&lines).Error; err != nil {
		return nil, err
	}
	if len(lines) == 0 {
		return rows, nil
	}
	ids := make([]uint, len(lines))
	for i, l := range lines {
		ids[i] = l.ItemID
	}

	awards, err := latestApprovedAwards(db, ids)
	if err != nil {
		return nil, err
	}
	var bookings []models.MaterialBooking
	if err := db.Where("item_id IN ?", ids).Order("created_at ASC, id ASC").Find(&bookings).Error; err != nil {
		return nil, err
	}
	bookingsByItem := map[uint][]models.MaterialBooking{}
	for _, b := range bookings {
		bookingsByItem[b.ItemID] = append(bookingsByItem[b.ItemID], b)
	}

	direct, err := directPis(db, ids)
	if err != nil {
		return nil, err
	}

	for _, l := range lines {
		row := materialsBookingRow{
			ItemID: l.ItemID, CostSheetID: l.CostSheetID, OrderBookID: l.OrderBookID,
			Buyer: l.Buyer, Style: l.Style, CsNumber: l.OrderNo, Usn: l.Usn, ItemName: l.ItemName,
			Category: sourcing.SectionLabel(l.Category), Source: l.Source, Unit: l.Um,
			OrderQty: l.OrderQty,
		}
		row.CadConsumption, row.CadWastage = cadFigures(l)
		row.RequiredQty = requiredQty(row.OrderQty, row.CadConsumption, row.CadWastage)
		applyApprovedAwards(&row, awards[l.ItemID])
		applyBookings(&row, bookingsByItem[l.ItemID], direct[l.ItemID], withBookings)
		rows = append(rows, row)
	}
	if withBookings {
		return rows, attachSubmittedPis(db, rows)
	}
	return rows, nil
}

// directPis is the items' PIs entered without a booking, oldest first.
func directPis(db *gorm.DB, itemIDs []uint) (map[uint][]materialsBookingDirectPi, error) {
	var pis []materialsBookingDirectPi
	if err := db.Table("supplier_pi_lines AS l").
		Select(`l.item_id, spi.id, spi.pi_number, spi.status, spi.supplier_id, spi.supplier_name, l.qty, l.value, spi.submitted_at`).
		Joins("JOIN supplier_pis AS spi ON spi.id = l.supplier_pi_id AND spi.deleted_at IS NULL").
		Where("l.material_booking_id IS NULL AND l.item_id IN ?", itemIDs).
		Order("l.id").Scan(&pis).Error; err != nil {
		return nil, err
	}
	out := map[uint][]materialsBookingDirectPi{}
	for _, pi := range pis {
		pi.Status = staffPiStatus(pi.Status)
		out[pi.ItemID] = append(out[pi.ItemID], pi)
	}
	return out, nil
}

// attachSubmittedPis fills the bookings' PI (models/supplier_pi.go). A
// draft PI is left out: only its supplier sees it.
func attachSubmittedPis(db *gorm.DB, rows []materialsBookingRow) error {
	byID := map[uint]*materialsBookingEntry{}
	ids := []uint{}
	for i := range rows {
		for j := range rows[i].Bookings {
			b := &rows[i].Bookings[j]
			byID[b.ID] = b
			ids = append(ids, b.ID)
		}
	}
	if len(ids) == 0 {
		return nil
	}
	var pis []struct {
		BookingID   uint
		PiNumber    string
		Status      string
		SubmittedAt *time.Time
	}
	if err := db.Table("supplier_pi_lines AS l").
		Select("l.material_booking_id AS booking_id, spi.pi_number, spi.status, spi.submitted_at").
		Joins("JOIN supplier_pis AS spi ON spi.id = l.supplier_pi_id").
		Where("l.material_booking_id IN ? AND spi.status <> ?", ids, models.SupplierPIStatusDraft).
		Scan(&pis).Error; err != nil {
		return err
	}
	for _, pi := range pis {
		byID[pi.BookingID].PiStatus = staffPiStatus(pi.Status)
		byID[pi.BookingID].PiNumber, byID[pi.BookingID].PiSubmittedAt = pi.PiNumber, pi.SubmittedAt
	}
	return nil
}

// cadFigures is the consumption and wastage % CAD approved for a line.
// A fabric line takes its Final Consumption card, falling back to the
// costed yy / wastage for a value CAD did not record; any other line is
// consumed as costed, with CAD's CCT waste (the costed wastage when CAD
// left it unchanged).
func cadFigures(l materialsBookingLine) (consumption, wastage float64) {
	consumption, wastage = l.Yy, l.Wastage
	if models.ItemCategory(l.Category) == models.ItemCategoryFabric {
		if l.FabricConsumption != nil {
			consumption = *l.FabricConsumption
		}
		if l.FabricWastage != nil {
			wastage = *l.FabricWastage
		}
		return consumption, wastage
	}
	if l.CctWaste != nil {
		wastage = *l.CctWaste
	}
	return consumption, wastage
}

// requiredQty is (order qty × CAD consumption) + CAD wastage, the wastage
// being wastagePct % of order qty × CAD consumption.
func requiredQty(orderQty, consumption, wastagePct float64) float64 {
	base := orderQty * consumption
	return base + base*wastagePct/100
}

// latestApprovedAwards is each line's awards from its most recently
// approved quotation (a line re-bid later keeps only the newer awards).
func latestApprovedAwards(db *gorm.DB, itemIDs []uint) (map[uint][]materialsBookingAward, error) {
	var awards []materialsBookingAward
	err := db.Table("bid_quotation_awards AS award").
		Select(`award.id, award.item_id, award.bid_quotation_id AS quotation_id, award.supplier_id,
			award.supplier_name, award.qty, award.approved_price, quotation.currency`).
		Joins("JOIN bid_quotations AS quotation ON quotation.id = award.bid_quotation_id AND quotation.deleted_at IS NULL").
		Where("award.deleted_at IS NULL AND quotation.status = ? AND award.item_id IN ?",
			models.BidQuotationStatusApproved, itemIDs).
		Order("quotation.approved_at DESC NULLS LAST, quotation.id DESC, award.id ASC").
		Scan(&awards).Error
	if err != nil {
		return nil, err
	}
	out := map[uint][]materialsBookingAward{}
	latest := map[uint]uint{}
	for _, a := range awards {
		if q, seen := latest[a.ItemID]; seen && q != a.QuotationID {
			continue
		}
		latest[a.ItemID] = a.QuotationID
		out[a.ItemID] = append(out[a.ItemID], a)
	}
	return out, nil
}

// applyApprovedAwards fills the row's approved supplier and price columns.
func applyApprovedAwards(row *materialsBookingRow, awards []materialsBookingAward) {
	row.Suppliers = make([]materialsBookingSupplier, 0, len(awards))
	prices := []float64{}
	for _, a := range awards {
		row.Suppliers = append(row.Suppliers, materialsBookingSupplier{
			AwardID: a.ID, SupplierID: a.SupplierID, SupplierName: a.SupplierName,
			ApprovedPrice: a.ApprovedPrice, AwardedQty: a.Qty,
		})
		if !slices.Contains(prices, a.ApprovedPrice) {
			prices = append(prices, a.ApprovedPrice)
		}
		if row.Currency == "" {
			row.Currency = a.Currency
		}
	}
	row.ApprovedSupplierCount = len(row.Suppliers)
	switch row.ApprovedSupplierCount {
	case 0:
	case 1:
		row.ApprovedSupplier = row.Suppliers[0].SupplierName
	default:
		row.ApprovedSupplier = zeroPadCount(row.ApprovedSupplierCount)
	}
	row.ApprovedPriceCount = len(prices)
	switch len(prices) {
	case 0:
	case 1:
		price := prices[0]
		row.ApprovedPrice = &price
		row.ApprovedPriceLabel = strconv.FormatFloat(price, 'f', -1, 64)
	default:
		row.ApprovedPriceLabel = zeroPadCount(len(prices))
	}
}

// applyBookings fills the row's booking columns and status from the line's
// bookings (oldest first) and its PIs without one.
func applyBookings(row *materialsBookingRow, bookings []models.MaterialBooking, direct []materialsBookingDirectPi, withBookings bool) {
	nos := make([]string, 0, len(bookings))
	waiting, rejected, active := false, false, 0
	var last time.Time
	for _, b := range bookings {
		nos = append(nos, b.BookingNo)
		if b.CountsTowardsBooked() {
			row.BookingQty += b.Qty
			active++
		}
		switch b.Status {
		case models.MaterialBookingStatusWaitingSupplier:
			waiting = true
		case models.MaterialBookingStatusSupplierRejected:
			rejected = true
		}
		if b.CreatedAt.After(last) {
			last = b.CreatedAt
		}
		if b.RespondedAt != nil && b.RespondedAt.After(last) {
			last = *b.RespondedAt
		}
		if withBookings {
			row.Bookings = append(row.Bookings, toMaterialsBookingEntry(b))
		}
	}
	for _, pi := range direct {
		row.BookingQty += pi.Qty
		active++
		if pi.SubmittedAt != nil && pi.SubmittedAt.After(last) {
			last = *pi.SubmittedAt
		}
	}
	if withBookings {
		row.DirectPis = direct
	}
	row.BookingID = models.MaterialBookingIDLabel(nos)
	row.BookingCount = len(nos)
	row.BalanceQty = row.RequiredQty - row.BookingQty
	if row.RequiredQty > 0 {
		row.BalancePercent = row.BalanceQty / row.RequiredQty * 100
	}
	if !last.IsZero() {
		row.StatusDate = last.Format(time.DateOnly)
	}
	switch {
	case len(bookings) == 0 && len(direct) == 0:
		row.Status = materialsBookingWaitingForBooking
	case waiting:
		row.Status = materialsBookingWaitingSupplier
	case active == 0 && rejected:
		row.Status = materialsBookingSupplierRejected
	case row.BalanceQty > 1e-6:
		row.Status = materialsBookingPartiallyBooked
	default:
		row.Status = materialsBookingBooked
	}
}

func toMaterialsBookingEntry(b models.MaterialBooking) materialsBookingEntry {
	return materialsBookingEntry{
		ID: b.ID, BookingNo: b.BookingNo, SupplierID: b.SupplierID, SupplierName: b.SupplierName,
		Qty: b.Qty, UnitPrice: b.UnitPrice, Value: b.Value, Currency: b.Currency, Unit: b.Unit,
		PaymentTerm: b.PaymentTerm, DeliveryLocation: b.DeliveryLocation, PartialDelivery: b.PartialDelivery,
		TransportMode: b.TransportMode, DeliveryDate: b.DeliveryDate, Status: b.Status,
		RejectReason: b.RejectReason, CreatedByName: b.CreatedByName, CreatedAt: b.CreatedAt.Format(time.RFC3339),
	}
}

// zeroPadCount is n at least two digits wide ("02", "10").
func zeroPadCount(n int) string {
	if n < 10 {
		return "0" + strconv.Itoa(n)
	}
	return strconv.Itoa(n)
}
