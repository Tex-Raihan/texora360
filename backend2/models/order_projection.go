package models

import (
	"errors"
	"fmt"
	"strings"

	"gorm.io/gorm"
)

// OrderProjectionStatus is the pipeline stage of a projected order, shown
// as a colored pill on the frontend's Order Projection list (see
// texora360/lib/models/forecast_row_model.dart's ForecastStatus, whose
// three values — submitted/awaitingPo/inDiscussion — map onto the three
// consts below).
type OrderProjectionStatus string

const (
	OrderProjectionStatusDropped      OrderProjectionStatus = "2710_projection_dropped"
	OrderProjectionStatusInDiscussion OrderProjectionStatus = "2720_projection_in_discussion"
	OrderProjectionStatusAwaitingPO   OrderProjectionStatus = "2730_projection_awaiting_po"
)

// OrderProjectionType is how the row entered the pipeline — mirrors the
// frontend's "+ Add Order" menu (texora360/lib/widgets/buttons.dart's
// AddOrderAction enum: newOrder/repeatOrder/devToConvertCosting), which is
// the only place "order type" is chosen in the app today.
type OrderProjectionType string

const (
	OrderProjectionTypeNewOrder            OrderProjectionType = "new_order"
	OrderProjectionTypeRepeatOrder         OrderProjectionType = "repeat_order"
	OrderProjectionTypeDevToConvertCosting OrderProjectionType = "dev_to_convert_costing"
)

type OrderProjectionRecordType string

const (
	OrderProjectionTypeProjection OrderProjectionRecordType = "projection"
	OrderCapacityType             OrderProjectionRecordType = "capacity"
)

// OrderProjection is a single row of the Order Projection list — a
// forecast/pipeline entry (projection number, buyer/brand/style/product,
// allocated factory, order type, pipeline status, quantities, dates, and
// the costing/productivity figures shown on the grid) that precedes a firm
// PO. Registered as a generic model (see controllers/registry.go), so it
// gets GET/POST/PUT/PATCH/DELETE for free via BaseController — no bespoke
// controller needed, same convention as OrderBook/PoOrderBook.
//
// BuyerName is deliberately NOT client-writable — a caller only supplies
// BuyerID, and BeforeCreate/BeforeUpdate below always overwrite BuyerName
// with the current name from the buyers table, same convention as
// OrderBook.BuyerName (models/orderbook.go) and PoOrderBook.BuyerName
// (models/po_orderbook.go).
type OrderProjection struct {
	BaseModel

	Type OrderProjectionRecordType `json:"type" gorm:"index" validate:"required,oneof=projection capacity"`

	// ProjectionNumber is the row's own business key (e.g. "PN-1"),
	// unique among non-deleted rows.
	ProjectionNumber string `json:"projectionNumber" gorm:"uniqueIndex:ux_order_projection_number,where:deleted_at IS NULL" validate:"required,max=100"`

	BuyerID uint `json:"buyerId" gorm:"index" validate:"required,gt=0"`
	// BuyerName is looked up from the buyers table in BeforeCreate/
	// BeforeUpdate below — validate:"-" since it's never taken from the
	// request body.
	BuyerName string `json:"buyerName" gorm:"index" validate:"-"`

	Brand string `json:"brand" validate:"omitempty,max=150"`
	// BrandID is the buyer's brand row (buyer_brands.id) the projection is
	// for. A client may send brandId or only brand; applyBuyer checks either
	// one against the buyer's brands and fills in the other (#1851).
	BrandID         *uint  `json:"brandId" gorm:"index" validate:"-"`
	Style           string `json:"style" gorm:"index" validate:"required,max=100"`
	Product         string `json:"product" validate:"omitempty,max=150"`
	ItemDescription string `json:"itemDescription" validate:"omitempty,max=255"`

	// Factory: the allocated factory for this projected order (frontend's
	// "Select or enter allocated factory" field/filter) — free text, same
	// convention as OrderBook.Factory (models/orderbook.go), not yet a FK
	// onto models.Factory.
	Factory string `json:"factory" gorm:"index" validate:"omitempty,max=150"`

	OrderType   OrderProjectionType   `json:"orderType" gorm:"index" validate:"required,oneof=new_order repeat_order dev_to_convert_costing"`
	OrderStatus OrderProjectionStatus `json:"orderStatus" gorm:"index" validate:"required,oneof=2710_projection_dropped 2720_projection_in_discussion 2730_projection_awaiting_po"`
	// IsCancelled is independent from OrderStatus. A projection may have the
	// Dropped pipeline status without being cancelled; only the row action's
	// explicit Cancel workflow sets this flag.
	IsCancelled bool `json:"isCancelled" gorm:"index;not null;default:false"`
	// ActionStatus records the terminal row action using the application's
	// shared status codes: confirm or cancel. It is deliberately separate
	// from OrderStatus, which remains the projection pipeline stage.
	ActionStatus string `json:"actionStatus" gorm:"index" validate:"omitempty,oneof=27_order_projection_confirm 28_order_projection_cancel"`

	OrderQty int `json:"orderQty" validate:"gte=0"`

	// PcdDate/DeliveryDate: ISO (YYYY-MM-DD) date strings, same convention
	// as PoOrderBook.Pcd/ShipDate (models/po_orderbook.go) — plain scalars
	// so they stay simple to filter/sort on, not time.Time.
	PcdDate      string `json:"pcdDate" validate:"omitempty,isodate"`
	DeliveryDate string `json:"deliveryDate" validate:"omitempty,isodate"`

	Fob            float64 `json:"fob" validate:"gte=0"`
	Cm             float64 `json:"cm" validate:"gte=0"`
	Smv            float64 `json:"smv" validate:"gte=0"`
	Epm            float64 `json:"epm" validate:"gte=0"`
	Productivity   int     `json:"productivity" validate:"gte=0"`
	MachineEarning float64 `json:"machineEarning" validate:"gte=0"`
}

