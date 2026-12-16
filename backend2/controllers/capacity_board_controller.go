package controllers

// GetCapacityBoard handles GET /capacity-board — the whole Capacity Board
// page (KPI cards, monthly chart/table, quarterly donuts, next-6-months
// heatmap, Performance Overview, Buyer/Product Category wise status) in
// one response (dto.CapacityBoardDTO).
//
// Query params (all optional). The list params take comma-separated
// values and/or repeated keys (factoryIds=1,2 or factoryIds=1&factoryIds=2);
// the single-value forms factoryId / quarter / month are still accepted and
// merged into their lists.
//   - factoryIds: the factories to combine; omitted = all factories.
//   - buyerIds: count only these buyers' bookings. Capacity is the
//     factories' own and is unaffected; Block Capacity entries (which have
//     no buyer) drop out. Performance Overview isn't per buyer and ignores it.
//   - year: the fiscal year, named by the calendar year it starts in
//     (models.FiscalYearStartMonth = April, so year=2026 is Apr-2026 …
//     Mar-2027). Default: the fiscal year containing today.
//   - quarters (1-4) / months (1-12): narrow the KPI cards, the Performance
//     Overview and the breakdowns' period totals to those fiscal quarters
//     (Q1 Apr–Jun … Q4 Jan–Mar) or calendar months of the fiscal year; any
//     month given wins over the quarters. The months table, quarter donuts
//     and buyer/category month cells always cover the whole fiscal year.
//
// Data sources (see loadBookingRows for the booking rules):
//   - capacity: monthly_capacity (total_monthly_capacity, computed on save);
//   - Confirmed: every PO on the PO Order Book — its PCD month and matrix
//     qty, with SMV/FOB/CM from the Order Book row it belongs to;
//   - Projection: active Order Projections of type "projection" — their
//     PCD month, order qty, SMV/FOB/CM and machine earning — plus Block
//     Capacity entries (type "capacity"), which add to Projection minutes
//     and qty only (no FOB/CM);
//   - Performance Overview: monthly_performance.
// Production month = PCD month. Orders and projections name their factory
// in free text, matched to factories by short or full name. Each source is
// read once for every month the board needs (this year, last year for the
// comparisons, and the heatmap window) and bucketed in Go. Every
// calculation goes through models/capacity_formulas.go.

import (
	"encoding/json"
	"fmt"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
)

// capacityBoardNow is overridable in tests so the default year and the
// heatmap window don't depend on the wall clock.
var capacityBoardNow = time.Now

// heatmapMonths is how many months the "Next 6 Months" heatmap shows.
const heatmapMonths = 6

// ym is a calendar month as a single ordinal (year*12 + month-1), so month
// ranges and "same month last year" (-12) are plain integer arithmetic.
type ym int

func toYM(year int, month int) ym { return ym(year*12 + month - 1) }
func (v ym) year() int            { return int(v) / 12 }
func (v ym) month() int16         { return int16(int(v)%12 + 1) }

// fiscalYear: the April-start fiscal year v falls in (Jan 2027 → 2026).
func (v ym) fiscalYear() int {
	if v.month() >= 4 {
		return v.year()
	}
	return v.year() - 1
}
func (v ym) dto() dto.YearMonthDTO {
	return dto.YearMonthDTO{Year: v.year(), Month: v.month()}
}

// booked is a set of bookings' totals. Qty/Minutes/FobValue/CmValue are
// plain sums; machine earning is kept as a sum plus the number of bookings
// that carry one, so it can be averaged at the end
// (models.AverageMachineEarning — averages can't be added together). Order
// Book rows have no machine earning, so they don't count towards that
// average rather than dragging it to 0.
type booked struct {
	Qty, Minutes, FobValue, CmValue float64
	McEarningSum                    float64
	McEarningCount                  int
}

func (b *booked) add(o booked) {
	b.Qty += o.Qty
	b.Minutes += o.Minutes
	b.FobValue += o.FobValue
	b.CmValue += o.CmValue
	b.McEarningSum += o.McEarningSum
	b.McEarningCount += o.McEarningCount
}

func (b booked) dto() dto.CapacityBookedDTO {
	return dto.CapacityBookedDTO{
		Minutes:  b.Minutes,
		Qty:      b.Qty,
		FobValue: b.FobValue,
		CmValue:  b.CmValue,
		// MC Earning = simple average of the bookings' entered values (TTLorder!R).
		McEarning: models.AverageMachineEarning(b.McEarningSum, b.McEarningCount),
	}
}

// capacityCell is everything known about one month (for one factory, or
// summed across factories).
type capacityCell struct {
	CapacityMinutes float64
	// CapacityQty is set per factory-month in loadCapacityGrid (capacity ÷
	// that factory's avg SMV) and only ever summed afterwards — the all-
	// factories figure is the sum of the per-factory ones
	// (CapacitySummary!D25 `=D10+D19`), not total minutes ÷ a blended SMV.
	CapacityQty    float64
	WorkingDays    int
	LineEfficiency []float64
	Confirmed      booked
	Projection     booked
}

func (c *capacityCell) add(o *capacityCell) {
	c.CapacityMinutes += o.CapacityMinutes
	c.CapacityQty += o.CapacityQty
	if o.WorkingDays > c.WorkingDays {
		c.WorkingDays = o.WorkingDays
	}
	c.LineEfficiency = append(c.LineEfficiency, o.LineEfficiency...)
	c.Confirmed.add(o.Confirmed)
	c.Projection.add(o.Projection)
}

// utilization: (Confirmed + Projection) ÷ Capacity × 100, in minutes
// (Texora Example!I50).
func (c *capacityCell) utilization() float64 {
	return models.UtilizationPct(c.CapacityMinutes, c.Confirmed.Minutes, c.Projection.Minutes)
}

// openMinutes: max(Capacity − Confirmed − Projection, 0) (Texora Example!I48).
func (c *capacityCell) openMinutes() float64 {
	return models.OpenCapacity(c.CapacityMinutes, c.Confirmed.Minutes, c.Projection.Minutes)
}

// openQty: max(Capacity Qty − Confirmed Qty − Projection Qty, 0) (Texora Example!E41).
func (c *capacityCell) openQty() float64 {
	return models.OpenCapacity(c.CapacityQty, c.Confirmed.Qty, c.Projection.Qty)
}

// cellMap is one scope's cells by month — all factories summed, or one
// factory's own cells.
type cellMap map[ym]*capacityCell

// at returns the cell for m (a zero cell if none).
func (cm cellMap) at(m ym) *capacityCell {
	if c, ok := cm[m]; ok {
		return c
	}
	return &capacityCell{}
}

// sum adds up the cells for from..to inclusive.
func (cm cellMap) sum(from, to ym) *capacityCell {
	sum := &capacityCell{}
	for m := from; m <= to; m++ {
		sum.add(cm.at(m))
	}
	return sum
}

// capacityGrid holds the loaded cells per factory and summed.
type capacityGrid struct {
	byFactory map[uint]cellMap
	total     cellMap
}

