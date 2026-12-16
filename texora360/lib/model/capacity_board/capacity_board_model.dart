/// Mirrors backend2/dto/capacity_board.go — the whole Capacity Board page
/// in one GET /capacity-board response. Every number here is calculated by
/// the backend (backend2/models/capacity_formulas.go); the frontend only
/// formats and displays it, it never recomputes anything.
library;

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
int _i(Object? v) => (v as num?)?.toInt() ?? 0;
Map<String, dynamic> _m(Object? v) =>
    v is Map<String, dynamic> ? v : const <String, dynamic>{};
List<Map<String, dynamic>> _list(Object? v) =>
    v is List ? v.whereType<Map<String, dynamic>>().toList() : const [];
List<int> _ints(Object? v) =>
    v is List ? v.whereType<num>().map((e) => e.toInt()).toList() : const [];

/// A calendar month — backend2's dto.YearMonthDTO.
class CapacityYearMonth {
  final int year;
  final int month; // 1-12

  const CapacityYearMonth({required this.year, required this.month});

  factory CapacityYearMonth.fromJson(Map<String, dynamic> json) =>
      CapacityYearMonth(year: _i(json['year']), month: _i(json['month']));
}

/// The filters the backend actually applied — dto.CapacityBoardFiltersDTO.
/// [year] is the fiscal year (April start). [periodMonths] are the months
/// the KPI cards / Performance Overview / breakdown period totals cover
/// (the chosen months, else the chosen quarters' months, else the whole
/// year); [periodFrom]/[periodTo] its first and last. [factoryId] /
/// [quarter] / [month] are the single-value forms (set only when exactly
/// one is chosen); the lists hold every chosen value.
class CapacityBoardFilters {
  final int? factoryId;
  final List<int> factoryIds;
  final List<int> buyerIds;
  final int year;
  final int quarter; // 0 = none
  final int month; // 0 = none
  final List<int> quarters;
  final List<int> months;
  final List<CapacityYearMonth> periodMonths;
  final CapacityYearMonth periodFrom;
  final CapacityYearMonth periodTo;

  const CapacityBoardFilters({
    this.factoryId,
    this.factoryIds = const [],
    this.buyerIds = const [],
    required this.year,
    this.quarter = 0,
    this.month = 0,
    this.quarters = const [],
    this.months = const [],
    this.periodMonths = const [],
    required this.periodFrom,
    required this.periodTo,
  });

  factory CapacityBoardFilters.fromJson(Map<String, dynamic> json) =>
      CapacityBoardFilters(
        factoryId: (json['factoryId'] as num?)?.toInt(),
        factoryIds: _ints(json['factoryIds']),
        buyerIds: _ints(json['buyerIds']),
        year: _i(json['year']),
        quarter: _i(json['quarter']),
        month: _i(json['month']),
        quarters: _ints(json['quarters']),
        months: _ints(json['months']),
        periodMonths: _list(
          json['periodMonths'],
        ).map(CapacityYearMonth.fromJson).toList(),
        periodFrom: CapacityYearMonth.fromJson(_m(json['periodFrom'])),
        periodTo: CapacityYearMonth.fromJson(_m(json['periodTo'])),
      );
}

/// Totals for a set of bookings — dto.CapacityBookedDTO. Minutes/qty/FOB/CM
/// are sums; [mcEarning] is the average of the bookings' entered values.
class CapacityBooked {
  final double minutes;
  final double qty;
  final double fobValue;
  final double cmValue;
  final double mcEarning;

  const CapacityBooked({
    this.minutes = 0,
    this.qty = 0,
    this.fobValue = 0,
    this.cmValue = 0,
    this.mcEarning = 0,
  });

  factory CapacityBooked.fromJson(Map<String, dynamic> json) => CapacityBooked(
    minutes: _d(json['minutes']),
    qty: _d(json['qty']),
    fobValue: _d(json['fobValue']),
    cmValue: _d(json['cmValue']),
    mcEarning: _d(json['mcEarning']),
  );
}

