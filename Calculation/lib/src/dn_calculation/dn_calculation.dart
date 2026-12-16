import '../calculator/cost_sheet_calculator.dart';
import '../calculator/cost_sheet_results.dart';
import '../models/change_model.dart';
import '../models/cost_product_model.dart';
import '../models/efficiency_req_model.dart';
import '../models/fabric_model.dart';
import '../models/feasibility_model.dart';
import '../models/feasibilitysub_model.dart';
import '../models/m_model.dart';
import '../models/other_model.dart';
import '../models/packing_model.dart';
import '../models/set_model.dart';
import '../models/trim_model.dart';
import '../regular_calculation/regular_calculation.dart';

/// DN (debit note) cost sheet.
///
/// The DN cost sheet reuses most of the regular cost sheet but differs in
/// some steps — those differences haven't been provided yet. Until they
/// are, every method here delegates to [RegularCalculation] unchanged, so
/// this class is fully usable today (same numbers as regular). As DN-specific
/// formulas are confirmed, swap the relevant method's body to the DN math —
/// one method at a time — without touching anything else here or in
/// [RegularCalculation].
class DnCalculation implements CostSheetCalculator {
  final RegularCalculation _regular = RegularCalculation();

  @override
  double safeDouble(double? value) => _regular.safeDouble(value);

  @override
  int safeInt(dynamic value, {int fallback = 0}) =>
      _regular.safeInt(value, fallback: fallback);

  @override
  int calculateProductionday(
    FeasibilityModel feasibility,
    FeasibilitySubModel subModel,
  ) =>
      _regular.calculateProductionday(feasibility, subModel);

  @override
  Map<String, dynamic> performOrderCalculations(Map<String, dynamic> input) =>
      _regular.performOrderCalculations(input);

  @override
  Map<String, dynamic> performCalculations({
    required CostProductModel product,
    required EfficiencyReqModel matchedEfficiency,
    required ChangeModel change,
  }) =>
      _regular.performCalculations(
        product: product,
        matchedEfficiency: matchedEfficiency,
        change: change,
      );

  @override
  Map<String, dynamic> buildOrderCalculationInput({
    required CostProductModel product,
    required List<EfficiencyReqModel> efficiencyReqs,
    required List<ChangeModel> changeReqs,
  }) =>
      _regular.buildOrderCalculationInput(
        product: product,
        efficiencyReqs: efficiencyReqs,
        changeReqs: changeReqs,
      );

  @override
  double calculateFabricApprovedCostWithWastage(FabricItem fabric) =>
      _regular.calculateFabricApprovedCostWithWastage(fabric);

  @override
  double calculateTrimApprovedCostWithWastage(TremItem trim) =>
      _regular.calculateTrimApprovedCostWithWastage(trim);

  @override
  double calculatePackingApprovedCostWithWastage(PackingModel pack) =>
      _regular.calculatePackingApprovedCostWithWastage(pack);

  @override
  double calculateTotalApprovedCost({
    required List<FabricItem> fabrics,
    required List<TremItem> trims,
    required List<PackingModel> packs,
    required List<OtherChargeModel> other,
    required List<MiscellaneousModel> mis,
  }) =>
      _regular.calculateTotalApprovedCost(
        fabrics: fabrics,
        trims: trims,
        packs: packs,
        other: other,
        mis: mis,
      );

  @override
  double calculateTargetPercent(SetModel model) =>
      _regular.calculateTargetPercent(model);

  @override
  double calculateTargetEfficiency(
          CostProductModel product, SetModel setModel, double targetPercent) =>
      _regular.calculateTargetEfficiency(product, setModel, targetPercent);

  @override
  double avgEfficiency(int orderQty, double smv, double dailyTargetFactor) =>
      _regular.avgEfficiency(orderQty, smv, dailyTargetFactor);

  @override
  double calculateTargetValue(double targetPercent, double efficiency) =>
      _regular.calculateTargetValue(targetPercent, efficiency);

