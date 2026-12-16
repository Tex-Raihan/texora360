import '../../calculations/monthly_capacity_calculation.dart';

/// Mirrors backend2/dto/monthly_capacity.go's MonthlyCapacityMonthDTO —
/// one month's row on the "Monthly Capacity Overview" grid for a given
/// factory + year. Raw input fields, plus [totalMonthlyCapacity] — a
/// plain stored column on the backend now, not backend math: this class
/// computes it (see [totalCapacityMin]) and sends the result in
/// [toJson]/[totalMonthlyCapacity], same as every other field here.
///
/// GET /factories/:id/capacity/:year returns a `List<MonthlyCapacityMonth>`
/// of exactly 12 entries (month 1-12, gap-filled with zero values by the
/// server for any month with no saved row). PUT to the same URL sends
/// MonthlyCapacityUpsertRequest.toJson() and gets the same 12-entry shape
/// back.
class MonthlyCapacityMonth {
  final int month;
  final int workingDays;
  final int sewingLines;
  final int machinesPerLine;
  final int manpowerPerLine;
  final double workingHoursDay;
  final double lineEfficiencyPct;

  const MonthlyCapacityMonth({
    required this.month,
    this.workingDays = 0,
    this.sewingLines = 0,
    this.machinesPerLine = 0,
    this.manpowerPerLine = 0,
    this.workingHoursDay = 0,
    this.lineEfficiencyPct = 0,
  });

  /// See calculateMonthlyCapacityMin. This is what gets sent to the
  /// backend as [totalMonthlyCapacity] — the backend stores it as-is and
  /// does no math of its own.
  double get totalCapacityMin => calculateMonthlyCapacityMin(
    manpowerPerLine: manpowerPerLine,
    workingHoursDay: workingHoursDay,
    sewingLines: sewingLines,
    workingDays: workingDays,
    lineEfficiencyPct: lineEfficiencyPct,
  );

  /// The value sent to/received from the API's totalMonthlyCapacity
  /// column — an alias for [totalCapacityMin] kept as its own getter so
  /// call sites that talk about the API field can use the same name the
  /// backend uses.
  double get totalMonthlyCapacity => totalCapacityMin;

  factory MonthlyCapacityMonth.fromJson(Map<String, dynamic> json) =>
      MonthlyCapacityMonth(
        month: (json['month'] as num?)?.toInt() ?? 0,
        workingDays: (json['workingDays'] as num?)?.toInt() ?? 0,
        sewingLines: (json['sewingLines'] as num?)?.toInt() ?? 0,
        machinesPerLine: (json['machinesPerLine'] as num?)?.toInt() ?? 0,
        manpowerPerLine: (json['manpowerPerLine'] as num?)?.toInt() ?? 0,
        workingHoursDay:
            (json['workingHoursDay'] as num?)?.toDouble() ?? 0,
        lineEfficiencyPct:
            (json['lineEfficiencyPct'] as num?)?.toDouble() ?? 0,
        // totalMonthlyCapacity itself isn't read back from JSON — this
        // class always recomputes it from the raw fields above via the
        // totalCapacityMin getter, so a value the server echoes back
        // never drifts from what these raw fields say it should be.
      );

  Map<String, dynamic> toJson() => {
    'month': month,
    'workingDays': workingDays,
    'sewingLines': sewingLines,
    'machinesPerLine': machinesPerLine,
    'manpowerPerLine': manpowerPerLine,
    'workingHoursDay': workingHoursDay,
    'lineEfficiencyPct': lineEfficiencyPct,
    'totalMonthlyCapacity': totalMonthlyCapacity,
  };

  MonthlyCapacityMonth copyWith({
    int? workingDays,
    int? sewingLines,
    int? machinesPerLine,
    int? manpowerPerLine,
    double? workingHoursDay,
    double? lineEfficiencyPct,
  }) => MonthlyCapacityMonth(
    month: month,
    workingDays: workingDays ?? this.workingDays,
    sewingLines: sewingLines ?? this.sewingLines,
    machinesPerLine: machinesPerLine ?? this.machinesPerLine,
    manpowerPerLine: manpowerPerLine ?? this.manpowerPerLine,
    workingHoursDay: workingHoursDay ?? this.workingHoursDay,
    lineEfficiencyPct: lineEfficiencyPct ?? this.lineEfficiencyPct,
  );
}

/// Request body for PUT /factories/:id/capacity/:year — up to 12 month
/// rows. Only the months included are upserted on the backend; any month
/// left out of [months] is untouched, not deleted or zeroed.
class MonthlyCapacityUpsertRequest {
  final List<MonthlyCapacityMonth> months;

  const MonthlyCapacityUpsertRequest({required this.months});

  Map<String, dynamic> toJson() => {
    'months': months.map((m) => m.toJson()).toList(),
  };
}

/// One failed field from backend2's validator — mirrors
/// backend2/internal/platform/httpx.ErrorBody's {error:{code,message}}
/// shape returned by the Monthly Capacity endpoints (a single code/message
/// pair, not a per-field list like Buyer/Factory/OrderBook).
class MonthlyCapacityApiException implements Exception {
  final int statusCode;
  final String code;
  final String message;

  const MonthlyCapacityApiException(
    this.statusCode,
    this.code,
    this.message,
  );

  @override
  String toString() => 'MonthlyCapacityApiException($statusCode $code): $message';
}
