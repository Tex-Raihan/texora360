import 'package:flutter/material.dart';

import '../../../model/capacity_board/capacity_board_model.dart';
import '../../../models/capacity_heatmap_model.dart';
import '../../../models/capacity_summary_model.dart';
import '../../../models/chart_data_model.dart';
import '../../../models/monthly_status_model.dart';
import '../../../models/performance_overview_model.dart';
import '../../../models/quarter_capacity_model.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/daily_loading_chart_widgets.dart';

/// Turns the GET /capacity-board response into the display models the
/// Capacity Board widgets take. Formatting only — every figure is used
/// exactly as the backend calculated it (backend2/models/capacity_formulas.go).

/// Minutes vs pieces — the page-level MIN / QTY toggle.
enum CapacityUnit { minutes, qty }

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String monthName(int month) =>
    month >= 1 && month <= 12 ? _monthNames[month - 1] : '';

String _yy(int year) => (year % 100).toString().padLeft(2, '0');

/// "2026" → "FY 2026-27" (the board year starts in April).
String fiscalYearLabel(int year) => 'FY $year-${_yy(year + 1)}';

/// "2025" → "FY 25" (short form, for column headers like "vs last FY 25").
String fiscalYearShort(int year) => 'FY ${_yy(year)}';

// ── Number formatting ──────────────────────────────────────────────────

/// 1320000 → "1,320,000" (rounded to a whole number).
String formatInt(double v) {
  final negative = v < 0;
  final digits = v.abs().round().toString();
  final out = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return '${negative ? '-' : ''}$out';
}

/// Up to [decimals] places, trailing zeros dropped: 26.923 → "26.92",
/// 5.0 → "5".
String formatDecimal(double v, {int decimals = 2}) {
  var s = v.toStringAsFixed(decimals);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  return s == '-0' ? '0' : s;
}

/// 26.923 → "26.92%".
String formatPct(double v) => '${formatDecimal(v)}%';

/// Rounded to a whole number, for the Capacity Summary's C, P, O | Total
/// column: 23.08 → "23%", 14.55 → "15%".
String formatPctRounded(double v) => '${formatDecimal(v, decimals: 0)}%';

/// Percentage-point change: 17.12 → "+17.12 pp", -3.08 → "-3.08 pp".
String formatPp(double v) {
  final sign = v > 0 ? '+' : '';
  return '$sign${formatDecimal(v)} pp';
}

/// Relative change: 25 → "+25%".
String formatChangePct(double v) {
  final sign = v > 0 ? '+' : '';
  return '$sign${formatDecimal(v, decimals: 1)}%';
}

/// Stat-card size: 1320000 → "1.32 M", 698000 → "698 K", 950 → "950".
String formatCompact(double v) {
  final a = v.abs();
  if (a >= 1e9) return '${formatDecimal(v / 1e9)} B';
  if (a >= 1e6) return '${formatDecimal(v / 1e6)} M';
  if (a >= 1e3) return '${formatDecimal(v / 1e3)} K';
  return formatDecimal(v);
}

/// Always in thousands, for the quarter cards: 2501000 → "2501 K".
String formatThousands(double v) => '${formatDecimal(v / 1e3, decimals: 0)} K';

/// Direction of a change for arrows/colours: up, down, or none.
bool? trendOf(double change) {
  if (change > 0.005) return true;
  if (change < -0.005) return false;
  return null;
}

// ── Stat cards ─────────────────────────────────────────────────────────

class CapacityStatCard {
  final String label;
  final String value;
  final String? unit;
  final String? trend;
  final bool trendPositive;

  const CapacityStatCard({
    required this.label,
    required this.value,
    this.unit,
    this.trend,
    this.trendPositive = true,
  });
}

