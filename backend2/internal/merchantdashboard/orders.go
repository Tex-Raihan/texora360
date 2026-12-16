package merchantdashboard

import (
	"encoding/json"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// POStatusCounts is how many of an order's listed POs are at each step of
// the PO approval flow (models/po_status.go). A PO saved before POs had a
// status counts as approved, as the Order Book treats it.
type POStatusCounts struct {
	Draft         int `json:"draft"`
	PendingAudit  int `json:"pendingAudit"`
	PendingCeo    int `json:"pendingCeo"`
	Approved      int `json:"approved"`
	EditRequested int `json:"editRequested"`
}

func poStatusCounts(by map[string]int) POStatusCounts {
	return POStatusCounts{
		Draft:         by[models.PoStatusDraft],
		PendingAudit:  by[models.PoStatusPendingApproval],
		PendingCeo:    by[models.PoStatusPendingCeo],
		Approved:      by[models.PoStatusApproved] + by[""],
		EditRequested: by[models.PoStatusEditRequested],
	}
}

// OrderRow is one row of the Order Breakdown section: a booked order with
// its POs rolled up and where its cost sheet is.
type OrderRow struct {
	OrderBookID uint `json:"orderBookId"`
	// OrderNo is the order's OAN — its cost sheet's number — or the Order
	// Book's own number while it has no cost sheet.
	OrderNo     string   `json:"orderNo"`
	OrderBookNo string   `json:"orderBookNo"`
	StyleNum    string   `json:"styleNum"`
	BuyerName   string   `json:"buyerName"`
	Brand       string   `json:"brand"`
	Factory     string   `json:"factory"`
	Status      string   `json:"status"`
	Colours     []string `json:"colours"`
	Fob         float64  `json:"fob"`
	FobCurrency string   `json:"fobCurrency"`

	PoCount     int      `json:"poCount"`
	PoNumbers   []string `json:"poNumbers"`
	OrderQty    int      `json:"orderQty"`
	FobValue    float64  `json:"fobValue"`
	EarliestPcd string   `json:"earliestPcd"`
	// Shipment is the earliest PO ship date.
	Shipment string         `json:"shipment"`
	PoStatus POStatusCounts `json:"poStatus"`
	// SizeBreakdownPending: booked with "Add size later" and still waiting
	// on its sizes (the Open Tasks "Order Breakdown" tab).
	SizeBreakdownPending bool `json:"sizeBreakdownPending"`

	CostSheetID    *uint     `json:"costSheetId"`
	CostSheetStage string    `json:"costSheetStage"`
	CreatedAt      time.Time `json:"createdAt"`
}

// OrderSection is the Order Breakdown section: the booked orders counted,
// and the newest of them.
type OrderSection struct {
	// Booked is the booked (non-draft) orders.
	Booked int64 `json:"booked"`
	// PendingSizes is those booked with "Add size later", still waiting on
	// their size breakdown (GET /orderbook/pending-breakdown).
	PendingSizes int64      `json:"pendingSizes"`
	Items        []OrderRow `json:"items"`
}

// orderHead is the order and cost sheet columns both order sections read.
type orderHead struct {
	ID        uint
	OrderNo   *string
	CsID      *uint
	CsOrderNo *string
	CsStatus  *string
	// CsSubmitdate / CsApprovedDate are the sheet's Submitdate and
	// ApprovedDate, as saved.
	CsSubmitdate   *string
	CsApprovedDate *string
	StyleNum       string
	BuyerName      *string
	Brand          *string
	Factory        *string
	Status         *string
	Colour         []byte
	Fob            float64
	FobCurrency    *string
	SizeLater      bool
	CreatedAt      time.Time
}

// orderNumber is the order's OAN (its cost sheet's number), else its own.
func (o orderHead) orderNumber() string {
	if n := deref(o.CsOrderNo); n != "" {
		return n
	}
	return deref(o.OrderNo)
}

// newestOrders is the limit newest booked orders, each with its live cost
// sheet (an order has at most one): what both the Order Breakdown and the
// Order Track List show.
func newestOrders(db *gorm.DB, s Scope, f Filter, limit int) ([]orderHead, error) {
	var rows []orderHead
	err := bookedOrders(db, s, f).
		Joins("LEFT JOIN cost_sheets AS cs ON cs.order_book_id = ob.id AND cs.deleted_at IS NULL").
		Select(`ob.id, ob.order_no, cs.id AS cs_id, cs.order_no AS cs_order_no, cs.status AS cs_status,
			cs.submitdate AS cs_submitdate, cs.approved_date AS cs_approved_date, ob.style_num,
			ob.buyer_name, ob.brand, ob.factory, ob.status, ob.colour, ob.fob, ob.fob_currency,
			ob.size_later, ob.created_at`).
		Order("ob.created_at DESC, ob.id DESC").Limit(limit).
		Scan(&rows).Error
	return rows, err
}

// orderRows rolls up heads' POs as the Order Book lists them.
func orderRows(db *gorm.DB, heads []orderHead) ([]OrderRow, error) {
	out := make([]OrderRow, 0, len(heads))
	if len(heads) == 0 {
		return out, nil
	}
	ids := make([]uint, len(heads))
	fob := make(map[uint]float64, len(heads))
	for i, o := range heads {
		ids[i] = o.ID
		fob[o.ID] = o.Fob
	}
	pos, err := RollupPOs(db, ids, POsListed, fob)
	if err != nil {
		return nil, err
	}
	for _, o := range heads {
		row := OrderRow{
			OrderBookID: o.ID, OrderNo: o.orderNumber(), OrderBookNo: deref(o.OrderNo),
			StyleNum: o.StyleNum, BuyerName: deref(o.BuyerName), Brand: deref(o.Brand),
			Factory: deref(o.Factory), Status: deref(o.Status), Colours: []string{},
			Fob: o.Fob, FobCurrency: deref(o.FobCurrency), PoNumbers: []string{},
			CostSheetID: o.CsID, CreatedAt: o.CreatedAt,
			// Still waiting on sizes: what GET /orderbook/pending-breakdown lists.
			SizeBreakdownPending: o.SizeLater,
		}
		if len(o.Colour) > 0 {
			_ = json.Unmarshal(o.Colour, &row.Colours) // validated on save
		}
		if o.CsID != nil {
			row.CostSheetStage, _ = CostSheetStage(deref(o.CsStatus))
		}
		if a := pos[o.ID]; a != nil {
			row.PoCount, row.PoNumbers, row.OrderQty, row.FobValue = a.Count, a.PoNumbers, a.Qty, a.FobValue
			row.EarliestPcd, row.Shipment = a.EarliestPcd, a.EarliestShip
			row.PoStatus = poStatusCounts(a.ByStatus)
		}
		out = append(out, row)
	}
	return out, nil
}
