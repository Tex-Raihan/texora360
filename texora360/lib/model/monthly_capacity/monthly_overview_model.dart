import '../../calculations/monthly_capacity_calculation.dart';

/// Mirrors backend2/dto/monthly_overview.go's MonthlyOverviewMonthDTO —
/// one month's row of the combined Capacity + Performance view
/// (GET /factories/:id/overview/:year), raw fields from both tables side
/// by side. [totalMonthlyCapacity] is the stored value the backend
/// returns (computed and sent by the Capacity panel's Save, then just
/// stored/returned as-is — see MonthlyCapacityMonth's doc comment).
/// [pnlMusd] is still frontend-only — the API never sends it.
class MonthlyOverviewMonth {
  final int month;

  final int workingDays;
  final int sewingLines;
  final int machinesPerLine;
  final int manpowerPerLine;
  final double workingHoursDay;
  final double lineEfficiencyPct;
  final double totalMonthlyCapacity;

  final double utilizationPct;
  final double workingHours;
  final double epmUsd;
  final double smv;
  final double machineEarningUsd;
  final double salesMusd;
  final double cogsMusd;
  final double expenseMusd;
  final double othersMusd;

  const MonthlyOverviewMonth({
    required this.month,
    this.workingDays = 0,
    this.sewingLines = 0,
    this.machinesPerLine = 0,
    this.manpowerPerLine = 0,
    this.workingHoursDay = 0,
    this.lineEfficiencyPct = 0,
    this.totalMonthlyCapacity = 0,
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

  /// Recomputed from the raw fields, independent of [totalMonthlyCapacity]
  /// — useful as a fallback/consistency check, but prefer
  /// [totalMonthlyCapacity] (the value actually stored) when displaying
  /// this month's total.
  double get totalCapacityMin => calculateMonthlyCapacityMin(
    manpowerPerLine: manpowerPerLine,
    workingHoursDay: workingHoursDay,
    sewingLines: sewingLines,
    workingDays: workingDays,
    lineEfficiencyPct: lineEfficiencyPct,
  );

  double get pnlMusd => salesMusd - cogsMusd - expenseMusd - othersMusd;

  factory MonthlyOverviewMonth.fromJson(Map<String, dynamic> json) =>
      MonthlyOverviewMonth(
        month: (json['month'] as num?)?.toInt() ?? 0,
        workingDays: (json['workingDays'] as num?)?.toInt() ?? 0,
        sewingLines: (json['sewingLines'] as num?)?.toInt() ?? 0,
        machinesPerLine: (json['machinesPerLine'] as num?)?.toInt() ?? 0,
        manpowerPerLine: (json['manpowerPerLine'] as num?)?.toInt() ?? 0,
        workingHoursDay:
            (json['workingHoursDay'] as num?)?.toDouble() ?? 0,
        lineEfficiencyPct:
            (json['lineEfficiencyPct'] as num?)?.toDouble() ?? 0,
        totalMonthlyCapacity:
            (json['totalMonthlyCapacity'] as num?)?.toDouble() ?? 0,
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
}