  @override
  double calculateReqDays({
    required int quantity,
    required double targetPercent,
    required double efficiency,
  }) =>
      _regular.calculateReqDays(
        quantity: quantity,
        targetPercent: targetPercent,
        efficiency: efficiency,
      );

  @override
  double calculateTargetCM(SetModel set, double targetPercent, double efficiency) =>
      _regular.calculateTargetCM(set, targetPercent, efficiency);

  @override
  double calculateTotalTargetCM(
    List<SetModel> sets,
    double targetPercent,
    double efficiency,
  ) =>
      _regular.calculateTotalTargetCM(sets, targetPercent, efficiency);

  @override
  double calculateNormalTotalTargetCM(CostProductModel product) =>
      _regular.calculateNormalTotalTargetCM(product);

  @override
  double calculateRequiredCM(CostProductModel product, SetModel setModel) =>
      _regular.calculateRequiredCM(product, setModel);

  @override
  double calculateTotalCost(CostProductModel model) =>
      _regular.calculateTotalCost(model);

  /// DN required CM (reqCM), per the DN cost sheet formula.
  ///
  /// Inputs are all reused from existing fields — no new user-input fields:
  /// - `product.totalMC` — Number of Machine
  /// - `product.smv` — SMV
  /// - `product.mcCost` — Machine Cost (user-entered)
  /// - avgEff — average efficiency pulled from the learning-curve table via
  ///   [buildOrderCalculationInput]/[performOrderCalculations] (NOT
  ///   re-simulated here; this reuses the existing day-by-day loop in
  ///   [RegularCalculation]/order_calculation.dart).
  ///
  /// ```
  /// helper (Supporting Man Power)   = product.totalMC * 0.25
  /// hundredPercentProduction        = (60 / product.smv) * (product.totalMC + helper) * 10
  /// productionAsPerLearningCurve    = hundredPercentProduction * (avgEff / 100)
  /// reqCM                           = (product.totalMC * product.mcCost) / productionAsPerLearningCurve
  /// ```
  double calculateDnReqCM({
    required CostProductModel product,
    required List<EfficiencyReqModel> efficiencyReqs,
    required List<ChangeModel> changeReqs,
  }) {
    final double smv = product.smv;
    if (smv == 0) return 0.0;

    final input = buildOrderCalculationInput(
      product: product,
      efficiencyReqs: efficiencyReqs,
      changeReqs: changeReqs,
    );
    final result = performOrderCalculations(input);
    final double avgEff = (result['avgEff'] ?? 0.0).toDouble();

    final double numberOfMachine = product.totalMC;
    final double mcCost = product.mcCost;
    final double helper = numberOfMachine * 0.25;

    final double hundredPercentProduction =
        (60 / smv) * (numberOfMachine + helper) * 10;

    final double productionAsPerLearningCurve =
        hundredPercentProduction * (avgEff / 100);

    if (productionAsPerLearningCurve == 0) return 0.0;

    return (numberOfMachine * mcCost) / productionAsPerLearningCurve;
  }

  /// DN FOB.
  ///
  /// ```
  /// fob = reqCM + product.directCost + product.finance + product.commision
  /// ```
  /// `directCost` (Materials Cost), `finance` (Commercial Cost), and
  /// `commision` (Buying Commission) are reused as-is — already computed by
  /// the regular flow, not recalculated here.
  double calculateDnFob({
    required CostProductModel product,
    required List<EfficiencyReqModel> efficiencyReqs,
    required List<ChangeModel> changeReqs,
  }) {
    final double reqCM = calculateDnReqCM(
      product: product,
      efficiencyReqs: efficiencyReqs,
      changeReqs: changeReqs,
    );

    return reqCM + product.directCost + product.finance + product.commision;
  }

  @override
  double calculateCM(CostProductModel model) => _regular.calculateCM(model);

  @override
  double calculateFinance(CostProductModel model) =>
      _regular.calculateFinance(model);

  @override
  CostProductModel recalculateTotalPiValueAll(CostProductModel model) =>
      _regular.recalculateTotalPiValueAll(model);

  @override
  double calculateCommission(CostProductModel model) =>
      _regular.calculateCommission(model);