func (g *capacityGrid) cell(factoryID uint, m ym) *capacityCell {
	f, ok := g.byFactory[factoryID]
	if !ok {
		f = cellMap{}
		g.byFactory[factoryID] = f
	}
	c, ok := f[m]
	if !ok {
		c = &capacityCell{}
		f[m] = c
	}
	return c
}

// capacityBoardQuery is the parsed filter. Every list is sorted and
// deduplicated; empty = not filtered.
type capacityBoardQuery struct {
	factoryIDs []uint
	buyerIDs   []uint
	year       int
	quarters   []int
	months     []int16
}

// queryInts collects the integer values of a list param — the plural key's
// comma-separated and/or repeated values plus the legacy singular key's —
// sorted and deduplicated. Each must be within lo..hi.
func queryInts(c *gin.Context, plural, singular string, lo, hi int) ([]int, error) {
	raw := c.QueryArray(plural)
	if s := c.Query(singular); s != "" {
		raw = append(raw, s)
	}
	seen := map[int]bool{}
	out := []int{}
	for _, r := range raw {
		for _, s := range strings.Split(r, ",") {
			s = strings.TrimSpace(s)
			if s == "" {
				continue
			}
			v, err := strconv.Atoi(s)
			if err != nil || v < lo || v > hi {
				return nil, fmt.Errorf("%q", s)
			}
			if !seen[v] {
				seen[v] = true
				out = append(out, v)
			}
		}
	}
	sort.Ints(out)
	return out, nil
}

func parseCapacityBoardQuery(c *gin.Context) (q capacityBoardQuery, ok bool) {
	// Default: the fiscal year containing today (Jan–Mar belong to the
	// fiscal year that started the previous April).
	now := capacityBoardNow()
	q.year = now.Year()
	if int(now.Month()) < models.FiscalYearStartMonth {
		q.year--
	}
	if s := c.Query("year"); s != "" {
		y, err := strconv.Atoi(s)
		if err != nil || y < 2000 || y > 2100 {
			httpx.Fail(c, http.StatusBadRequest, "invalid_year", "year must be between 2000 and 2100")
			return q, false
		}
		q.year = y
	}
	quarters, err := queryInts(c, "quarters", "quarter", 1, 4)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_quarter", "quarter must be between 1 and 4")
		return q, false
	}
	q.quarters = quarters
	months, err := queryInts(c, "months", "month", 1, 12)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_month", "month must be between 1 and 12")
		return q, false
	}
	q.months = make([]int16, 0, len(months))
	for _, m := range months {
		q.months = append(q.months, int16(m))
	}
	buyers, err := queryInts(c, "buyerIds", "buyerId", 1, int(^uint32(0)>>1))
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_buyer_id", "buyerIds must be positive integers")
		return q, false
	}
	q.buyerIDs = toUints(buyers)
	factories, err := queryInts(c, "factoryIds", "factoryId", 1, int(^uint32(0)>>1))
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_factory_id", "factoryId must be a positive integer")
		return q, false
	}
	q.factoryIDs = toUints(factories)
	if len(q.factoryIDs) > 0 {
		var found int64
		if err := config.DB.Model(&models.Factory{}).Where("id IN ?", q.factoryIDs).Count(&found).Error; err != nil {
			httpx.Fail(c, http.StatusInternalServerError, "factory_lookup_failed", "failed to look up factory")
			return q, false
		}
		if found != int64(len(q.factoryIDs)) {
			httpx.Fail(c, http.StatusNotFound, "factory_not_found", "factory not found")
			return q, false
		}
	}
	return q, true
}

func toUints(vs []int) []uint {
	out := make([]uint, 0, len(vs))
	for _, v := range vs {
		out = append(out, uint(v))
	}
	return out
}

// periodMonths: the months the KPI period covers — the chosen months, else
// every month of the chosen quarters, else the whole fiscal year starting
// at start. Sorted, no duplicates.
func (q capacityBoardQuery) periodMonths(start ym) []ym {
	var out []ym
	switch {
	case len(q.months) > 0:
		for _, mo := range q.months {
			m := toYM(start.year(), int(mo))
			if m < start { // falls in the second calendar year of the fiscal year
				m += 12
			}
			out = append(out, m)
		}
	case len(q.quarters) > 0:
		for _, qt := range q.quarters {
			from := start + ym(3*(qt-1))
			out = append(out, from, from+1, from+2)
		}
	default:
		return ymRange(start, start+11)
	}
	sort.Slice(out, func(i, j int) bool { return out[i] < out[j] })
	return out
}

// ymRange is from..to inclusive.
func ymRange(from, to ym) []ym {
	out := make([]ym, 0, int(to-from)+1)
	for m := from; m <= to; m++ {
		out = append(out, m)
	}
	return out
}

// containsUint reports whether ids (sorted) contains id.
func containsUint(ids []uint, id uint) bool {
	i := sort.Search(len(ids), func(i int) bool { return ids[i] >= id })
	return i < len(ids) && ids[i] == id
}

// capacityFactoryAccess is the factories a caller may see on the capacity
// board: every factory unless their access groups limit them by factory
// (restricted), then only ids.
type capacityFactoryAccess struct {
	restricted bool
	ids        []uint
}

// allows reports whether the board may show factoryID.
func (a capacityFactoryAccess) allows(factoryID uint) bool {
	return !a.restricted || containsUint(a.ids, factoryID)
}

// narrow turns the requested factory filter into the one the board uses:
// unchanged for an unrestricted caller; otherwise only allowed factories,
// all of them when none was asked for, and []uint{0} (matching nothing)
// when nothing asked for is allowed.
func (a capacityFactoryAccess) narrow(requested []uint) []uint {
	if !a.restricted {
		return requested
	}
	out := []uint{}
	if len(requested) == 0 {
		out = append(out, a.ids...)
	} else {
		for _, id := range requested {
			if containsUint(a.ids, id) {
				out = append(out, id)
			}
		}
	}
	if len(out) == 0 {
		return []uint{0}
	}
	sort.Slice(out, func(i, j int) bool { return out[i] < out[j] })
	return out
}

// loadCapacityFactoryAccess reads the caller's factory scope (access
// groups). It answers the error itself and returns false when it fails.
func loadCapacityFactoryAccess(c *gin.Context) (capacityFactoryAccess, bool) {
	claims, ok := authz.ClaimsFromContext(c)
	if !ok {
		return capacityFactoryAccess{}, true
	}
	scope, err := rbac.UserAccessScope(c.Request.Context(), config.DB, claims.UserID)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "capacity_board_query_failed", "failed to load capacity board")
		return capacityFactoryAccess{}, false
	}
	return capacityFactoryAccess{restricted: scope.FactoriesRestricted, ids: scope.FactoryIDs}, true
}

// GetCapacityBoard handles GET /capacity-board. A caller limited by factory
// (access groups) sees only their factories: the factory options, the
// totals, the heatmap and the breakdowns all leave the others out.
func GetCapacityBoard(c *gin.Context) {
	q, ok := parseCapacityBoardQuery(c)
	if !ok {
		return
	}
	access, ok := loadCapacityFactoryAccess(c)
	if !ok {
		return
	}

	board, err := buildCapacityBoard(q, access)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "capacity_board_query_failed", "failed to load capacity board")
		return
	}
	httpx.OK(c, board)
}

