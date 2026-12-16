package controllers

// Order Book Excel import: POST /orderbook/import — the Order Book page's
// Export button. Reads the company's Order Book sheet (the layout the
// Template button downloads — see orderbook_export_controller.go) and books
// every row as an OrderBook (one per Texora number, or per buyer + style
// when the row has none) with a PoOrderBook (one per row's PO).
//
// A row whose Costing Number is already in the Order Book is skipped as
// existing; every other row is uploaded. Every write
// still goes through the generic OrderBook/PoOrderBook services, so the
// usual create permission, ownership, validation and activity log apply.

import (
	"context"
	"errors"
	"fmt"
	"math"
	"net/http"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/xuri/excelize/v2"
	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
)

// maxOrderBookImportBytes caps one upload — the template with ~2k rows is
// well under 1 MB.
const maxOrderBookImportBytes = 10 << 20

// orderBookImportHeaders is the template's header row, in column order
// (A..P). The upload is rejected unless its header row matches this
// exactly (compared with orderBookImportHeaderKey), so only this template
// can be imported.
//
// Column A is the order's Texora number — its OAN, which is also its cost
// sheet / projection number (see OrderBookOAN). The export fills it in;
// the import books a row under the order with that number, or keeps it
// as a new order's number (see obImpOrderNo / importOrderBookRows).
var orderBookImportHeaders = []string{
	"Texora- Costing Number/ Projection", "Factory", "BUYER", "Brand", "DEPT", "STYLE NO", "PO", "DESCRIPTION/ ITEM",
	"Planned Line", "ORDER QTY", "Ship Date", "PCD", "Style Image", "SMV", "CM", "FOB",
}

// orderBookExportHeaders is the header row the export / Template download
// writes: the import's columns (A..P) plus Machine Earning (Q). The import
// only requires A..P, so Machine Earning is optional on upload and ignored.
var orderBookExportHeaders = append(append([]string{}, orderBookImportHeaders...), "Machine Earning")

// Column positions in orderBookImportHeaders.
const (
	obImpTexoraNo = iota
	obImpFactory
	obImpBuyer
	obImpBrand
	obImpDept
	obImpStyle
	obImpPo
	obImpDescription
	obImpPlannedLine
	obImpOrderQty
	obImpShipDate
	obImpPcd
	obImpStyleImage
	obImpSmv
	obImpCm
	obImpFob
)

// orderBookImportHeaderScanRows is how many rows from the top are searched
// for the header row (the template has a totals row above it).
const orderBookImportHeaderScanRows = 10

// orderBookImportColour is the colour an imported order and its POs are
// booked under: the sheet has no colour/size breakdown, but a PO's Order
// Qty is stored per colour (PoOrderBookMatrixEntry.Colour is required).
// Imported orders are saved with SizeLater, so they show as an "Order
// Breakdown" pending task until someone enters the real breakdown.
const orderBookImportColour = "Assorted"

// OrderBookImportSkip is one sheet row that wasn't imported (or was
// skipped), and why — written for the user, saying what to fix.
type OrderBookImportSkip struct {
	Row    int    `json:"row"`
	Reason string `json:"reason"`
}

// OrderBookImportResult is POST /orderbook/import's response.
type OrderBookImportResult struct {
	TotalRows     int `json:"totalRows"`
	OrdersCreated int `json:"ordersCreated"`
	PosCreated    int `json:"posCreated"`
	// SkippedExisting: rows whose Costing Number was already in the Order
	// Book before this upload.
	SkippedExisting int `json:"skippedExisting"`
	// SkippedDuplicate: rows with no PO for an order an earlier row of the
	// same sheet already booked — nothing new to add — and rows whose PO
	// number the buyer already holds on a live PO (models.FindDuplicatePo):
	// a PO is never booked twice.
	SkippedDuplicate int `json:"skippedDuplicate"`
	// Skipped: one entry per skipped row (SkippedExisting +
	// SkippedDuplicate), saying which order / PO already exists.
	Skipped []OrderBookImportSkip `json:"skipped"`
	// Failed: rows that couldn't be imported, each with the reason.
	Failed []OrderBookImportSkip `json:"failed"`
	// BuyersCreated: names of the buyers the sheet named that didn't exist
	// yet, added as name-only draft buyers (see createImportedBuyer).
	BuyersCreated []string `json:"buyersCreated"`
	// FactoriesCreated: factories the sheet named that didn't exist yet,
	// added with the sheet's name as both full and short name (see
	// createImportedFactory).
	FactoriesCreated []string `json:"factoriesCreated"`
}

