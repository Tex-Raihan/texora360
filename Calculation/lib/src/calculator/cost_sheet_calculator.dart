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
import '../dn_calculation/dn_calculation.dart';
import '../dummy_calculation/dummy_calculation.dart';
import 'cost_sheet_results.dart';

/// Selects which [CostSheetCalculator] implementation to use.
enum CalculationType { regular, dn, dummy }

/// The full order/cost-sheet calculation contract.
///
/// Every step of the cost sheet — feasibility/production-day projection,
/// material costing, finance/commission, CM, Phase One/Two, per-category
/// line-item recalculation — is its own method here, so a caller can pick
/// an implementation once (regular / DN / dummy) and then invoke any single
/// step on it, not just run one big pipeline.
///
/// Implementations:
/// - [RegularCalculation] — the real, production cost sheet.
/// - [DnCalculation] — the DN (debit note) cost sheet. Until its formulas
///   are provided, every method delegates to [RegularCalculation] so it's
///   fully usable in the meantime; methods get swapped to real DN math one
///   at a time as formulas are confirmed.
/// - [DummyCalculation] — deterministic, safe placeholder values. Useful
///   for UI development/testing without running real math.
abstract class CostSheetCalculator {
  // ===========================================================================
  // Shared numeric helpers
  // ===========================================================================

  double safeDouble(double? value);
  int safeInt(dynamic value, {int fallback = 0});

  // ===========================================================================
  // Feasibility: single-day production
  // ===========================================================================

  int calculateProductionday(
    FeasibilityModel feasibility,
    FeasibilitySubModel subModel,
  );

  // ===========================================================================
  // Order calculation: feasibility/production-day projection
  // ===========================================================================

  Map<String, dynamic> performOrderCalculations(Map<String, dynamic> input);

  Map<String, dynamic> performCalculations({
    required CostProductModel product,
    required EfficiencyReqModel matchedEfficiency,
    required ChangeModel change,
  });

  Map<String, dynamic> buildOrderCalculationInput({
    required CostProductModel product,
    required List<EfficiencyReqModel> efficiencyReqs,
    required List<ChangeModel> changeReqs,
  });

  // ===========================================================================
  // Cost sheet: material cost, finance, CM, Phase One / Phase Two
  // ===========================================================================

  double calculateFabricApprovedCostWithWastage(FabricItem fabric);
  double calculateTrimApprovedCostWithWastage(TremItem trim);
  double calculatePackingApprovedCostWithWastage(PackingModel pack);

  double calculateTotalApprovedCost({
    required List<FabricItem> fabrics,
    required List<TremItem> trims,
    required List<PackingModel> packs,
    required List<OtherChargeModel> other,
    required List<MiscellaneousModel> mis,
  });

  double calculateTargetPercent(SetModel model);

  double calculateTargetEfficiency(
      CostProductModel product, SetModel setModel, double targetPercent);

  double avgEfficiency(int orderQty, double smv, double dailyTargetFactor);

  double calculateTargetValue(double targetPercent, double efficiency);

  double calculateReqDays({
    required int quantity,
    required double targetPercent,
    required double efficiency,
  });

  double calculateTargetCM(SetModel set, double targetPercent, double efficiency);

  double calculateTotalTargetCM(
    List<SetModel> sets,
    double targetPercent,
    double efficiency,
  );

  double calculateNormalTotalTargetCM(CostProductModel product);

  double calculateRequiredCM(CostProductModel product, SetModel setModel);

  double calculateTotalCost(CostProductModel model);

  double calculateCM(CostProductModel model);

  double calculateFinance(CostProductModel model);

  CostProductModel recalculateTotalPiValueAll(CostProductModel model);

  double calculateCommission(CostProductModel model);

  double calculateMonthlyMachineCost(CostProductModel model);

  double calculateCMPercent({required double cm, required double fob});

  double calculateEPM(CostProductModel model);

  double? calculateProductionDays(CostProductModel product);

