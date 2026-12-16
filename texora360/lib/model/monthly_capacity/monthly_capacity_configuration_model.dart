import 'monthly_capacity_model.dart';

/// Mirrors backend2/dto/monthly_capacity_list.go's
/// MonthlyCapacityConfigurationDTO — one row of the Factory Configuration
/// list page: a (factory, year) pair with saved capacity data, plus all
/// 12 months' raw fields. Total/Average/Highest/Lowest Monthly Capacity
/// are computed here on the frontend from [months] — the backend never
/// aggregates them.
///
/// GET /factory-configurations returns a
/// `List<MonthlyCapacityConfiguration>`, one entry per (factory, year)
/// pair that has at least one saved monthly_capacity row, across every
/// factory.
class MonthlyCapacityConfiguration {
  final int factoryId;
  final String factoryName;
  final int year;
  final List<MonthlyCapacityMonth> months;

  const MonthlyCapacityConfiguration({
    required this.factoryId,
    required this.factoryName,
    required this.year,
    required this.months,
  });

  factory MonthlyCapacityConfiguration.fromJson(Map<String, dynamic> json) =>
      MonthlyCapacityConfiguration(
        factoryId: (json['factoryId'] as num?)?.toInt() ?? 0,
        factoryName: json['factoryName'] as String? ?? '',
        year: (json['year'] as num?)?.toInt() ?? 0,
        months: (json['months'] as List? ?? [])
            .map((e) => MonthlyCapacityMonth.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  double get totalAnnualCapacity =>
      months.fold(0, (sum, m) => sum + m.totalCapacityMin);

  double get averageMonthlyCapacity =>
      months.isEmpty ? 0 : totalAnnualCapacity / months.length;

  MonthlyCapacityMonth? get _highestMonth => months.isEmpty
      ? null
      : months.reduce(
          (a, b) => a.totalCapacityMin >= b.totalCapacityMin ? a : b,
        );

  MonthlyCapacityMonth? get _lowestMonth => months.isEmpty
      ? null
      : months.reduce(
          (a, b) => a.totalCapacityMin <= b.totalCapacityMin ? a : b,
        );

  double get highestMonthlyCapacity => _highestMonth?.totalCapacityMin ?? 0;
  double get lowestMonthlyCapacity => _lowestMonth?.totalCapacityMin ?? 0;

  static const _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String get highestMonthName {
    final m = _highestMonth;
    return m == null ? '' : _monthNames[m.month - 1];
  }

  String get lowestMonthName {
    final m = _lowestMonth;
    return m == null ? '' : _monthNames[m.month - 1];
  }
}
