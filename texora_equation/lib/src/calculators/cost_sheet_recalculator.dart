import '../adapters/cost_sheet_adapter.dart';
import '../adapters/efficiency_adapter.dart';
import 'cost_calculators.dart';
import 'feasibility_calculators.dart';

/// Persists the recalculated product (e.g. `syncHelper.saveModel(...)`).
typedef SaveProductCallback<P> = Future<void> Function(P product);

/// Full costsheet recalculation (same steps as merchant's
/// `RecalculationService.recalculateProduct`) for any product model.
///
/// ```dart
/// final recalculator = CostSheetRecalculator<CostProductModel,
///     EfficiencyReqModel, ChangeModel>(
///   product: costProductAdapter,
///   efficiency: efficiencyAdapter,
///   change: changeAdapter,
/// );
/// final updated = recalculator.recalculate(product,
///     efficiencyReqs: effReqs, changeReqs: changeReqs);
/// ```
/// Σ approved cost with wastage of all material sections
/// (merchant's `TotalDirectCostCalculator.calculateTotalApprovedCost`).
class TotalDirectCostCalculator {
  static double calculate<P>(P product, CostSheetAdapter<P> adapter) {
    double of(MaterialSection<P, dynamic>? s) => s?.directCost(product) ?? 0.0;
    final double total = of(adapter.fabrics) +
        of(adapter.trims) +
        of(adapter.packing) +
        of(adapter.other) +
        of(adapter.mis);
    return total == 0.0 ? 0.0 : total;
  }
}

/// Σ totalPiValue of fabric + mis + other + packing + trim
/// (merchant's `TotalPiValueCalculator.recalculateTotalPiValueAll`; put the
/// value into your model with `copyWith(totalPiValueAll: ...)`).
class TotalPiValueCalculator {
  static double calculate<P>(P product, CostSheetAdapter<P> adapter) {
    double of(MaterialSection<P, dynamic>? s) => s?.totalPiValue(product) ?? 0.0;
    return of(adapter.fabrics) +
        of(adapter.mis) +
        of(adapter.other) +
        of(adapter.packing) +
        of(adapter.trims);
  }
}

/// Merchant's `AvgProductionCalculatorWithEff.calculate` (avrprodDay).
class AvgProductionCalculatorWithEff {
  static double calculate<P, E, C>({
    required P product,
    required CostSheetAdapter<P> productAdapter,
    required List<E> efficiencyReqs,
    required EfficiencyAdapter<E> efficiencyAdapter,
    required List<C> changeReqs,
    required ChangeAdapter<C> changeAdapter,
  }) {
    return FeasibilityCalculator.forProduct<P, E, C>(
      product: product,
      productAdapter: productAdapter,
      efficiencyReqs: efficiencyReqs,
      efficiencyAdapter: efficiencyAdapter,
      changeReqs: changeReqs,
      changeAdapter: changeAdapter,
    ).avrprodDay;
  }
}

class CostSheetRecalculator<P, E, C> {
  final CostSheetAdapter<P> product;
  final EfficiencyAdapter<E> efficiency;
  final ChangeAdapter<C> change;

  const CostSheetRecalculator({
    required this.product,
    required this.efficiency,
    required this.change,
  });

  /// Calculates every value and returns your updated model.
  P recalculate(
    P model, {
    required List<E> efficiencyReqs,
    required List<C> changeReqs,
  }) {
    return calculate(model, efficiencyReqs: efficiencyReqs, changeReqs: changeReqs).$1;
  }

  /// [recalculate], then saves through [onSave]. The save error is rethrown
  /// so the UI can show it.
  Future<P> recalculateAndSave(
    P model, {
    required List<E> efficiencyReqs,
    required List<C> changeReqs,
    required SaveProductCallback<P> onSave,
  }) async {
    final updated =
        recalculate(model, efficiencyReqs: efficiencyReqs, changeReqs: changeReqs);
    await onSave(updated);
    return updated;
  }

