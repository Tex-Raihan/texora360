package models

// capacity_formulas.go is the single place every Capacity Board number is
// calculated — the monthly capacity total (MonthlyCapacity.BeforeSave), the
// per-order-line booked values (Order Book POs + Order Projections) and the
// board-level figures (controllers/capacity_board_controller.go). Nothing
// else in the codebase does capacity math, so a wrong number on the board
// traces back to exactly one function here.
//
// Each function's comment states:
//   - the formula in plain math,
//   - its units,
//   - which board section(s) it feeds,
//   - its source in "Capacity Calculation.xlsx" (sheet!cell), or the
//     product decision it comes from.
//
// NOTE: changing MonthlyCapacityMinutes/AvailableMinutes only affects
// monthly_capacity rows saved afterwards — existing rows keep their stored
// total until re-saved or recomputed by a backfill migration (see
// migrations/0027_recompute_monthly_capacity_total.up.sql for the pattern).
// The per-order-line values are calculated on every board request.

// FiscalYearStartMonth is the calendar month (1-12) the board year and Q1
// start in: 4 = April, so Q1 Apr–Jun, Q2 Jul–Sep, Q3 Oct–Dec, Q4 Jan–Mar,
// and "year=2026" on the board means Apr-2026 … Mar-2027. The months
// table, quarters, KPI period and Performance Overview all follow it.
// Source: product decision (user, Capacity Board quarters).
const FiscalYearStartMonth = 4

// ── Monthly capacity (stored on monthly_capacity) ───────────────────────

// MonthlyCapacityMinutes — raw sewing capacity of a factory for one month.
//
//	Capacity Min = Manpower per line × Sewing lines × Working hours/day × 60 × Working days
//
// Units: minutes.
// Feeds: AvailableMinutes (below).
// Source: Capacity Calculation.xlsx › CapacitySummary!D8 `=(51*30)*D7*60*D4`,
// Texora Example for Capacity!E31.
func MonthlyCapacityMinutes(manpowerPerLine, sewingLines int, hoursPerDay float64, workingDays int) float64 {
	return float64(manpowerPerLine) * float64(sewingLines) * hoursPerDay * 60 * float64(workingDays)
}

// AvailableMinutes — capacity actually plannable after line efficiency;
// this is what monthly_capacity.total_monthly_capacity stores and what the
// board calls "capacity".
//
//	Available Min = Capacity Min × Line efficiency % ÷ 100
//
// Units: minutes (lineEffPct is 0-100).
// Feeds: every "Capacity (Min)" figure — Total Available Capacity card,
// Monthly table/chart, quarter donuts, heatmap.
// Source: Capacity Calculation.xlsx › CapacitySummary!D9 `=D8*D6` ("Planned Min"),
// Texora Example for Capacity!E35.
func AvailableMinutes(capacityMin, lineEffPct float64) float64 {
	return capacityMin * lineEffPct / 100
}

// ── Per order line (a PO on the Order Book, or an Order Projection) ─────

// BookingMinutes — sewing minutes a booking consumes.
//
//	Booked Min = Order qty × SMV
//
// Units: minutes.
// Feeds: Confirmed/Projection Booked (Min), utilization, open capacity.
// Source: Capacity Calculation.xlsx › TTLorder!AE `=K*O`,
// Texora Example for Capacity!G6 `=E6*F6`.
func BookingMinutes(qty int, smv float64) float64 {
	return float64(qty) * smv
}

// BookingFobValue — total FOB value of a booking (FOB is per piece).
//
//	FOB Value = Order qty × FOB
//
// Units: $.
// Feeds: FOB toggle on the Monthly / Buyer / Product Category tables.
// Source: Capacity Calculation.xlsx › TTLorder!AD `=V*K`,
// Texora Example for Capacity!AA6 `=Y6*Z6`; SummaryFOB.
func BookingFobValue(qty int, fob float64) float64 {
	return float64(qty) * fob
}

// BookingCmValue — total CM value of a booking (CM is per piece).
//
//	CM Value = Order qty × CM
//
// Units: $.
// Feeds: CM toggle on the Monthly / Buyer / Product Category tables.
// Source: Capacity Calculation.xlsx › TTLorder!AC `=S*K`; SummaryCM.
func BookingCmValue(qty int, cm float64) float64 {
	return float64(qty) * cm
}