func buildCapacityBoard(q capacityBoardQuery, access capacityFactoryAccess) (dto.CapacityBoardDTO, error) {
	now := capacityBoardNow()
	nowYM := toYM(now.Year(), int(now.Month()))
	start := toYM(q.year, models.FiscalYearStartMonth)
	end := start + 11
	period := q.periodMonths(start)

	loadFrom, loadTo := capacityBoardLoadRange(start, end, nowYM)

	factories, err := capacityBoardFactories(access)
	if err != nil {
		return dto.CapacityBoardDTO{}, err
	}
	// The factory filter the board applies: the requested one, narrowed to
	// the caller's factories.
	factoryIDs := access.narrow(q.factoryIDs)

	// Every factory's and buyer's bookings are read once: the buyer options
	// come from all of them, then the factory/buyer filters narrow them.
	all, err := loadBookingRows(nil, loadFrom, loadTo)
	if err != nil {
		return dto.CapacityBoardDTO{}, err
	}
	all.rows = access.keepRows(all.rows)
	buyers := capacityBoardBuyers(all.rows, start, end)
	rows := make([]bookingRow, 0, len(all.rows))
	// Every factory's rows (buyer filter only), for the fallback Avg SMV.
	smvRows := make([]bookingRow, 0, len(all.rows))
	for _, r := range all.rows {
		// Block Capacity has no buyer (BuyerID 0), so a buyer filter drops it.
		if len(q.buyerIDs) > 0 && !containsUint(q.buyerIDs, r.BuyerID) {
			continue
		}
		smvRows = append(smvRows, r)
		if len(factoryIDs) > 0 && !containsUint(factoryIDs, r.FactoryID) {
			continue
		}
		rows = append(rows, r)
	}

	grid, err := loadCapacityGrid(factoryIDs, loadFrom, loadTo, rows, smvRows)
	if err != nil {
		return dto.CapacityBoardDTO{}, err
	}

	heatmap, err := buildCapacityHeatmap(grid, factoryIDs, nowYM)
	if err != nil {
		return dto.CapacityBoardDTO{}, err
	}

	// Performance entries are per factory, not per buyer: buyerIDs don't apply.
	performance, err := buildCapacityPerformance(factoryIDs, period)
	if err != nil {
		return dto.CapacityBoardDTO{}, err
	}

	filters := dto.CapacityBoardFiltersDTO{
		FactoryIDs:   q.factoryIDs,
		BuyerIDs:     q.buyerIDs,
		Year:         q.year,
		Quarters:     q.quarters,
		Months:       q.months,
		PeriodMonths: make([]dto.YearMonthDTO, 0, len(period)),
		PeriodFrom:   period[0].dto(),
		PeriodTo:     period[len(period)-1].dto(),
	}
	for _, m := range period {
		filters.PeriodMonths = append(filters.PeriodMonths, m.dto())
	}
	if len(q.factoryIDs) == 1 {
		id := q.factoryIDs[0]
		filters.FactoryID = &id
	}
	if len(q.months) == 1 {
		filters.Month = q.months[0]
	} else if len(q.months) == 0 && len(q.quarters) == 1 {
		filters.Quarter = q.quarters[0]
	}

	board := dto.CapacityBoardDTO{
		Filters:           filters,
		UnmatchedBookings: access.unmatched(all.unmatched),
		Kpis:              buildCapacityKpis(grid.total, period),
		Months:            make([]dto.CapacityBoardMonthDTO, 0, 12),
		Quarters:          make([]dto.CapacityBoardQuarterDTO, 0, 4),
		Heatmap:           heatmap,
		Performance:       performance,
		BuyerWise:         buildCapacityBreakdown(rows, start, end, period, buyerKey),
		CategoryWise:      buildCapacityBreakdown(rows, start, end, period, categoryKey),
		Factories:         factories,
		Buyers:            buyers,
	}
	confirmed := bookingsWithStatus(rows, bookingConfirmed)
	projection := bookingsWithStatus(rows, bookingProjection)
	board.BuyerWiseConfirmed = buildCapacityBreakdown(confirmed, start, end, period, buyerKey)
	board.BuyerWiseProjection = buildCapacityBreakdown(projection, start, end, period, buyerKey)
	board.CategoryWiseConfirmed = buildCapacityBreakdown(confirmed, start, end, period, categoryKey)
	board.CategoryWiseProjection = buildCapacityBreakdown(projection, start, end, period, categoryKey)
	for m := start; m <= end; m++ {
		board.Months = append(board.Months, buildCapacityMonth(grid.total, m))
	}
	for qt := 1; qt <= 4; qt++ {
		from := start + ym(3*(qt-1))
		board.Quarters = append(board.Quarters, buildCapacityQuarter(grid.total, qt, from, from+2))
	}
	return board, nil
}

// keepRows drops the bookings of factories the caller may not see.
func (a capacityFactoryAccess) keepRows(rows []bookingRow) []bookingRow {
	if !a.restricted {
		return rows
	}
	out := make([]bookingRow, 0, len(rows))
	for _, r := range rows {
		if a.allows(r.FactoryID) {
			out = append(out, r)
		}
	}
	return out
}

// unmatched is the unmatched-bookings count the caller may see: none for a
// caller limited by factory, since those lines name no factory of theirs.
func (a capacityFactoryAccess) unmatched(n int) int {
	if a.restricted {
		return 0
	}
	return n
}

// capacityBoardFactories: every factory the caller may see, sorted by name
// — the factory filter's options.
func capacityBoardFactories(access capacityFactoryAccess) ([]dto.CapacityBoardFactoryDTO, error) {
	var factories []models.Factory
	if err := config.DB.Select("id, full_name, short_name").Find(&factories).Error; err != nil {
		return nil, err
	}
	out := make([]dto.CapacityBoardFactoryDTO, 0, len(factories))
	for _, f := range factories {
		if !access.allows(f.ID) {
			continue
		}
		name := f.ShortName
		if name == "" {
			name = f.FullName
		}
		out = append(out, dto.CapacityBoardFactoryDTO{ID: f.ID, Name: name})
	}
	sort.SliceStable(out, func(i, j int) bool {
		return strings.ToLower(out[i].Name) < strings.ToLower(out[j].Name)
	})
	return out, nil
}

// capacityBoardBuyers: every buyer with a booking in start..end, sorted by
// name — the buyer filter's options. Block Capacity (no buyer) isn't one.
func capacityBoardBuyers(rows []bookingRow, start, end ym) []dto.CapacityBoardBuyerDTO {
	seen := map[uint]bool{}
	out := []dto.CapacityBoardBuyerDTO{}
	for _, r := range rows {
		if r.BuyerID == 0 || seen[r.BuyerID] || r.Period < start || r.Period > end {
			continue
		}
		seen[r.BuyerID] = true
		out = append(out, dto.CapacityBoardBuyerDTO{ID: r.BuyerID, Name: r.BuyerName})
	}
	sort.SliceStable(out, func(i, j int) bool {
		return strings.ToLower(out[i].Name) < strings.ToLower(out[j].Name)
	})
	return out
}