/// The stat cards — dto.CapacityBoardKpisDTO.
class CapacityBoardKpis {
  final double capacityMinutes;
  final double capacityQty;
  final CapacityBooked confirmed;
  final CapacityBooked projection;
  final double openMinutes;
  final double openQty;
  final double utilizationPct;
  final double utilizationVsLastYearPp;
  final double lineEfficiencyPct;
  final double lineEfficiencyVsLastYearPp;

  const CapacityBoardKpis({
    this.capacityMinutes = 0,
    this.capacityQty = 0,
    this.confirmed = const CapacityBooked(),
    this.projection = const CapacityBooked(),
    this.openMinutes = 0,
    this.openQty = 0,
    this.utilizationPct = 0,
    this.utilizationVsLastYearPp = 0,
    this.lineEfficiencyPct = 0,
    this.lineEfficiencyVsLastYearPp = 0,
  });

  factory CapacityBoardKpis.fromJson(Map<String, dynamic> json) =>
      CapacityBoardKpis(
        capacityMinutes: _d(json['capacityMinutes']),
        capacityQty: _d(json['capacityQty']),
        confirmed: CapacityBooked.fromJson(_m(json['confirmed'])),
        projection: CapacityBooked.fromJson(_m(json['projection'])),
        openMinutes: _d(json['openMinutes']),
        openQty: _d(json['openQty']),
        utilizationPct: _d(json['utilizationPct']),
        utilizationVsLastYearPp: _d(json['utilizationVsLastYearPp']),
        lineEfficiencyPct: _d(json['lineEfficiencyPct']),
        lineEfficiencyVsLastYearPp: _d(json['lineEfficiencyVsLastYearPp']),
      );
}

/// Confirmed / Projection / Open as a % of capacity in one unit, and that
/// unit's utilization vs the same month last FY — dto.CapacityShareDTO.
class CapacityShare {
  final double confirmedPct;
  final double projectionPct;
  final double openPct;
  final double utilizationPct;
  final double lastYearUtilizationPct;

  /// Utilization change vs the same month last FY, in percentage points.
  final double vsLastYearPp;

  const CapacityShare({
    this.confirmedPct = 0,
    this.projectionPct = 0,
    this.openPct = 0,
    this.utilizationPct = 0,
    this.lastYearUtilizationPct = 0,
    this.vsLastYearPp = 0,
  });

  factory CapacityShare.fromJson(Map<String, dynamic> json) => CapacityShare(
    confirmedPct: _d(json['confirmedPct']),
    projectionPct: _d(json['projectionPct']),
    openPct: _d(json['openPct']),
    utilizationPct: _d(json['utilizationPct']),
    lastYearUtilizationPct: _d(json['lastYearUtilizationPct']),
    vsLastYearPp: _d(json['vsLastYearPp']),
  );
}

/// One month of the Capacity Summary table / monthly chart —
/// dto.CapacityBoardMonthDTO.
class CapacityBoardMonth {
  final CapacityYearMonth period;
  final int workingDays;
  final double capacityMinutes;
  final double capacityQty;

  /// Σ (confirmed + projection qty) × style FOB / CM for the month.
  final double capacityFob;
  final double capacityCm;
  final CapacityBooked confirmed;
  final CapacityBooked projection;
  final double openMinutes;
  final double openQty;

  /// Capacity FOB / CM − (confirmed + projection), floored at 0.
  final double openFob;
  final double openCm;
  final double confirmedPct;
  final double projectionPct;
  final double openPct;
  final double utilizationPct;
  final double lastYearUtilizationPct;
  final double vsLastYearPp;

  /// Shares of the month's capacity in pieces / FOB / CM (the *Pct fields
  /// above are in minutes).
  final CapacityShare qtyShare;
  final CapacityShare fobShare;
  final CapacityShare cmShare;