// CapacityValue — a month's order value at FOB or CM: every order line
// booked in it, confirmed and projection, at its own style's price.
//
//	Capacity FOB = Σ (Order Book qty + Projection qty) × style FOB
//	             = Confirmed FOB value + Projection FOB value
//	Capacity CM  = Σ (Order Book qty + Projection qty) × style CM
//
// Units: $.
// Feeds: Capacity column of the Capacity Summary table's FOB / CM view.
// Source: Capacity Calculation.xlsx › Texora Example for Capacity!AL16
// `=SUM(AL6:AL15)`, AL = AH + AA (projection FOB + confirmed FOB per style).
func CapacityValue(confirmedValue, projectionValue float64) float64 {
	return confirmedValue + projectionValue
}

// AverageMachineEarning — machine earning is typed in per booking (not
// calculated); wherever bookings are combined it is their simple average.
//
//	MC Earning = Σ machine earning ÷ number of bookings   (0 if none)
//
// Units: $ (as entered).
// Feeds: MC Earning toggle on the Buyer / Product Category tables.
// Source: Capacity Calculation.xlsx › TTLorder!R (manual input column);
// averaging is a product decision (user).
func AverageMachineEarning(sum float64, count int) float64 {
	if count == 0 {
		return 0
	}
	return sum / float64(count)
}

// ── Board-level figures ─────────────────────────────────────────────────

// OpenCapacity — capacity still unbooked.
//
//	Open = max(Capacity − Confirmed − Projection, 0)
//
// Units: minutes, or pieces for the QTY toggle.
// Feeds: "Open Capacity" card, Monthly table "Open", chart open bar,
// quarter donuts.
// Source: Capacity Calculation.xlsx › Texora Example for Capacity!I48
// `=I45-I46-I47` and E41 `=E38-(E39+E40)`; clamped at 0 per product
// decision (Excel shows overbooking as negative).
func OpenCapacity(capacity, confirmed, projection float64) float64 {
	open := capacity - confirmed - projection
	if open < 0 {
		return 0
	}
	return open
}

// UtilizationPct — share of capacity already booked.
//
//	Utilization % = (Confirmed + Projection) ÷ Capacity × 100   (0 if no capacity)
//
// Units: % (0-100), in minutes — or in QTY / FOB / CM for the monthly
// table's unit views (capacity and bookings both in that unit).
// Feeds: Utilization card, quarter donuts, heatmap, monthly "vs last FY"
// (minutes and each of QTY / FOB / CM).
// Source: Capacity Calculation.xlsx › Texora Example for Capacity!I50
// `=(I46+I47)/I45`.
func UtilizationPct(capacity, confirmed, projection float64) float64 {
	return SharePct(confirmed+projection, capacity)
}

// CapacityQty — one factory-month's capacity converted into pieces, using
// the average SMV of everything booked there (confirmed + projection).
//
//	Avg SMV      = Σ Booked Min ÷ Σ Booked Qty
//	Capacity Qty = Available Min ÷ Avg SMV       (0 if nothing booked)
//
// Units: pieces.
// Feeds: QTY toggle — capacity and open qty on cards, Monthly table.
// Must be applied PER FACTORY, then summed across factories (see the
// board controller) — CapacitySummary!D25 `=D10+D19`.
// Source: Capacity Calculation.xlsx › CapacitySummary!D5 (Avg SMV), D10
// `=D9/D5`; Texora Example for Capacity!R19 `=R16/Q16`, E38 `=E35/R19`.
func CapacityQty(availableMinutes, bookedMinutes, bookedQty float64) float64 {
	if bookedMinutes <= 0 || bookedQty <= 0 {
		return 0
	}
	avgSmv := bookedMinutes / bookedQty
	return availableMinutes / avgSmv
}

// CapacityQtyWithFallback — CapacityQty for a factory-month, falling back to
// another Avg SMV (the factory's fiscal-year average) when the month itself
// has nothing booked, so open capacity still shows in pieces.
//
//	Capacity Qty = Available Min ÷ month Avg SMV       (month has bookings)
//	             = Available Min ÷ fallback Avg SMV    (otherwise; 0 if none)
//
// Units: pieces.
// Feeds: same as CapacityQty.
func CapacityQtyWithFallback(availableMinutes, bookedMinutes, bookedQty, fallbackAvgSmv float64) float64 {
	if bookedMinutes > 0 && bookedQty > 0 {
		return CapacityQty(availableMinutes, bookedMinutes, bookedQty)
	}
	if fallbackAvgSmv <= 0 {
		return 0
	}
	return availableMinutes / fallbackAvgSmv
}