// importedBuyerStatus is the status a buyer added by the import gets: the
// Buyer form's draft code ("10_buyer_draft"), since only its name is known
// and a draft skips the Add Buyer required-field check (models.Buyer.
// Validate). The user fills in the rest from the Buyer page later.
const importedBuyerStatus = models.BuyerStatusDraft

// orderBookImportHeaderKey normalises a header cell for matching: case,
// line breaks, repeated spaces and spaces around "/" don't matter.
func orderBookImportHeaderKey(s string) string {
	s = strings.ToLower(strings.Join(strings.Fields(s), " "))
	return strings.ReplaceAll(strings.ReplaceAll(s, "/ ", "/"), " /", "/")
}

// findOrderBookImportHeader returns the index of the template's header
// row, or -1 when none of the top rows matches it.
func findOrderBookImportHeader(rows [][]string) int {
	for i := 0; i < len(rows) && i < orderBookImportHeaderScanRows; i++ {
		row := rows[i]
		if len(row) < len(orderBookImportHeaders) {
			continue
		}
		match := true
		for col, want := range orderBookImportHeaders {
			if orderBookImportHeaderKey(row[col]) != orderBookImportHeaderKey(want) {
				match = false
				break
			}
		}
		if match {
			return i
		}
	}
	return -1
}

// obImpCell is row[col] trimmed, or "" past the row's end.
func obImpCell(row []string, col int) string {
	if col >= len(row) {
		return ""
	}
	return strings.TrimSpace(row[col])
}

// obImpNumber parses a numeric cell; blank is 0.
func obImpNumber(row []string, col int) (float64, error) {
	s := strings.ReplaceAll(obImpCell(row, col), ",", "")
	if s == "" {
		return 0, nil
	}
	v, err := strconv.ParseFloat(s, 64)
	if err != nil || math.IsNaN(v) || math.IsInf(v, 0) {
		return 0, fmt.Errorf("%s %q is not a number", orderBookImportHeaders[col], s)
	}
	return v, nil
}

// obImpDateLayouts are the text date formats accepted besides Excel's own
// date cells.
var obImpDateLayouts = []string{"2006-01-02", "02/01/2006", "2/1/2006", "02-01-2006", "02-Jan-2006", "2-Jan-2006", "02-Jan-06", "2-Jan-06", "02 Jan 2006"}

// obImpDate parses a date cell into YYYY-MM-DD; blank or an Excel error
// value (#REF! etc.) is "".
func obImpDate(row []string, col int) (string, error) {
	s := obImpCell(row, col)
	if s == "" || strings.HasPrefix(s, "#") {
		return "", nil
	}
	if serial, err := strconv.ParseFloat(s, 64); err == nil {
		t, err := excelize.ExcelDateToTime(serial, false)
		if err != nil {
			return "", fmt.Errorf("%s %q is not a valid date", orderBookImportHeaders[col], s)
		}
		return t.Format("2006-01-02"), nil
	}
	for _, layout := range obImpDateLayouts {
		if t, err := time.Parse(layout, s); err == nil {
			return t.Format("2006-01-02"), nil
		}
	}
	return "", fmt.Errorf("%s %q is not a valid date", orderBookImportHeaders[col], s)
}

// obImpErrorMessage turns a service error into one line for the report.
func obImpErrorMessage(err error) string {
	if ve, ok := models.AsValidationErrors(err); ok {
		msgs := make([]string, 0, len(ve.Errors))
		for _, fe := range ve.Errors {
			msgs = append(msgs, fe.Field+": "+fe.Message)
		}
		return strings.Join(msgs, "; ")
	}
	return err.Error()
}

// obImpKey is the case-insensitive key a buyer name, style or PO is
// matched on.
func obImpKey(s string) string {
	return strings.ToLower(strings.Join(strings.Fields(s), " "))
}

// obImpOrderNoPattern is a Texora order number: G<2-digit year>-<n>.
var obImpOrderNoPattern = regexp.MustCompile(`^G(\d{2})-0*(\d+)$`)

