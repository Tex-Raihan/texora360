package models

import (
	"encoding/json"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"

	"gorm.io/datatypes"
	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
)

// OrderBook is a single order-book row: one style/factory/colour
// combination. Registered as a generic model (see
// controllers/registry.go), so it gets GET/POST/PUT/PATCH/DELETE for free
// via BaseController — no bespoke controller needed, same as OrderBreak,
// Item, etc.
//
// BuyerName is deliberately NOT client-writable — a caller only supplies
// BuyerID, and BeforeCreate/BeforeUpdate below always overwrite BuyerName
// with the current name from the buyers table, so it can never drift out
// of sync with Buyer.BuyerName (see models/buyer.go).
type OrderBook struct {
	BaseModel

	BuyerID uint `json:"buyerId" gorm:"index" validate:"required,gt=0"`
	// BuyerName is looked up from the buyers table in BeforeCreate/
	// BeforeUpdate below — validate:"-" since it's never taken from the
	// request body.
	BuyerName string `json:"buyerName" gorm:"index" validate:"-"`

	// PayerBuyerID / BillToBuyerID: the buyer's payer entity (which supplies
	// the payment terms and carries the credit exposure) and bill-to entity
	// when the order was booked, kept so exposure and invoicing know them
	// later. Server-owned: applyBuyer sets them on create and when the
	// order's buyer changes (Buyer.PayerID / BillToID, which fall back to the
	// buyer itself).
	PayerBuyerID  *uint `json:"payerBuyerId" gorm:"index" validate:"-"`
	BillToBuyerID *uint `json:"billToBuyerId" gorm:"index" validate:"-"`

	// OrderNo is the order's Texora number — its OAN, which is also its
	// cost sheet / projection number, e.g. "G26-144". Server-generated:
	// AfterCreate stamps G<yy>-<id> (NextOrderBookNo), unless the Order
	// Book Excel import has already supplied the number the order was
	// known by. Read-only for clients.
	OrderNo string `json:"orderNo" gorm:"index" validate:"omitempty,max=50"`

	Brand string `json:"brand" validate:"omitempty,max=150"`
	// BrandID is the buyer's brand row (buyer_brands.id) the order is booked
	// under, so later steps follow the brand itself, not its name. A client
	// may send brandId or only brand; applyBuyer checks either one against
	// the buyer's brands and fills in the other.
	BrandID    *uint  `json:"brandId" gorm:"index" validate:"-"`
	StyleNum   string `json:"styleNum" gorm:"index" validate:"required"`
	Factory    string `json:"factory" validate:"omitempty,max=150"`
	PlanedLine int    `json:"planedLine" validate:"gte=0"`
	// Fob is the order's current FOB, and always the last entry of
	// FobHistory below — every existing reader (the Cost Details FOB
	// card, the cost-sheet list's fob column, the Add PO header) keeps
	// reading this one number and so keeps getting the latest value.
	Fob float64 `json:"fob" validate:"gte=0"`
	// FobHistory is every FOB this order has been booked at, oldest
	// first: FOB is append-only, so a save that changes it adds the new
	// value and keeps all the previous ones instead of overwriting.
	//
	// Server-maintained — appendFob below (called from BeforeCreate/
	// BeforeUpdate) is the only thing that writes it, and it's listed in
	// ReadOnlyFields so a client can neither rewrite nor shorten the
	// trail; a caller only ever sends `fob`.
	//
	// A plain jsonb array of numbers — no date/user/reason per entry.
	// Struct tags can't reach inside it, hence `validate:"-"`; appendFob
	// is what guarantees its contents.
	FobHistory datatypes.JSONSlice[float64] `json:"fobHistory" gorm:"type:jsonb" validate:"-"`
	Smv        float64                      `json:"smv" validate:"gte=0"`
	Cm         float64                      `json:"cm" validate:"gte=0"`
	// FobCurrency/CmCurrency are the currency codes the FOB and CM were
	// entered in (the pills on the New/Edit Order form).
	FobCurrency string `json:"fobCurrency" gorm:"default:USD" validate:"omitempty,max=3"`
	CmCurrency  string `json:"cmCurrency" gorm:"default:USD" validate:"omitempty,max=3"`
	Department  string `json:"department" validate:"omitempty,max=100"`
	// ProductCategory: picked from the buyer's own Size List rows for the
	// chosen Department (BuyerSizeList.ProductCategory, models/buyer.go) —
	// it's what decides the size type the order's Size array is booked in.
	ProductCategory string `json:"productCategory" validate:"omitempty,max=100"`

	// Status is a string status code, e.g. "20_order_draft"/"21_order_create"
	// (see texora360/lib/model/status/statusmap.dart) — set by the client
	// depending on whether the order was saved as a draft or added.
	Status string `json:"status" validate:"omitempty,max=100"`

	// Size/Colour: a style can be booked in multiple sizes and colours, so
	// both are jsonb arrays of strings — same convention as StyleImages
	// below (struct tags can't validate jsonb contents, so they're
	// tagged `validate:"-"` and checked manually in Validate()).
	Size   datatypes.JSON `json:"size" gorm:"type:jsonb" validate:"-"`
	Colour datatypes.JSON `json:"colour" gorm:"type:jsonb" validate:"-"`

	// SizeLater: the order was booked with PO + colour-wise Order Qty only,
	// via the New Order form's "Add size later" option, because the buyer
	// hasn't sent the size breakdown yet. While true, Size stays empty and
	// the order's POs carry one size-less matrix entry per colour (see
	// PoOrderBookMatrixEntry); it shows as an "Order Breakdown" pending task
	// on the Merchandising Dashboard (GetOrderBookPendingBreakdown) until
	// the form saves it again with sizes and sizeLater false.
	//
	// A flag rather than a Status code on purpose: Status already says where
	// the order came from (new/repeat/convert) and whether it's a draft, and
	// the Repeat Order/Convert Costing pickers filter on it.
	SizeLater bool `json:"sizeLater" gorm:"index;not null;default:false"`

	// AiExtracted: the order was filled from a buyer PO sheet read by AI —
	AiExtracted       bool   `json:"aiExtracted" gorm:"not null;default:false"`
	AiExtractedByID   uint   `json:"aiExtractedById" gorm:"index;not null;default:0" validate:"-"`
	AiExtractedByName string `json:"aiExtractedByName" gorm:"size:150" validate:"-"`
	// AiExtractedAt: when the user uploaded the PO sheet for Auto Extract.
	// The form sends it with the first save that carries AiExtracted; the
	// server takes it only then (and only if plausible — see
	// stampAiExtracted), and keeps the stored value on every later save.
	AiExtractedAt *time.Time `json:"aiExtractedAt,omitempty" validate:"-"`

	// StyleImages: hosted URLs of the style image(s) uploaded for this
	// order (via fileuploader.UploadOrderBookStyleImage — see
	// fileuploader/fileuploader.go), capped at 2 — the form's upload slot
	// never offers a 3rd, and Validate() below rejects a payload that tries
	// to send one anyway. Each image is converted to WebP server-side
	// before upload (fileuploader.ConvertImageToWebP), so every URL here
	// points at a .webp object.
	//
	// A raw jsonb byte slice, same as Buyer.RequiredCertificates — struct
	// tags can't validate its contents, so Validate() below unmarshals and
	// checks it manually.
	StyleImages datatypes.JSON `json:"styleImages,omitempty" gorm:"type:jsonb" validate:"-"`

	// StyleImageThumbnails: the thumbnail counterpart of StyleImages, same
	// length and same index order (StyleImageThumbnails[i] is the
	// thumbnail for StyleImages[i]) — also capped at 2 and also WebP.
	StyleImageThumbnails datatypes.JSON `json:"styleImageThumbnails,omitempty" gorm:"type:jsonb" validate:"-"`
}

