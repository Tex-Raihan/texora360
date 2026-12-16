class QuarterCapacityData {
  final String quarter;
  final String monthsRange;
  final String availableText;
  final double confirmedPercentage;
  final double projectionPercentage;
  final double openPercentage;
  final int utilizationPercentage;
  final String comparisonValue;
  final String comparisonYear;
  final String comparisonDetails;
  /// Direction of [comparisonValue]: true = up (green), false = down (red),
  /// null = no change / nothing to compare (grey).
  final bool? comparisonPositive;
  final bool isSelected;

  const QuarterCapacityData({
    required this.quarter,
    required this.monthsRange,
    required this.availableText,
    required this.confirmedPercentage,
    required this.projectionPercentage,
    required this.openPercentage,
    required this.utilizationPercentage,
    required this.comparisonValue,
    required this.comparisonYear,
    required this.comparisonDetails,
    this.comparisonPositive = true,
    this.isSelected = false,
  });
}