// buyerKey / categoryKey group bookings into Buyer Wise / Product Category
// wise rows (buildCapacityBreakdown).
func buyerKey(r bookingRow) (string, string, uint) {
	return strconv.FormatUint(uint64(r.BuyerID), 10), r.BuyerName, r.BuyerID
}

func categoryKey(r bookingRow) (string, string, uint) {
	return r.Category, r.Category, 0
}

// capacityBoardLoadRange is the months the board reads: last year (for the
// comparisons) through the board year, plus the heatmap window, which is
// anchored on today rather than the filter.
func capacityBoardLoadRange(start, end, nowYM ym) (from, to ym) {
	from, to = start-12, end
	if nowYM < from {
		from = nowYM
	}
	if hmEnd := nowYM + heatmapMonths - 1; hmEnd > to {
		to = hmEnd
	}
	return from, to
}

// GetCapacityBoardYear handles GET /capacity-board/year?year= — the fiscal
// year (default: the one containing today) for every factory scope and
// every period in one response (dto.CapacityBoardYearDTO). Each slice is
// what GET /capacity-board returns for the same factory/quarter/month; the
// sources are read once and every scope is bucketed from them in Go.
func GetCapacityBoardYear(c *gin.Context) {
	q, ok := parseCapacityBoardQuery(c)
	if !ok {
		return
	}
	access, ok := loadCapacityFactoryAccess(c)
	if !ok {
		return
	}
	board, err := buildCapacityBoardYear(q.year, access)
	if err != nil {
		httpx.Fail(c, http.StatusInternalServerError, "capacity_board_query_failed", "failed to load capacity board")
		return
	}
	httpx.OK(c, board)
}

func buildCapacityBoardYear(year int, access capacityFactoryAccess) (dto.CapacityBoardYearDTO, error) {
	now := capacityBoardNow()
	nowYM := toYM(now.Year(), int(now.Month()))
	start := toYM(year, models.FiscalYearStartMonth)
	end := start + 11
	loadFrom, loadTo := capacityBoardLoadRange(start, end, nowYM)

	out := dto.CapacityBoardYearDTO{Year: year}

	factories, err := capacityBoardFactories(access)
	if err != nil {
		return out, err
	}
	out.Factories = factories
	// nil (every factory), or the caller's factories when access groups
	// limit them.
	factoryIDs := access.narrow(nil)

	bookings, err := loadBookingRows(nil, loadFrom, loadTo)
	if err != nil {
		return out, err
	}
	bookings.rows = access.keepRows(bookings.rows)
	out.UnmatchedBookings = access.unmatched(bookings.unmatched)

	grid, err := loadCapacityGrid(factoryIDs, loadFrom, loadTo, bookings.rows, bookings.rows)
	if err != nil {
		return out, err
	}
	if out.Heatmap, err = buildCapacityHeatmap(grid, factoryIDs, nowYM); err != nil {
		return out, err
	}

	// Performance: every row the year's periods (and their last-year
	// comparisons) can touch, read once and split per factory.
	var perfRows []models.MonthlyPerformance
	perfQ := config.DB.Where("year BETWEEN ? AND ?", (start - 12).year(), end.year())
	if len(factoryIDs) > 0 {
		perfQ = perfQ.Where("factory_id IN ?", factoryIDs)
	}
	if err := perfQ.Find(&perfRows).Error; err != nil {
		return out, err
	}
	perfByFactory := map[uint][]models.MonthlyPerformance{}
	for _, r := range perfRows {
		perfByFactory[r.FactoryID] = append(perfByFactory[r.FactoryID], r)
	}
	bookingsByFactory := map[uint][]bookingRow{}
	for _, r := range bookings.rows {
		bookingsByFactory[r.FactoryID] = append(bookingsByFactory[r.FactoryID], r)
	}

	out.Scopes = make([]dto.CapacityBoardScopeDTO, 0, len(out.Factories)+1)
	out.Scopes = append(out.Scopes, buildCapacityScope(nil, grid.total, bookings.rows, perfRows, start, end))
	for _, f := range out.Factories {
		id := f.ID
		out.Scopes = append(out.Scopes,
			buildCapacityScope(&id, grid.byFactory[id], bookingsByFactory[id], perfByFactory[id], start, end))
	}
	return out, nil
}

// buildCapacityScope: the board year start..end for one scope's cells,
// bookings and performance rows, with KPIs and Performance Overview for
// the year, each quarter and each month.
func buildCapacityScope(factoryID *uint, cells cellMap, bookings []bookingRow, perf []models.MonthlyPerformance, start, end ym) dto.CapacityBoardScopeDTO {
	performance := func(months []ym) dto.CapacityBoardPerformanceDTO {
		return capacityPerformanceDTO(perf, months)
	}
	year := ymRange(start, end)
	scope := dto.CapacityBoardScopeDTO{
		FactoryID: factoryID,
		Months:    make([]dto.CapacityBoardMonthDTO, 0, 12),
		Quarters:  make([]dto.CapacityBoardQuarterDTO, 0, 4),
		Kpis: dto.CapacityBoardKpisByPeriodDTO{
			Year:     buildCapacityKpis(cells, year),
			Quarters: make([]dto.CapacityBoardKpisDTO, 0, 4),
			Months:   make([]dto.CapacityBoardKpisDTO, 0, 12),
		},
		Performance: dto.CapacityBoardPerformanceByPeriodDTO{
			Year:     performance(year),
			Quarters: make([]dto.CapacityBoardPerformanceDTO, 0, 4),
			Months:   make([]dto.CapacityBoardPerformanceDTO, 0, 12),
		},
		BuyerWise:    buildCapacityBreakdown(bookings, start, end, year, buyerKey),
		CategoryWise: buildCapacityBreakdown(bookings, start, end, year, categoryKey),
	}
	confirmed := bookingsWithStatus(bookings, bookingConfirmed)
	projection := bookingsWithStatus(bookings, bookingProjection)
	scope.BuyerWiseConfirmed = buildCapacityBreakdown(confirmed, start, end, year, buyerKey)
	scope.BuyerWiseProjection = buildCapacityBreakdown(projection, start, end, year, buyerKey)
	scope.CategoryWiseConfirmed = buildCapacityBreakdown(confirmed, start, end, year, categoryKey)
	scope.CategoryWiseProjection = buildCapacityBreakdown(projection, start, end, year, categoryKey)
	for m := start; m <= end; m++ {
		scope.Months = append(scope.Months, buildCapacityMonth(cells, m))
		scope.Kpis.Months = append(scope.Kpis.Months, buildCapacityKpis(cells, []ym{m}))
		scope.Performance.Months = append(scope.Performance.Months, performance([]ym{m}))
	}
	for qt := 1; qt <= 4; qt++ {
		from := start + ym(3*(qt-1))
		quarter := ymRange(from, from+2)
		scope.Quarters = append(scope.Quarters, buildCapacityQuarter(cells, qt, from, from+2))
		scope.Kpis.Quarters = append(scope.Kpis.Quarters, buildCapacityKpis(cells, quarter))
		scope.Performance.Quarters = append(scope.Performance.Quarters, performance(quarter))
	}
	return scope
}