// maxStyleImages is the hard cap on OrderBook.StyleImages/
// StyleImageThumbnails — the New Order form's upload slot only ever offers
// up to 2 images, and this is what actually enforces that server-side
// rather than trusting the frontend alone.
const maxStyleImages = 2

func (OrderBook) TableName() string { return "orderbook" }

// ReadOnlyFields: fobHistory is built server-side by appendFob from the
// `fob` each save sends — a client can't write it directly, so the trail
// of previous FOBs can't be rewritten or truncated from a request body.
//
// orderNo is server-generated too (see AfterCreate), and so is who ran
// Auto Extract (see stampAiExtracted). aiExtractedAt isn't listed: the
// upload time comes from the form, and stampAiExtracted guards it instead.
//
// payerBuyerId/billToBuyerId come from the buyer (see applyBuyer).
func (o *OrderBook) ReadOnlyFields() []string {
	return []string{"fobHistory", "orderNo", "aiExtractedById", "aiExtractedByName", "payerBuyerId", "billToBuyerId"}
}

// aiUploadMaxAge: how far back a client-sent Auto Extract upload time may
// lie and still be taken — the upload and the save happen in the same New
// Order form session. Anything older (or in the future, or missing) is
// replaced by the save time.
const aiUploadMaxAge = 24 * time.Hour

