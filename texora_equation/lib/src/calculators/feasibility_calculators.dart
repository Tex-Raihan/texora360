import '../adapters/cost_sheet_adapter.dart';
import '../adapters/efficiency_adapter.dart';

double safeDouble(double? value) {
  if (value == null || value.isNaN || value.isInfinite) {
    return 1.0; // fallback value
  }
  // Format to 2 decimal places
  return double.parse(value.toStringAsFixed(2));
}

int safeInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is double) return value.round();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

class ProductiondayCalculator {
  /// Pieces produced in one day at [targetEff] %.
  static int calculate({
    required double machine,
    required double helper,
    required double reqSMV,
    required double workhrsDay,
    required double targetEff,
  }) {
    if (reqSMV <= 0 || workhrsDay <= 0) return 0;

    final double manpower = machine + helper;
    if (manpower <= 0) return 0;

    final double target = (60 / reqSMV) * manpower * workhrsDay;
    if (target.isNaN || target.isInfinite) return 0;

    final double prod = (target * targetEff) / 100;
    if (prod.isNaN || prod.isInfinite) return 0;

    return prod.round();
  }
}

/// One day row of the feasibility table.
class FeasibilityDay {
  final int days;
  final double targetEff;
  final int productionDay;
  final double totalproductionDay;
  final double utilizedhr;
  final double setupLosshr;
  final double totalTargetEff;
  final double totalutilizedhr;
  final double totalsetupLosshr;

  const FeasibilityDay({
    required this.days,
    required this.targetEff,
    required this.productionDay,
    required this.totalproductionDay,
    required this.utilizedhr,
    required this.setupLosshr,
    required this.totalTargetEff,
    required this.totalutilizedhr,
    required this.totalsetupLosshr,
  });
}

class FeasibilityResult {
  final List<FeasibilityDay> days;
  final double avgEff;
  final double totalProductionDay;
  final double totalUtilized;
  final double totalSetupLoss;
  final double updateeff;
  final double prodPerHr;
  final double avrprodDay;
  final double dayMachineCost;
  final double costMintk;
  final double costMindollar;
  final double dayLineCostMachineUse;
  final double antisetupdayline;
  final double concernStyle;
  final double concernSetupCost;
  final double totalProdCost;
  final double perPieceCost;
  final double breakevenCM;
  final double reqCM;
  final double profitLoss;

  const FeasibilityResult({
    required this.days,
    required this.avgEff,
    required this.totalProductionDay,
    required this.totalUtilized,
    required this.totalSetupLoss,
    required this.updateeff,
    required this.prodPerHr,
    required this.avrprodDay,
    required this.dayMachineCost,
    required this.costMintk,
    required this.costMindollar,
    required this.dayLineCostMachineUse,
    required this.antisetupdayline,
    required this.concernStyle,
    required this.concernSetupCost,
    required this.totalProdCost,
    required this.perPieceCost,
    required this.breakevenCM,
    required this.reqCM,
    required this.profitLoss,
  });

  /// Convert the day rows into your own model.
  List<D> mapDays<D>(D Function(FeasibilityDay day) toModel) =>
      days.map(toModel).toList();

  /// Same keys as the old `performCalculations` map ('subList' holds [FeasibilityDay]s).
  Map<String, dynamic> toMap() => {
        'subList': days,
        'avgEff': avgEff,
        'totalProductionDay': totalProductionDay,
        'totalUtilized': totalUtilized,
        'totalSetupLoss': totalSetupLoss,
        'updateeff': updateeff,
        'prodPerHr': prodPerHr,
        'avrprodDay': avrprodDay,
        'dayMachineCost': dayMachineCost,
        'costMintk': costMintk,
        'costMindollar': costMindollar,
        'dayLineCostMachineUse': dayLineCostMachineUse,
        'antisetupdayline': antisetupdayline,
        'concernStyle': concernStyle,
        'concernSetupCost': concernSetupCost,
        'totalProdCost': totalProdCost,
        'perPieceCost': perPieceCost,
        'breakevenCM': breakevenCM,
        'reqCM': reqCM,
        'profitLoss': profitLoss,
      };
}