// obImpOrderNo reads the Costing Number/ Projection cell: a Texora number
// like "G26-144" (case and spaces ignored), normalised, or ok=false for a
// blank cell or any other text.
func obImpOrderNo(cell string) (string, bool) {
	s := strings.ToUpper(strings.Join(strings.Fields(cell), ""))
	m := obImpOrderNoPattern.FindStringSubmatch(s)
	if m == nil {
		return "", false
	}
	return "G" + m[1] + "-" + m[2], true
}

// ImportOrderBookExcel handles POST /api/v0.1/orderbook/import (multipart
// "file", an .xlsx in the Order Book template). Each row books one PO:
//
//   - BUYER is matched to an existing buyer's name (ignoring case/spacing);
//     a name with no match is added as a new name-only draft buyer, when
//     the caller may write buyers. STYLE NO is required.
//   - Texora- Costing Number/ Projection: a number like G26-144 picks the
//     order with that number, or creates one that keeps it. Blank or any
//     other text means no number: the order is the one with the same
//     buyer + style, or a new one with a freshly generated number.
//   - A new order is built from the row (Factory, Brand, DEPT, Planned
//     Line, SMV, CM, FOB). A Factory not in the factories list is added.
//   - A row whose Costing Number matches an order already in the Order
//     Book is skipped as existing. That is the only "already exists"
//     check: every other row is uploaded.
//   - The PO carries ORDER QTY, Ship Date and PCD. A row with a blank PO
//     only books the order (if it's new), since there's no PO to hold them.
//
// DESCRIPTION/ITEM has no Order Book field and Style Image is a picture
// slot ("keep blank"), so neither is stored.
func ImportOrderBookExcel(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	ctx := actorContext(c, claims)
	if !dbmodel.CanAction(ctx, orderBookController.Service.Policy, claims.UserID, claims.Role, dbmodel.ActionCreate) ||
		!dbmodel.CanAction(ctx, poOrderBookController.Service.Policy, claims.UserID, claims.Role, dbmodel.ActionCreate) {
		httpx.Fail(c, http.StatusForbidden, "forbidden", "not allowed to create orders")
		return
	}

	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxOrderBookImportBytes+1<<20)
	header, err := c.FormFile("file")
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "missing_file", "attach the Excel file as form field \"file\" (at most 10 MB)")
		return
	}
	if header.Size > maxOrderBookImportBytes {
		httpx.Fail(c, http.StatusBadRequest, "file_too_large", "the file is larger than 10 MB")
		return
	}
	if !strings.HasSuffix(strings.ToLower(header.Filename), ".xlsx") {
		httpx.Fail(c, http.StatusBadRequest, "invalid_file_type", "upload the Order Book template as an .xlsx file")
		return
	}
	file, err := header.Open()
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_file", "could not read the uploaded file")
		return
	}
	defer file.Close()

	book, err := excelize.OpenReader(file)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_sheet", "the file is not a readable .xlsx workbook")
		return
	}
	defer book.Close()
	// Raw values: dates come back as Excel serial numbers and numbers
	// without their display formatting, whatever the cell format is.
	rows, err := book.GetRows(book.GetSheetName(0), excelize.Options{RawCellValue: true})
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_sheet", "could not read the first sheet")
		return
	}
	headerAt := findOrderBookImportHeader(rows)
	if headerAt < 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_template",
			"this is not the Order Book template — the first sheet's header row must be: "+
				strings.Join(orderBookImportHeaders, " | "))
		return
	}

	// Factories have no permission of their own (POST /factories is open
	// to any signed-in user), so the import may always add one.
	hooks := orderBookImportHooks{createFactory: func(name string) error { return createImportedFactory(c, claims, name) }}
	if rbac.Cache != nil && rbac.Cache.Has(claims.Role, rbac.PermBuyerWrite) {
		hooks.createBuyer = func(name string) (uint, error) { return createImportedBuyer(c, claims, name) }
	}
	result, err := importOrderBookRows(ctx, config.DB.WithContext(c.Request.Context()), claims, hooks, rows, headerAt)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, result)
}

