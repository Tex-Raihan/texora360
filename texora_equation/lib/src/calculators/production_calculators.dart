import '../adapters/set_adapter.dart';

// Efficiency tables: [minSMV, day1 … day10]
const List<List<num>> _targetEfficiencyTable = [
  [0, 60, 60, 65, 70, 75, 75, 75, 80, 80, 85],
  [4.51, 50, 55, 60, 70, 75, 75, 75, 75, 80, 80],
  [7.51, 45, 50, 60, 70, 75, 75, 75, 75, 75, 75],
  [11.51, 45, 50, 60, 65, 70, 70, 75, 75, 75, 75],
  [15.01, 40, 45, 55, 65, 65, 70, 70, 70, 70, 70],
  [18.51, 35, 40, 55, 60, 60, 60, 65, 65, 65, 65],
  [22.01, 35, 40, 50, 55, 55, 60, 65, 65, 65, 65],
  [25.01, 30, 40, 50, 55, 55, 55, 60, 60, 65, 65],
];

const List<List<num>> _avgProductionEfficiencyTable = [
  [0, 60, 60, 65, 70, 75, 75, 75, 80, 80, 85],
  [4.51, 50, 55, 60, 70, 75, 75, 75, 75, 80, 80],
  [7.51, 45, 50, 60, 70, 75, 75, 75, 75, 75, 75],
  [11.51, 45, 50, 60, 65, 70, 70, 75, 75, 75, 75],
  [15.01, 40, 45, 55, 65, 65, 70, 70, 70, 70, 70],
  [18.51, 35, 40, 50, 55, 55, 60, 65, 65, 65, 65],
  [22.01, 35, 40, 50, 55, 55, 60, 65, 65, 65, 65],
  [25.01, 30, 40, 50, 55, 55, 55, 60, 60, 65, 65],
];

/// Sum of efficiencies / days needed to reach [orderQty] (raw percent, e.g. 72.5).
double _runEfficiency(
    List<List<num>> table, int orderQty, double smv, double dailyTargetFactor) {
  int smvRow = 0;
  for (int i = table.length - 1; i >= 0; i--) {
    if (smv >= table[i][0]) {
      smvRow = i;
      break;
    }
  }

  int totalOutput = 0;
  double totalEfficiency = 0;
  int dayCount = 0;

  while (totalOutput < orderQty) {
    dayCount++;
    final int dayIndex = dayCount <= 10 ? dayCount : 10;
    final int efficiency = table[smvRow][dayIndex].toInt();
    final int dailyOutput = (dailyTargetFactor * efficiency).round();
    totalOutput += dailyOutput;
    totalEfficiency += efficiency;
  }

  return totalEfficiency / dayCount;
}

/// Average efficiency as a fraction (e.g. 0.725).
double avgEfficiency(int orderQty, double smv, double dailyTargetFactor) {
  return _runEfficiency(_targetEfficiencyTable, orderQty, smv, dailyTargetFactor) / 100;
}

class TargetPercentCalculator {
  /// (60 / smv) × (mc + mc × 0.25) × 10
  static double calculate({required double setSMV, required double setMC}) {
    if (setSMV == 0) return 0.0;
    return (60 / setSMV) * (setMC + setMC * 0.25) * 10;
  }

  static double formatted({required double setSMV, required double setMC}) {
    return calculate(setSMV: setSMV, setMC: setMC);
  }

  static double ofSet<S>(S set, SetAdapter<S> adapter) {
    return calculate(setSMV: adapter.setSMV(set), setMC: adapter.setMC(set));
  }
}

class TargetEfficiancy {
  static double calculate({
    required int qty,
    required double setSMV,
    required double? targetPercent,
  }) {
    if (targetPercent == null) return 0.0;
    return avgEfficiency(qty, setSMV, targetPercent / 100);
  }
}

class Target {
  static double calculateTargetValue(double? targetPercent, double? efficiency) {
    if (targetPercent == null || efficiency == null) return 0.0;
    return targetPercent * efficiency;
  }
}

class Reqdays {
  static double calculateReqDays({
    required int quantity,
    required double? targetPercent,
    required double? efficiency,
  }) {
    if (quantity == 0) return 0.0;
    final double target = Target.calculateTargetValue(targetPercent, efficiency);
    if (target == 0) return 0.0;
    return quantity / target;
  }
}

class TargetCM {
  /// 42 × setMC / target
  static double calculate({
    required double setMC,
    required double? targetPercent,
    required double? efficiency,
  }) {
    if (targetPercent == null || efficiency == null) return 0.0;
    final target = Target.calculateTargetValue(targetPercent, efficiency);
    if (target <= 0) return 0.0;
    return 42 * setMC / target;
  }
}

class TotalTargetCM {
  static double calculate<S>(
    Iterable<S> sets,
    SetAdapter<S> adapter,
    double? targetPercent,
    double? efficiency,
  ) {
    double sum = 0;
    for (final set in sets) {
      sum += TargetCM.calculate(
        setMC: adapter.setMC(set),
        targetPercent: targetPercent,
        efficiency: efficiency,
      );
    }
    return sum;
  }
}

class RequiredCM {
  /// mcCost × setMC / target
  static double calculate({
    required double mcCost,
    required int qty,
    required double setSMV,
    required double setMC,
  }) {
    final double targetPercent =
        TargetPercentCalculator.calculate(setSMV: setSMV, setMC: setMC);
    if (targetPercent == 0) return 0.0;

    final double efficiency = TargetEfficiancy.calculate(
      qty: qty,
      setSMV: setSMV,
      targetPercent: targetPercent,
    );
    if (efficiency == 0) return 0.0;

    final double target = Target.calculateTargetValue(targetPercent, efficiency);
    if (target == 0) return 0.0;
    return mcCost * setMC / target;
  }
}

class AvgProductionPerLineCalculator {
  /// Daily target of all sets: (60 / ΣSMV) × Σ(mc + mc × 0.25) × 10
  static double? dailyTarget<S>(Iterable<S> sets, SetAdapter<S> adapter) {
    double totalSMV = 0;
    double totalManpower = 0;

    for (final set in sets) {
      final mc = adapter.setMC(set);
      totalSMV += adapter.setSMV(set);
      totalManpower += mc + mc * 0.25;
    }

    if (totalSMV == 0) return null;
    return (60 / totalSMV) * totalManpower * 10;
  }

  /// Raw average efficiency in percent (e.g. 72.5).
  static double avgEfficiencys(int orderQty, double smv, double dailyTargetFactor) {
    return _runEfficiency(_avgProductionEfficiencyTable, orderQty, smv, dailyTargetFactor);
  }

  static double? normalizedEfficiency<S>({
    required int qty,
    required List<S> sets,
    required SetAdapter<S> adapter,
  }) {
    if (qty == 0 || sets.isEmpty) return null;

    double totalSMV = 0;
    for (final set in sets) {
      totalSMV += adapter.setSMV(set);
    }

    final dailyTargetFactor = dailyTarget(sets, adapter);
    if (dailyTargetFactor == null || totalSMV == 0) return null;

    return avgEfficiencys(qty, totalSMV, dailyTargetFactor) / 100;
  }

  static double? avgProductionPerLine<S>({
    required int qty,
    required List<S> sets,
    required SetAdapter<S> adapter,
  }) {
    final dailyTargetFactor = dailyTarget(sets, adapter);
    final efficiency = normalizedEfficiency(qty: qty, sets: sets, adapter: adapter);
    if (dailyTargetFactor == null || efficiency == null) return null;
    return dailyTargetFactor * efficiency;
  }
}