List<CapacityStatCard> statCards(CapacityBoardKpis k, CapacityUnit unit) {
  final isQty = unit == CapacityUnit.qty;
  final unitLabel = isQty ? 'Qty' : 'Minutes';
  return [
    CapacityStatCard(
      label: 'Total Available Capacity',
      value: formatCompact(isQty ? k.capacityQty : k.capacityMinutes),
      unit: unitLabel,
    ),
    CapacityStatCard(
      label: 'Confirmed Booked',
      value: formatCompact(isQty ? k.confirmed.qty : k.confirmed.minutes),
      unit: unitLabel,
    ),
    CapacityStatCard(
      label: 'Projection Booked',
      value: formatCompact(isQty ? k.projection.qty : k.projection.minutes),
      unit: unitLabel,
    ),
    CapacityStatCard(
      label: 'Open Capacity',
      value: formatCompact(isQty ? k.openQty : k.openMinutes),
      unit: unitLabel,
    ),
    CapacityStatCard(
      label: 'Utilization',
      value: formatPct(k.utilizationPct),
      trend: formatPp(k.utilizationVsLastYearPp),
      trendPositive: k.utilizationVsLastYearPp >= 0,
    ),
    CapacityStatCard(
      label: 'Line Efficiency',
      value: formatPct(k.lineEfficiencyPct),
      trend: formatPp(k.lineEfficiencyVsLastYearPp),
      trendPositive: k.lineEfficiencyVsLastYearPp >= 0,
    ),
  ];
}

// ── Selected period ────────────────────────────────────────────────────

/// True for calendar months inside the board's period — the chosen months,
/// the chosen quarters' months, or (none chosen) the whole fiscal year;
/// not necessarily contiguous. Every section keeps its months; ones outside
/// the period show "-" or 0.
bool Function(CapacityYearMonth) inPeriod(CapacityBoard board) {
  final f = board.filters;
  int key(CapacityYearMonth p) => p.year * 12 + p.month;
  if (f.periodMonths.isNotEmpty) {
    final months = {for (final p in f.periodMonths) key(p)};
    return (p) => months.contains(key(p));
  }
  // A board without periodMonths (CapacityBoardYear.boardFor): a range.
  final from = key(f.periodFrom);
  final to = key(f.periodTo);
  return (p) {
    final v = key(p);
    return v >= from && v <= to;
  };
}

/// Whether quarters or months narrow the period (vs the whole year).
bool _isNarrowed(CapacityBoard board) {
  final f = board.filters;
  return f.quarter != 0 ||
      f.month != 0 ||
      f.quarters.isNotEmpty ||
      f.months.isNotEmpty;
}

/// The quarters highlighted on the donuts: the chosen ones, unless months
/// were chosen (months win over quarters).
Set<int> _selectedQuarters(CapacityBoard board) {
  final f = board.filters;
  if (f.months.isNotEmpty || f.month != 0) return const {};
  return {...f.quarters, if (f.quarter != 0) f.quarter};
}

// ── Monthly Projection & Open Capacity chart ───────────────────────────

List<ChartData> chartData(CapacityBoard board, CapacityUnit unit) {
  final isQty = unit == CapacityUnit.qty;
  final isIn = inPeriod(board);
  return [
    for (final m in board.months)
      isIn(m.period)
          ? ChartData(
              month: monthName(m.period.month),
              confirmed: isQty ? m.confirmed.qty : m.confirmed.minutes,
              projection: isQty ? m.projection.qty : m.projection.minutes,
              openCapacity: isQty ? m.openQty : m.openMinutes,
              capacity: isQty ? m.capacityQty : m.capacityMinutes,
            )
          // Outside the period: an empty bar.
          : ChartData(
              month: monthName(m.period.month),
              confirmed: 0,
              projection: 0,
              openCapacity: 0,
              capacity: 0,
            ),
  ];
}

// ── Capacity Trend (Quarterly) ─────────────────────────────────────────