// loadCapacityGrid reads monthly_capacity for from..to (only factoryIDs',
// if any) and adds the bookings (loadBookingRows) into a capacityGrid.
// smvBookings are every factory's bookings (before a factory filter), for
// the fallback Avg SMV of factory-months with nothing booked.
func loadCapacityGrid(factoryIDs []uint, from, to ym, bookings, smvBookings []bookingRow) (*capacityGrid, error) {
	grid := &capacityGrid{byFactory: map[uint]cellMap{}, total: cellMap{}}

	var capRows []struct {
		FactoryID            uint
		Year                 int
		Month                int16
		WorkingDays          int
		LineEfficiencyPct    float64
		TotalMonthlyCapacity float64
	}
	capQ := config.DB.Model(&models.MonthlyCapacity{}).
		Select("factory_id, year, month, working_days, line_efficiency_pct, total_monthly_capacity").
		Where("year BETWEEN ? AND ?", from.year(), to.year())
	if len(factoryIDs) > 0 {
		capQ = capQ.Where("factory_id IN ?", factoryIDs)
	}
	if err := capQ.Scan(&capRows).Error; err != nil {
		return nil, err
	}
	for _, r := range capRows {
		m := toYM(r.Year, int(r.Month))
		if m < from || m > to {
			continue
		}
		cell := grid.cell(r.FactoryID, m)
		cell.CapacityMinutes += r.TotalMonthlyCapacity
		cell.WorkingDays = r.WorkingDays
		if r.LineEfficiencyPct != 0 {
			cell.LineEfficiency = append(cell.LineEfficiency, r.LineEfficiencyPct)
		}
	}

	for _, r := range bookings {
		if r.Period < from || r.Period > to {
			continue
		}
		cell := grid.cell(r.FactoryID, r.Period)
		if r.Status == bookingConfirmed {
			cell.Confirmed.add(r.totals())
		} else {
			cell.Projection.add(r.totals())
		}
	}

	// Fallback Avg SMV for factory-months with nothing booked: the factory's
	// fiscal-year Avg SMV, else all factories' for that fiscal year.
	type smvKey struct {
		factoryID uint
		fy        int
	}
	type smvSum struct{ minutes, qty float64 }
	factorySmv, allSmv := map[smvKey]smvSum{}, map[int]smvSum{}
	for _, r := range smvBookings {
		if r.Period < from || r.Period > to {
			continue
		}
		t := r.totals()
		k := smvKey{r.FactoryID, r.Period.fiscalYear()}
		fs, as := factorySmv[k], allSmv[k.fy]
		fs.minutes, fs.qty = fs.minutes+t.Minutes, fs.qty+t.Qty
		as.minutes, as.qty = as.minutes+t.Minutes, as.qty+t.Qty
		factorySmv[k], allSmv[k.fy] = fs, as
	}

	for factoryID, months := range grid.byFactory {
		for m, cell := range months {
			fs, as := factorySmv[smvKey{factoryID, m.fiscalYear()}], allSmv[m.fiscalYear()]
			fallback := models.AvgSmv(fs.minutes, fs.qty)
			if fallback == 0 {
				fallback = models.AvgSmv(as.minutes, as.qty)
			}
			// Capacity Qty = Available Min ÷ this factory-month's Avg SMV
			// (CapacitySummary!D10 `=D9/D5`, D5 = Σ booked min ÷ Σ booked qty),
			// or ÷ the fallback Avg SMV when the month has nothing booked.
			cell.CapacityQty = models.CapacityQtyWithFallback(cell.CapacityMinutes,
				cell.Confirmed.Minutes+cell.Projection.Minutes, cell.Confirmed.Qty+cell.Projection.Qty, fallback)
			t, ok := grid.total[m]
			if !ok {
				t = &capacityCell{}
				grid.total[m] = t
			}
			t.add(cell)
		}
	}
	return grid, nil
}

// buildCapacityKpis: the stat cards for the KPI period's months, with
// "vs last year" against the same months a year earlier.
func buildCapacityKpis(cells cellMap, months []ym) dto.CapacityBoardKpisDTO {
	cur, last := &capacityCell{}, &capacityCell{}
	for _, m := range months {
		cur.add(cells.at(m))
		last.add(cells.at(m - 12))
	}

	util := cur.utilization()
	eff := models.LineEfficiencyPct(cur.LineEfficiency)
	return dto.CapacityBoardKpisDTO{
		CapacityMinutes: cur.CapacityMinutes, // Total Available Capacity: Σ available min (CapacitySummary!D9)
		CapacityQty:     cur.CapacityQty,     // Σ per-factory capacity qty (CapacitySummary!D25)
		Confirmed:       cur.Confirmed.dto(), // Confirmed Booked
		Projection:      cur.Projection.dto(),
		OpenMinutes:     cur.openMinutes(), // Open Capacity (Texora Example!I48)
		OpenQty:         cur.openQty(),     // (Texora Example!E41)

		UtilizationPct:             util, // (Confirmed + Projection) ÷ Capacity (Texora Example!I50)
		UtilizationVsLastYearPp:    models.ChangePp(util, last.utilization()),
		LineEfficiencyPct:          eff,
		LineEfficiencyVsLastYearPp: models.ChangePp(eff, models.LineEfficiencyPct(last.LineEfficiency)),
	}
}

// buildCapacityMonth: one row of Capacity Summary (Monthly) / one bar
// group of the Monthly Projection & Open Capacity chart.
func buildCapacityMonth(cells cellMap, m ym) dto.CapacityBoardMonthDTO {
	cur := cells.at(m)
	last := cells.at(m - 12)
	openMin := cur.openMinutes()
	util := cur.utilization()
	lastUtil := last.utilization()
	// Capacity FOB / CM = Σ (confirmed + projection qty) × style price (Example!AL16).
	capFob := models.CapacityValue(cur.Confirmed.FobValue, cur.Projection.FobValue)
	capCm := models.CapacityValue(cur.Confirmed.CmValue, cur.Projection.CmValue)
	// Open FOB / CM = max(Capacity − (Confirmed + Projection), 0), like Open min/qty.
	openFob := models.OpenCapacity(capFob, cur.Confirmed.FobValue, cur.Projection.FobValue)
	openCm := models.OpenCapacity(capCm, cur.Confirmed.CmValue, cur.Projection.CmValue)
	lastCapFob := models.CapacityValue(last.Confirmed.FobValue, last.Projection.FobValue)
	lastCapCm := models.CapacityValue(last.Confirmed.CmValue, last.Projection.CmValue)

	return dto.CapacityBoardMonthDTO{
		YearMonthDTO:    m.dto(),
		WorkingDays:     cur.WorkingDays,
		CapacityMinutes: cur.CapacityMinutes,
		CapacityQty:     cur.CapacityQty,
		CapacityFob:     capFob,
		CapacityCm:      capCm,
		Confirmed:       cur.Confirmed.dto(),
		Projection:      cur.Projection.dto(),
		OpenMinutes:     openMin,
		OpenQty:         cur.openQty(),
		OpenFob:         openFob,
		OpenCm:          openCm,

		// Percentage column: each ÷ capacity (SummaryQty!P9 pattern).
		ConfirmedPct:   models.SharePct(cur.Confirmed.Minutes, cur.CapacityMinutes),
		ProjectionPct:  models.SharePct(cur.Projection.Minutes, cur.CapacityMinutes),
		OpenPct:        models.SharePct(openMin, cur.CapacityMinutes),
		UtilizationPct: util,

		// "vs last FY": utilization change in percentage points.
		LastYearUtilizationPct: lastUtil,
		VsLastYearPp:           models.ChangePp(util, lastUtil),

		// Percentage and "vs last FY" columns for the QTY / FOB / CM views:
		// each ÷ that unit's capacity, utilization vs the same month last FY.
		QtyShare: capacityShare(cur.CapacityQty, cur.Confirmed.Qty, cur.Projection.Qty, cur.openQty(),
			last.CapacityQty, last.Confirmed.Qty, last.Projection.Qty),
		FobShare: capacityShare(capFob, cur.Confirmed.FobValue, cur.Projection.FobValue, openFob,
			lastCapFob, last.Confirmed.FobValue, last.Projection.FobValue),
		CmShare: capacityShare(capCm, cur.Confirmed.CmValue, cur.Projection.CmValue, openCm,
			lastCapCm, last.Confirmed.CmValue, last.Projection.CmValue),
	}
}