// stampAiExtracted records who ran Auto Extract for this order, from the
// logged-in caller the write is made for (dbmodel.WriteInfo, attached by
// controllers.actorContext and carried on the transaction's context) —
// falling back to the row's creator (OUId/OUName, stamped from the same
// caller on create) when no actor is on the context.
//
// The stamp happens once: the first save with AiExtracted = true. After
// that, AiExtractedByID (read-only, so restored from the stored row on
// every update) keeps AiExtracted on, so a later save can't clear it, and
// AiExtractedAt is reloaded from the stored row so it can't be rewritten.
//
// AiExtractedAt is the upload time the form sent; when it's missing, in
// the future or older than aiUploadMaxAge, the save time is used instead.
func (o *OrderBook) stampAiExtracted(tx *gorm.DB) error {
	if o.AiExtractedByID != 0 {
		o.AiExtracted = true
		if o.ID != 0 && tx != nil {
			var stored struct{ AiExtractedAt *time.Time }
			if err := tx.Session(&gorm.Session{NewDB: true}).
				Table(o.TableName()).Select("ai_extracted_at").
				Where("id = ?", o.ID).Take(&stored).Error; err != nil {
				return err
			}
			o.AiExtractedAt = stored.AiExtractedAt
		}
		return nil
	}
	if !o.AiExtracted {
		o.AiExtractedAt = nil
		return nil
	}
	id, name := o.OUId, o.OUName
	if tx != nil && tx.Statement != nil && tx.Statement.Context != nil {
		if info := dbmodel.WriteInfoFrom(tx.Statement.Context); info.ActorUserID != 0 {
			id, name = info.ActorUserID, info.ActorName
		}
	}
	now := time.Now()
	o.AiExtractedByID = id
	o.AiExtractedByName = name
	if at := o.AiExtractedAt; at == nil || at.IsZero() || at.After(now) || now.Sub(*at) > aiUploadMaxAge {
		o.AiExtractedAt = &now
	}
	return nil
}

// appendFob keeps FobHistory append-only: it records o.Fob whenever that
// differs from the latest entry already in the history, and never removes
// or rewrites what's there.
//
// It appends onto whatever is already on o rather than re-reading the
// column, because every write path loads the stored row first and then
// overlays the payload onto it (GenericService.Update/Patch, see
// internal/platform/dbmodel/service.go), and RestoreServerFields puts
// read-only fields — FobHistory among them — back to their stored values
// before the save. So by the time this runs, o.FobHistory is the stored
// trail and o.Fob is the incoming value.
//
// A zero FOB is skipped: an order saved as a draft before anyone has
// entered a price shouldn't seed the history with a 0 entry.
func (o *OrderBook) appendFob() {
	if o.Fob <= 0 {
		return
	}
	history := []float64(o.FobHistory)
	if len(history) > 0 && history[len(history)-1] == o.Fob {
		return
	}
	o.FobHistory = datatypes.NewJSONSlice(append(history, o.Fob))
}