List<QuarterCapacityData> quarterData(
  CapacityBoard board, [
  CapacityUnit unit = CapacityUnit.minutes,
]) {
  final selected = _selectedQuarters(board);
  return [
    for (final q in board.quarters)
      _quarterDonut(
        q,
        unit,
        lastYear: board.filters.year - 1,
        isSelected: selected.contains(q.quarter),
      ),
  ];
}

QuarterCapacityData _quarterDonut(
  CapacityBoardQuarter q,
  CapacityUnit unit, {
  required int lastYear,
  required bool isSelected,
}) {
  final isQty = unit == CapacityUnit.qty;
  // Donut shares and "vs last FY" in the toggled unit.
  final share = isQty
      ? q.qtyShare
      : CapacityShare(
          confirmedPct: q.confirmedPct,
          projectionPct: q.projectionPct,
          openPct: q.openPct,
          utilizationPct: q.utilizationPct,
          lastYearUtilizationPct: q.lastYearUtilizationPct,
          vsLastYearPp: q.vsLastYearPp,
        );
  final (capacity, lastYearBooked, lastYearCapacity) = isQty
      ? (q.capacityQty, q.lastYearBookedQty, q.lastYearCapacityQty)
      : (q.capacityMinutes, q.lastYearBookedMinutes, q.lastYearCapacityMinutes);
  return QuarterCapacityData(
    quarter: 'Q${q.quarter}',
    monthsRange:
        '${monthName(q.from.month)}-${monthName(q.to.month)} ${q.to.year}',
    // OLD (design shows "2501 K Available", not "2.5 M Available"):
    // availableText: '${formatCompact(capacity)} Available',
    availableText: '${formatThousands(capacity)} Available',
    confirmedPercentage: share.confirmedPct / 100,
    projectionPercentage: share.projectionPct / 100,
    openPercentage: share.openPct / 100,
    utilizationPercentage: share.utilizationPct.round(),
    comparisonValue: formatPp(share.vsLastYearPp),
    comparisonPositive: trendOf(share.vsLastYearPp),
    // OLD (design shows "vs 2025"):
    // comparisonYear: 'vs FY $lastYear',
    comparisonYear: 'vs $lastYear',
    // OLD:
    // comparisonDetails:
    //     '${formatCompact(lastYearBooked)} | ${formatCompact(lastYearCapacity)}',
    comparisonDetails:
        '${formatThousands(lastYearBooked)} | ${formatThousands(lastYearCapacity)}',
    isSelected: isSelected,
  );
}

// ── Capacity Summary (Monthly) ─────────────────────────────────────────

/// Rows for the summary table's own unit toggle ('Minutes', 'QTY', 'FOB',
/// 'CM'). FOB/CM Capacity and Open come from the backend (Capacity = Σ
/// (confirmed + projection qty) × style price; Open = Capacity − booked).
/// The percentage column is each figure's share of capacity in that unit.
/// With a quarter/month filter, its months are highlighted and the other
/// months show "-".
List<CapacitySummaryData> summaryRows(CapacityBoard board, String unit) {
  final isIn = inPeriod(board);
  final narrowed = _isNarrowed(board);
  return [
    for (final m in board.months)
      isIn(m.period)
          ? _summaryRow(m, unit, isSelected: narrowed)
          : _blankSummaryRow(m),
  ];
}

/// A month outside the period: its label, "-" for every figure.
CapacitySummaryData _blankSummaryRow(CapacityBoardMonth m) {
  final noCapacity = m.capacityMinutes == 0 && m.workingDays == 0;
  return CapacitySummaryData(
    month:
        '${monthName(m.period.month)} ${_yy(m.period.year)} '
        '(${noCapacity ? '—' : m.workingDays} day)',
    capacity: '-',
    confirmed: '-',
    projection: '-',
    open: '-',
    confirmedPct: '-',
    projectionPct: '-',
    openPct: '-',
    totalPct: '-',
    vsLastYear: '-',
    vsLastYearPositive: null,
  );
}