// capacityShare: Confirmed / Projection / Open as a % of capacity in one
// unit — the same SharePct the minutes columns use (SummaryQty!P9 pattern)
// — and that unit's utilization, (Confirmed + Projection) ÷ Capacity × 100,
// against the same month last FY (lastCapacity/lastConfirmed/lastProjection),
// as a change in percentage points: the minutes "vs last FY" formula
// applied to QTY / FOB / CM.
func capacityShare(capacity, confirmed, projection, open, lastCapacity, lastConfirmed, lastProjection float64) dto.CapacityShareDTO {
	util := models.UtilizationPct(capacity, confirmed, projection)
	lastUtil := models.UtilizationPct(lastCapacity, lastConfirmed, lastProjection)
	return dto.CapacityShareDTO{
		ConfirmedPct:  models.SharePct(confirmed, capacity),
		ProjectionPct: models.SharePct(projection, capacity),
		OpenPct:       models.SharePct(open, capacity),

		UtilizationPct:         util,
		LastYearUtilizationPct: lastUtil,
		VsLastYearPp:           models.ChangePp(util, lastUtil),
	}
}

// buildCapacityQuarter: one Capacity Trend (Quarterly) donut — fiscal
// quarter from..to vs the same quarter last year.
func buildCapacityQuarter(cells cellMap, quarter int, from, to ym) dto.CapacityBoardQuarterDTO {
	cur := cells.sum(from, to)
	last := cells.sum(from-12, to-12)
	openMin := cur.openMinutes()
	util := cur.utilization()
	lastUtil := last.utilization()

	return dto.CapacityBoardQuarterDTO{
		Quarter: quarter,
		From:    from.dto(),
		To:      to.dto(),

		CapacityMinutes:   cur.CapacityMinutes, // "… K Available"
		ConfirmedMinutes:  cur.Confirmed.Minutes,
		ProjectionMinutes: cur.Projection.Minutes,
		OpenMinutes:       openMin,

		// Donut segments: each ÷ capacity.
		ConfirmedPct:   models.SharePct(cur.Confirmed.Minutes, cur.CapacityMinutes),
		ProjectionPct:  models.SharePct(cur.Projection.Minutes, cur.CapacityMinutes),
		OpenPct:        models.SharePct(openMin, cur.CapacityMinutes),
		UtilizationPct: util,

		// Footer: "booked | capacity" last year and the change in pp.
		LastYearCapacityMinutes: last.CapacityMinutes,
		LastYearBookedMinutes:   last.Confirmed.Minutes + last.Projection.Minutes,
		LastYearUtilizationPct:  lastUtil,
		VsLastYearPp:            models.ChangePp(util, lastUtil),

		// The same in pieces, for the QTY toggle.
		CapacityQty:         cur.CapacityQty,
		ConfirmedQty:        cur.Confirmed.Qty,
		ProjectionQty:       cur.Projection.Qty,
		OpenQty:             cur.openQty(),
		LastYearCapacityQty: last.CapacityQty,
		LastYearBookedQty:   last.Confirmed.Qty + last.Projection.Qty,
		QtyShare: capacityShare(cur.CapacityQty, cur.Confirmed.Qty, cur.Projection.Qty, cur.openQty(),
			last.CapacityQty, last.Confirmed.Qty, last.Projection.Qty),
	}
}

// buildCapacityHeatmap: one row per factory that has capacity or bookings
// in the next heatmapMonths months (or just the filtered factories, each
// even with nothing in the window), sorted by name.
func buildCapacityHeatmap(grid *capacityGrid, factoryIDs []uint, from ym) (dto.CapacityBoardHeatmapDTO, error) {
	out := dto.CapacityBoardHeatmapDTO{
		Months: make([]dto.YearMonthDTO, 0, heatmapMonths),
		Rows:   []dto.CapacityBoardHeatmapRowDTO{},
	}
	to := from + heatmapMonths - 1
	for m := from; m <= to; m++ {
		out.Months = append(out.Months, m.dto())
	}

	ids := make([]uint, 0, len(grid.byFactory))
	if len(factoryIDs) > 0 {
		ids = append(ids, factoryIDs...)
	} else {
		for id, months := range grid.byFactory {
			for m := range months {
				if m >= from && m <= to {
					ids = append(ids, id)
					break
				}
			}
		}
	}
	if len(ids) == 0 {
		return out, nil
	}

	var factories []models.Factory
	if err := config.DB.Select("id, full_name, short_name").Where("id IN ?", ids).Find(&factories).Error; err != nil {
		return out, err
	}
	for _, f := range factories {
		name := f.ShortName
		if name == "" {
			name = f.FullName
		}
		row := dto.CapacityBoardHeatmapRowDTO{
			FactoryID:      f.ID,
			FactoryName:    name,
			UtilizationPct: make([]float64, 0, heatmapMonths),
		}
		for m := from; m <= to; m++ {
			util := 0.0
			if cell, ok := grid.byFactory[f.ID][m]; ok {
				util = cell.utilization()
			}
			row.UtilizationPct = append(row.UtilizationPct, util)
		}
		out.Rows = append(out.Rows, row)
	}
	sort.Slice(out.Rows, func(i, j int) bool { return out.Rows[i].FactoryName < out.Rows[j].FactoryName })
	return out, nil
}

// capacityPerformanceMetrics fixes the Performance Overview card order and labels.
var capacityPerformanceMetrics = []struct{ key, label string }{
	{"utilization", "Utilization %"},
	{"workingHours", "Working Hour"},
	{"epm", "EPM"},
	{"smv", "SMV"},
	{"machineEarning", "Machine Earning"},
	{"sales", "Sales"},
	{"cogs", "COGS"},
	{"expense", "Expense"},
	{"others", "Others"},
	{"pnl", "P&L"},
}