  const CapacityBoardMonth({
    required this.period,
    this.workingDays = 0,
    this.capacityMinutes = 0,
    this.capacityQty = 0,
    this.capacityFob = 0,
    this.capacityCm = 0,
    this.confirmed = const CapacityBooked(),
    this.projection = const CapacityBooked(),
    this.openMinutes = 0,
    this.openQty = 0,
    this.openFob = 0,
    this.openCm = 0,
    this.confirmedPct = 0,
    this.projectionPct = 0,
    this.openPct = 0,
    this.utilizationPct = 0,
    this.lastYearUtilizationPct = 0,
    this.vsLastYearPp = 0,
    this.qtyShare = const CapacityShare(),
    this.fobShare = const CapacityShare(),
    this.cmShare = const CapacityShare(),
  });

  factory CapacityBoardMonth.fromJson(Map<String, dynamic> json) =>
      CapacityBoardMonth(
        // YearMonthDTO is embedded, so year/month sit on the row itself.
        period: CapacityYearMonth.fromJson(json),
        workingDays: _i(json['workingDays']),
        capacityMinutes: _d(json['capacityMinutes']),
        capacityQty: _d(json['capacityQty']),
        capacityFob: _d(json['capacityFob']),
        capacityCm: _d(json['capacityCm']),
        confirmed: CapacityBooked.fromJson(_m(json['confirmed'])),
        projection: CapacityBooked.fromJson(_m(json['projection'])),
        openMinutes: _d(json['openMinutes']),
        openQty: _d(json['openQty']),
        openFob: _d(json['openFob']),
        openCm: _d(json['openCm']),
        confirmedPct: _d(json['confirmedPct']),
        projectionPct: _d(json['projectionPct']),
        openPct: _d(json['openPct']),
        utilizationPct: _d(json['utilizationPct']),
        lastYearUtilizationPct: _d(json['lastYearUtilizationPct']),
        vsLastYearPp: _d(json['vsLastYearPp']),
        qtyShare: CapacityShare.fromJson(_m(json['qtyShare'])),
        fobShare: CapacityShare.fromJson(_m(json['fobShare'])),
        cmShare: CapacityShare.fromJson(_m(json['cmShare'])),
      );
}

/// One Capacity Trend (Quarterly) donut — dto.CapacityBoardQuarterDTO.
class CapacityBoardQuarter {
  final int quarter;
  final CapacityYearMonth from;
  final CapacityYearMonth to;
  final double capacityMinutes;
  final double confirmedMinutes;
  final double projectionMinutes;
  final double openMinutes;
  final double confirmedPct;
  final double projectionPct;
  final double openPct;
  final double utilizationPct;
  final double lastYearCapacityMinutes;
  final double lastYearBookedMinutes;
  final double lastYearUtilizationPct;
  final double vsLastYearPp;

  /// The same donut in pieces, for the QTY toggle.
  final double capacityQty;
  final double confirmedQty;
  final double projectionQty;
  final double openQty;
  final double lastYearCapacityQty;
  final double lastYearBookedQty;
  final CapacityShare qtyShare;

  const CapacityBoardQuarter({
    required this.quarter,
    required this.from,
    required this.to,
    this.capacityMinutes = 0,
    this.confirmedMinutes = 0,
    this.projectionMinutes = 0,
    this.openMinutes = 0,
    this.confirmedPct = 0,
    this.projectionPct = 0,
    this.openPct = 0,
    this.utilizationPct = 0,
    this.lastYearCapacityMinutes = 0,
    this.lastYearBookedMinutes = 0,
    this.lastYearUtilizationPct = 0,
    this.vsLastYearPp = 0,
    this.capacityQty = 0,
    this.confirmedQty = 0,
    this.projectionQty = 0,
    this.openQty = 0,
    this.lastYearCapacityQty = 0,
    this.lastYearBookedQty = 0,
    this.qtyShare = const CapacityShare(),
  });

