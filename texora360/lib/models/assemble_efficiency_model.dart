/// One row of the Assemble Range efficiency lookup table: a MIN-SMV to
/// MAX-SMV band, and the target efficiency % for each day (1st–10th) that
/// range ramps up to.
class AssembleEfficiencyRow {
  final double minSmv;
  final double maxSmv;
  final List<int> dayPercentages; // exactly 10 values, 1st Day .. 10th Day

  const AssembleEfficiencyRow({
    required this.minSmv,
    required this.maxSmv,
    required this.dayPercentages,
  });
}