// buildCapacityPerformance: Performance Overview from the monthly
// performance entries (of factoryIDs, if any) for the board's KPI period
// months (whole fiscal year by default, or the selected quarters/months),
// vs the same months last year. Metric formulas: models.PerformanceMetrics.
func buildCapacityPerformance(factoryIDs []uint, months []ym) (dto.CapacityBoardPerformanceDTO, error) {
	var rows []models.MonthlyPerformance
	q := config.DB.Where("year BETWEEN ? AND ?", (months[0] - 12).year(), months[len(months)-1].year())
	if len(factoryIDs) > 0 {
		q = q.Where("factory_id IN ?", factoryIDs)
	}
	if err := q.Find(&rows).Error; err != nil {
		return dto.CapacityBoardPerformanceDTO{}, err
	}
	return capacityPerformanceDTO(rows, months), nil
}

// capacityPerformanceDTO: Performance Overview for the period months
// (sorted, non-empty) from already-loaded performance rows.
func capacityPerformanceDTO(rows []models.MonthlyPerformance, months []ym) dto.CapacityBoardPerformanceDTO {
	return dto.CapacityBoardPerformanceDTO{
		PeriodFrom: months[0].dto(), PeriodTo: months[len(months)-1].dto(),
		Metrics: capacityPerformanceMetricsFor(rows, months),
	}
}

// capacityPerformanceMetricsFor: the Performance Overview cards from
// already-loaded monthly performance rows — the rows in the period months
// against those in the same months a year earlier. Rows outside both are
// ignored, so the caller can pass a wider set (e.g. a whole year for any
// period).
func capacityPerformanceMetricsFor(rows []models.MonthlyPerformance, months []ym) []dto.CapacityBoardMetricDTO {
	inCur := make(map[ym]bool, len(months))
	for _, m := range months {
		inCur[m] = true
	}
	var cur, last models.PerformanceYTD
	for _, r := range rows {
		m := toYM(r.Year, int(r.Month))
		var p *models.PerformanceYTD
		switch {
		case inCur[m]:
			p = &cur
		case inCur[m+12]:
			p = &last
		default:
			continue
		}
		p.UtilizationPct = append(p.UtilizationPct, r.UtilizationPct)
		p.WorkingHours = append(p.WorkingHours, r.WorkingHours)
		p.EpmUsd = append(p.EpmUsd, r.EpmUsd)
		p.Smv = append(p.Smv, r.Smv)
		p.MachineEarningUsd = append(p.MachineEarningUsd, r.MachineEarningUsd)
		p.SalesMusd += r.SalesMusd
		p.CogsMusd += r.CogsMusd
		p.ExpenseMusd += r.ExpenseMusd
		p.OthersMusd += r.OthersMusd
	}

	curVals := models.PerformanceMetrics(cur)
	lastVals := models.PerformanceMetrics(last)
	metrics := make([]dto.CapacityBoardMetricDTO, 0, len(capacityPerformanceMetrics))
	for _, m := range capacityPerformanceMetrics {
		metrics = append(metrics, dto.CapacityBoardMetricDTO{
			Key:           m.key,
			Label:         m.label,
			Value:         curVals[m.key],
			LastYearValue: lastVals[m.key],
			ChangePct:     models.ChangePct(curVals[m.key], lastVals[m.key]), // "vs last year" %
		})
	}
	return metrics
}

// uncategorizedLabel labels bookings saved without a product category.
const uncategorizedLabel = "Uncategorized"

// blockCapacityLabel is the Buyer Wise / Product Category row that Block
// Capacity entries (which have neither a buyer nor a product) fall under.
const blockCapacityLabel = "Block Capacity"

// breakdownRow accumulates one buyer/category row as internal booked
// totals (so the MC Earning average stays correct) before conversion.
type breakdownRow struct {
	id       uint
	label    string
	months   [12]booked
	quarters [4]booked
	total    booked
	period   booked // the board's period months only
}

func (r *breakdownRow) dto() dto.CapacityBoardBreakdownRowDTO {
	out := dto.CapacityBoardBreakdownRowDTO{
		ID: r.id, Label: r.label, Months: make([]dto.CapacityBookedDTO, 12), Total: r.total.dto(),
		QuarterTotals: make([]dto.CapacityBookedDTO, 4), PeriodTotal: r.period.dto(),
	}
	for i, b := range r.months {
		out.Months[i] = b.dto()
	}
	for i, b := range r.quarters {
		out.QuarterTotals[i] = b.dto()
	}
	return out
}

// buildCapacityBreakdown: Buyer Wise / Product Category wise Status — the
// fiscal year's bookings (confirmed + projection) grouped by key (buyer or
// product category) into 12-month rows, sorted by total qty descending.
// Each cell is QTY / FOB / CM (sums) and MC Earning (average); Excel:
// SummaryQty / SummaryFOB / SummaryCM pivots. Each row's PeriodTotal
// covers only the period months.
func buildCapacityBreakdown(bookings []bookingRow, start, end ym, period []ym, key func(bookingRow) (groupKey, label string, id uint)) dto.CapacityBoardBreakdownDTO {
	inPeriod := make(map[ym]bool, len(period))
	for _, m := range period {
		inPeriod[m] = true
	}
	grand := &breakdownRow{label: "Grand Total"}
	byKey := map[string]*breakdownRow{}
	order := []string{}
	for _, r := range bookings {
		if r.Period < start || r.Period > end {
			continue
		}
		groupKey, label, id := key(r)
		row, ok := byKey[groupKey]
		if !ok {
			row = &breakdownRow{id: id, label: label}
			if row.label == "" {
				row.label = uncategorizedLabel
			}
			byKey[groupKey] = row
			order = append(order, groupKey)
		}
		i := int(r.Period - start)
		b := r.totals()
		row.months[i].add(b)
		row.quarters[i/3].add(b)
		row.total.add(b)
		grand.months[i].add(b)
		grand.quarters[i/3].add(b)
		grand.total.add(b)
		if inPeriod[r.Period] {
			row.period.add(b)
			grand.period.add(b)
		}
	}

	out := dto.CapacityBoardBreakdownDTO{
		Rows:       make([]dto.CapacityBoardBreakdownRowDTO, 0, len(order)),
		GrandTotal: grand.dto(),
	}
	for _, k := range order {
		out.Rows = append(out.Rows, byKey[k].dto())
	}
	sort.SliceStable(out.Rows, func(i, j int) bool {
		if out.Rows[i].Total.Qty != out.Rows[j].Total.Qty {
			return out.Rows[i].Total.Qty > out.Rows[j].Total.Qty
		}
		return out.Rows[i].Label < out.Rows[j].Label
	})
	return out
}

// ── Bookings: PO Order Book (confirmed) + Order Projection (projection) ──

type bookingStatus int

const (
	bookingConfirmed bookingStatus = iota
	bookingProjection
)

// bookingRow is one order line that consumes capacity, normalised from
// either source. Period is its PCD month (production month = PCD month).
type bookingRow struct {
	Status    bookingStatus
	FactoryID uint
	Period    ym
	BuyerID   uint
	BuyerName string
	Category  string
	Qty       float64
	Smv       float64
	Fob       float64 // per piece
	Cm        float64 // per piece
	McEarning float64 // as entered; 0 = not entered
}