CapacitySummaryData _summaryRow(
  CapacityBoardMonth m,
  String unit, {
  required bool isSelected,
}) {
  // Percentage and "vs last FY" columns: each ÷ capacity in the selected
  // unit, and that unit's utilization change vs last FY (backend-calculated).
  final share = switch (unit) {
    'QTY' => m.qtyShare,
    'FOB' => m.fobShare,
    'CM' => m.cmShare,
    _ => CapacityShare(
      confirmedPct: m.confirmedPct,
      projectionPct: m.projectionPct,
      openPct: m.openPct,
      utilizationPct: m.utilizationPct,
      lastYearUtilizationPct: m.lastYearUtilizationPct,
      vsLastYearPp: m.vsLastYearPp,
    ),
  };
  // No capacity entered for this month: show "—", not a misleading 0.
  final noCapacity = m.capacityMinutes == 0 && m.workingDays == 0;
  String cap(String v) => noCapacity ? '—' : v;
  final (capacity, confirmed, projection, open) = switch (unit) {
    // Capacity in pieces needs the month's booked SMV, so it's "—" until
    // something is booked.
    'QTY' => (
      m.capacityQty == 0 ? '—' : formatInt(m.capacityQty),
      formatInt(m.confirmed.qty),
      formatInt(m.projection.qty),
      m.capacityQty == 0 ? '—' : formatInt(m.openQty),
    ),
    // Capacity / Open FOB and CM, as calculated by the backend.
    'FOB' => (
      formatInt(m.capacityFob),
      formatInt(m.confirmed.fobValue),
      formatInt(m.projection.fobValue),
      formatInt(m.openFob),
    ),
    'CM' => (
      formatInt(m.capacityCm),
      formatInt(m.confirmed.cmValue),
      formatInt(m.projection.cmValue),
      formatInt(m.openCm),
    ),
    _ => (
      cap(formatInt(m.capacityMinutes)),
      formatInt(m.confirmed.minutes),
      formatInt(m.projection.minutes),
      cap(formatInt(m.openMinutes)),
    ),
  };
  return CapacitySummaryData(
    month:
        '${monthName(m.period.month)} ${_yy(m.period.year)} '
        '(${noCapacity ? '—' : m.workingDays} day)',
    capacity: capacity,
    confirmed: confirmed,
    projection: projection,
    open: open,
    confirmedPct: cap(formatPctRounded(share.confirmedPct)),
    projectionPct: cap(formatPctRounded(share.projectionPct)),
    openPct: cap(formatPctRounded(share.openPct)),
    totalPct: cap(
      formatPctRounded(
        share.confirmedPct + share.projectionPct + share.openPct,
      ),
    ),
    vsLastYear: formatPp(share.vsLastYearPp),
    vsLastYearPositive: trendOf(share.vsLastYearPp),
    isSelected: isSelected,
  );
}

// ── Capacity Summary (Next 6 Months) heatmap ───────────────────────────

List<String> heatmapMonths(CapacityBoard board) => [
  for (final m in board.heatmap.months) monthName(m.month),
];

/// Months outside the board's period (the chosen month / quarter / fiscal
/// year) get no value, so the heatmap shows "-" there.
List<CapacityHeatmapRow> heatmapRows(CapacityBoard board) {
  final labels = heatmapMonths(board);
  final isIn = inPeriod(board);
  return [
    for (final r in board.heatmap.rows)
      CapacityHeatmapRow(
        label: r.factoryName,
        monthlyValues: {
          for (int i = 0; i < labels.length && i < r.utilizationPct.length; i++)
            if (isIn(board.heatmap.months[i]))
              labels[i]: r.utilizationPct[i].round(),
        },
      ),
  ];
}

// ── Performance Overview ───────────────────────────────────────────────

/// Metrics where a rise is bad news (shown red when they go up).
const _costMetrics = {'cogs', 'expense', 'others'};