// LatestFob is the most recent FOB in the history, falling back to Fob
// itself for a row with no history at all — config.seedOrderBookFobHistory
// backfills rows that predate the column at boot, so this is
// belt-and-braces for a draft saved before any FOB was entered.
func (o *OrderBook) LatestFob() float64 {
	if n := len(o.FobHistory); n > 0 {
		return o.FobHistory[n-1]
	}
	return o.Fob
}

// applyBuyer loads BuyerName for the current BuyerID and applies the buyer
// rules (models/buyer_order_rules.go), using tx so it participates in the
// transaction GORM runs the hook inside:
//   - On create, and when an update changes the buyer, the buyer must be
//     selectable (422 buyer_not_selectable), and PayerBuyerID/BillToBuyerID
//     are taken from it.
//   - On create, and when an update changes the buyer, brand, brandId or a
//     currency, the brand must be one of the buyer's brands, and
//     FobCurrency/CmCurrency must be one of its currencies or USD (422
//     oneof_buyer). Brand and BrandID are set to match each other
//     (resolveBrand).
//   - An update that changes the buyer moves the order's POs to the new
//     buyer too, since a PO's buyer is its order's (#1850).
//   - Any other update only refreshes BuyerName, so an order stays editable
//     after its buyer becomes Inactive.
func (o *OrderBook) applyBuyer(tx *gorm.DB, creating bool) error {
	if o.BuyerID == 0 {
		return nil
	}
	buyerChanged, termsChanged := true, true
	var prev struct {
		BuyerID     uint
		Brand       string
		BrandID     *uint
		FobCurrency string
		CmCurrency  string
	}
	if !creating && o.ID != 0 {
		err := tx.Session(&gorm.Session{NewDB: true}).Table(o.TableName()).
			Select("buyer_id, brand, brand_id, fob_currency, cm_currency").Where("id = ?", o.ID).Take(&prev).Error
		switch {
		case errors.Is(err, gorm.ErrRecordNotFound):
		case err != nil:
			return err
		default:
			buyerChanged = prev.BuyerID != o.BuyerID
			termsChanged = buyerChanged ||
				!sameID(prev.BrandID, o.BrandID) ||
				!strings.EqualFold(strings.TrimSpace(prev.Brand), strings.TrimSpace(o.Brand)) ||
				OrderCurrency(prev.FobCurrency) != OrderCurrency(o.FobCurrency) ||
				OrderCurrency(prev.CmCurrency) != OrderCurrency(o.CmCurrency)
		}
	}

	if !termsChanged {
		name, err := lookupBuyerName(tx, o.BuyerID)
		if err != nil {
			return err
		}
		o.BuyerName = name
		return nil
	}

	var b *Buyer
	var err error
	if buyerChanged {
		b, err = LoadOrderBuyer(tx, o.BuyerID)
	} else {
		b, err = loadBuyerLists(tx, o.BuyerID)
	}
	if err != nil {
		return err
	}
	o.BuyerName = b.BuyerName
	if buyerChanged {
		payer, billTo := b.PayerID(), b.BillToID()
		o.PayerBuyerID, o.BillToBuyerID = &payer, &billTo
	}
	if err := o.validateBuyerTerms(b, prev.BrandID, prev.Brand); err != nil {
		return err
	}
	if buyerChanged && !creating && o.ID != 0 {
		// A PO's buyer is its order's buyer (PoOrderBook.applyBuyer), so
		// the order's POs move with it, in the same transaction.
		db := tx.Session(&gorm.Session{NewDB: true})
		if err := db.Model(&PoOrderBook{}).
			Where("order_book_id = ?", o.ID).
			UpdateColumns(map[string]any{"buyer_id": o.BuyerID, "buyer_name": o.BuyerName}).Error; err != nil {
			return err
		}
		// So does its cost sheet, unless approved: an approved sheet is a
		// frozen record, as applyOrderToCostSheet treats it. The sheet's
		// feasibility stores its sheet's buyer, so it moves with it.
		sheets := db.Model(&CostSheet{}).Select("id").
			Where("order_book_id = ?", o.ID).
			Where("status NOT IN ?", []string{CostSheetStatusCeoApproved, CostSheetStatusApproved})
		if err := db.Model(&FeasibilityModel{}).
			Where("cost_sheet_id IN (?)", sheets).
			UpdateColumns(map[string]any{"buyer_id": o.BuyerID, "buyer": o.BuyerName}).Error; err != nil {
			return err
		}
		return db.Model(&CostSheet{}).
			Where("order_book_id = ?", o.ID).
			Where("status NOT IN ?", []string{CostSheetStatusCeoApproved, CostSheetStatusApproved}).
			UpdateColumns(map[string]any{"buyer_id": o.BuyerID, "buyer": o.BuyerName}).Error
	}
	return nil
}