// createImportedBuyer adds a buyer the sheet names but the buyers table
// doesn't have yet: only BuyerName is set, as a draft (importedBuyerStatus),
// owned and logged the same way CreateBuyer does it.
func createImportedBuyer(c *gin.Context, claims *authn.Claims, name string) (uint, error) {
	buyer := models.Buyer{BuyerName: name, Status: importedBuyerStatus}
	buyer.SetOrigin(dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: buyerOwnerGroup(c, claims)})
	buyer.CreatedByName, buyer.CreatedByRole = claims.Name, claims.Role
	buyer.UpdatedByName, buyer.UpdatedByRole = claims.Name, claims.Role
	if err := config.DB.WithContext(c.Request.Context()).Create(&buyer).Error; err != nil {
		return 0, err
	}
	publishResourceChange("buyer", buyer.ID, 0, "create", dto.ToBuyerSummaryDTO(buyer, false))
	logRequestActivity(c, activityEntry{
		EntityType: buyerResource, EntityID: buyer.ID,
		Action: activity.ActionCreate, After: &buyer,
		OwnerID: buyer.OUId, OwnerGroupID: buyer.OUGid, RecordVersion: buyer.Version,
	})
	return buyer.ID, nil
}

// createImportedFactory adds a factory the sheet names but the factories
// table doesn't have yet, the same way CreateFactory does: the sheet's
// name becomes both its full and short name (the short name is what an
// order stores and the New Order form's dropdown shows).
//
// It's owned by and stamped with the uploading user, like everything else
// the import adds.
func createImportedFactory(c *gin.Context, claims *authn.Claims, name string) error {
	factory := models.Factory{FullName: name, ShortName: name}
	factory.SetOrigin(dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: claims.GroupID})
	factory.CreatedByName, factory.CreatedByRole = claims.Name, claims.Role
	factory.UpdatedByName, factory.UpdatedByRole = claims.Name, claims.Role
	if err := config.DB.WithContext(c.Request.Context()).Create(&factory).Error; err != nil {
		return err
	}
	publishResourceChange("factory", factory.ID, 0, "create", factory)
	logRequestActivity(c, activityEntry{
		EntityType: "factory", EntityID: factory.ID,
		Action: activity.ActionCreate, After: &factory,
		OwnerID: factory.OUId, OwnerGroupID: factory.OUGid, RecordVersion: factory.Version,
	})
	return nil
}

// stampImportedBy records the uploading user on a row the import created
// (created + updated by) or added to (updated by only). Its owner id
// (ou_id) is already the uploader's — GenericService.Create sets it from
// the origin — but the generic create leaves the by-name/role columns
// blank, and adding a PO to an existing order doesn't touch the order row.
//
// UpdateColumns: no hooks and no version bump, so an editor that has the
// order open isn't sent into a version conflict by this stamp alone.
func stampImportedBy(db *gorm.DB, table string, id uint, claims *authn.Claims, created bool) error {
	cols := map[string]any{
		"updated_by_name": claims.Name,
		"updated_by_role": claims.Role,
		"updated_at":      time.Now(),
	}
	if created {
		cols["created_by_name"] = claims.Name
		cols["created_by_role"] = claims.Role
	}
	return db.Table(table).Where("id = ?", id).UpdateColumns(cols).Error
}

// orderBookImportHooks creates the buyers and factories a sheet names but
// the database doesn't have yet. A nil func means the caller may not add
// that kind of record.
type orderBookImportHooks struct {
	createBuyer   func(name string) (uint, error)
	createFactory func(name string) error
}