// AvgSmv — average SMV of a set of bookings.
//
//	Avg SMV = Σ Booked Min ÷ Σ Booked Qty   (0 if nothing booked)
//
// Source: Capacity Calculation.xlsx › CapacitySummary!D5.
func AvgSmv(bookedMinutes, bookedQty float64) float64 {
	if bookedMinutes <= 0 || bookedQty <= 0 {
		return 0
	}
	return bookedMinutes / bookedQty
}

// LineEfficiencyPct — the Line Efficiency card for a period.
//
//	Line Efficiency % = average of the non-zero monthly line_efficiency_pct values
//
// Units: % (0-100).
// Feeds: Line Efficiency card (+ vs last year).
// Source: not in Capacity Calculation.xlsx.
// TODO(capacity-formula): confirm — a capacity-weighted average may be intended.
func LineEfficiencyPct(values []float64) float64 {
	return averageNonZero(values)
}

// SharePct — part as a percentage of whole.
//
//	Share % = Part ÷ Whole × 100   (0 if Whole is 0)
//
// Units: % (0-100).
// Feeds: Confirmed % / Projection % / Open % columns, utilization.
// Source: Capacity Calculation.xlsx › SummaryQty!P9 `=P6/P3` (Open %).
func SharePct(part, whole float64) float64 {
	if whole == 0 {
		return 0
	}
	return part / whole * 100
}

// ChangePct — relative change against last year.
//
//	Change % = (Current − Previous) ÷ Previous × 100   (0 if no previous)
//
// Units: %.
// Feeds: Performance Overview "vs last year".
func ChangePct(current, previous float64) float64 {
	if previous == 0 {
		return 0
	}
	return (current - previous) / previous * 100
}

// ChangePp — absolute change between two percentages.
//
//	Change pp = Current % − Previous %
//
// Units: percentage points.
// Feeds: Utilization / Line Efficiency cards "vs last year", quarter donuts
// and monthly table "vs last FY".
func ChangePp(currentPct, previousPct float64) float64 {
	return currentPct - previousPct
}

// ── Performance Overview (from monthly_performance) ─────────────────────

// PerformanceYTD is one period's monthly_performance values, collected for
// PerformanceMetrics. (The period is the board's KPI period — the whole
// fiscal year by default, or the selected quarter/month.)
type PerformanceYTD struct {
	UtilizationPct    []float64
	WorkingHours      []float64
	EpmUsd            []float64
	Smv               []float64
	MachineEarningUsd []float64
	SalesMusd         float64
	CogsMusd          float64
	ExpenseMusd       float64
	OthersMusd        float64
}

// PerformanceMetrics — the Performance Overview cards for one period.
//
//	Utilization / Working Hour / EPM / SMV / Machine Earning
//	                  = average of the non-zero months entered
//	Sales / COGS / Expense / Others = Σ months
//	P&L              = Sales − COGS − Expense − Others
//
// Units: as entered on the Performance Overview grid (%, hours, $, $M).
// Feeds: Performance Overview cards.
// Source: values come from the monthly performance entries (product
// decision); P&L is the same definition the Performance Overview grid
// already uses on the frontend.
func PerformanceMetrics(p PerformanceYTD) map[string]float64 {
	return map[string]float64{
		"utilization":    averageNonZero(p.UtilizationPct),
		"workingHours":   averageNonZero(p.WorkingHours),
		"epm":            averageNonZero(p.EpmUsd),
		"smv":            averageNonZero(p.Smv),
		"machineEarning": averageNonZero(p.MachineEarningUsd),
		"sales":          p.SalesMusd,
		"cogs":           p.CogsMusd,
		"expense":        p.ExpenseMusd,
		"others":         p.OthersMusd,
		"pnl":            p.SalesMusd - p.CogsMusd - p.ExpenseMusd - p.OthersMusd,
	}
}

func averageNonZero(values []float64) float64 {
	var sum float64
	var n int
	for _, v := range values {
		if v != 0 {
			sum += v
			n++
		}
	}
	if n == 0 {
		return 0
	}
	return sum / float64(n)
}