  @override
  double calculateMonthlyMachineCost(CostProductModel model) =>
      _regular.calculateMonthlyMachineCost(model);

  @override
  double calculateCMPercent({required double cm, required double fob}) =>
      _regular.calculateCMPercent(cm: cm, fob: fob);

  @override
  double calculateEPM(CostProductModel model) => _regular.calculateEPM(model);

  @override
  double? calculateProductionDays(CostProductModel product) =>
      _regular.calculateProductionDays(product);

  @override
  double? calculateAvgProductionPerLineCustomValue(List<SetModel> models) =>
      _regular.calculateAvgProductionPerLineCustomValue(models);

  @override
  double? calculateNormalizedEfficiency(CostProductModel product) =>
      _regular.calculateNormalizedEfficiency(product);

  @override
  double avgEfficiencyByItemSets(
          int orderQty, double smv, double dailyTargetFactor) =>
      _regular.avgEfficiencyByItemSets(orderQty, smv, dailyTargetFactor);

  @override
  double? calculateAvgProductionPerLine(CostProductModel product) =>
      _regular.calculateAvgProductionPerLine(product);

  @override
  double calculateAvgProductionWithEff({
    required CostProductModel product,
    required List<EfficiencyReqModel> efficiencyReqs,
    required List<ChangeModel> changeReqs,
  }) =>
      _regular.calculateAvgProductionWithEff(
        product: product,
        efficiencyReqs: efficiencyReqs,
        changeReqs: changeReqs,
      );

  @override
  int calculateTotalMisRequirement({
    required double yy,
    required double price,
    required double wastage,
    required int totalQty,
  }) =>
      _regular.calculateTotalMisRequirement(
        yy: yy,
        price: price,
        wastage: wastage,
        totalQty: totalQty,
      );

  @override
  double calculateTotalProjectedAmount({
    required double price,
    required int totalReq,
  }) =>
      _regular.calculateTotalProjectedAmount(price: price, totalReq: totalReq);

  @override
  double calculateProjectedAmountPercent({
    required double totalProjectedAmount,
    required double masterLc,
  }) =>
      _regular.calculateProjectedAmountPercent(
        totalProjectedAmount: totalProjectedAmount,
        masterLc: masterLc,
      );

  @override
  double calculateLineItemTotalCost({
    required double yy,
    required double price,
  }) =>
      _regular.calculateLineItemTotalCost(yy: yy, price: price);

  @override
  double calculateTotalCmEarned(CostProductModel model) =>
      _regular.calculateTotalCmEarned(model);

  @override
  double calculateMcCost(CostProductModel model) =>
      _regular.calculateMcCost(model);

  @override
  CostProductModel recalculateTotalCmValuePtwo(CostProductModel model) =>
      _regular.recalculateTotalCmValuePtwo(model);

  @override
  double perPcsCmPtwo(CostProductModel model) => _regular.perPcsCmPtwo(model);

  @override
  double perDznCmPtwo(CostProductModel model) => _regular.perDznCmPtwo(model);

  @override
  double totalCmEarnPtwo(CostProductModel model) =>
      _regular.totalCmEarnPtwo(model);

  @override
  double cmPercentPtwo(CostProductModel model) =>
      _regular.cmPercentPtwo(model);

  @override
  double mcCostPtwo(CostProductModel model) => _regular.mcCostPtwo(model);

  @override
  PhaseOneResult calculatePhaseOne({
    required CostProductModel product,
    required int totalQty,
    required double directCostVal,
    required double updatedFinance,
    required double commission,
    required double fabricTotalProj,
    required double packTotalProj,
    required double trimTotalProj,
    required double misTotalProj,
    required double otherTotalProj,
  }) =>
      _regular.calculatePhaseOne(
        product: product,
        totalQty: totalQty,
        directCostVal: directCostVal,
        updatedFinance: updatedFinance,
        commission: commission,
        fabricTotalProj: fabricTotalProj,
        packTotalProj: packTotalProj,
        trimTotalProj: trimTotalProj,
        misTotalProj: misTotalProj,
        otherTotalProj: otherTotalProj,
      );