  factory CapacityBoardQuarter.fromJson(Map<String, dynamic> json) =>
      CapacityBoardQuarter(
        quarter: _i(json['quarter']),
        from: CapacityYearMonth.fromJson(_m(json['from'])),
        to: CapacityYearMonth.fromJson(_m(json['to'])),
        capacityMinutes: _d(json['capacityMinutes']),
        confirmedMinutes: _d(json['confirmedMinutes']),
        projectionMinutes: _d(json['projectionMinutes']),
        openMinutes: _d(json['openMinutes']),
        confirmedPct: _d(json['confirmedPct']),
        projectionPct: _d(json['projectionPct']),
        openPct: _d(json['openPct']),
        utilizationPct: _d(json['utilizationPct']),
        lastYearCapacityMinutes: _d(json['lastYearCapacityMinutes']),
        lastYearBookedMinutes: _d(json['lastYearBookedMinutes']),
        lastYearUtilizationPct: _d(json['lastYearUtilizationPct']),
        vsLastYearPp: _d(json['vsLastYearPp']),
        capacityQty: _d(json['capacityQty']),
        confirmedQty: _d(json['confirmedQty']),
        projectionQty: _d(json['projectionQty']),
        openQty: _d(json['openQty']),
        lastYearCapacityQty: _d(json['lastYearCapacityQty']),
        lastYearBookedQty: _d(json['lastYearBookedQty']),
        qtyShare: CapacityShare.fromJson(_m(json['qtyShare'])),
      );
}

/// One factory row of the next-6-months heatmap.
class CapacityBoardHeatmapRow {
  final int factoryId;
  final String factoryName;
  final List<double> utilizationPct; // parallel to CapacityBoardHeatmap.months

  const CapacityBoardHeatmapRow({
    required this.factoryId,
    required this.factoryName,
    required this.utilizationPct,
  });

  factory CapacityBoardHeatmapRow.fromJson(Map<String, dynamic> json) =>
      CapacityBoardHeatmapRow(
        factoryId: _i(json['factoryId']),
        factoryName: json['factoryName'] as String? ?? '',
        utilizationPct: (json['utilizationPct'] as List? ?? const [])
            .map(_d)
            .toList(),
      );
}

/// dto.CapacityBoardHeatmapDTO.
class CapacityBoardHeatmap {
  final List<CapacityYearMonth> months;
  final List<CapacityBoardHeatmapRow> rows;

  const CapacityBoardHeatmap({this.months = const [], this.rows = const []});

  factory CapacityBoardHeatmap.fromJson(Map<String, dynamic> json) =>
      CapacityBoardHeatmap(
        months: _list(json['months']).map(CapacityYearMonth.fromJson).toList(),
        rows: _list(
          json['rows'],
        ).map(CapacityBoardHeatmapRow.fromJson).toList(),
      );
}

/// One Performance Overview card — dto.CapacityBoardMetricDTO. [key] is
/// stable (utilization, workingHours, epm, smv, machineEarning, sales,
/// cogs, expense, others, pnl); [changePct] is vs the same period last year.
class CapacityBoardMetric {
  final String key;
  final String label;
  final double value;
  final double lastYearValue;
  final double changePct;

  const CapacityBoardMetric({
    required this.key,
    required this.label,
    this.value = 0,
    this.lastYearValue = 0,
    this.changePct = 0,
  });

  factory CapacityBoardMetric.fromJson(Map<String, dynamic> json) =>
      CapacityBoardMetric(
        key: json['key'] as String? ?? '',
        label: json['label'] as String? ?? '',
        value: _d(json['value']),
        lastYearValue: _d(json['lastYearValue']),
        changePct: _d(json['changePct']),
      );
}

/// dto.CapacityBoardPerformanceDTO.
class CapacityBoardPerformance {
  final List<CapacityBoardMetric> metrics;

  const CapacityBoardPerformance({this.metrics = const []});

  factory CapacityBoardPerformance.fromJson(Map<String, dynamic> json) =>
      CapacityBoardPerformance(
        metrics: _list(
          json['metrics'],
        ).map(CapacityBoardMetric.fromJson).toList(),
      );
}

/// One Buyer / Product Category row: 12 fiscal months (index 0 = April)
/// plus the year total.
class CapacityBoardBreakdownRow {
  final int id; // buyer id; 0 for product categories
  final String label;
  final List<CapacityBooked> months;
  final CapacityBooked total;