  /// Returns the updated model and the raw [CostSheetResult].
  (P, CostSheetResult) calculate(
    P model, {
    required List<E> efficiencyReqs,
    required List<C> changeReqs,
  }) {
    final a = product;
    final apply = a.applyResult;
    if (apply == null) {
      throw StateError('CostSheetAdapter<$P>.applyResult is required for recalculation');
    }

    final int totalQty = a.qty(model);
    final double fob = a.fob(model);
    final double totalMC = a.totalMC(model);
    final int pack = a.pack(model);

    // Step 0: masterLc from fob × qty before any sub-calculation uses it
    final double masterLc = fob * totalQty;

    // Step 1: materials — updated item lists are written into the model
    var updated = model;
    MaterialSectionSummary section(MaterialSection<P, dynamic>? s) {
      if (s == null) return MaterialSectionSummary.empty;
      final (next, summary) = s.recalculate(updated, totalQty, masterLc);
      updated = next;
      return summary;
    }

    final fabric = section(a.fabrics);
    final trim = section(a.trims);
    final packing = section(a.packing);
    final other = section(a.other);
    final mis = section(a.mis);

    // Step 2: direct cost
    final double directCost = TotalDirectCostCalculator.calculate(updated, a);

    // Step 3–7: finance, commission, total cost, CM, CM %, EPM
    final double finance =
        FinanceCalculator.calculate(fob: fob, commercial: a.commercial(model));
    final double commision =
        CommisionCalculator.calculate(fob: fob, buying: a.buying(model));
    final double totalCost = TotalCostCalculator.calculate(
      directCost: directCost,
      finance: finance,
      commision: commision,
    );
    final double cm = NormalCMCalculator.calculate(fob: fob, totalCost: totalCost);
    final double cmPercent = CMPercentCalculator.calculate(cm: cm, fob: fob);
    final double epm = EPMCalculator.calculate(cm: cm, smv: a.smv(model));

    // Step 8: avg production (feasibility)
    final double avgProduction = AvgProductionCalculatorWithEff.calculate<P, E, C>(
      product: model,
      productAdapter: a,
      efficiencyReqs: efficiencyReqs,
      efficiencyAdapter: efficiency,
      changeReqs: changeReqs,
      changeAdapter: change,
    );

    // Step 9–11: CM earned, MC cost, production days
    final double totalCmEarn =
        TotalCmEarnedCalculator.calculate(cm: cm, avgProduction: avgProduction);
    final double mcCost = McCostCalculator.calculate(
      totalCmEarn: totalCmEarn,
      totalMC: totalMC,
      pack: pack,
    );
    final double? productionDays = ProductionDaysCalculator.calculate(
      qty: totalQty,
      plannedLine: a.plannedLine(model),
      avgProduction: avgProduction,
    );

    // Step 12: phase one
    final phaseOne = PhaseOne(
      fob: fob,
      totalQty: totalQty,
      finance: finance,
      commission: commision,
      fabricTotalProj: fabric.totalProjectedSum,
      packTotalProj: packing.totalProjectedSum,
      trimTotalProj: trim.totalProjectedSum,
      misTotalProj: mis.totalProjectedSum,
      otherTotalProj: other.totalProjectedSum,
    );

    // Step 13: phase two (PI values)
    final double totalPiValueAll = TotalPiValueCalculator.calculate(updated, a);
    final double totalCmValuePtwo = PhaseTwoCalculator.totalCmValuePtwo(
      masterLc: phaseOne.masterLc,
      totalPiValueAll: totalPiValueAll,
      totalCommercial: phaseOne.totalCommercial,
      buyingComission: phaseOne.buyingCommission,
    );
    final double perPcsCmPtwo =
        PhaseTwoCalculator.perPcsCmPtwo(totalCmValuePtwo: totalCmValuePtwo, qty: totalQty);

    final result = CostSheetResult(
      masterLc: phaseOne.masterLc,
      directCost: directCost,
      finance: finance,
      commision: commision,
      totalCost: totalCost,
      cm: cm,
      cmPercent: cmPercent,
      epm: epm,
      avgProduction: avgProduction,
      totalCmEarn: totalCmEarn,
      mcCost: mcCost,
      productionDays: productionDays,
      // Step 14: monthly machine cost
      machineCost: MachineCostMonthCalculator.calculate(mcCost: mcCost),
      totalRawMat: phaseOne.totalRawMat,
      totalCommercial: phaseOne.totalCommercial,
      buyingComission: phaseOne.buyingCommission,
      totalCmValue: phaseOne.totalCm,
      perPcsCm: phaseOne.perPcsCm,
      perDznCm: phaseOne.perDznCm,
      totalPiValueAll: totalPiValueAll,
      totalCmValuePtwo: totalCmValuePtwo,
      perPcsCmPtwo: perPcsCmPtwo,
      perDznCmPtwo:
          PhaseTwoCalculator.perDznCmPtwo(totalCmValuePtwo: totalCmValuePtwo, qty: totalQty),
      totalCmEarnPtwo: PhaseTwoCalculator.totalCmEarn(
          perPcsCmPtwo: perPcsCmPtwo, avgProduction: avgProduction),
      cmPercentPtwo: PhaseTwoCalculator.cmPercent(perPcsCmPtwo: perPcsCmPtwo, fob: fob),
      mcCostPtwo: PhaseTwoCalculator.mcCostPtwo(
        perPcsCmPtwo: perPcsCmPtwo,
        avgProduction: avgProduction,
        totalMC: totalMC,
        pack: pack,
      ),
      fabric: fabric,
      trim: trim,
      packing: packing,
      other: other,
      mis: mis,
    );

    // Step 15: your copyWith
    return (apply(updated, result), result);
  }
}
