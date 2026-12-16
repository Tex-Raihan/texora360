/// Mirrors backend2/dto/monthly_performance.go's
/// MonthlyPerformanceMonthDTO — one month's row on the "Performance
/// Overview" grid for a given factory + year. Raw input fields only —
/// there is deliberately no pnlMusd field: P&L ($M) is computed on this
/// frontend as [salesMusd] - [cogsMusd] - [expenseMusd] - [othersMusd],
/// not sent or received from the API.
///
/// GET /factories/:id/performance/:year returns a
/// `List<MonthlyPerformanceMonth>` of exactly 12 entries (month 1-12,
/// gap-filled with zero values by the server for any month with no saved
/// row). PUT to the same URL sends MonthlyPerformanceUpsertRequest.toJson()
/// and gets the same 12-entry shape back.
class MonthlyPerformanceMonth {
  final int month;
  final double utilizationPct;
  final double workingHours;
  final double epmUsd;
  final double smv;
  final double machineEarningUsd;
  final double salesMusd;
  final double cogsMusd;
  final double expenseMusd;
  final double othersMusd;

  const MonthlyPerformanceMonth({
    required this.month,
    this.utilizationPct = 0,
    this.workingHours = 0,
    this.epmUsd = 0,
    this.smv = 0,
    this.machineEarningUsd = 0,
    this.salesMusd = 0,
    this.cogsMusd = 0,
    this.expenseMusd = 0,
    this.othersMusd = 0,
  });

  /// Computed client-side only — never sent to or read from the API.
  double get pnlMusd => salesMusd - cogsMusd - expenseMusd - othersMusd;

  factory MonthlyPerformanceMonth.fromJson(Map<String, dynamic> json) =>
      MonthlyPerformanceMonth(
        month: (json['month'] as num?)?.toInt() ?? 0,
        utilizationPct: (json['utilizationPct'] as num?)?.toDouble() ?? 0,
        workingHours: (json['workingHours'] as num?)?.toDouble() ?? 0,
        epmUsd: (json['epmUsd'] as num?)?.toDouble() ?? 0,
        smv: (json['smv'] as num?)?.toDouble() ?? 0,
        machineEarningUsd:
            (json['machineEarningUsd'] as num?)?.toDouble() ?? 0,
        salesMusd: (json['salesMusd'] as num?)?.toDouble() ?? 0,
        cogsMusd: (json['cogsMusd'] as num?)?.toDouble() ?? 0,
        expenseMusd: (json['expenseMusd'] as num?)?.toDouble() ?? 0,
        othersMusd: (json['othersMusd'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {
    'month': month,
    'utilizationPct': utilizationPct,
    'workingHours': workingHours,
    'epmUsd': epmUsd,
    'smv': smv,
    'machineEarningUsd': machineEarningUsd,
    'salesMusd': salesMusd,
    'cogsMusd': cogsMusd,
    'expenseMusd': expenseMusd,
    'othersMusd': othersMusd,
  };

  MonthlyPerformanceMonth copyWith({
    double? utilizationPct,
    double? workingHours,
    double? epmUsd,
    double? smv,
    double? machineEarningUsd,
    double? salesMusd,
    double? cogsMusd,
    double? expenseMusd,
    double? othersMusd,
  }) => MonthlyPerformanceMonth(
    month: month,
    utilizationPct: utilizationPct ?? this.utilizationPct,
    workingHours: workingHours ?? this.workingHours,
    epmUsd: epmUsd ?? this.epmUsd,
    smv: smv ?? this.smv,
    machineEarningUsd: machineEarningUsd ?? this.machineEarningUsd,
    salesMusd: salesMusd ?? this.salesMusd,
    cogsMusd: cogsMusd ?? this.cogsMusd,
    expenseMusd: expenseMusd ?? this.expenseMusd,
    othersMusd: othersMusd ?? this.othersMusd,
  );
}

/// Request body for PUT /factories/:id/performance/:year — up to 12 month
/// rows. Only the months included are upserted on the backend; any month
/// left out of [months] is untouched, not deleted or zeroed.
class MonthlyPerformanceUpsertRequest {
  final List<MonthlyPerformanceMonth> months;

  const MonthlyPerformanceUpsertRequest({required this.months});

  Map<String, dynamic> toJson() => {
    'months': months.map((m) => m.toJson()).toList(),
  };
}

/// Mirrors backend2/internal/platform/httpx.ErrorBody's
/// {error:{code,message}} shape returned by the Monthly Performance
/// endpoints.
class MonthlyPerformanceApiException implements Exception {
  final int statusCode;
  final String code;
  final String message;

  const MonthlyPerformanceApiException(
    this.statusCode,
    this.code,
    this.message,
  );

  @override
  String toString() =>
      'MonthlyPerformanceApiException($statusCode $code): $message';
}