  /// Totals per fiscal quarter (index 0 = Q1) — for a quarter-filtered
  /// table; MC Earning is an average, so it can't be added up from [months].
  final List<CapacityBooked> quarterTotals;

  /// The total over the board's period months (filters.periodMonths) —
  /// any set of months, with MC Earning averaged over their bookings.
  final CapacityBooked periodTotal;

  const CapacityBoardBreakdownRow({
    this.id = 0,
    required this.label,
    required this.months,
    required this.total,
    this.quarterTotals = const [],
    this.periodTotal = const CapacityBooked(),
  });

  factory CapacityBoardBreakdownRow.fromJson(Map<String, dynamic> json) =>
      CapacityBoardBreakdownRow(
        id: _i(json['id']),
        label: json['label'] as String? ?? '',
        months: _list(json['months']).map(CapacityBooked.fromJson).toList(),
        total: CapacityBooked.fromJson(_m(json['total'])),
        quarterTotals: _list(
          json['quarterTotals'],
        ).map(CapacityBooked.fromJson).toList(),
        periodTotal: CapacityBooked.fromJson(_m(json['periodTotal'])),
      );
}

/// The Buyer Wise / Product Category tables' booking status toggle labels.
abstract final class CapacityBookingStatus {
  static const all = 'All';
  static const confirmed = 'Confirmed';
  static const projection = 'Projection';
  static const values = [all, confirmed, projection];
}

/// dto.CapacityBoardBreakdownDTO.
class CapacityBoardBreakdown {
  final List<CapacityBoardBreakdownRow> rows;
  final CapacityBoardBreakdownRow grandTotal;

  const CapacityBoardBreakdown({required this.rows, required this.grandTotal});

  /// No rows — the default for a payload without a status breakdown.
  static const empty = CapacityBoardBreakdown(
    rows: [],
    grandTotal: CapacityBoardBreakdownRow(
      label: 'Grand Total',
      months: [],
      total: CapacityBooked(),
    ),
  );

  factory CapacityBoardBreakdown.fromJson(Map<String, dynamic> json) =>
      CapacityBoardBreakdown(
        rows: _list(
          json['rows'],
        ).map(CapacityBoardBreakdownRow.fromJson).toList(),
        grandTotal: CapacityBoardBreakdownRow.fromJson(_m(json['grandTotal'])),
      );
}

/// The whole GET /capacity-board response — dto.CapacityBoardDTO.
class CapacityBoard {
  final CapacityBoardFilters filters;

  /// Order lines (Order Book POs / Order Projections) in the board year
  /// whose factory name matches no factory — left out of every figure.
  final int unmatchedBookings;
  final CapacityBoardKpis kpis;
  final List<CapacityBoardMonth> months; // 12, fiscal order (Apr → Mar)
  final List<CapacityBoardQuarter> quarters; // 4, Q1 = Apr–Jun
  final CapacityBoardHeatmap heatmap;
  final CapacityBoardPerformance performance;
  final CapacityBoardBreakdown buyerWise;
  final CapacityBoardBreakdown categoryWise;

  /// The same tables for one booking status only ([buyerWise] /
  /// [categoryWise] hold both) — see [buyerWiseFor] / [categoryWiseFor].
  final CapacityBoardBreakdown buyerWiseConfirmed;
  final CapacityBoardBreakdown buyerWiseProjection;
  final CapacityBoardBreakdown categoryWiseConfirmed;
  final CapacityBoardBreakdown categoryWiseProjection;

  /// The factory / buyer filters' options (every factory; every buyer with
  /// a booking in the board year).
  final List<CapacityBoardFactory> factories;
  final List<CapacityBoardBuyer> buyers;

  const CapacityBoard({
    required this.filters,
    this.unmatchedBookings = 0,
    required this.kpis,
    required this.months,
    required this.quarters,
    required this.heatmap,
    required this.performance,
    required this.buyerWise,
    required this.categoryWise,
    this.buyerWiseConfirmed = CapacityBoardBreakdown.empty,
    this.buyerWiseProjection = CapacityBoardBreakdown.empty,
    this.categoryWiseConfirmed = CapacityBoardBreakdown.empty,
    this.categoryWiseProjection = CapacityBoardBreakdown.empty,
    this.factories = const [],
    this.buyers = const [],
  });