// validateBuyerTerms resolves the brand against b (resolveBrand), checks
// the FOB/CM currencies, and stores the currencies in their normal form
// (upper case, USD when empty). prevBrandID and prevBrand are the stored
// values, nil and "" on create.
func (o *OrderBook) validateBuyerTerms(b *Buyer, prevBrandID *uint, prevBrand string) error {
	o.FobCurrency, o.CmCurrency = OrderCurrency(o.FobCurrency), OrderCurrency(o.CmCurrency)
	var errs []FieldValidationError
	if fe := resolveBrand(b, &o.BrandID, &o.Brand, prevBrandID, prevBrand); fe != nil {
		errs = append(errs, *fe)
	}
	for _, c := range []struct{ field, code string }{{"fobCurrency", o.FobCurrency}, {"cmCurrency", o.CmCurrency}} {
		if !b.AllowsCurrency(c.code) {
			errs = append(errs, FieldValidationError{
				Field: c.field, Tag: BuyerNotInListTag,
				Message: fmt.Sprintf("currency %s is not one of %s's currencies (%s)", c.code, b.BuyerName, buyerCurrencyCodes(b)),
			})
		}
	}
	if len(errs) == 0 {
		return nil
	}
	return &ValidationErrors{Errors: errs}
}

func (o *OrderBook) Validate() error {
	structErr := validateStruct(o)
	imagesErr := validateStyleImageArray(o.StyleImages, "styleImages")
	thumbsErr := validateStyleImageArray(o.StyleImageThumbnails, "styleImageThumbnails")
	sizeErr := validateJSONStringArray(o.Size, "size")
	colourErr := validateJSONStringArray(o.Colour, "colour")

	var lengthErr error
	images := jsonStringArrayLen(o.StyleImages)
	thumbs := jsonStringArrayLen(o.StyleImageThumbnails)
	if images != thumbs {
		lengthErr = &ValidationErrors{Errors: []FieldValidationError{{
			Field:   "styleImageThumbnails",
			Tag:     "len",
			Message: "styleImageThumbnails must have exactly one thumbnail per styleImages entry",
		}}}
	}

	return mergeValidationErrors(structErr, imagesErr, thumbsErr, sizeErr, colourErr, lengthErr, o.validateSizeLater())
}