  @override
  double fabricTotalReqQty(List<FabricItem> items) =>
      _regular.fabricTotalReqQty(items);

  @override
  double packingTotalReqQty(List<PackingModel> items) =>
      _regular.packingTotalReqQty(items);

  @override
  double trimTotalReqQty(List<TremItem> items) =>
      _regular.trimTotalReqQty(items);

  @override
  double misTotalReqQty(List<MiscellaneousModel> items) =>
      _regular.misTotalReqQty(items);

  @override
  double otherTotalReqQty(List<OtherChargeModel> items) =>
      _regular.otherTotalReqQty(items);

  @override
  double fabricTotalProjected(List<FabricItem> items) =>
      _regular.fabricTotalProjected(items);

  @override
  double packingTotalProjected(List<PackingModel> items) =>
      _regular.packingTotalProjected(items);

  @override
  double trimTotalProjected(List<TremItem> items) =>
      _regular.trimTotalProjected(items);

  @override
  double misTotalProjected(List<MiscellaneousModel> items) =>
      _regular.misTotalProjected(items);

  @override
  double otherTotalProjected(List<OtherChargeModel> items) =>
      _regular.otherTotalProjected(items);

  @override
  double fabricTotalCost(List<FabricItem> items) =>
      _regular.fabricTotalCost(items);

  @override
  double packingTotalCost(List<PackingModel> items) =>
      _regular.packingTotalCost(items);

  @override
  double trimTotalCost(List<TremItem> items) => _regular.trimTotalCost(items);

  @override
  double misTotalCost(List<MiscellaneousModel> items) =>
      _regular.misTotalCost(items);

  @override
  double otherTotalCost(List<OtherChargeModel> items) =>
      _regular.otherTotalCost(items);

  @override
  double? fabricAvgMatPrice(List<FabricItem> items) =>
      _regular.fabricAvgMatPrice(items);

  @override
  double? packingAvgMatPrice(List<PackingModel> items) =>
      _regular.packingAvgMatPrice(items);

  @override
  double? trimAvgMatPrice(List<TremItem> items) =>
      _regular.trimAvgMatPrice(items);

  @override
  double? misAvgMatPrice(List<MiscellaneousModel> items) =>
      _regular.misAvgMatPrice(items);

  @override
  double? otherAvgMatPrice(List<OtherChargeModel> items) =>
      _regular.otherAvgMatPrice(items);

  @override
  double? fabricSingleUnitPrice(double totalProj, int qty) =>
      _regular.fabricSingleUnitPrice(totalProj, qty);

  @override
  double? packingSingleUnitPrice(double totalProj, int qty) =>
      _regular.packingSingleUnitPrice(totalProj, qty);

  @override
  double? trimSingleUnitPrice(double totalProj, int qty) =>
      _regular.trimSingleUnitPrice(totalProj, qty);

  @override
  double? misSingleUnitPrice(double totalProj, int qty) =>
      _regular.misSingleUnitPrice(totalProj, qty);

  @override
  double? otherSingleUnitPrice(double totalProj, int qty) =>
      _regular.otherSingleUnitPrice(totalProj, qty);

  @override
  LineItemRecalculationResult<FabricItem> recalculateFabrics({
    required CostProductModel product,
  }) =>
      _regular.recalculateFabrics(product: product);

  @override
  LineItemRecalculationResult<TremItem> recalculateTrims({
    required CostProductModel product,
  }) =>
      _regular.recalculateTrims(product: product);

  @override
  LineItemRecalculationResult<PackingModel> recalculatePacking({
    required CostProductModel product,
  }) =>
      _regular.recalculatePacking(product: product);

  @override
  LineItemRecalculationResult<OtherChargeModel> recalculateOther({
    required CostProductModel product,
  }) =>
      _regular.recalculateOther(product: product);

  @override
  LineItemRecalculationResult<MiscellaneousModel> recalculateMisc({
    required CostProductModel product,
  }) =>
      _regular.recalculateMisc(product: product);
}