// importOrderBookRows books every data row below rows[headerAt].
//
// Rows carrying a Texora number (G<yy>-<n>) in the Costing Number/
// Projection column are booked first and grouped by that number: a new
// order is created and keeps the number. Rows without one (blank or other
// text) are grouped by buyer + style, and a new order gets a fresh number
// (models.NextOrderBookNo). A row whose Costing Number is already in the
// Order Book is skipped as existing.
func importOrderBookRows(ctx context.Context, db *gorm.DB, claims *authn.Claims, hooks orderBookImportHooks, rows [][]string, headerAt int) (OrderBookImportResult, error) {
	result := OrderBookImportResult{Skipped: []OrderBookImportSkip{}, Failed: []OrderBookImportSkip{}, BuyersCreated: []string{}, FactoriesCreated: []string{}}

	var buyers []struct {
		ID        uint
		BuyerName string
	}
	if err := db.Table("buyers").Select("id, buyer_name").Where("deleted_at IS NULL").Find(&buyers).Error; err != nil {
		return result, err
	}
	buyerIDs := make(map[string]uint, len(buyers))
	for _, b := range buyers {
		if k := obImpKey(b.BuyerName); k != "" {
			if _, dup := buyerIDs[k]; !dup {
				buyerIDs[k] = b.ID
			}
		}
	}

	// Factories are matched on short name or full name; an order stores
	// the short name, which is what the New Order form's dropdown offers.
	var factories []struct {
		FullName  string
		ShortName string
	}
	if err := db.Table("factories").Select("full_name, short_name").Where("deleted_at IS NULL").Order("id").Find(&factories).Error; err != nil {
		return result, err
	}
	factoryNames := make(map[string]string, 2*len(factories))
	for _, f := range factories {
		name := f.ShortName
		if strings.TrimSpace(name) == "" {
			name = f.FullName
		}
		for _, k := range []string{obImpKey(f.ShortName), obImpKey(f.FullName)} {
			if _, dup := factoryNames[k]; k != "" && !dup {
				factoryNames[k] = name
			}
		}
	}
	// resolveFactory returns the factory name to store for a sheet value,
	// adding the factory when it's new. A factory that can't be added
	// doesn't stop the order: the sheet's text is stored as it is.
	resolveFactory := func(raw string) string {
		name := strings.Join(strings.Fields(raw), " ")
		if name == "" {
			return ""
		}
		if known, ok := factoryNames[obImpKey(name)]; ok {
			return known
		}
		if hooks.createFactory == nil || len([]rune(name)) < 2 || len([]rune(name)) > 50 {
			return name
		}
		if err := hooks.createFactory(name); err != nil {
			return name
		}
		factoryNames[obImpKey(name)] = name
		result.FactoriesCreated = append(result.FactoriesCreated, name)
		return name
	}

	// Stored orders keyed by buyer id + style and by Texora number — what
	// "already exists" is checked against.
	// The Costing Numbers already in the Order Book — the only thing a
	// row is checked against.
	var orders []struct {
		ID        uint
		OrderNo   string
		CreatedAt time.Time
	}
	if err := db.Table("orderbook").Select("id, order_no, created_at").Where("deleted_at IS NULL").Find(&orders).Error; err != nil {
		return result, err
	}
	storedNo := make(map[string]bool, len(orders))
	for _, o := range orders {
		no := o.OrderNo
		if no == "" {
			no = models.OrderBookNoFor(o.ID, o.CreatedAt)
		}
		storedNo[strings.ToUpper(no)] = true
	}
	// Orders created by this upload, by Costing Number and by buyer +
	// style, so further rows of the same order add their PO to it.
	orderIDs := map[string]uint{}
	orderByNo := map[string]uint{}
	// What each order is, for the messages: its number, buyer id and
	// style.
	type orderInfo struct {
		no      string
		buyerID uint
		style   string
	}
	orderInfos := map[uint]orderInfo{}
	buyerNames := make(map[uint]string, len(buyers))
	for _, b := range buyers {
		buyerNames[b.ID] = b.BuyerName
	}
	// The sheet row that booked each order in this upload, so a repeat
	// can point back at it.
	orderFirstRow := map[uint]int{}
	// buyerReady caches, per buyer, why no order can be booked for it ("" when
	// it is selectable), so its grids are loaded once per upload.
	buyerReady := map[uint]string{}

	origin := dbmodel.Origin{UserID: claims.UserID, Name: claims.Name, GroupID: claims.GroupID}
	colour, _ := datatypes.NewJSONType([]string{orderBookImportColour}).MarshalJSON()

	// Numbered rows first, then the rest, each in sheet order.
	var numbered, unnumbered []int
	for i := headerAt + 1; i < len(rows); i++ {
		if _, ok := obImpOrderNo(obImpCell(rows[i], obImpTexoraNo)); ok {
			numbered = append(numbered, i)
		} else {
			unnumbered = append(unnumbered, i)
		}
	}

	for _, i := range append(numbered, unnumbered...) {
		row := rows[i]
		sheetRow := i + 1
		blank := true
		for col := range orderBookImportHeaders {
			if obImpCell(row, col) != "" && col != obImpStyleImage && col != obImpTexoraNo {
				blank = false
				break
			}
		}
		if blank {
			continue
		}
		result.TotalRows++
		fail := func(reason string) {
			result.Failed = append(result.Failed, OrderBookImportSkip{Row: sheetRow, Reason: reason})
		}
		skipped := func(reason string) {
			result.Skipped = append(result.Skipped, OrderBookImportSkip{Row: sheetRow, Reason: reason})
		}

		buyerName, style, poNumber := obImpCell(row, obImpBuyer), obImpCell(row, obImpStyle), obImpCell(row, obImpPo)
		var missing []string
		for _, f := range []struct{ name, value string }{{"BUYER", buyerName}, {"STYLE NO", style}} {
			if f.value == "" {
				missing = append(missing, f.name)
			}
		}
		if len(missing) > 0 {
			verb := "is"
			if len(missing) > 1 {
				verb = "are"
			}
			fail(fmt.Sprintf("%s %s blank — every order needs a buyer and a style number. "+
				"Fill in %s in the sheet and upload it again.",
				strings.Join(missing, " and "), verb, strings.Join(missing, " and ")))
			continue
		}
		buyerID, ok := buyerIDs[obImpKey(buyerName)]
		if !ok {
			if hooks.createBuyer == nil {
				fail(fmt.Sprintf("Buyer %q doesn't exist, and you don't have permission to add buyers — "+
					"fix the buyer name, or ask someone who can add buyers to add it first.", buyerName))
				continue
			}
			name := strings.Join(strings.Fields(buyerName), " ")
			id, err := hooks.createBuyer(name)
			if err != nil {
				fail(fmt.Sprintf("Could not add the new buyer %q: %s", name, obImpErrorMessage(err)))
				continue
			}
			buyerID = id
			buyerIDs[obImpKey(buyerName)] = id
			result.BuyersCreated = append(result.BuyersCreated, name)
		}
		// Orders are only booked against a selectable buyer (Active and set
		// up, models.LoadOrderBuyer). A buyer that isn't, including one just
		// added above as a Draft, fails its rows so the merchant can finish
		// it in Buyer master and import them again.
		readyMsg, checked := buyerReady[buyerID]
		if !checked {
			readyMsg = ""
			if b, err := models.LoadOrderBuyer(db, buyerID); err != nil && b == nil {
				if _, isValidation := models.AsValidationErrors(err); !isValidation {
					return result, err
				}
				readyMsg = fmt.Sprintf("Buyer %q was not found — fix the buyer name and upload the sheet again.", buyerName)
			} else if err != nil {
				readyMsg = fmt.Sprintf("Buyer %q is %s, so no order can be booked for it yet — finish its setup in "+
					"Buyer master and activate it, then upload these rows again.",
					b.BuyerName, models.BuyerStatusLabel(b.Status))
				if models.NormalizeBuyerStatus(b.Status) == models.BuyerStatusActive {
					readyMsg = fmt.Sprintf("Buyer %q is Active but its setup is incomplete, so no order can be booked "+
						"for it yet — finish its setup in Buyer master, then upload these rows again.", b.BuyerName)
				}
			}
			buyerReady[buyerID] = readyMsg
		}
		if readyMsg != "" {
			fail(readyMsg)
			continue
		}

		var numErr error
		num := func(col int) float64 {
			v, err := obImpNumber(row, col)
			if err != nil && numErr == nil {
				numErr = err
			}
			return v
		}
		qty, smv, cm, fob, line := num(obImpOrderQty), num(obImpSmv), num(obImpCm), num(obImpFob), num(obImpPlannedLine)
		shipDate, shipErr := obImpDate(row, obImpShipDate)
		pcd, pcdErr := obImpDate(row, obImpPcd)
		if err := errors.Join(numErr, shipErr, pcdErr); err != nil {
			fail(strings.ReplaceAll(err.Error(), "\n", "; ") + " — fix the cell and upload the sheet again.")
			continue
		}
		orderQty := int(math.Round(qty))

		orderNo, numberedRow := obImpOrderNo(obImpCell(row, obImpTexoraNo))
		// The only "already exists" check: the Costing Number.
		if numberedRow && storedNo[orderNo] {
			result.SkippedExisting++
			skipped(fmt.Sprintf("Already exists: Costing Number %s is already in the Order Book.", orderNo))
			continue
		}

		// A further row of an order created earlier in this upload adds
		// its PO to that order.
		orderKey := fmt.Sprintf("%d|%s", buyerID, obImpKey(style))
		var orderID uint
		if numberedRow {
			orderID = orderByNo[orderNo]
		} else {
			orderID = orderIDs[orderKey]
		}
		if orderID != 0 && poNumber == "" {
			info := orderInfos[orderID]
			result.SkippedDuplicate++
			skipped(fmt.Sprintf("Repeats row %d: Order %s (%s / %s) was already booked by that row, and this row has no PO to add.",
				orderFirstRow[orderID], info.no, buyerNames[info.buyerID], info.style))
			continue
		}

		if orderID == 0 {
			order := models.OrderBook{
				BuyerID:     buyerID,
				Brand:       obImpCell(row, obImpBrand),
				StyleNum:    style,
				Factory:     resolveFactory(obImpCell(row, obImpFactory)),
				PlanedLine:  int(math.Round(line)),
				Fob:         fob,
				Smv:         smv,
				Cm:          cm,
				FobCurrency: "USD",
				CmCurrency:  "USD",
				Department:  obImpCell(row, obImpDept),
				Status:      "21_order_create",
				Size:        datatypes.JSON("[]"),
				Colour:      datatypes.JSON(colour),
				SizeLater:   true,
			}
			if err := orderBookController.Service.Create(ctx, claims.Role, origin, &order); err != nil {
				if errors.Is(err, dbmodel.ErrForbidden) {
					return result, err
				}
				fail(fmt.Sprintf("Could not create the order for %s / %s: %s", buyerName, style, obImpErrorMessage(err)))
				continue
			}
			orderID = order.ID
			// orderNo is read-only, so Create gave the order a fresh
			// number (OrderBook.AfterCreate); a numbered row keeps the
			// sheet's number instead.
			if err := stampImportedBy(db, "orderbook", orderID, claims, true); err != nil {
				return result, err
			}
			if numberedRow {
				if err := db.Model(&models.OrderBook{}).Where("id = ?", orderID).UpdateColumn("order_no", orderNo).Error; err != nil {
					return result, err
				}
			} else if order.OrderNo != "" {
				orderNo = strings.ToUpper(order.OrderNo)
			} else {
				orderNo = models.OrderBookNoFor(order.ID, order.CreatedAt)
			}
			orderByNo[orderNo] = orderID
			orderInfos[orderID] = orderInfo{no: orderNo, buyerID: buyerID, style: style}
			buyerNames[buyerID] = strings.Join(strings.Fields(buyerName), " ")
			if _, dup := orderIDs[orderKey]; !dup {
				orderIDs[orderKey] = orderID
			}
			orderFirstRow[orderID] = sheetRow
			result.OrdersCreated++
		}
		if poNumber == "" {
			continue
		}

		matrix, _ := datatypes.NewJSONType([]models.PoOrderBookMatrixEntry{{
			Colour: orderBookImportColour, Qty: orderQty, OrderQty: orderQty,
		}}).MarshalJSON()
		// The sheet has one FOB per row, so that is the PO's own FOB too: a PO
		// without one is not approved with the order (models.PoApprovalProblem).
		po := models.PoOrderBook{
			OrderBookID: orderID,
			BuyerID:     buyerID,
			PoNumber:    poNumber,
			Pcd:         pcd,
			ShipDate:    shipDate,
			PoFob:       fob,
			Matrix:      datatypes.JSON(matrix),
		}
		if err := poOrderBookController.Service.Create(ctx, claims.Role, origin, &po); err != nil {
			if errors.Is(err, dbmodel.ErrForbidden) {
				return result, err
			}
			// A PO number the buyer already has on a live PO (earlier in this
			// sheet or already stored) is never booked twice.
			if dup, ok := models.AsDuplicatePoError(err); ok {
				result.SkippedDuplicate++
				skipped("Duplicate PO: " + dup.Error() + ".")
				continue
			}
			fail(fmt.Sprintf("Could not add PO %s to order %s: %s", poNumber, orderInfos[orderID].no, obImpErrorMessage(err)))
			continue
		}
		if err := stampImportedBy(db, "po_orderbook", po.ID, claims, true); err != nil {
			return result, err
		}
		result.PosCreated++
	}
	sort.Slice(result.Failed, func(a, b int) bool { return result.Failed[a].Row < result.Failed[b].Row })
	sort.Slice(result.Skipped, func(a, b int) bool { return result.Skipped[a].Row < result.Skipped[b].Row })
	return result, nil
}
