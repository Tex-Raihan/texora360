package sourcing

import (
	"math"
	"sort"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// details.go computes the Active Bidding details page
// (GET /bidding-events/:id/details): the summary cards, each supplier's bid
// ranked across the whole event, the item × supplier price matrix and each
// supplier's bid over the event's days.
//
// Pricing rule, used everywhere here: an offer is judged on its UnitPrice
// (the negotiated price once there is one, else the offer price). For a
// line, a supplier's price is their offer for that USN, else their offer
// for the whole event; a line with neither is not covered by them. A
// supplier's TotalBidValue is Σ price × qty over the lines they cover,
// BudgetValue the CS value of the same lines, and BidPrice their average
// unit price over those lines (TotalBidValue ÷ covered qty).

// maxTrendDays bounds the price trend (an event runs at most 60 days, plus
// any time it was paused).
const maxTrendDays = 120

// BidSummary is the details page's header cards and information panel.
type BidSummary struct {
	TotalBudgetedValue float64 `json:"totalBudgetedValue"`
	// AvgBudgetedPrice is TotalBudgetedValue ÷ TotalRequiredQty.
	AvgBudgetedPrice float64 `json:"avgBudgetedPrice"`
	TotalRequiredQty float64 `json:"totalRequiredQty"`
	LineCount        int     `json:"lineCount"`
	GroupCount       int     `json:"groupCount"`
	// ItemName / Category / Unit: the lines' common value, "" when they differ.
	ItemName string `json:"itemName"`
	Category string `json:"category"`
	Unit     string `json:"unit"`
	// Source: "Nominated" / "Non-Nominated" when every line is one or the
	// other, "Mixed" otherwise.
	Source      string     `json:"source"`
	TargetPrice float64    `json:"targetPrice"`
	Currency    string     `json:"currency"`
	BiddingDays int        `json:"biddingDays"`
	Status      string     `json:"status"`
	StartAt     *time.Time `json:"startAt"`
	Deadline    *time.Time `json:"deadline"`
	// DeliveryDate (YYYY-MM-DD, "" when unknown) is when the materials are
	// due (delivery_date.go) — not the bid Deadline.
	DeliveryDate string     `json:"deliveryDate"`
	Paused       bool       `json:"paused"`
	PausedAt     *time.Time `json:"pausedAt"`
	// RemainingSeconds is the countdown to Deadline: frozen while paused, 0
	// for a draft, a closed or a cancelled event.
	RemainingSeconds     int64 `json:"remainingSeconds"`
	InvitedSupplierCount int   `json:"invitedSupplierCount"`
	// BidsReceived is how many suppliers have an offer on the event's lines.
	BidsReceived int `json:"bidsReceived"`
	OfferCount   int `json:"offerCount"`
	// BestBidPrice is the rank-1 supplier's BidPrice (0 with no bids).
	BestBidPrice float64 `json:"bestBidPrice"`
}

// SupplierBid is one supplier's bid on the whole event, ranked cheapest
// first (BidPrice, then name).
type SupplierBid struct {
	Rank             int     `json:"rank"`
	SupplierID       uint    `json:"supplierId"`
	SupplierName     string  `json:"supplierName"`
	BidPrice         float64 `json:"bidPrice"`
	TotalBidValue    float64 `json:"totalBidValue"`
	BudgetValue      float64 `json:"budgetValue"`
	BudgetDifference float64 `json:"budgetDifference"` // TotalBidValue − BudgetValue; negative is a saving
	CoveredLineCount int     `json:"coveredLineCount"`
	CoveredQty       float64 `json:"coveredQty"`
	OfferIDs         []uint  `json:"offerIds"`
	// AddedBy* is who keyed in the supplier's first offer, and when (for a
	// portal bid, the supplier's own account). UpdatedBy* is the latest
	// change to any of its offers since; empty while none was edited.
	AddedByName   string     `json:"addedByName"`
	AddedByRole   string     `json:"addedByRole"`
	AddedAt       *time.Time `json:"addedAt"`
	UpdatedByName string     `json:"updatedByName"`
	UpdatedByRole string     `json:"updatedByRole"`
	UpdatedAt     *time.Time `json:"updatedAt"`
}

// stampAuthorship sets each bid's AddedBy* (its supplier's earliest offer)
// and UpdatedBy* (the latest edit to one of its offers, if any).
func stampAuthorship(bids []SupplierBid, offers []models.BiddingOffer) {
	index := map[uint]int{}
	for i, b := range bids {
		index[b.SupplierID] = i
	}
	for _, o := range offers {
		i, ok := index[o.SupplierID]
		if !ok {
			continue
		}
		b := &bids[i]
		if created := o.CreatedAt; b.AddedAt == nil || created.Before(*b.AddedAt) {
			b.AddedAt = &created
			b.AddedByName, b.AddedByRole = o.CreatedByName, o.CreatedByRole
		}
		// An offer's version moves on with every edit.
		if updated := o.UpdatedAt; o.Version > 1 && (b.UpdatedAt == nil || updated.After(*b.UpdatedAt)) {
			b.UpdatedAt = &updated
			b.UpdatedByName, b.UpdatedByRole = o.UpdatedByName, o.UpdatedByRole
		}
	}
}

// BidMatrixSupplier is one matrix column, in ranking order.
type BidMatrixSupplier struct {
	SupplierID   uint   `json:"supplierId"`
	SupplierName string `json:"supplierName"`
}

// BidMatrixItem is one matrix row per USN.
type BidMatrixItem struct {
	ItemID      uint    `json:"itemId"`
	Usn         string  `json:"usn"`
	ItemName    string  `json:"itemName"`
	ItemGroupID *uint   `json:"itemGroupId"`
	GroupCode   string  `json:"groupCode"`
	Qty         float64 `json:"qty"`
	Unit        string  `json:"unit"`
	BudgetPrice float64 `json:"budgetPrice"`
	BudgetValue float64 `json:"budgetValue"`
}

// BidMatrixGroup is one matrix row per item group (lines launched without
// a group have no group row).
type BidMatrixGroup struct {
	ItemGroupID uint    `json:"itemGroupId"`
	GroupCode   string  `json:"groupCode"`
	ItemName    string  `json:"itemName"` // the group's common item name, "" when they differ
	LineCount   int     `json:"lineCount"`
	Qty         float64 `json:"qty"`
	BudgetValue float64 `json:"budgetValue"`
}

// BidMatrix is the multi bid table: ItemPrices[i][s] is supplier s's price
// for item i (null: not covered); GroupPrices[g][s] is supplier s's average
// unit price over group g's lines they cover (null: none).
type BidMatrix struct {
	Suppliers   []BidMatrixSupplier `json:"suppliers"`
	Items       []BidMatrixItem     `json:"items"`
	ItemPrices  [][]*float64        `json:"itemPrices"`
	Groups      []BidMatrixGroup    `json:"groups"`
	GroupPrices [][]*float64        `json:"groupPrices"`
}

// BidTrendPoint is one moment a supplier's BidPrice changed: their first
// bid, or a rebid at a different price.
type BidTrendPoint struct {
	At    time.Time `json:"at"`
	Price float64   `json:"price"`
}

// BidTrendSeries is one supplier's price over the event.
//   - Values is their BidPrice at the end of each trend day (null before
//     their first bid).
//   - Points has one entry per price change, at the exact time it was made.
//     Re-saving the same price adds none, so the chart marks a rebid only
//     when the price really moved.
type BidTrendSeries struct {
	SupplierID   uint            `json:"supplierId"`
	SupplierName string          `json:"supplierName"`
	Values       []*float64      `json:"values"`
	Points       []BidTrendPoint `json:"points"`
}

// BidTrend is the price trend chart: Labels are days (YYYY-MM-DD) from the
// event's start to today or its deadline, whichever is first. Start and End
// are those two moments, the span the Points are plotted over; a supplier's
// last price holds until End.
type BidTrend struct {
	Labels []string         `json:"labels"`
	Series []BidTrendSeries `json:"series"`
	Start  time.Time        `json:"start"`
	End    time.Time        `json:"end"`
}

// BidDetails is everything the details page shows that is computed from the
// event's lines and offers.
type BidDetails struct {
	Summary   BidSummary    `json:"summary"`
	Suppliers []SupplierBid `json:"suppliers"`
	Matrix    BidMatrix     `json:"matrix"`
	Trend     BidTrend      `json:"trend"`
}

// offerPrice is one offer's price at some moment.
type offerPrice struct {
	OfferID      uint
	SupplierID   uint
	SupplierName string
	ItemID       *uint
	Price        float64
}

// supplierPricing is one supplier's bid under the pricing rule above.
type supplierPricing struct {
	SupplierID   uint
	SupplierName string
	lineprice    map[uint]float64 // item id → the supplier's price for that line
	TotalBid     float64
	Budget       float64
	Qty          float64
	Covered      int
	OfferIDs     []uint
}

func (sp *supplierPricing) bidPrice() float64 {
	if sp.Qty > 0 {
		return sp.TotalBid / sp.Qty
	}
	if len(sp.lineprice) == 0 {
		return 0
	}
	var sum float64
	for _, p := range sp.lineprice {
		sum += p
	}
	return sum / float64(len(sp.lineprice))
}

// priceSuppliers applies the pricing rule to offers (in their id order) for
// lines, answering each supplier that covers at least one line, ranked.
func priceSuppliers(lines []EventLine, offers []offerPrice) []*supplierPricing {
	bySupplier := map[uint]*supplierPricing{}
	whole := map[uint]float64{}
	hasWhole := map[uint]bool{}
	perItem := map[uint]map[uint]float64{}
	var order []uint
	for _, o := range offers {
		sp, ok := bySupplier[o.SupplierID]
		if !ok {
			sp = &supplierPricing{SupplierID: o.SupplierID, SupplierName: o.SupplierName, lineprice: map[uint]float64{}}
			bySupplier[o.SupplierID] = sp
			perItem[o.SupplierID] = map[uint]float64{}
			order = append(order, o.SupplierID)
		}
		sp.OfferIDs = append(sp.OfferIDs, o.OfferID)
		if o.ItemID == nil {
			whole[o.SupplierID], hasWhole[o.SupplierID] = o.Price, true
		} else {
			perItem[o.SupplierID][*o.ItemID] = o.Price
		}
	}
	out := make([]*supplierPricing, 0, len(order))
	for _, id := range order {
		sp := bySupplier[id]
		for _, l := range lines {
			price, ok := perItem[id][l.ItemID]
			if !ok {
				if !hasWhole[id] {
					continue
				}
				price = whole[id]
			}
			sp.lineprice[l.ItemID] = price
			sp.TotalBid += price * l.Qty
			sp.Budget += l.TotalValue
			sp.Qty += l.Qty
			sp.Covered++
		}
		if sp.Covered > 0 {
			out = append(out, sp)
		}
	}
	sort.SliceStable(out, func(i, j int) bool {
		pi, pj := out[i].bidPrice(), out[j].bidPrice()
		if pi != pj {
			return pi < pj
		}
		ni, nj := strings.ToLower(out[i].SupplierName), strings.ToLower(out[j].SupplierName)
		if ni != nj {
			return ni < nj
		}
		return out[i].SupplierID < out[j].SupplierID
	})
	return out
}

// Details computes the details page for event e with its lines and
// invites, as of now.
func Details(db *gorm.DB, e *models.BiddingEvent, lines []EventLine, invites []models.BiddingInvite, now time.Time) (BidDetails, error) {
	var offers []models.BiddingOffer
	if err := db.Where("bidding_event_id = ?", e.ID).Order("id ASC").Find(&offers).Error; err != nil {
		return BidDetails{}, err
	}
	current := make([]offerPrice, len(offers))
	offerIDs := make([]uint, len(offers))
	for i, o := range offers {
		current[i] = offerPrice{OfferID: o.ID, SupplierID: o.SupplierID, SupplierName: o.SupplierName, ItemID: o.ItemID, Price: o.UnitPrice()}
		offerIDs[i] = o.ID
	}
	ranked := priceSuppliers(lines, current)

	out := BidDetails{
		Summary:   summarize(e, lines, invites, ranked, len(offers), now),
		Suppliers: make([]SupplierBid, len(ranked)),
		Matrix:    buildMatrix(lines, ranked),
	}
	for i, sp := range ranked {
		out.Suppliers[i] = SupplierBid{
			Rank: i + 1, SupplierID: sp.SupplierID, SupplierName: sp.SupplierName,
			BidPrice: sp.bidPrice(), TotalBidValue: sp.TotalBid, BudgetValue: sp.Budget,
			BudgetDifference: sp.TotalBid - sp.Budget,
			CoveredLineCount: sp.Covered, CoveredQty: sp.Qty, OfferIDs: sp.OfferIDs,
		}
	}
	stampAuthorship(out.Suppliers, offers)
	var err error
	if out.Summary.DeliveryDate, err = DeliveryDate(db, e); err != nil {
		return BidDetails{}, err
	}

	var points []models.BiddingOfferPrice
	if len(offerIDs) > 0 {
		if err := db.Where("bidding_event_id = ? AND offer_id IN ?", e.ID, offerIDs).
			Order("recorded_at ASC, id ASC").Find(&points).Error; err != nil {
			return BidDetails{}, err
		}
	}
	out.Trend = buildTrend(e, lines, offers, points, ranked, now)
	return out, nil
}

// summarize fills the header cards.
func summarize(e *models.BiddingEvent, lines []EventLine, invites []models.BiddingInvite, ranked []*supplierPricing, offerCount int, now time.Time) BidSummary {
	s := BidSummary{
		LineCount: len(lines), TargetPrice: e.TargetPrice, Currency: e.Currency,
		BiddingDays: e.BiddingDays, Status: e.Status, StartAt: e.StartAt, Deadline: e.EndAt,
		Paused: e.Paused(), PausedAt: e.PausedAt,
		InvitedSupplierCount: len(invites), BidsReceived: len(ranked), OfferCount: offerCount,
	}
	groups := map[uint]bool{}
	nominated := 0
	for i, l := range lines {
		s.TotalBudgetedValue += l.TotalValue
		s.TotalRequiredQty += l.Qty
		if l.ItemGroupID != nil {
			groups[*l.ItemGroupID] = true
		}
		if l.Nominated {
			nominated++
		}
		if i == 0 {
			s.ItemName, s.Category, s.Unit = l.ItemName, l.Category, l.Unit
			continue
		}
		if matchKey(l.ItemName) != matchKey(s.ItemName) {
			s.ItemName = ""
		}
		if matchKey(l.Category) != matchKey(s.Category) {
			s.Category = ""
		}
		if l.Unit != s.Unit {
			s.Unit = ""
		}
	}
	s.GroupCount = len(groups)
	if s.TotalRequiredQty > 0 {
		s.AvgBudgetedPrice = s.TotalBudgetedValue / s.TotalRequiredQty
	}
	switch {
	case len(lines) == 0:
	case nominated == len(lines):
		s.Source = "Nominated"
	case nominated == 0:
		s.Source = "Non-Nominated"
	default:
		s.Source = "Mixed"
	}
	if len(ranked) > 0 {
		s.BestBidPrice = ranked[0].bidPrice()
	}
	if e.EndAt != nil && (e.Status == models.BiddingStatusLive || e.Status == models.BiddingStatusScheduled) {
		from := now
		if e.Paused() {
			from = *e.PausedAt
		}
		if left := e.EndAt.Sub(from); left > 0 {
			s.RemainingSeconds = int64(left.Round(time.Second) / time.Second)
		}
	}
	return s
}

// buildMatrix fills the item × supplier and group × supplier tables.
func buildMatrix(lines []EventLine, ranked []*supplierPricing) BidMatrix {
	m := BidMatrix{
		Suppliers:   make([]BidMatrixSupplier, len(ranked)),
		Items:       make([]BidMatrixItem, len(lines)),
		ItemPrices:  make([][]*float64, len(lines)),
		Groups:      []BidMatrixGroup{},
		GroupPrices: [][]*float64{},
	}
	for s, sp := range ranked {
		m.Suppliers[s] = BidMatrixSupplier{SupplierID: sp.SupplierID, SupplierName: sp.SupplierName}
	}
	groupAt := map[uint]int{}
	var groupLines [][]EventLine
	for i, l := range lines {
		m.Items[i] = BidMatrixItem{
			ItemID: l.ItemID, Usn: l.Usn, ItemName: l.ItemName, ItemGroupID: l.ItemGroupID, GroupCode: l.GroupCode,
			Qty: l.Qty, Unit: l.Unit, BudgetPrice: l.Price, BudgetValue: l.TotalValue,
		}
		row := make([]*float64, len(ranked))
		for s, sp := range ranked {
			if p, ok := sp.lineprice[l.ItemID]; ok {
				row[s] = &p
			}
		}
		m.ItemPrices[i] = row
		if l.ItemGroupID == nil {
			continue
		}
		g, ok := groupAt[*l.ItemGroupID]
		if !ok {
			g = len(m.Groups)
			groupAt[*l.ItemGroupID] = g
			m.Groups = append(m.Groups, BidMatrixGroup{ItemGroupID: *l.ItemGroupID, GroupCode: l.GroupCode, ItemName: l.ItemName})
			groupLines = append(groupLines, nil)
		}
		grp := &m.Groups[g]
		grp.LineCount++
		grp.Qty += l.Qty
		grp.BudgetValue += l.TotalValue
		if matchKey(grp.ItemName) != matchKey(l.ItemName) {
			grp.ItemName = ""
		}
		groupLines[g] = append(groupLines[g], l)
	}
	for g := range m.Groups {
		row := make([]*float64, len(ranked))
		for s, sp := range ranked {
			var total, qty float64
			var sum float64
			n := 0
			for _, l := range groupLines[g] {
				if p, ok := sp.lineprice[l.ItemID]; ok {
					total += p * l.Qty
					qty += l.Qty
					sum += p
					n++
				}
			}
			if n == 0 {
				continue
			}
			price := sum / float64(n)
			if qty > 0 {
				price = total / qty
			}
			row[s] = &price
		}
		m.GroupPrices = append(m.GroupPrices, row)
	}
	return m
}

// buildTrend replays the offers' price history day by day. An offer with no
// recorded history (one saved before history was kept) counts at its
// current price from when it was created. Offers deleted since don't count.
func buildTrend(e *models.BiddingEvent, lines []EventLine, offers []models.BiddingOffer, points []models.BiddingOfferPrice, ranked []*supplierPricing, now time.Time) BidTrend {
	trend := BidTrend{Labels: []string{}, Series: make([]BidTrendSeries, len(ranked))}
	for s, sp := range ranked {
		trend.Series[s] = BidTrendSeries{SupplierID: sp.SupplierID, SupplierName: sp.SupplierName, Values: []*float64{}, Points: []BidTrendPoint{}}
	}
	if len(ranked) == 0 {
		return trend
	}

	type event struct {
		at    time.Time
		price offerPrice
	}
	meta := map[uint]models.BiddingOffer{}
	hasHistory := map[uint]bool{}
	for _, o := range offers {
		meta[o.ID] = o
	}
	var changes []event
	for _, p := range points {
		o, ok := meta[p.OfferID]
		if !ok {
			continue
		}
		hasHistory[p.OfferID] = true
		changes = append(changes, event{p.RecordedAt, offerPrice{OfferID: o.ID, SupplierID: o.SupplierID, SupplierName: o.SupplierName, ItemID: o.ItemID, Price: p.UnitPrice()}})
	}
	for _, o := range offers {
		if !hasHistory[o.ID] {
			changes = append(changes, event{o.CreatedAt, offerPrice{OfferID: o.ID, SupplierID: o.SupplierID, SupplierName: o.SupplierName, ItemID: o.ItemID, Price: o.UnitPrice()}})
		}
	}
	sort.SliceStable(changes, func(i, j int) bool { return changes[i].at.Before(changes[j].at) })

	loc := now.Location()
	dayOf := func(t time.Time) time.Time {
		t = t.In(loc)
		return time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, loc)
	}
	start := now
	switch {
	case e.StartAt != nil:
		start = *e.StartAt
	case e.LaunchedAt != nil:
		start = *e.LaunchedAt
	}
	if len(changes) > 0 && changes[0].at.Before(start) {
		start = changes[0].at
	}
	end := now
	if e.EndAt != nil && e.EndAt.Before(end) {
		end = *e.EndAt
	}
	if end.Before(start) {
		end = start
	}
	trend.Start, trend.End = start, end
	first, last := dayOf(start), dayOf(end)
	var days []time.Time
	for d := first; !d.After(last); d = d.AddDate(0, 0, 1) {
		days = append(days, d)
	}
	if len(days) > maxTrendDays {
		days = days[len(days)-maxTrendDays:]
	}

	column := map[uint]int{}
	for s, sp := range ranked {
		column[sp.SupplierID] = s
	}
	state := map[uint]offerPrice{}
	next := 0
	for _, d := range days {
		dayEnd := d.AddDate(0, 0, 1)
		for next < len(changes) && changes[next].at.Before(dayEnd) {
			state[changes[next].price.OfferID] = changes[next].price
			next++
		}
		priced := map[uint]float64{}
		for _, sp := range priceSuppliers(lines, statePrices(state)) {
			priced[sp.SupplierID] = sp.bidPrice()
		}
		trend.Labels = append(trend.Labels, d.Format("2006-01-02"))
		for id, s := range column {
			var v *float64
			if p, ok := priced[id]; ok {
				v = &p
			}
			trend.Series[s].Values = append(trend.Series[s].Values, v)
		}
	}

	// Points: replay the changes again, one moment at a time. Changes that
	// share a moment (one save writing several offers) are applied together,
	// so they make one point rather than a run of in-between prices.
	state = map[uint]offerPrice{}
	lastPrice := map[uint]float64{}
	for i := 0; i < len(changes); {
		at := changes[i].at
		for ; i < len(changes) && changes[i].at.Equal(at); i++ {
			state[changes[i].price.OfferID] = changes[i].price
		}
		if at.After(end) {
			break
		}
		for _, sp := range priceSuppliers(lines, statePrices(state)) {
			s, ok := column[sp.SupplierID]
			if !ok {
				continue
			}
			price := sp.bidPrice()
			if prev, seen := lastPrice[sp.SupplierID]; seen && math.Abs(prev-price) <= 1e-9 {
				continue
			}
			lastPrice[sp.SupplierID] = price
			trend.Series[s].Points = append(trend.Series[s].Points, BidTrendPoint{At: at, Price: price})
		}
	}
	return trend
}

// statePrices lists the offers' prices in offer id order, so pricing them is
// deterministic.
func statePrices(state map[uint]offerPrice) []offerPrice {
	ids := make([]uint, 0, len(state))
	for id := range state {
		ids = append(ids, id)
	}
	sort.Slice(ids, func(i, j int) bool { return ids[i] < ids[j] })
	out := make([]offerPrice, len(ids))
	for i, id := range ids {
		out[i] = state[id]
	}
	return out
}