// bookingsWithStatus: the rows of one status — the Buyer Wise / Product
// Category tables' Confirmed / Projection toggle. Block Capacity rows are
// bookingProjection, so they fall under Projection.
func bookingsWithStatus(rows []bookingRow, s bookingStatus) []bookingRow {
	out := make([]bookingRow, 0, len(rows))
	for _, r := range rows {
		if r.Status == s {
			out = append(out, r)
		}
	}
	return out
}

// totals turns one order line into booked figures — formulas and Excel
// sources in models/capacity_formulas.go.
func (r bookingRow) totals() booked {
	qty := int(r.Qty)
	b := booked{
		Qty:      r.Qty,
		Minutes:  models.BookingMinutes(qty, r.Smv),  // qty × SMV (TTLorder!AE)
		FobValue: models.BookingFobValue(qty, r.Fob), // qty × FOB (TTLorder!AD)
		CmValue:  models.BookingCmValue(qty, r.Cm),   // qty × CM  (TTLorder!AC)
	}
	if r.McEarning > 0 {
		b.McEarningSum, b.McEarningCount = r.McEarning, 1
	}
	return b
}

type bookingSet struct {
	rows []bookingRow
	// unmatched counts in-range order lines whose factory text matches no
	// factory — they can't be placed against any capacity, so the board
	// leaves them out and reports how many.
	unmatched int
}

// loadBookingRows reads every order line with a PCD in from..to:
//
//   - Confirmed: each non-deleted PO on the PO Order Book, dated by its
//     pcd, qty = Σ matrix qty, SMV/FOB/CM/buyer/factory/department from its
//     (non-deleted) Order Book row.
//   - Projection: Order Projections of type "projection" that are still in
//     play — not dropped, not cancelled, and not already confirmed into an
//     order (which would count them twice) — dated by pcdDate; plus Block
//     Capacity entries (type "capacity", not cancelled), which reserve
//     qty × SMV at a factory and are counted as Projection minutes/qty —
//     but never FOB/CM (Block Capacity carries no price; its EPM is stored
//     but not turned into a CM here).
//
// Factories are matched case-insensitively on short or full name. With a
// factory filter, only that factory's lines are returned.
func loadBookingRows(factoryID *uint, from, to ym) (bookingSet, error) {
	var out bookingSet

	factoryByName, err := factoryNameIndex()
	if err != nil {
		return out, err
	}
	// PCD dates are ISO YYYY-MM-DD strings, so a string range selects the months.
	fromDate := fmt.Sprintf("%04d-%02d-01", from.year(), from.month())
	toDate := fmt.Sprintf("%04d-%02d-31", to.year(), to.month())

	place := func(r bookingRow, factory, pcd string) {
		d, err := time.Parse(time.DateOnly, pcd)
		if err != nil {
			return
		}
		r.Period = toYM(d.Year(), int(d.Month()))
		if r.Period < from || r.Period > to {
			return
		}
		id, ok := factoryByName[normalizeName(factory)]
		if !ok {
			out.unmatched++
			return
		}
		if factoryID != nil && id != *factoryID {
			return
		}
		r.FactoryID = id
		out.rows = append(out.rows, r)
	}

	var pos []struct {
		Pcd       string
		Matrix    []byte
		Factory   string
		BuyerID   uint
		BuyerName string
		Category  string
		Smv       float64
		Fob       float64
		Cm        float64
	}
	if err := config.DB.Table("po_orderbook AS po").
		Select("po.pcd, po.matrix, ob.factory, ob.buyer_id, ob.buyer_name, ob.department AS category, ob.smv, ob.fob, ob.cm").
		Joins("JOIN orderbook AS ob ON ob.id = po.order_book_id AND ob.deleted_at IS NULL").
		Where("po.deleted_at IS NULL AND po.pcd BETWEEN ? AND ?", fromDate, toDate).
		// Confirmed bookings: only POs whose qty counts (models.PoCountsSQL)
		// — not Rejected, Superseded or Cancelled ones, and not a PO added
		// after the cost sheet's approval until Audit approves it.
		Where(models.PoCountsSQL("po")).
		Scan(&pos).Error; err != nil {
		return out, err
	}
	for _, p := range pos {
		// Qty = Σ the PO's colour × size quantities.
		var matrix []models.PoOrderBookMatrixEntry
		if len(p.Matrix) > 0 {
			if err := json.Unmarshal(p.Matrix, &matrix); err != nil {
				return out, fmt.Errorf("po_orderbook matrix: %w", err)
			}
		}
		qty := 0
		for _, e := range matrix {
			qty += e.Qty
		}
		place(bookingRow{
			Status: bookingConfirmed, BuyerID: p.BuyerID, BuyerName: p.BuyerName, Category: p.Category,
			Qty: float64(qty), Smv: p.Smv, Fob: p.Fob, Cm: p.Cm,
		}, p.Factory, p.Pcd)
	}

	var projections []models.OrderProjection
	if err := config.DB.
		Where("(type = ? AND order_status <> ? AND is_cancelled = ? AND COALESCE(action_status, '') <> ?) OR (type = ? AND is_cancelled = ?)",
			models.OrderProjectionTypeProjection, models.OrderProjectionStatusDropped, false, "27_order_projection_confirm",
			models.OrderCapacityType, false).
		Where("pcd_date BETWEEN ? AND ?", fromDate, toDate).
		Find(&projections).Error; err != nil {
		return out, err
	}
	for _, p := range projections {
		if p.Type == models.OrderCapacityType {
			// Block Capacity: qty × SMV reserved at the factory, no buyer or
			// product, and no FOB/CM — its EPM is stored for reference but
			// deliberately not converted into a CM here, so it never counts
			// toward the board's FOB/CM figures.
			place(bookingRow{
				Status: bookingProjection, BuyerName: blockCapacityLabel, Category: blockCapacityLabel,
				Qty: float64(p.OrderQty), Smv: p.Smv,
			}, p.Factory, p.PcdDate)
			continue
		}
		place(bookingRow{
			Status: bookingProjection, BuyerID: p.BuyerID, BuyerName: p.BuyerName, Category: p.Product,
			Qty: float64(p.OrderQty), Smv: p.Smv, Fob: p.Fob, Cm: p.Cm, McEarning: p.MachineEarning,
		}, p.Factory, p.PcdDate)
	}
	return out, nil
}

// factoryNameIndex maps each factory's normalised short and full name to
// its id, for matching the free-text factory on orders and projections.
func factoryNameIndex() (map[string]uint, error) {
	var factories []models.Factory
	if err := config.DB.Select("id, full_name, short_name").Find(&factories).Error; err != nil {
		return nil, err
	}
	index := make(map[string]uint, len(factories)*2)
	for _, f := range factories {
		for _, name := range []string{f.ShortName, f.FullName} {
			if key := normalizeName(name); key != "" {
				if _, taken := index[key]; !taken {
					index[key] = f.ID
				}
			}
		}
	}
	return index, nil
}

func normalizeName(s string) string { return strings.ToLower(strings.TrimSpace(s)) }