// validateSizeLater keeps a size-pending order consistent: no sizes yet
// (otherwise it isn't pending, and the dashboard would chase an order that
// already has its breakdown), but at least one colour — the PO's Order Qty
// is entered per colour, so without one there's nothing booked at all.
func (o *OrderBook) validateSizeLater() error {
	if !o.SizeLater {
		return nil
	}
	var errs []FieldValidationError
	if jsonStringArrayLen(o.Size) > 0 {
		errs = append(errs, FieldValidationError{
			Field:   "size",
			Tag:     "size_later",
			Message: "size must be empty while sizeLater is set; clear sizeLater when adding sizes",
		})
	}
	if jsonStringArrayLen(o.Colour) == 0 {
		errs = append(errs, FieldValidationError{
			Field:   "colour",
			Tag:     "required",
			Message: "at least one colour is required when adding sizes later",
		})
	}
	if len(errs) == 0 {
		return nil
	}
	return &ValidationErrors{Errors: errs}
}

// validateStyleImageArray runs the shared JSON-string-array checks
// (validateJSONStringArray, models/validation.go) plus OrderBook's own cap
// of maxStyleImages entries.
func validateStyleImageArray(raw datatypes.JSON, fieldName string) error {
	if err := validateJSONStringArray(raw, fieldName); err != nil {
		return err
	}
	if jsonStringArrayLen(raw) > maxStyleImages {
		return &ValidationErrors{Errors: []FieldValidationError{{
			Field:   fieldName,
			Tag:     "max",
			Message: fmt.Sprintf("%s supports at most %d images", fieldName, maxStyleImages),
		}}}
	}
	return nil
}

// jsonStringArrayLen returns the number of entries in a jsonb string-array
// column, or 0 for an empty/malformed one — malformed is already reported
// separately by validateJSONStringArray, so this just needs to not panic.
func jsonStringArrayLen(raw datatypes.JSON) int {
	if len(raw) == 0 {
		return 0
	}
	var items []string
	if err := json.Unmarshal(raw, &items); err != nil {
		return 0
	}
	return len(items)
}

func (o *OrderBook) BeforeCreate(tx *gorm.DB) error {
	if err := o.applyBuyer(tx, true); err != nil {
		return err
	}
	o.appendFob()
	if err := o.stampAiExtracted(tx); err != nil {
		return err
	}
	return mergeValidationErrors(o.Validate(), o.validateCosting())
}

// validateCosting enforces positive costing values and CM below FOB on
// live orders. Drafts may be incomplete; Convert Costing creates its order
// before costing values are available.
func (o *OrderBook) validateCosting() error {
	if IsOrderBookDraftStatus(o.Status) || o.Status == "23_convert_costing" {
		return nil
	}

	var fieldErrs []FieldValidationError
	if o.Fob <= 0 {
		fieldErrs = append(fieldErrs, FieldValidationError{
			Field: "fob", Tag: "gt", Message: "FOB must be greater than 0",
		})
	}
	if o.Smv <= 0 {
		fieldErrs = append(fieldErrs, FieldValidationError{
			Field: "smv", Tag: "gt", Message: "SMV must be greater than 0",
		})
	}
	if o.Cm <= 0 {
		fieldErrs = append(fieldErrs, FieldValidationError{
			Field: "cm", Tag: "gt", Message: "CM must be greater than 0",
		})
	} else if o.Fob > 0 && o.Cm >= o.Fob {
		fieldErrs = append(fieldErrs, FieldValidationError{
			Field: "cm", Tag: "ltfield",
			Message: fmt.Sprintf("CM (%.2f) must be less than FOB (%.2f)", o.Cm, o.Fob),
		})
	}
	if len(fieldErrs) == 0 {
		return nil
	}
	return &ValidationErrors{Errors: fieldErrs}
}

