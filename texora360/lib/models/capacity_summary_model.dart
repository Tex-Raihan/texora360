class CapacitySummaryData {
  final String month;
  final String capacity;
  final String confirmed;
  final String projection;
  final String open;
  final String confirmedPct;
  final String projectionPct;
  final String openPct;
  final String totalPct;
  final String vsLastYear;
  /// Direction of [vsLastYear]: true = up (green), false = down (red),
  /// null = no change (grey).
  final bool? vsLastYearPositive;
  final bool isSelected;

  const CapacitySummaryData({
    required this.month,
    required this.capacity,
    required this.confirmed,
    required this.projection,
    required this.open,
    required this.confirmedPct,
    required this.projectionPct,
    required this.openPct,
    required this.totalPct,
    required this.vsLastYear,
    this.vsLastYearPositive = true,
    this.isSelected = false,
  });
}