// OLD _metricValue (commented out): it showed no plus sign and wrote
// negative money as "$-0.075" instead of "-$0.075".
// String _metricValue(CapacityBoardMetric m) => switch (m.key) {
  // 'utilization' => formatPct(m.value),
  // 'workingHours' => '${formatDecimal(m.value)} Hr',
  // 'epm' => '\$${formatDecimal(m.value, decimals: 3)}',
  // 'machineEarning' => '\$${formatDecimal(m.value)}',
  // 'sales' ||
  // 'cogs' ||
  // 'expense' ||
  // 'others' ||
  // 'pnl' => '\$${formatDecimal(m.value)} M',
  // _ => formatDecimal(m.value),
// };

/// Sign for a figure: "-" when negative, "+" when positive (if [plus]).
String _sign(double v, {bool plus = true}) =>
    v < 0 ? '-' : (plus && v > 0 ? '+' : '');

/// Money with the sign BEFORE the dollar sign: -0.075 → "-$0.075",
/// 40.3 → "+$40.3 M".
String _money(
  double v, {
  int decimals = 2,
  String suffix = '',
  bool plus = true,
}) =>
    '${_sign(v, plus: plus)}\$${formatDecimal(v.abs(), decimals: decimals)}$suffix';

String _metricValue(CapacityBoardMetric m) => switch (m.key) {
  'utilization' => '${_sign(m.value)}${formatPct(m.value.abs())}',
  'workingHours' => '${formatDecimal(m.value)} Hr',
  'epm' => _money(m.value, decimals: 3),
  'machineEarning' => _money(m.value),
  'sales' || 'cogs' || 'expense' || 'others' => _money(m.value, suffix: ' M'),
  'pnl' => _money(m.value, suffix: ' M', plus: false),
  _ => '${_sign(m.value)}${formatDecimal(m.value.abs())}',
};

List<PerformanceMetricData> performanceMetrics(CapacityBoard board) {
  return [for (final m in board.performance.metrics) _performanceCard(m)];
}

PerformanceMetricData _performanceCard(CapacityBoardMetric m) {
  final hasLastYear = m.lastYearValue != 0;
  final direction = hasLastYear ? trendOf(m.changePct) : null;
  final good = direction == null
      ? null
      : (_costMetrics.contains(m.key) ? !direction : direction);

  // Gauge fill: utilization is already a 0-100 share; everything else is
  // shown against the larger of this year and last year.
  final double progress;
  if (m.key == 'utilization') {
    progress = (m.value / 100).clamp(0.0, 1.0);
  } else {
    final scale = [
      m.value.abs(),
      m.lastYearValue.abs(),
    ].reduce((a, b) => a > b ? a : b);
    progress = scale == 0 ? 0 : (m.value.abs() / scale).clamp(0.0, 1.0);
  }

  final isBad = good == false;
  return PerformanceMetricData(
    title: m.label,
    value: _metricValue(m),
    progress: progress,
    primaryColor: isBad ? const Color(0xFFDC2626) : AppColors.chartConfirmed,
    trackColor: isBad ? const Color(0xFFFFC9C4) : const Color(0xFFD6F5DC),
    // OLD (design: "10%" with an arrow, and "+vs Last year" when no last year):
    // comparisonText: hasLastYear ? formatChangePct(m.changePct) : 'No LY data',
    comparisonText: hasLastYear
        ? formatChangePct(m.changePct).replaceFirst('+', '')
        : '+vs Last year',
    comparisonPositive: good,
  );
}

// ── Buyer Wise / Product Category wise Status ──────────────────────────

/// The status tables' column headers, in fiscal order (Apr … Mar).
List<String> fiscalMonthLabels(CapacityBoard board) => [
  for (final m in board.months) monthName(m.period.month),
];