// costingChanged reports whether this update touches what validateCosting
// checks — FOB, SMV, CM, or a draft going live — so an older order with
// incomplete costing can still be edited otherwise.
func (o *OrderBook) costingChanged(tx *gorm.DB) (bool, error) {
	if o.ID == 0 {
		return true, nil
	}
	var prev struct {
		Fob    float64
		Smv    float64
		Cm     float64
		Status string
	}
	err := tx.Session(&gorm.Session{NewDB: true}).Table("orderbook").
		Select("fob, smv, cm, status").Where("id = ?", o.ID).Take(&prev).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return true, nil
	}
	if err != nil {
		return false, err
	}
	return prev.Fob != o.Fob || prev.Smv != o.Smv || prev.Cm != o.Cm ||
		(IsOrderBookDraftStatus(prev.Status) && !IsOrderBookDraftStatus(o.Status)), nil
}

// AfterCreate gives a new order its number when it was created without
// one: G<yy>-<id>, or the next free G<yy>-<n> when an imported order
// already carries that number (see NextOrderBookNo).
func (o *OrderBook) AfterCreate(tx *gorm.DB) error {
	if o.OrderNo != "" {
		return nil
	}
	no, err := NextOrderBookNo(tx, o.ID, o.CreatedAt)
	if err != nil {
		return err
	}
	if err := tx.Model(o).UpdateColumn("order_no", no).Error; err != nil {
		return err
	}
	o.OrderNo = no
	return nil
}

// OrderBookNoFor is the default number of an order: G<yy of createdAt,
// UTC>-<id>.
func OrderBookNoFor(id uint, createdAt time.Time) string {
	if createdAt.IsZero() {
		createdAt = time.Now()
	}
	return fmt.Sprintf("G%02d-%d", createdAt.UTC().Year()%100, id)
}

// NextOrderBookNo is the number to give order id: OrderBookNoFor(id), or —
// when another order already holds that (an order imported from Excel
// keeps the number it came with, so its number isn't tied to its id) — one
// past the highest G<yy>-<n> stored for that year that's still free.
func NextOrderBookNo(tx *gorm.DB, id uint, createdAt time.Time) (string, error) {
	no := OrderBookNoFor(id, createdAt)
	taken := func(candidate string) (bool, error) {
		var n int64
		err := tx.Table("orderbook").Where("order_no = ? AND id <> ? AND deleted_at IS NULL", candidate, id).Count(&n).Error
		return n > 0, err
	}
	if t, err := taken(no); err != nil || !t {
		return no, err
	}
	prefix := no[:strings.Index(no, "-")+1]
	var nos []string
	if err := tx.Table("orderbook").Where("order_no LIKE ?", prefix+"%").Pluck("order_no", &nos).Error; err != nil {
		return "", err
	}
	next := uint64(id)
	for _, s := range nos {
		if n, err := strconv.ParseUint(strings.TrimPrefix(s, prefix), 10, 64); err == nil && n >= next {
			next = n + 1
		}
	}
	for {
		no = prefix + strconv.FormatUint(next, 10)
		t, err := taken(no)
		if err != nil || !t {
			return no, err
		}
		next++
	}
}

func (o *OrderBook) BeforeUpdate(tx *gorm.DB) error {
	if err := o.applyBuyer(tx, false); err != nil {
		return err
	}
	o.appendFob()
	if err := o.stampAiExtracted(tx); err != nil {
		return err
	}
	changed, err := o.costingChanged(tx)
	if err != nil {
		return err
	}
	var costingErr error
	if changed {
		costingErr = o.validateCosting()
	}
	return mergeValidationErrors(o.Validate(), costingErr)
}

// OrderBookDraftStatuses are the order codes of an order only saved as a
// draft (texora360 statusmap.dart orderBookDraftStatuses): the legacy draft
// and the New / Repeat / Convert Costing forms' draft codes. Any other
// status is a live order.
var OrderBookDraftStatuses = map[string]bool{
	"20_order_draft": true, "24_new_order": true, "25_repeat_order": true, "26_convert_order": true,
}

// IsOrderBookDraftStatus reports whether an order is still only a draft.
func IsOrderBookDraftStatus(status string) bool { return OrderBookDraftStatuses[status] }
