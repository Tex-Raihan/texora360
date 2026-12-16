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

/// Sentinel placeholder value every numeric output in [DummyCalculation]
/// returns, so dummy output is visually obvious and never confusable with a
/// real, legitimately-zero result.
const double _kDummyValue = -95.0;
const int _kDummyIntValue = -95;

/// Trivial, deterministic stand-in for [RegularCalculation] / [DnCalculation].
///
/// Every method returns a fixed sentinel placeholder ([_kDummyValue] /
/// [_kDummyIntValue], or the input model/list unchanged where a model/list
/// must be returned) without doing any real math. Useful for UI
/// development/testing when you want predictable, obviously-fake output.
class DummyCalculation implements CostSheetCalculator {
  @override
  double safeDouble(double? value) => _kDummyValue;

  @override
  int safeInt(dynamic value, {int fallback = 0}) => _kDummyIntValue;

  @override
  int calculateProductionday(
    FeasibilityModel feasibility,
    FeasibilitySubModel subModel,
  ) =>
      _kDummyIntValue;

  @override
  Map<String, dynamic> performOrderCalculations(Map<String, dynamic> input) =>
      _dummyFeasibilityResult;

  @override
  Map<String, dynamic> performCalculations({
    required CostProductModel product,
    required EfficiencyReqModel matchedEfficiency,
    required ChangeModel change,
  }) =>
      _dummyFeasibilityResult;

  @override
  Map<String, dynamic> buildOrderCalculationInput({
    required CostProductModel product,
    required List<EfficiencyReqModel> efficiencyReqs,
    required List<ChangeModel> changeReqs,
  }) =>
      const {};

  static const Map<String, dynamic> _dummyFeasibilityResult = {
    'subList': <FeasibilitySubModel>[],
    'avgEff': _kDummyValue,
    'totalProductionDay': _kDummyValue,
    'totalUtilized': _kDummyValue,
    'totalSetupLoss': _kDummyValue,
    'updateeff': _kDummyValue,
    'prodPerHr': _kDummyValue,
    'avrprodDay': _kDummyValue,
    'dayMachineCost': _kDummyValue,
    'costMintk': _kDummyValue,
    'costMindollar': _kDummyValue,
    'dayLineCostMachineUse': _kDummyValue,
    'antisetupdayline': _kDummyValue,
    'concernStyle': _kDummyValue,
    'concernSetupCost': _kDummyValue,
    'totalProdCost': _kDummyValue,
    'perPieceCost': _kDummyValue,
    'breakevenCM': _kDummyValue,
    'reqCM': _kDummyValue,
    'profitLoss': _kDummyValue,
  };

  @override
  double calculateFabricApprovedCostWithWastage(FabricItem fabric) =>
      _kDummyValue;

  @override
  double calculateTrimApprovedCostWithWastage(TremItem trim) => _kDummyValue;

  @override
  double calculatePackingApprovedCostWithWastage(PackingModel pack) =>
      _kDummyValue;

  @override
  double calculateTotalApprovedCost({
    required List<FabricItem> fabrics,
    required List<TremItem> trims,
    required List<PackingModel> packs,
    required List<OtherChargeModel> other,
    required List<MiscellaneousModel> mis,
  }) =>
      _kDummyValue;

  @override
  double calculateTargetPercent(SetModel model) => _kDummyValue;

  @override
  double calculateTargetEfficiency(
          CostProductModel product, SetModel setModel, double targetPercent) =>
      _kDummyValue;

  @override
  double avgEfficiency(int orderQty, double smv, double dailyTargetFactor) =>
      _kDummyValue;

  @override
  double calculateTargetValue(double targetPercent, double efficiency) =>
      _kDummyValue;

  @override
  double calculateReqDays({
    required int quantity,
    required double targetPercent,
    required double efficiency,
  }) =>
      _kDummyValue;

  @override
  double calculateTargetCM(SetModel set, double targetPercent, double efficiency) =>
      _kDummyValue;

  @override
  double calculateTotalTargetCM(
    List<SetModel> sets,
    double targetPercent,
    double efficiency,
  ) =>
      _kDummyValue;

  @override
  double calculateNormalTotalTargetCM(CostProductModel product) =>
      _kDummyValue;

  @override
  double calculateRequiredCM(CostProductModel product, SetModel setModel) =>
      _kDummyValue;

  @override
  double calculateTotalCost(CostProductModel model) => _kDummyValue;

  @override
  double calculateCM(CostProductModel model) => _kDummyValue;

  @override
  double calculateFinance(CostProductModel model) => _kDummyValue;

  @override
  CostProductModel recalculateTotalPiValueAll(CostProductModel model) =>
      model;

  @override
  double calculateCommission(CostProductModel model) => _kDummyValue;

  @override
  double calculateMonthlyMachineCost(CostProductModel model) => _kDummyValue;

  @override
  double calculateCMPercent({required double cm, required double fob}) =>
      _kDummyValue;

  @override
  double calculateEPM(CostProductModel model) => _kDummyValue;

  @override
  double? calculateProductionDays(CostProductModel product) => _kDummyValue;

  @override
  double? calculateAvgProductionPerLineCustomValue(List<SetModel> models) =>
      _kDummyValue;

  @override
  double? calculateNormalizedEfficiency(CostProductModel product) =>
      _kDummyValue;

  @override
  double avgEfficiencyByItemSets(
          int orderQty, double smv, double dailyTargetFactor) =>
      _kDummyValue;

  @override
  double? calculateAvgProductionPerLine(CostProductModel product) =>
      _kDummyValue;