class FeasibilityCalculator {
  /// Day-by-day line feasibility from plain numbers.
  static FeasibilityResult calculate({
    required double smvValue,
    required double machineValue,
    required double helper,
    required int totalQty,
    required int planLine,
    required List<int> dailyValues,
    required double additionalEff,
    required double dollarRate,
    required double prodCostPerMonth,
    required double workDaysInMonth,
    required double workhrsDay,
    required double projectedCM,
  }) {
    final int planLineQuantity = planLine != 0 ? (totalQty / planLine).toInt() : 0;

    final List<({int days, double eff, int production, double accumulated})> rows = [];
    double accumulatedProduction = 0;
    int dayCount = 0;
    final List<double> effValues = [];

    while (accumulatedProduction < planLineQuantity) {
      final effInt = (dayCount < 10) ? dailyValues[dayCount] : dailyValues.last;
      final double eff = effInt.toDouble();
      effValues.add(eff);

      final production = ProductiondayCalculator.calculate(
        machine: machineValue,
        helper: helper,
        reqSMV: smvValue,
        workhrsDay: workhrsDay,
        targetEff: eff,
      );
      if (production <= 0) break;

      final int remainingQty = planLineQuantity - accumulatedProduction.toInt();
      final int finalProd = (accumulatedProduction + production > planLineQuantity)
          ? remainingQty
          : production;

      accumulatedProduction += finalProd;
      rows.add((
        days: dayCount + 1,
        eff: eff,
        production: finalProd,
        accumulated: accumulatedProduction,
      ));

      dayCount++;
    }

    final double avgEff =
        safeDouble(effValues.fold(0.0, (a, b) => a + b) / effValues.length);
    final double updateeff = safeDouble(avgEff + additionalEff);
    final double prodPerHr =
        safeDouble(((60 / smvValue) * (machineValue + helper) * updateeff) / 100);
    final double avrprodDay = safeDouble(prodPerHr * workhrsDay);
    final double dayMachineCost = safeDouble(prodCostPerMonth / workDaysInMonth);
    final double costMintk = safeDouble(dayMachineCost / workhrsDay / 60);
    final double costMindollar = safeDouble(costMintk / dollarRate);
    final double dayLineCostMachineUse = safeDouble(dayMachineCost * machineValue);

    double totalUtilized = 0;
    double totalSetupLoss = 0;
    double totalProductionDay = 0;

    final hours = rows.map((r) {
      final double utilized = prodPerHr > 0 ? r.production / prodPerHr : 0;
      final double setupLoss = workhrsDay - utilized;
      totalUtilized += utilized;
      totalSetupLoss += setupLoss;
      totalProductionDay += r.production;
      return (utilized: utilized, setupLoss: setupLoss);
    }).toList();

    final days = [
      for (var i = 0; i < rows.length; i++)
        FeasibilityDay(
          days: rows[i].days,
          targetEff: rows[i].eff,
          productionDay: rows[i].production,
          totalproductionDay: totalProductionDay,
          utilizedhr: hours[i].utilized,
          setupLosshr: hours[i].setupLoss,
          totalTargetEff: avgEff,
          totalutilizedhr: totalUtilized,
          totalsetupLosshr: totalSetupLoss,
        ),
    ];

    final double antisetupdayline = safeDouble(totalSetupLoss / 10);
    final double concernStyle = safeDouble(antisetupdayline * planLine);
    final double concernSetupCost = safeDouble(concernStyle * dayLineCostMachineUse);
    final double totalProdCost =
        safeDouble((totalQty / avrprodDay + concernStyle) * dayLineCostMachineUse);
    final double perPieceCost = safeDouble(totalProdCost / totalQty);
    final double breakevenCM = safeDouble(perPieceCost / dollarRate);
    final double reqCM = safeDouble((42 * machineValue) / avrprodDay);
    final double profitLoss = safeDouble(projectedCM - reqCM);

    return FeasibilityResult(
      days: days,
      avgEff: avgEff,
      totalProductionDay: totalProductionDay,
      totalUtilized: totalUtilized,
      totalSetupLoss: totalSetupLoss,
      updateeff: updateeff,
      prodPerHr: prodPerHr,
      avrprodDay: avrprodDay,
      dayMachineCost: dayMachineCost,
      costMintk: costMintk,
      costMindollar: costMindollar,
      dayLineCostMachineUse: dayLineCostMachineUse,
      antisetupdayline: antisetupdayline,
      concernStyle: concernStyle,
      concernSetupCost: concernSetupCost,
      totalProdCost: totalProdCost,
      perPieceCost: perPieceCost,
      breakevenCM: breakevenCM,
      reqCM: reqCM,
      profitLoss: profitLoss,
    );
  }

  static FeasibilityResult forProduct<P, E, C>({
    required P product,
    required CostSheetAdapter<P> productAdapter,
    required List<E> efficiencyReqs,
    required EfficiencyAdapter<E> efficiencyAdapter,
    required List<C> changeReqs,
    required ChangeAdapter<C> changeAdapter,
  }) {
    final double smvValue = productAdapter.smv(product);
    final double machineValue = productAdapter.totalMC(product);
    final int qty = productAdapter.qty(product);
    final int pack = productAdapter.pack(product);
    final int plannedLine = productAdapter.plannedLine(product);
    final C? change = changeReqs.isNotEmpty ? changeReqs.last : null;

    return calculate(
      smvValue: smvValue,
      machineValue: machineValue,
      helper: machineValue * 0.25,
      totalQty: qty * (pack > 0 ? pack : 1),
      planLine: plannedLine > 0 ? plannedLine : 1,
      dailyValues: efficiencyAdapter.dailyValuesFor(smvValue, efficiencyReqs),
      additionalEff: productAdapter.additionalEff(product),
      dollarRate: change == null ? 0 : changeAdapter.dollarRate(change),
      prodCostPerMonth: change == null ? 0 : changeAdapter.prodCostMachinePerMonth(change),
      workDaysInMonth: change == null ? 0 : changeAdapter.workDayMonth(change),
      workhrsDay: change == null ? 0 : changeAdapter.workHrsDay(change),
      projectedCM: safeDouble(productAdapter.cm(product)),
    );
  }

