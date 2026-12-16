package sourcing

import (
	"database/sql"
	"errors"
	"fmt"
	"sort"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// awarded_details.go is the Awarded Details page: one CEO-approved bid with its
// totals, the suppliers that bid (and which of them were awarded) and the
// approval timeline.

// ErrNotAwarded: the bid doesn't exist or its quotation is not CEO-approved.
var ErrNotAwarded = errors.New("awarded bid not found")

// AwardedSupplierRow is one supplier that bid on the awarded bid.
type AwardedSupplierRow struct {
	// Rank is 1 for the cheapest (negotiated) price.
	Rank       int    `json:"rank"`
	SupplierID uint   `json:"supplierId"`
	Supplier   string `json:"supplier"`
	// IsApproved: the supplier was awarded some of the bid (the OAS mark).
	IsApproved bool `json:"isApproved"`
	// BidPrice is the supplier's own offer, NegotiatedPrice what it came to
	// after negotiation (the offer when there was none); both are averages
	// weighted by quantity when the supplier bid on several lines.
	BidPrice        float64 `json:"bidPrice"`
	NegotiatedPrice float64 `json:"negotiatedPrice"`
	// The awarded figures are nil for a supplier that got nothing. PnL is the
	// approved value less the budget for the awarded quantity: negative is a
	// saving.
	ApprovedPrice *float64   `json:"approvedPrice"`
	ApprovedValue *float64   `json:"approvedValue"`
	PnL           *float64   `json:"pnl"`
	PnLPercent    *float64   `json:"pnlPercent"`
	OfferDate     *time.Time `json:"offerDate"`
	DeliveryDate  *time.Time `json:"deliveryDate"`
	CollectedBy   string     `json:"collectedBy"`
	Comment       string     `json:"comment"`
	HasComments   bool       `json:"hasComments"`
}

// AwardedTimeline are the dates of the approval timeline; any may be nil.
// CostingApprovedAt uses the recorded approval time, falling back to the
// last sheet update for older records without an approval timestamp.
type AwardedTimeline struct {
	CostingApprovedBy string     `json:"costingApprovedBy"`
	BidStartedBy      string     `json:"bidStartedBy"`
	BidEndedBy        string     `json:"bidEndedBy"`
	PriceApprovedBy   string     `json:"priceApprovedBy"`
	CostingApprovedAt *time.Time `json:"costingApprovedAt"`
	BidStartAt        *time.Time `json:"bidStartAt"`
	BidEndAt          *time.Time `json:"bidEndAt"`
	PriceApprovedAt   *time.Time `json:"priceApprovedAt"`
}

// AwardedDetail is the Awarded Details page.
type AwardedDetail struct {
	EventID     uint   `json:"eventId"`
	BidID       string `json:"bidId"`
	QuotationID uint   `json:"quotationId"`
	QuotationNo string `json:"quotationNo"`
	Currency    string `json:"currency"`

	// The info card.
	ItemName        string   `json:"itemName"`
	ItemCategory    string   `json:"itemCategory"`
	Description     string   `json:"description"`
	Source          string   `json:"source"`
	RequiredQty     float64  `json:"requiredQty"`
	Unit            string   `json:"unit"`
	ApprovedPrice   float64  `json:"approvedPrice"`
	CsNumberCovered int      `json:"csNumberCovered"`
	CsNumbers       []string `json:"csNumbers"`
	Status          string   `json:"status"`
	StatusLabel     string   `json:"statusLabel"`
	ApprovedByName  string   `json:"approvedByName"`

	// The stat cards: PnL is the budget less what was approved (positive is
	// saved), PnLPercent its share of the budget.
	BudgetedValue float64 `json:"budgetedValue"`
	ApprovedValue float64 `json:"approvedValue"`
	PnL           float64 `json:"pnl"`
	PnLPercent    float64 `json:"pnlPercent"`

	Suppliers []AwardedSupplierRow `json:"suppliers"`
	Timeline  AwardedTimeline      `json:"timeline"`
}

// LoadAwardedDetail answers the Awarded Details page of closed bid eventID, or
// ErrNotAwarded when its quotation isn't CEO-approved.
func LoadAwardedDetail(db *gorm.DB, eventID uint) (AwardedDetail, error) {
	var e models.BiddingEvent
	if err := db.Where("status = ?", models.BiddingStatusClosed).First(&e, eventID).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return AwardedDetail{}, ErrNotAwarded
		}
		return AwardedDetail{}, err
	}
	var q models.BidQuotation
	err := db.Where("bidding_event_id = ? AND status = ?", eventID, models.BidQuotationStatusApproved).First(&q).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return AwardedDetail{}, ErrNotAwarded
	}
	if err != nil {
		return AwardedDetail{}, err
	}

	byEvent, err := EventLines(db, []uint{eventID})
	if err != nil {
		return AwardedDetail{}, err
	}
	lines := byEvent[eventID]
	offers, err := EventOffers(db, eventID)
	if err != nil {
		return AwardedDetail{}, err
	}
	var awards []models.BidQuotationAward
	if err := db.Where("bid_quotation_id = ?", q.ID).Order("id ASC").Find(&awards).Error; err != nil {
		return AwardedDetail{}, err
	}

	out := AwardedDetail{
		EventID: e.ID, BidID: e.Code, QuotationID: q.ID, QuotationNo: q.Code, Currency: e.Currency,
		Status: q.Status, StatusLabel: models.BidQuotationStatusLabel(q.Status, q.SentBackByStage, q.TargetPrice),
		ApprovedByName: q.CeoByName, CsNumbers: []string{}, Suppliers: []AwardedSupplierRow{},
		Timeline: AwardedTimeline{BidStartAt: e.StartAt, BidEndAt: e.EndAt, PriceApprovedAt: q.ApprovedAt, PriceApprovedBy: q.CeoByName},
	}

	// Resolve actors from recorded bid transitions, including automatic actions.
	var logs []models.BiddingEventLog
	if err := db.Where("bidding_event_id = ? AND action IN ?", eventID, []string{models.BidLogStarted, models.BidLogClosed}).Order("at ASC, id ASC").Find(&logs).Error; err != nil {
		return out, err
	}
	for _, log := range logs {
		switch log.Action {
		case models.BidLogStarted:
			out.Timeline.BidStartedBy = log.ByName
		case models.BidLogClosed:
			out.Timeline.BidEndedBy = log.ByName
		}
	}

	// The info card.
	var row QuotationRow
	describeLines(&row, lines, map[uint]string{})
	out.ItemName, out.ItemCategory, out.Source = row.Item, row.Category, row.Source
	switch len(lines) {
	case 0:
	case 1:
		out.Description = lines[0].Description
	default:
		out.Description = fmt.Sprintf("%d items", len(lines))
	}
	units := distinctList{}
	budgetOf := map[uint]float64{} // a line's budget price per unit
	sheetIDs := []uint{}
	cs := distinctList{}
	for _, l := range lines {
		out.RequiredQty += l.Qty
		out.BudgetedValue += l.TotalValue
		units.add(l.Unit)
		budgetOf[l.ItemID] = l.Price
		sheetIDs = append(sheetIDs, l.CostSheetID)
		cs.add(l.CsNumber)
	}
	if len(units) == 1 {
		out.Unit = units[0]
	}
	out.CsNumbers = append(out.CsNumbers, cs...)
	out.CsNumberCovered = len(cs)

	// Awards, in total and per supplier.
	type won struct{ qty, value, budget, priceSum, count float64 }
	wonBy := map[uint]*won{}
	var awardedQty float64
	for _, a := range awards {
		w := wonBy[a.SupplierID]
		if w == nil {
			w = &won{}
			wonBy[a.SupplierID] = w
		}
		w.qty += a.Qty
		w.priceSum += a.ApprovedPrice
		w.count++
		w.value += a.Value
		w.budget += a.Qty * budgetOf[a.ItemID]
		out.ApprovedValue += a.Value
		awardedQty += a.Qty
	}
	if awardedQty > 0 {
		out.ApprovedPrice = out.ApprovedValue / awardedQty
	} else if len(awards) > 0 {
		for _, a := range awards {
			out.ApprovedPrice += a.ApprovedPrice
		}
		out.ApprovedPrice /= float64(len(awards))
	}
	out.PnL = out.BudgetedValue - out.ApprovedValue
	if out.BudgetedValue > 0 {
		out.PnLPercent = out.PnL / out.BudgetedValue * 100
	}

	// Suppliers: one row each, with its offers' quantity-weighted prices.
	type bid struct {
		AwardedSupplierRow
		qty, offerValue, negotiatedValue float64
	}
	bySupplier := map[uint]*bid{}
	order := []uint{}
	for _, o := range offers {
		b := bySupplier[o.SupplierID]
		if b == nil {
			b = &bid{AwardedSupplierRow: AwardedSupplierRow{SupplierID: o.SupplierID, Supplier: o.SupplierName}}
			bySupplier[o.SupplierID] = b
			order = append(order, o.SupplierID)
		}
		qty := o.Qty
		if qty <= 0 {
			qty = 1
		}
		b.qty += qty
		b.offerValue += qty * o.OfferPrice
		b.negotiatedValue += qty * o.UnitPrice
		date := o.OfferDate
		if date == nil {
			t := o.CreatedAt
			date = &t
		}
		if b.OfferDate == nil || date.After(*b.OfferDate) {
			b.OfferDate = date
		}
		if o.DeliveryDate != nil && (b.DeliveryDate == nil || o.DeliveryDate.After(*b.DeliveryDate)) {
			b.DeliveryDate = o.DeliveryDate
		}
		if b.CollectedBy == "" {
			b.CollectedBy = o.CreatedByName
		}
		if o.Comment != "" && b.Comment == "" {
			b.Comment, b.HasComments = o.Comment, true
		}
	}
	rows := make([]*bid, 0, len(order))
	for _, id := range order {
		b := bySupplier[id]
		if b.qty > 0 {
			b.BidPrice, b.NegotiatedPrice = b.offerValue/b.qty, b.negotiatedValue/b.qty
		}
		if w := wonBy[id]; w != nil {
			price, value := w.priceSum/w.count, w.value
			if w.qty > 0 {
				price = w.value / w.qty
			}
			pnl := w.value - w.budget
			b.IsApproved = true
			b.ApprovedPrice, b.ApprovedValue, b.PnL = &price, &value, &pnl
			if w.budget > 0 {
				pct := pnl / w.budget * 100
				b.PnLPercent = &pct
			}
		}
		rows = append(rows, b)
	}
	sort.SliceStable(rows, func(i, j int) bool { return rows[i].NegotiatedPrice < rows[j].NegotiatedPrice })
	for i, b := range rows {
		b.Rank = i + 1
		out.Suppliers = append(out.Suppliers, b.AwardedSupplierRow)
	}

	// The timeline's costing date.
	if len(sheetIDs) > 0 {
		var updated []sql.NullTime
		if err := db.Table("cost_sheets").Where("id IN ?", sheetIDs).Pluck("updated_at", &updated).Error; err != nil {
			return out, err
		}
		for _, n := range updated {
			if n.Valid && (out.Timeline.CostingApprovedAt == nil || n.Time.After(*out.Timeline.CostingApprovedAt)) {
				t := n.Time
				out.Timeline.CostingApprovedAt = &t
			}
		}
	}
	// Use the actual cost-sheet approval records when available. Several sheets
	// may be covered by a bid, so retain every distinct approver's name.
	if len(sheetIDs) > 0 {
		var sheets []models.CostSheet
		if err := db.Select("id", "ceo_approved_at", "ceo_approved_by").Where("id IN ?", sheetIDs).Order("id ASC").Find(&sheets).Error; err != nil {
			return out, err
		}
		names := distinctList{}
		var latest *time.Time
		for _, sheet := range sheets {
			if sheet.CeoApprovedBy != "" {
				names.add(sheet.CeoApprovedBy)
			}
			if at, err := time.Parse(time.RFC3339, sheet.CeoApprovedAt); err == nil && (latest == nil || at.After(*latest)) {
				t := at
				latest = &t
			}
		}
		out.Timeline.CostingApprovedBy = strings.Join(names, ", ")
		if latest != nil {
			out.Timeline.CostingApprovedAt = latest
		}
	}
	return out, nil
}