String _bookedValue(CapacityBooked b, String unit) => switch (unit) {
  'FOB' => formatInt(b.fobValue),
  'CM' => formatInt(b.cmValue),
  'MC Earning' => formatDecimal(b.mcEarning),
  _ => formatInt(b.qty),
};

/// A row's total for the board's period, as the backend calculated it:
/// its period total (any set of months), or — for a board without one
/// (CapacityBoardYear.boardFor) — the month's own cell, the quarter total,
/// or the year total.
CapacityBooked _periodTotal(
  CapacityBoard board,
  CapacityBoardBreakdownRow row,
) {
  final f = board.filters;
  if (f.periodMonths.isNotEmpty) return row.periodTotal;
  if (f.month != 0) {
    final isIn = inPeriod(board);
    for (int i = 0; i < board.months.length && i < row.months.length; i++) {
      if (isIn(board.months[i].period)) return row.months[i];
    }
    return const CapacityBooked();
  }
  if (f.quarter != 0) {
    return f.quarter <= row.quarterTotals.length
        ? row.quarterTotals[f.quarter - 1]
        : const CapacityBooked();
  }
  return row.total;
}

/// One buyer / category row: the period's months show their values, the
/// others "-"; Total is the period's total.
MonthlyStatusData _statusRow(
  CapacityBoard board,
  CapacityBoardBreakdownRow row,
  String unit, {
  bool isGrandTotal = false,
}) {
  final isIn = inPeriod(board);
  final values = [
    for (int i = 0; i < 12; i++)
      i < row.months.length &&
              i < board.months.length &&
              isIn(board.months[i].period) &&
              row.months[i].qty != 0
          ? _bookedValue(row.months[i], unit)
          : '-',
  ];
  return MonthlyStatusData.fromValues(
    label: row.label,
    values: values,
    total: _bookedValue(_periodTotal(board, row), unit),
    isGrandTotal: isGrandTotal,
  );
}

List<MonthlyStatusData> breakdownRows(
  CapacityBoard board,
  CapacityBoardBreakdown breakdown,
  String unit,
) => [for (final r in breakdown.rows) _statusRow(board, r, unit)];

MonthlyStatusData breakdownGrandTotal(
  CapacityBoard board,
  CapacityBoardBreakdown breakdown,
  String unit,
) => _statusRow(board, breakdown.grandTotal, unit, isGrandTotal: true);

// ── Daily loading (from the Line Planning Board) ───────────────────────

/// TODO: backend2's GET /capacity-board does not send daily loading yet.
/// Until it does, this returns the sample figures from the design so the
/// section can be seen. When the backend has the list, convert it here.
List<DailyLoadData> dailyLoadingData(CapacityBoard board) =>
    _sampleDailyLoading();

const _good = DailyLoadStatus.good;
const _warn = DailyLoadStatus.warning;
const _crit = DailyLoadStatus.critical;
const _off = DailyLoadStatus.off;

/// Day 1 … 30, as in the design image.
const List<(double, DailyLoadStatus)> _sampleDailyValues = [
  (12.0, _good), (12.0, _good), (90.0, _good), (53.0, _good), (57.0, _warn),
  (8.0, _off), (24.0, _crit), (74.0, _crit), (71.0, _crit), (51.0, _crit),
  (90.0, _good), (76.0, _good), (8.0, _off), (90.0, _crit), (92.0, _good),
  (49.0, _good), (6.0, _good), (24.0, _warn), (96.0, _good), (8.0, _off),
  (58.0, _good), (8.0, _good), (22.0, _good), (30.0, _good), (96.0, _good),
  (38.0, _good), (8.0, _off), (14.0, _good), (8.0, _good), (39.0, _good),
];

List<DailyLoadData> _sampleDailyLoading() => [
  for (int i = 0; i < _sampleDailyValues.length; i++)
    DailyLoadData(
      day: i + 1,
      percent: _sampleDailyValues[i].$1,
      status: _sampleDailyValues[i].$2,
    ),
];