func (OrderProjection) TableName() string { return "order_projections" }

// applyBuyer loads BuyerName from the buyers table for the current BuyerID,
// using tx so it participates in whatever transaction GORM is already
// running the hook inside. Fails the save with a validation error if BuyerID
// doesn't reference an existing buyer — same convention as
// OrderBook.applyBuyer/PoOrderBook.applyBuyer.
//
// The buyer rules (models/buyer_order_rules.go, #1851):
//   - On create, and when an update changes the buyer, the buyer must be
//     selectable (422 buyer_not_selectable).
//   - On create, and when an update changes the buyer, brand or brandId, a
//     non-empty brand must be one of the buyer's brands (422 oneof_buyer),
//     and Brand and BrandID are set to match each other (resolveBrand).
//   - Any other update only refreshes BuyerName, so a projection stays
//     editable after its buyer becomes Inactive, and one saved with an
//     older free-text brand stays editable until its brand is changed.
//
// A capacity record (Type capacity) is exempt: it reserves factory capacity
// and may name any existing buyer, or none, and it has no brand id.
func (o *OrderProjection) applyBuyer(tx *gorm.DB, creating bool) error {
	if o.BuyerID == 0 || o.Type == OrderCapacityType {
		o.BrandID = nil
		if o.BuyerID == 0 {
			return nil
		}
		name, err := lookupBuyerName(tx, o.BuyerID)
		if err != nil {
			return err
		}
		o.BuyerName = name
		return nil
	}
	buyerChanged, brandChanged := true, true
	var prev struct {
		BuyerID uint
		Brand   string
		BrandID *uint
	}
	if !creating && o.ID != 0 {
		err := tx.Session(&gorm.Session{NewDB: true}).Table(o.TableName()).
			Select("buyer_id, brand, brand_id").Where("id = ?", o.ID).Take(&prev).Error
		switch {
		case errors.Is(err, gorm.ErrRecordNotFound):
		case err != nil:
			return err
		default:
			buyerChanged = prev.BuyerID != o.BuyerID
			brandChanged = buyerChanged ||
				!sameID(prev.BrandID, o.BrandID) ||
				!strings.EqualFold(strings.TrimSpace(prev.Brand), strings.TrimSpace(o.Brand))
		}
	}
	if !brandChanged {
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
	if fe := resolveBrand(b, &o.BrandID, &o.Brand, prev.BrandID, prev.Brand); fe != nil {
		return &ValidationErrors{Errors: []FieldValidationError{*fe}}
	}
	return nil
}

func (o *OrderProjection) Validate() error {
	if o.Type == "" {
		o.Type = OrderProjectionTypeProjection
	}
	if o.Type != OrderCapacityType {
		return validateStruct(o)
	}

	return validateStruct(struct {
		Type     OrderProjectionRecordType `validate:"required,oneof=projection capacity"`
		Factory  string                    `validate:"omitempty,max=150"`
		Brand    string                    `validate:"omitempty,max=150"`
		OrderQty int                       `validate:"gte=0"`
		PcdDate  string                    `validate:"omitempty,isodate"`
		Smv      float64                   `validate:"gte=0"`
		Epm      float64                   `validate:"gte=0"`
	}{
		Type: o.Type, Factory: o.Factory, Brand: o.Brand,
		OrderQty: o.OrderQty, PcdDate: o.PcdDate, Smv: o.Smv, Epm: o.Epm,
	})
}

// generateProjectionNumber reserves the row's auto-incrementing ID before
// insert and uses it as the human-readable sequence. PostgreSQL's sequence is
// concurrency-safe; SQLite is only used by the isolated model tests.
func (o *OrderProjection) generateProjectionNumber(tx *gorm.DB) error {
	if o.ID == 0 {
		if tx.Dialector.Name() == "postgres" {
			if err := tx.Raw(
				"SELECT nextval(pg_get_serial_sequence('order_projections', 'id'))",
			).Scan(&o.ID).Error; err != nil {
				return err
			}
		} else {
			if err := tx.Model(&OrderProjection{}).
				Select("COALESCE(MAX(id), 0) + 1").
				Scan(&o.ID).Error; err != nil {
				return err
			}
		}
	}
	o.ProjectionNumber = fmt.Sprintf("PN-%d", o.ID)
	return nil
}

func (o *OrderProjection) BeforeCreate(tx *gorm.DB) error {
	// ProjectionNumber is generated server-side because the Add Projection
	// design intentionally has no editable business-number field. Keeping the
	// generation here also protects every API client, not only the Flutter UI.
	if o.ProjectionNumber == "" {
		if err := o.generateProjectionNumber(tx); err != nil {
			return err
		}
	}
	if err := o.applyBuyer(tx, true); err != nil {
		return err
	}
	return o.Validate()
}

func (o *OrderProjection) BeforeUpdate(tx *gorm.DB) error {
	if err := o.applyBuyer(tx, false); err != nil {
		return err
	}
	return o.Validate()
}
