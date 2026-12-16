/// One row of the Learning Efficiency Curve table. [isTotal] renders the
/// row as the bottom summary line (bold, no numbering, "Total" label).
class LearningEfficiencyRow {
  final int? day;
  final double days;
  final double targetEffPercent;
  final double productionPerDay;
  final double setUpLossHour;
  final double utilizedHour;
  final bool isTotal;

  const LearningEfficiencyRow({
    this.day,
    required this.days,
    required this.targetEffPercent,
    required this.productionPerDay,
    required this.setUpLossHour,
    required this.utilizedHour,
    this.isTotal = false,
  });
}