  /// Buyer Wise Status for a booking status toggle:
  /// [CapacityBookingStatus.confirmed] / [CapacityBookingStatus.projection],
  /// anything else = both.
  CapacityBoardBreakdown buyerWiseFor(String status) => switch (status) {
    CapacityBookingStatus.confirmed => buyerWiseConfirmed,
    CapacityBookingStatus.projection => buyerWiseProjection,
    _ => buyerWise,
  };

  /// Product Category wise Status for a booking status, as [buyerWiseFor].
  CapacityBoardBreakdown categoryWiseFor(String status) => switch (status) {
    CapacityBookingStatus.confirmed => categoryWiseConfirmed,
    CapacityBookingStatus.projection => categoryWiseProjection,
    _ => categoryWise,
  };

  factory CapacityBoard.fromJson(Map<String, dynamic> json) => CapacityBoard(
    filters: CapacityBoardFilters.fromJson(_m(json['filters'])),
    unmatchedBookings: _i(json['unmatchedBookings']),
    kpis: CapacityBoardKpis.fromJson(_m(json['kpis'])),
    months: _list(json['months']).map(CapacityBoardMonth.fromJson).toList(),
    quarters: _list(
      json['quarters'],
    ).map(CapacityBoardQuarter.fromJson).toList(),
    heatmap: CapacityBoardHeatmap.fromJson(_m(json['heatmap'])),
    performance: CapacityBoardPerformance.fromJson(_m(json['performance'])),
    buyerWise: CapacityBoardBreakdown.fromJson(_m(json['buyerWise'])),
    categoryWise: CapacityBoardBreakdown.fromJson(_m(json['categoryWise'])),
    buyerWiseConfirmed: CapacityBoardBreakdown.fromJson(
      _m(json['buyerWiseConfirmed']),
    ),
    buyerWiseProjection: CapacityBoardBreakdown.fromJson(
      _m(json['buyerWiseProjection']),
    ),
    categoryWiseConfirmed: CapacityBoardBreakdown.fromJson(
      _m(json['categoryWiseConfirmed']),
    ),
    categoryWiseProjection: CapacityBoardBreakdown.fromJson(
      _m(json['categoryWiseProjection']),
    ),
    factories: _list(
      json['factories'],
    ).map(CapacityBoardFactory.fromJson).toList(),
    buyers: _list(json['buyers']).map(CapacityBoardBuyer.fromJson).toList(),
  );
}

/// One buyer filter option — dto.CapacityBoardBuyerDTO.
class CapacityBoardBuyer {
  final int id;
  final String name;

  const CapacityBoardBuyer({required this.id, required this.name});

  factory CapacityBoardBuyer.fromJson(Map<String, dynamic> json) =>
      CapacityBoardBuyer(
        id: _i(json['id']),
        name: json['name'] as String? ?? '',
      );
}

/// One factory filter option — dto.CapacityBoardFactoryDTO.
class CapacityBoardFactory {
  final int id;
  final String name; // short name, else full name

  const CapacityBoardFactory({required this.id, required this.name});

  factory CapacityBoardFactory.fromJson(Map<String, dynamic> json) =>
      CapacityBoardFactory(
        id: _i(json['id']),
        name: json['name'] as String? ?? '',
      );
}

/// One figure for every period the filter can select —
/// dto.CapacityBoardKpisByPeriodDTO / CapacityBoardPerformanceByPeriodDTO.
/// [quarters] index 0 = Q1; [months] index 0 = the fiscal year's first
/// month (April).
class CapacityBoardByPeriod<T> {
  final T year;
  final List<T> quarters;
  final List<T> months;

  const CapacityBoardByPeriod({
    required this.year,
    required this.quarters,
    required this.months,
  });