  @override
  double calculateAvgProductionWithEff({
    required CostProductModel product,
    required List<EfficiencyReqModel> efficiencyReqs,
    required List<ChangeModel> changeReqs,
  }) =>
      _kDummyValue;

  @override
  int calculateTotalMisRequirement({
    required double yy,
    required double price,
    required double wastage,
    required int totalQty,
  }) =>
      _kDummyIntValue;

  @override
  double calculateTotalProjectedAmount({
    required double price,
    required int totalReq,
  }) =>
      _kDummyValue;

  @override
  double calculateProjectedAmountPercent({
    required double totalProjectedAmount,
    required double masterLc,
  }) =>
      _kDummyValue;

  @override
  double calculateLineItemTotalCost({
    required double yy,
    required double price,
  }) =>
      _kDummyValue;

  @override
  double calculateTotalCmEarned(CostProductModel model) => _kDummyValue;

  @override
  double calculateMcCost(CostProductModel model) => _kDummyValue;

  @override
  CostProductModel recalculateTotalCmValuePtwo(CostProductModel model) =>
      model;

  @override
  double perPcsCmPtwo(CostProductModel model) => _kDummyValue;

  @override
  double perDznCmPtwo(CostProductModel model) => _kDummyValue;

  @override
  double totalCmEarnPtwo(CostProductModel model) => _kDummyValue;

  @override
  double cmPercentPtwo(CostProductModel model) => _kDummyValue;

  @override
  double mcCostPtwo(CostProductModel model) => _kDummyValue;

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
      const PhaseOneResult(
        masterLc: _kDummyValue,
        totalRawMat: _kDummyValue,
        totalCommercial: _kDummyValue,
        buyingCommission: _kDummyValue,
        totalCm: _kDummyValue,
        perPcsCm: _kDummyValue,
        perDznCm: _kDummyValue,
      );

  @override
  double fabricTotalReqQty(List<FabricItem> items) => _kDummyValue;

  @override
  double packingTotalReqQty(List<PackingModel> items) => _kDummyValue;

  @override
  double trimTotalReqQty(List<TremItem> items) => _kDummyValue;

  @override
  double misTotalReqQty(List<MiscellaneousModel> items) => _kDummyValue;

  @override
  double otherTotalReqQty(List<OtherChargeModel> items) => _kDummyValue;

  @override
  double fabricTotalProjected(List<FabricItem> items) => _kDummyValue;

  @override
  double packingTotalProjected(List<PackingModel> items) => _kDummyValue;

  @override
  double trimTotalProjected(List<TremItem> items) => _kDummyValue;

  @override
  double misTotalProjected(List<MiscellaneousModel> items) => _kDummyValue;

  @override
  double otherTotalProjected(List<OtherChargeModel> items) => _kDummyValue;

  @override
  double fabricTotalCost(List<FabricItem> items) => _kDummyValue;

  @override
  double packingTotalCost(List<PackingModel> items) => _kDummyValue;

  @override
  double trimTotalCost(List<TremItem> items) => _kDummyValue;

  @override
  double misTotalCost(List<MiscellaneousModel> items) => _kDummyValue;

  @override
  double otherTotalCost(List<OtherChargeModel> items) => _kDummyValue;

  @override
  double? fabricAvgMatPrice(List<FabricItem> items) => _kDummyValue;

  @override
  double? packingAvgMatPrice(List<PackingModel> items) => _kDummyValue;

  @override
  double? trimAvgMatPrice(List<TremItem> items) => _kDummyValue;

  @override
  double? misAvgMatPrice(List<MiscellaneousModel> items) => _kDummyValue;

  @override
  double? otherAvgMatPrice(List<OtherChargeModel> items) => _kDummyValue;

  @override
  double? fabricSingleUnitPrice(double totalProj, int qty) => _kDummyValue;

  @override
  double? packingSingleUnitPrice(double totalProj, int qty) => _kDummyValue;

  @override
  double? trimSingleUnitPrice(double totalProj, int qty) => _kDummyValue;

  @override
  double? misSingleUnitPrice(double totalProj, int qty) => _kDummyValue;

  @override
  double? otherSingleUnitPrice(double totalProj, int qty) => _kDummyValue;

  @override
  LineItemRecalculationResult<FabricItem> recalculateFabrics({
    required CostProductModel product,
  }) =>
      LineItemRecalculationResult(
        items: product.fabrics,
        totalProjectedSum: _kDummyValue,
        singleUnitPrice: _kDummyValue,
      );

  @override
  LineItemRecalculationResult<TremItem> recalculateTrims({
    required CostProductModel product,
  }) =>
      LineItemRecalculationResult(
        items: product.trims,
        totalProjectedSum: _kDummyValue,
        singleUnitPrice: _kDummyValue,
      );

  @override
  LineItemRecalculationResult<PackingModel> recalculatePacking({
    required CostProductModel product,
  }) =>
      LineItemRecalculationResult(
        items: product.packing,
        totalProjectedSum: _kDummyValue,
        singleUnitPrice: _kDummyValue,
      );

  @override
  LineItemRecalculationResult<OtherChargeModel> recalculateOther({
    required CostProductModel product,
  }) =>
      LineItemRecalculationResult(
        items: product.other,
        totalProjectedSum: _kDummyValue,
        singleUnitPrice: _kDummyValue,
      );

  @override
  LineItemRecalculationResult<MiscellaneousModel> recalculateMisc({
    required CostProductModel product,
  }) =>
      LineItemRecalculationResult(
        items: product.mis,
        totalProjectedSum: _kDummyValue,
        singleUnitPrice: _kDummyValue,
      );
}
