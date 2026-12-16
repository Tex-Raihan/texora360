package merchantdashboard

import (
	"time"

	"gorm.io/gorm"

	"backend2/internal/sourcing"
	"backend2/models"
)

// PriceRow is one USN line of the Price Approval section: its cost price
// against the price its bid quotation approved, and how far that
// quotation has got. Audit and the CEO approve; the merchant follows.
type PriceRow struct {
	ItemID      uint   `json:"itemId"`
	CostSheetID uint   `json:"costSheetId"`
	OrderBookID *uint  `json:"orderBookId"`
	CsNumber    string `json:"csNumber"`
	Buyer       string `json:"buyer"`
	Style       string `json:"style"`
	StyleImage  string `json:"styleImage"`

	Usn         string `json:"usn"`
	Category    string `json:"category"`
	ItemName    string `json:"itemName"`
	Description string `json:"description"`
	Source      string `json:"source"`
	// ApprovedDate is when the line's quotation was CEO-approved
	// (bid_quotations.approved_at); nil until then.
	ApprovedDate *time.Time `json:"approvedDate"`

	// CostPrice is the price costed on the sheet; ApprovedPrice the price
	// the CEO approved for the line, nil until there is one.
	CostPrice     float64  `json:"costPrice"`
	ApprovedPrice *float64 `json:"approvedPrice"`
	Currency      string   `json:"currency"`

	Status         string `json:"status"`
	StatusLabel    string `json:"statusLabel"`
	SourcingStatus string `json:"sourcingStatus"`

	// EventID / EventCode are the bid the line is on, and QuotationNo its
	// quotation's code: what the details and Awarded pages open. Zero or
	// empty while the line is not on a bid or not quoted yet.
	EventID     uint   `json:"eventId"`
	EventCode   string `json:"eventCode"`
	QuotationNo string `json:"quotationNo"`
}

// PriceSection is the Price Approval section: the USN lines of the
// caller's CEO-approved cost sheets counted per price status, and the
// newest of them.
type PriceSection struct {
	Counts map[string]int64 `json:"counts"`
	Total  int64            `json:"total"`
	Items  []PriceRow       `json:"items"`
}

// priceLines is the USN lines of the caller's CEO-approved cost sheets
// (sourcing.USNLines: items AS i, cost_sheets AS cs, orderbook AS ob),
// narrowed by f.
func priceLines(db *gorm.DB, s Scope, f Filter) *gorm.DB {
	q := sourcing.USNLines(db).Where("cs.id IN (?)", s.Sheets)
	q = byBuyer(q, "cs.buyer_id", "cs.buyer", f)
	return eq(q, "ob.factory", f.Factory)
}

// priceSection counts the lines per price status and lists the limit
// newest: newest cost sheet first, in line order within a sheet.
func priceSection(db *gorm.DB, s Scope, f Filter, limit int) (PriceSection, error) {
	out := PriceSection{Counts: map[string]int64{}, Items: []PriceRow{}}
	for _, st := range PriceStatuses {
		out.Counts[st] = 0
	}
	expr := priceStatusSQL("i.sourcing_status")
	var counts []struct {
		Status string
		N      int64
	}
	if err := priceLines(db, s, f).Select(expr + " AS status, COUNT(*) AS n").
		Group(expr).Scan(&counts).Error; err != nil {
		return out, err
	}
	for _, c := range counts {
		out.Counts[c.Status] += c.N
		out.Total += c.N
	}

	var rows []struct {
		ItemID               uint
		CostSheetID          uint
		OrderBookID          *uint
		CsNumber             string
		Buyer                string
		Style                string
		Usn                  string
		Category             string
		ItemName             string
		Description          *string
		Source               *string
		CostPrice            float64
		ApprovedPrice        *float64
		Currency             *string
		SourcingStatus       *string
		EventID              *uint
		EventCode            *string
		QuotationNo          *string
		StyleImages          []byte
		StyleImageThumbnails []byte
	}
	// A line is on at most one live bid (ux_bidding_event_items_item), and
	// a bid has at most one live quotation, so these joins add no rows.
	if err := priceLines(db, s, f).
		Joins("LEFT JOIN bidding_event_items AS b ON b.item_id = i.id AND b.deleted_at IS NULL").
		Joins("LEFT JOIN bidding_events AS e ON e.id = b.bidding_event_id AND e.deleted_at IS NULL").
		Joins("LEFT JOIN bid_quotations AS q ON q.bidding_event_id = b.bidding_event_id AND q.deleted_at IS NULL").
		Select(`i.id AS item_id, cs.id AS cost_sheet_id, cs.order_book_id, cs.order_no AS cs_number, cs.buyer, cs.style,
			i.usn, i.category, i.item_name, i.description, i.source, i.price AS cost_price, i.approved_price,
			ob.fob_currency AS currency, i.sourcing_status, b.bidding_event_id AS event_id, e.code AS event_code,
			q.code AS quotation_no, ob.style_images, ob.style_image_thumbnails`).
		Order("cs.id DESC, i.id ASC").Limit(limit).
		Scan(&rows).Error; err != nil {
		return out, err
	}

	itemIDs := make([]uint, len(rows))
	for i, r := range rows {
		itemIDs[i] = r.ItemID
	}
	approvedDates, err := itemApprovedDates(db, itemIDs)
	if err != nil {
		return out, err
	}

	for _, r := range rows {
		status := PriceStatus(deref(r.SourcingStatus))
		row := PriceRow{
			ItemID: r.ItemID, CostSheetID: r.CostSheetID, OrderBookID: r.OrderBookID,
			CsNumber: r.CsNumber, Buyer: r.Buyer, Style: r.Style,
			StyleImage: firstStyleImage(r.StyleImageThumbnails, r.StyleImages),
			Usn:        r.Usn, Category: r.Category, ItemName: r.ItemName,
			Description: deref(r.Description), Source: deref(r.Source),
			CostPrice: r.CostPrice, ApprovedPrice: r.ApprovedPrice, Currency: deref(r.Currency),
			Status: status, StatusLabel: PriceLabel(status), SourcingStatus: deref(r.SourcingStatus),
			EventCode: deref(r.EventCode), QuotationNo: deref(r.QuotationNo),
			ApprovedDate: approvedDates[r.ItemID],
		}
		if r.EventID != nil {
			row.EventID = *r.EventID
		}
		out.Items = append(out.Items, row)
	}
	return out, nil
}

// itemApprovedDates is itemID -> when its CEO-approved quotation was
// approved (bid_quotation_awards joined to an approved bid_quotations
// row); absent until then. A line sent for rebidding after an earlier,
// now-superseded quotation has no entry here, even though old award rows
// for it still exist.
func itemApprovedDates(db *gorm.DB, itemIDs []uint) (map[uint]*time.Time, error) {
	out := map[uint]*time.Time{}
	if len(itemIDs) == 0 {
		return out, nil
	}
	var awards []struct {
		ItemID     uint
		ApprovedAt *time.Time
	}
	if err := db.Table("bid_quotation_awards AS aw").
		Joins("JOIN bid_quotations AS q ON q.id = aw.bid_quotation_id AND q.deleted_at IS NULL").
		Where("aw.item_id IN (?) AND aw.deleted_at IS NULL AND q.status = ?", itemIDs, models.BidQuotationStatusApproved).
		Select("aw.item_id, q.approved_at").
		Scan(&awards).Error; err != nil {
		return out, err
	}
	for _, a := range awards {
		out[a.ItemID] = a.ApprovedAt
	}
	return out, nil
}
