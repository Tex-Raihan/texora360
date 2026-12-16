
class EfficiencyAdapter<E> {
  final double Function(E e) minSMV;
  final double Function(E e) maxSMV;

  /// Exactly 10 values: efficiency % for day 1 … day 10.
  final List<int> Function(E e) dailyValues;

  const EfficiencyAdapter({
    required this.minSMV,
    required this.maxSMV,
    required this.dailyValues,
  });

  List<int> dailyValuesFor(double smv, Iterable<E> requirements) {
    for (final e in requirements) {
      if (smv >= minSMV(e) && smv <= maxSMV(e)) return dailyValues(e);
    }
    return List<int>.filled(10, 0);
  }
}


class ChangeAdapter<C> {
  final double Function(C c) dollarRate;
  final double Function(C c) prodCostMachinePerMonth;
  final double Function(C c) workDayMonth;
  final double Function(C c) workHrsDay;

  const ChangeAdapter({
    required this.dollarRate,
    required this.prodCostMachinePerMonth,
    required this.workDayMonth,
    required this.workHrsDay,
  });
}