  /// Same as merchant's `performOrderCalculations(buildOrderCalculationInput(...))`.
  static FeasibilityResult forOrderInput<P, E, C>({
    required P product,
    required CostSheetAdapter<P> productAdapter,
    required List<E> efficiencyReqs,
    required EfficiencyAdapter<E> efficiencyAdapter,
    required List<C> changeReqs,
    required ChangeAdapter<C> changeAdapter,
  }) {
    final double smvValue = safeDouble(productAdapter.smv(product));
    final double machineValue = safeDouble(productAdapter.totalMC(product));
    final int qty = productAdapter.qty(product);
    final int pack = productAdapter.pack(product);
    final C? change = changeReqs.isNotEmpty ? changeReqs.last : null;

    return calculate(
      smvValue: smvValue,
      machineValue: machineValue,
      helper: safeDouble(machineValue * 0.25),
      totalQty: qty * (pack > 0 ? pack : 1),
      planLine: productAdapter.plannedLine(product),
      dailyValues: efficiencyAdapter.dailyValuesFor(smvValue, efficiencyReqs),
      additionalEff: safeDouble(productAdapter.additionalEff(product)),
      dollarRate: safeDouble(change == null ? 0 : changeAdapter.dollarRate(change)),
      prodCostPerMonth:
          safeDouble(change == null ? 0 : changeAdapter.prodCostMachinePerMonth(change)),
      workDaysInMonth: safeDouble(change == null ? 0 : changeAdapter.workDayMonth(change)),
      workhrsDay: safeDouble(change == null ? 0 : changeAdapter.workHrsDay(change)),
      projectedCM: safeDouble(productAdapter.cm(product)),
    );
  }
}

Map<String, dynamic> buildOrderCalculationInput<P, E, C>({
  required P product,
  required CostSheetAdapter<P> productAdapter,
  required List<E> efficiencyReqs,
  required EfficiencyAdapter<E> efficiencyAdapter,
  required List<C> changeReqs,
  required ChangeAdapter<C> changeAdapter,
}) {
  final double smvValue = safeDouble(productAdapter.smv(product));
  final double machineValue = safeDouble(productAdapter.totalMC(product));
  final double helper = safeDouble(machineValue * 0.25);
  final int qty = productAdapter.qty(product);
  final int pack = productAdapter.pack(product);
  final int totalQty = qty * (pack > 0 ? pack : 1);

  E? matchedEff;
  for (final e in efficiencyReqs) {
    if (smvValue >= efficiencyAdapter.minSMV(e) && smvValue <= efficiencyAdapter.maxSMV(e)) {
      matchedEff = e;
      break;
    }
  }
  final C? matchedChange = changeReqs.isNotEmpty ? changeReqs.last : null;

  return {
    'smvValue': smvValue,
    'machineValue': machineValue,
    'helper': helper,
    'totalQty': totalQty,
    'planLine': productAdapter.plannedLine(product),
    'dailyValues': efficiencyAdapter.dailyValuesFor(smvValue, efficiencyReqs),
    'additionalEff': safeDouble(productAdapter.additionalEff(product)),
    'dollarRate': safeDouble(matchedChange == null ? 0 : changeAdapter.dollarRate(matchedChange)),
    'prodCostPerMonth': safeDouble(
        matchedChange == null ? 0 : changeAdapter.prodCostMachinePerMonth(matchedChange)),
    'workDaysInMonth':
        safeDouble(matchedChange == null ? 0 : changeAdapter.workDayMonth(matchedChange)),
    'workhrsDay': safeDouble(matchedChange == null ? 0 : changeAdapter.workHrsDay(matchedChange)),
    'projectedCM': safeDouble(productAdapter.cm(product)),
    'matchedEff': matchedEff,
    'matchedChange': matchedChange,
  };
}

Map<String, dynamic> performOrderCalculations(Map<String, dynamic> input) {
  return FeasibilityCalculator.calculate(
    smvValue: input['smvValue'],
    machineValue: input['machineValue'],
    helper: input['helper'],
    totalQty: input['totalQty'],
    planLine: input['planLine'],
    dailyValues: List<int>.from(input['dailyValues']),
    additionalEff: input['additionalEff'],
    dollarRate: input['dollarRate'],
    prodCostPerMonth: input['prodCostPerMonth'],
    workDaysInMonth: input['workDaysInMonth'],
    workhrsDay: input['workhrsDay'],
    projectedCM: input['projectedCM'] ?? 0.0,
  ).toMap();
}