  double? calculateAvgProductionPerLineCustomValue(List<SetModel> models);

  double? calculateNormalizedEfficiency(CostProductModel product);

  double avgEfficiencyByItemSets(
      int orderQty, double smv, double dailyTargetFactor);

  double? calculateAvgProductionPerLine(CostProductModel product);

  double calculateAvgProductionWithEff({
    required CostProductModel product,
    required List<EfficiencyReqModel> efficiencyReqs,
    required List<ChangeModel> changeReqs,
  });

  int calculateTotalMisRequirement({
    required double yy,
    required double price,
    required double wastage,
    required int totalQty,
  });

  double calculateTotalProjectedAmount({
    required double price,
    required int totalReq,
  });

  double calculateProjectedAmountPercent({
    required double totalProjectedAmount,
    required double masterLc,
  });

  double calculateLineItemTotalCost({
    required double yy,
    required double price,
  });

  double calculateTotalCmEarned(CostProductModel model);

  double calculateMcCost(CostProductModel model);

  CostProductModel recalculateTotalCmValuePtwo(CostProductModel model);

  double perPcsCmPtwo(CostProductModel model);
  double perDznCmPtwo(CostProductModel model);
  double totalCmEarnPtwo(CostProductModel model);
  double cmPercentPtwo(CostProductModel model);
  double mcCostPtwo(CostProductModel model);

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
  });

  // --- Fab/Pack/Trim/Mis/Other aggregate helpers ---

  double fabricTotalReqQty(List<FabricItem> items);
  double packingTotalReqQty(List<PackingModel> items);
  double trimTotalReqQty(List<TremItem> items);
  double misTotalReqQty(List<MiscellaneousModel> items);
  double otherTotalReqQty(List<OtherChargeModel> items);

  double fabricTotalProjected(List<FabricItem> items);
  double packingTotalProjected(List<PackingModel> items);
  double trimTotalProjected(List<TremItem> items);
  double misTotalProjected(List<MiscellaneousModel> items);
  double otherTotalProjected(List<OtherChargeModel> items);

  double fabricTotalCost(List<FabricItem> items);
  double packingTotalCost(List<PackingModel> items);
  double trimTotalCost(List<TremItem> items);
  double misTotalCost(List<MiscellaneousModel> items);
  double otherTotalCost(List<OtherChargeModel> items);

  double? fabricAvgMatPrice(List<FabricItem> items);
  double? packingAvgMatPrice(List<PackingModel> items);
  double? trimAvgMatPrice(List<TremItem> items);
  double? misAvgMatPrice(List<MiscellaneousModel> items);
  double? otherAvgMatPrice(List<OtherChargeModel> items);

  double? fabricSingleUnitPrice(double totalProj, int qty);
  double? packingSingleUnitPrice(double totalProj, int qty);
  double? trimSingleUnitPrice(double totalProj, int qty);
  double? misSingleUnitPrice(double totalProj, int qty);
  double? otherSingleUnitPrice(double totalProj, int qty);

  LineItemRecalculationResult<FabricItem> recalculateFabrics({
    required CostProductModel product,
  });

  LineItemRecalculationResult<TremItem> recalculateTrims({
    required CostProductModel product,
  });

  LineItemRecalculationResult<PackingModel> recalculatePacking({
    required CostProductModel product,
  });

  LineItemRecalculationResult<OtherChargeModel> recalculateOther({
    required CostProductModel product,
  });

  LineItemRecalculationResult<MiscellaneousModel> recalculateMisc({
    required CostProductModel product,
  });
}

/// Resolves a [CostSheetCalculator] implementation by [CalculationType].
class CostSheetCalculatorFactory {
  CostSheetCalculatorFactory._();

  static CostSheetCalculator get(CalculationType type) {
    switch (type) {
      case CalculationType.regular:
        return RegularCalculation();
      case CalculationType.dn:
        return DnCalculation();
      case CalculationType.dummy:
        return DummyCalculation();
    }
  }
}