  factory CapacityBoardByPeriod.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) parse,
  ) => CapacityBoardByPeriod(
    year: parse(_m(json['year'])),
    quarters: _list(json['quarters']).map(parse).toList(),
    months: _list(json['months']).map(parse).toList(),
  );
}

/// The board for one factory scope (null = all factories) —
/// dto.CapacityBoardScopeDTO.
class CapacityBoardScope {
  final int? factoryId;
  final List<CapacityBoardMonth> months; // 12, fiscal order
  final List<CapacityBoardQuarter> quarters; // 4
  final CapacityBoardByPeriod<CapacityBoardKpis> kpis;
  final CapacityBoardByPeriod<CapacityBoardPerformance> performance;
  final CapacityBoardBreakdown buyerWise;
  final CapacityBoardBreakdown categoryWise;
  final CapacityBoardBreakdown buyerWiseConfirmed;
  final CapacityBoardBreakdown buyerWiseProjection;
  final CapacityBoardBreakdown categoryWiseConfirmed;
  final CapacityBoardBreakdown categoryWiseProjection;

  const CapacityBoardScope({
    this.factoryId,
    required this.months,
    required this.quarters,
    required this.kpis,
    required this.performance,
    required this.buyerWise,
    required this.categoryWise,
    this.buyerWiseConfirmed = CapacityBoardBreakdown.empty,
    this.buyerWiseProjection = CapacityBoardBreakdown.empty,
    this.categoryWiseConfirmed = CapacityBoardBreakdown.empty,
    this.categoryWiseProjection = CapacityBoardBreakdown.empty,
  });

  factory CapacityBoardScope.fromJson(Map<String, dynamic> json) =>
      CapacityBoardScope(
        factoryId: (json['factoryId'] as num?)?.toInt(),
        months: _list(json['months']).map(CapacityBoardMonth.fromJson).toList(),
        quarters: _list(
          json['quarters'],
        ).map(CapacityBoardQuarter.fromJson).toList(),
        kpis: CapacityBoardByPeriod.fromJson(
          _m(json['kpis']),
          CapacityBoardKpis.fromJson,
        ),
        performance: CapacityBoardByPeriod.fromJson(
          _m(json['performance']),
          CapacityBoardPerformance.fromJson,
        ),
        buyerWise: CapacityBoardBreakdown.fromJson(_m(json['buyerWise'])),
        categoryWise: CapacityBoardBreakdown.fromJson(_m(json['categoryWise'])),
        buyerWiseConfirmed: CapacityBoardBreakdown.fromJson(
          _m(json['buyerWiseConfirmed']),
        ),
        buyerWiseProjection: CapacityBoardBreakdown.fromJson(
          _m(json['buyerWiseProjection']),
        ),
        categoryWiseConfirmed: CapacityBoardBreakdown.fromJson(
          _m(json['categoryWiseConfirmed']),
        ),
        categoryWiseProjection: CapacityBoardBreakdown.fromJson(
          _m(json['categoryWiseProjection']),
        ),
      );
}

/// The whole GET /capacity-board/year response — dto.CapacityBoardYearDTO:
/// one fiscal year already calculated by the backend for every factory
/// scope and period. [boardFor] picks the slice for the page's filters, so
/// changing factory / quarter / month needs no request and no formulas.
class CapacityBoardYear {
  final int year;
  final int unmatchedBookings;
  final List<CapacityBoardFactory> factories;
  final CapacityBoardHeatmap heatmap; // every factory's row
  final List<CapacityBoardScope> scopes; // all factories first

  CapacityBoardYear({
    required this.year,
    this.unmatchedBookings = 0,
    required this.factories,
    required this.heatmap,
    required this.scopes,
  });

  factory CapacityBoardYear.fromJson(Map<String, dynamic> json) =>
      CapacityBoardYear(
        year: _i(json['year']),
        unmatchedBookings: _i(json['unmatchedBookings']),
        factories: _list(
          json['factories'],
        ).map(CapacityBoardFactory.fromJson).toList(),
        heatmap: CapacityBoardHeatmap.fromJson(_m(json['heatmap'])),
        scopes: _list(json['scopes']).map(CapacityBoardScope.fromJson).toList(),
      );

  bool hasFactory(int id) => factories.any((f) => f.id == id);

  ({int? factoryId, int? quarter, int? month})? _lastKey;
  CapacityBoard? _last;

  /// The board as GET /capacity-board would return it for these filters:
  /// [factoryId] null = all factories (an unknown id also falls back to
  /// all); [month] (calendar 1-12 within this fiscal year) wins over
  /// [quarter] (1-4); neither = the whole year. The last result is kept,
  /// so rebuilding with the same filters costs nothing.
  CapacityBoard boardFor({int? factoryId, int? quarter, int? month}) {
    final key = (factoryId: factoryId, quarter: quarter, month: month);
    if (_last != null && _lastKey == key) return _last!;

    final all = scopes.first;
    final scope = factoryId == null
        ? all
        : scopes.firstWhere((s) => s.factoryId == factoryId, orElse: () => all);
    final scopedFactory = scope.factoryId;

    // Period: the chosen month, else the chosen quarter, else the year —
    // located by position in the scope's fiscal-order months/quarters.
    final validMonth = month != null && month >= 1 && month <= 12
        ? month
        : null;
    final validQuarter =
        validMonth == null && quarter != null && quarter >= 1 && quarter <= 4
        ? quarter
        : null;
    var kpis = scope.kpis.year;
    var performance = scope.performance.year;
    var from = scope.months.first.period;
    var to = scope.months.last.period;
    if (validMonth != null) {
      final i = (validMonth - from.month + 12) % 12;
      kpis = scope.kpis.months[i];
      performance = scope.performance.months[i];
      from = to = scope.months[i].period;
    } else if (validQuarter != null) {
      final q = scope.quarters[validQuarter - 1];
      kpis = scope.kpis.quarters[validQuarter - 1];
      performance = scope.performance.quarters[validQuarter - 1];
      from = q.from;
      to = q.to;
    }

    _lastKey = key;
    return _last = CapacityBoard(
      filters: CapacityBoardFilters(
        factoryId: scopedFactory,
        year: year,
        quarter: validQuarter ?? 0,
        month: validMonth ?? 0,
        periodFrom: from,
        periodTo: to,
      ),
      unmatchedBookings: unmatchedBookings,
      kpis: kpis,
      months: scope.months,
      quarters: scope.quarters,
      heatmap: scopedFactory == null ? heatmap : _heatmapFor(scopedFactory),
      performance: performance,
      buyerWise: scope.buyerWise,
      categoryWise: scope.categoryWise,
      buyerWiseConfirmed: scope.buyerWiseConfirmed,
      buyerWiseProjection: scope.buyerWiseProjection,
      categoryWiseConfirmed: scope.categoryWiseConfirmed,
      categoryWiseProjection: scope.categoryWiseProjection,
    );
  }

  /// One factory's heatmap row — or a row of zeros under its name when it
  /// has nothing in the window, as the per-factory backend board shows.
  CapacityBoardHeatmap _heatmapFor(int factoryId) {
    for (final r in heatmap.rows) {
      if (r.factoryId == factoryId) {
        return CapacityBoardHeatmap(months: heatmap.months, rows: [r]);
      }
    }
    final name = factories
        .firstWhere(
          (f) => f.id == factoryId,
          orElse: () => CapacityBoardFactory(id: factoryId, name: ''),
        )
        .name;
    return CapacityBoardHeatmap(
      months: heatmap.months,
      rows: [
        CapacityBoardHeatmapRow(
          factoryId: factoryId,
          factoryName: name,
          utilizationPct: [for (final _ in heatmap.months) 0.0],
        ),
      ],
    );
  }
}

/// Thrown when GET /capacity-board(/year) fails — carries backend2's httpx.Fail
/// {"error": {"code", "message"}} payload.
class CapacityBoardApiException implements Exception {
  final int statusCode;
  final String code;
  final String message;

  const CapacityBoardApiException(this.statusCode, this.code, this.message);

  @override
  String toString() => 'CapacityBoardApiException($statusCode $code): $message';
}
