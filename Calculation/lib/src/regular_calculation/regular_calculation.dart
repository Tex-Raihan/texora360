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

/// The full "regular" order/cost calculation, in one place.
///
/// This merges what used to be three separate files:
/// - feasibillity_equation.dart (single day production-day math)
/// - order_calculation.dart (feasibility/production-day projection loop)
/// - equation.dart (full cost sheet: material cost, finance, CM, Phase
///   One/Two, per-line-item recalculation for fabric/trim/packing/other/misc)
///
/// Implements [CostSheetCalculator] — see that interface for the full list
/// of steps. A DN (debit note) cost sheet differs from this in some steps;
/// that lives in [DnCalculation].
class RegularCalculation implements CostSheetCalculator {
  // ===========================================================================
  // Shared numeric helpers
  // ===========================================================================

  @override
  double safeDouble(double? value) {
    if (value == null || value.isNaN || value.isInfinite) {
      return 1.0;
    }
    return double.parse(value.toStringAsFixed(2));
  }

  @override
  int safeInt(dynamic value, {int fallback = 0}) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is double) return value.round();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  // ===========================================================================
  // Feasibility: single-day production
  // (was feasibillity_equation.dart -> ProductiondayCalculator)
  // ===========================================================================

  /// Expected production quantity for one day, given the feasibility setup
  /// ([FeasibilityModel]: machine/helper count, required SMV, work hours)
  /// and that day's target efficiency ([FeasibilitySubModel.TargetEff]).
  @override
  int calculateProductionday(
    FeasibilityModel feasibility,
    FeasibilitySubModel subModel,
  ) {
    final double machine = feasibility.machine;
    final double helper = feasibility.helper;
    final double reqSMV = feasibility.reqSMV;
    final double workhrsDay = feasibility.workhrsDay;
    final double targetEff = subModel.TargetEff;

    if (reqSMV <= 0 || workhrsDay <= 0) {
      return 0;
    }

    final double manpower = machine + helper;
    if (manpower <= 0) {
      return 0;
    }

    final double target = (60 / reqSMV) * manpower * workhrsDay;
    if (target.isNaN || target.isInfinite) {
      return 0;
    }

    final double prod = (target * targetEff) / 100;
    if (prod.isNaN || prod.isInfinite) {
      return 0;
    }

    return prod.round();
  }

  // ===========================================================================
  // Order calculation: feasibility/production-day projection
  // (was order_calculation.dart)
  // ===========================================================================

  /// Same projection as [performCalculations], but driven by a raw input
  /// map (see [buildOrderCalculationInput]) instead of model objects.
  @override
  Map<String, dynamic> performOrderCalculations(
      Map<String, dynamic> input) {
    final double smvValue = input['smvValue'];
    final double machineValue = input['machineValue'];
    final double helper = input['helper'];
    final int totalQty = input['totalQty'];
    final int planLine = input['planLine'];
    final List<int> dailyValues = List<int>.from(input['dailyValues']);
    final double additionalEff = input['additionalEff'];
    final double dollarRate = input['dollarRate'];
    final double prodCostPerMonth = input['prodCostPerMonth'];
    final double workDaysInMonth = input['workDaysInMonth'];
    final double workhrsDay = input['workhrsDay'];

    final int planLineQuantity =
        planLine != 0 ? (totalQty / planLine).toInt() : 0;

    final feasibilityModel = FeasibilityModel(
      qty: totalQty.toDouble(),
      machine: machineValue,
      helper: helper.toDouble(),
      reqSMV: smvValue,
      workhrsDay: workhrsDay,
      plannedline: planLine.toDouble(),
    );

    final List<FeasibilitySubModel> subList = [];
    double accumulatedProduction = 0;
    int dayCount = 0;
    List<double> effValues = [];

    while (accumulatedProduction < planLineQuantity) {
      final effInt =
          (dayCount < 10) ? dailyValues[dayCount] : dailyValues.last;
      final double eff = effInt.toDouble();
      effValues.add(eff);

      final int days = dayCount + 1;

      final sub = FeasibilitySubModel(
        days: days,
        TargetEff: eff,
      );

      final production = calculateProductionday(feasibilityModel, sub);

      if (production <= 0) {
        break;
      }
      final int remainingQty =
          planLineQuantity - accumulatedProduction.toInt();
      final int finalProd =
          (accumulatedProduction + production > planLineQuantity)
              ? remainingQty
              : production;

      accumulatedProduction += finalProd;

      subList.add(sub.copyWith(
        productionDay: finalProd,
        totalproductionDay: accumulatedProduction,
      ));

      dayCount++;
    }

    final double avgEff =
        safeDouble(effValues.fold(0.0, (a, b) => a + b) / effValues.length);
    final double updateeff = safeDouble(avgEff + additionalEff);
    final double prodPerHr = safeDouble(
        ((60 / smvValue) * (machineValue + helper) * updateeff) / 100);
    final double avrprodDay = safeDouble(prodPerHr * workhrsDay);
    final double dayMachineCost =
        safeDouble(prodCostPerMonth / workDaysInMonth);
    final double costMintk = safeDouble(dayMachineCost / workhrsDay / 60);
    final double costMindollar = safeDouble(costMintk / dollarRate);
    final double dayLineCostMachineUse =
        safeDouble(dayMachineCost * machineValue);

    double totalUtilized = 0;
    double totalSetupLoss = 0;
    double totalProductionDay = 0;

    final updatedSubList = subList.map((sub) {
      final prod = sub.productionDay;
      final utilized = prodPerHr > 0 ? prod / prodPerHr : 0;
      final setupLoss = workhrsDay - utilized;

      totalUtilized += utilized;
      totalSetupLoss += setupLoss;
      totalProductionDay += prod;

      return sub.copyWith(
        utilizedhr: utilized.toDouble(),
        setupLosshr: setupLoss,
      );
    }).toList();

    final avgEffStr = avgEff;
    final totalProdStr = totalProductionDay;
    final totalUtilizedStr = totalUtilized;
    final totalSetupLossStr = totalSetupLoss;

    final finalSubList = updatedSubList.map((sub) {
      return sub.copyWith(
        totalTargetEff: avgEffStr,
        totalproductionDay: totalProdStr,
        totalutilizedhr: totalUtilizedStr,
        totalsetupLosshr: totalSetupLossStr,
      );
    }).toList();

    final double antisetupdayline = safeDouble(totalSetupLoss / 10);
    final double concernStyle = safeDouble(antisetupdayline * planLine);
    final double concernSetupCost =
        safeDouble(concernStyle * dayLineCostMachineUse);
    final double totalProdCost = safeDouble(
        (totalQty / avrprodDay + concernStyle) * dayLineCostMachineUse);
    final double perPieceCost = safeDouble(totalProdCost / totalQty);
    final double breakevenCM = safeDouble(perPieceCost / dollarRate);
    final double reqCM = safeDouble((42 * machineValue) / avrprodDay);
    final double profitLoss =
        safeDouble((input['projectedCM'] ?? 0.0) - reqCM);

    return {
      'subList': finalSubList,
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

  /// Feasibility/production-day projection for [product], using the
  /// efficiency table row that matches its SMV and the currently active
  /// rate settings ([change]). Returns a map of computed values — avgEff,
  /// avrprodDay, breakevenCM, reqCM, profitLoss, etc.
  @override
  Map<String, dynamic> performCalculations({
    required CostProductModel product,
    required EfficiencyReqModel matchedEfficiency,
    required ChangeModel change,
  }) {
    final double smvValue = (product.smv);
    final double machineValue = (product.totalMC);
    final double helper = machineValue * 0.25;
    final int qty = safeInt(product.qty);
    final int pack = safeInt(product.pack);
    final int totalQty = qty * (pack > 0 ? pack : 1);

    final int planLine = (product.plannedline > 0) ? product.plannedline : 1;
    final double additionalEff = (product.additionalEff);
    final double dollarRate = change.dollarRate;
    final double prodCostPerMonth = change.prodCostMachinePerMonth;
    final double workDaysInMonth = change.workDayMonth;
    final double workhrsDay = change.workHrsDay;

    final List<int> dailyValues = [
      matchedEfficiency.firstDay,
      matchedEfficiency.secondDay,
      matchedEfficiency.thirdDay,
      matchedEfficiency.fourthDay,
      matchedEfficiency.fifthDay,
      matchedEfficiency.sixthDay,
      matchedEfficiency.seventhDay,
      matchedEfficiency.eightthDay,
      matchedEfficiency.ninethDay,
      matchedEfficiency.tenthDay,
    ];

    final int planLineQuantity =
        planLine != 0 ? (totalQty / planLine).toInt() : 0;

    final feasibilityModel = FeasibilityModel(
      qty: totalQty.toDouble(),
      machine: machineValue,
      helper: helper,
      reqSMV: smvValue,
      workhrsDay: workhrsDay,
      plannedline: planLine.toDouble(),
    );

    final List<FeasibilitySubModel> subList = [];
    double accumulatedProduction = 0;
    int dayCount = 0;
    List<double> effValues = [];

    while (accumulatedProduction < planLineQuantity) {
      final effInt =
          (dayCount < 10) ? dailyValues[dayCount] : dailyValues.last;
      final double eff = effInt.toDouble();
      effValues.add(eff);

      final int days = dayCount + 1;

      final sub = FeasibilitySubModel(
        days: days,
        TargetEff: eff,
      );

      final production = calculateProductionday(feasibilityModel, sub);

      if (production <= 0) {
        break;
      }

      final int remainingQty =
          planLineQuantity - accumulatedProduction.toInt();
      final int finalProd =
          (accumulatedProduction + production > planLineQuantity)
              ? remainingQty
              : production;

      accumulatedProduction += finalProd;

      subList.add(sub.copyWith(
        productionDay: finalProd,
        totalproductionDay: accumulatedProduction,
      ));

      dayCount++;
    }

    final double avgEff =
        safeDouble(effValues.fold(0.0, (a, b) => a + b) / effValues.length);
    final double updateeff = safeDouble(avgEff + additionalEff);
    final double prodPerHr = safeDouble(
        ((60 / smvValue) * (machineValue + helper) * updateeff) / 100);
    final double avrprodDay = safeDouble(prodPerHr * workhrsDay);
    final double dayMachineCost =
        safeDouble(prodCostPerMonth / workDaysInMonth);
    final double costMintk = safeDouble(dayMachineCost / workhrsDay / 60);
    final double costMindollar = safeDouble(costMintk / dollarRate);
    final double dayLineCostMachineUse =
        safeDouble(dayMachineCost * machineValue);

    double totalUtilized = 0;
    double totalSetupLoss = 0;
    double totalProductionDay = 0;

    final updatedSubList = subList.map((sub) {
      final prod = (sub.productionDay);
      final utilized = prodPerHr > 0 ? prod / prodPerHr : 0;
      final setupLoss = workhrsDay - utilized;

      totalUtilized += utilized;
      totalSetupLoss += setupLoss;
      totalProductionDay += prod;

      return sub.copyWith(
        utilizedhr: utilized.toDouble(),
        setupLosshr: setupLoss,
      );
    }).toList();

    final avgEffStr = avgEff;
    final totalProdStr = totalProductionDay;
    final totalUtilizedStr = totalUtilized;
    final totalSetupLossStr = totalSetupLoss;

    final finalSubList = updatedSubList.map((sub) {
      return sub.copyWith(
        totalTargetEff: avgEffStr,
        totalproductionDay: totalProdStr,
        totalutilizedhr: totalUtilizedStr,
        totalsetupLosshr: totalSetupLossStr,
      );
    }).toList();

    final double antisetupdayline = safeDouble(totalSetupLoss / 10);
    final double concernStyle = safeDouble(antisetupdayline * planLine);
    final double concernSetupCost =
        safeDouble(concernStyle * dayLineCostMachineUse);
    final double totalProdCost = safeDouble(
        (totalQty / avrprodDay + concernStyle) * dayLineCostMachineUse);
    final double perPieceCost = safeDouble(totalProdCost / totalQty);
    final double breakevenCM = safeDouble(perPieceCost / dollarRate);
    final double reqCM = safeDouble((42 * machineValue) / avrprodDay);
    final double projectedCM = safeDouble((product.cm));
    final double profitLoss = safeDouble(projectedCM - reqCM);
    return {
      'subList': finalSubList,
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

  /// Builds the raw input map [performOrderCalculations] expects, from
  /// model objects — matches the efficiency row to the product's SMV and
  /// picks the most recent [ChangeModel].
  @override
  Map<String, dynamic> buildOrderCalculationInput({
    required CostProductModel product,
    required List<EfficiencyReqModel> efficiencyReqs,
    required List<ChangeModel> changeReqs,
  }) {
    final double smvValue = safeDouble((product.smv));
    final double machineValue = safeDouble((product.totalMC));
    final double helper = safeDouble(machineValue * 0.25);
    final int qty = safeInt(product.qty);
    final int pack = safeInt(product.pack);
    final int totalQty = qty * (pack > 0 ? pack : 1);

    final int planLine = (product.plannedline);
    final double additionalEff = (product.additionalEff);
    final double projectedCM = (product.cm);

    final EfficiencyReqModel matchedEff = efficiencyReqs.firstWhere(
      (e) => smvValue >= e.minSMV && smvValue <= e.maxSMV,
      orElse: () => EfficiencyReqModel(),
    );

    final dailyValues = [
      matchedEff.firstDay,
      matchedEff.secondDay,
      matchedEff.thirdDay,
      matchedEff.fourthDay,
      matchedEff.fifthDay,
      matchedEff.sixthDay,
      matchedEff.seventhDay,
      matchedEff.eightthDay,
      matchedEff.ninethDay,
      matchedEff.tenthDay,
    ];

    final ChangeModel matchedChange =
        changeReqs.isNotEmpty ? changeReqs.last : ChangeModel();

    return {
      'smvValue': smvValue,
      'machineValue': machineValue,
      'helper': helper,
      'totalQty': totalQty,
      'planLine': planLine,
      'dailyValues': dailyValues,
      'additionalEff': safeDouble(additionalEff),
      'dollarRate': safeDouble(matchedChange.dollarRate),
      'prodCostPerMonth': safeDouble(matchedChange.prodCostMachinePerMonth),
      'workDaysInMonth': safeDouble(matchedChange.workDayMonth),
      'workhrsDay': safeDouble(matchedChange.workHrsDay),
      'projectedCM': safeDouble(projectedCM),
      'matchedEff': matchedEff,
      'matchedChange': matchedChange,
    };
  }

  // ===========================================================================
  // Cost sheet: material cost, finance, CM, Phase One / Phase Two
  // (was equation.dart)
  // ===========================================================================

  double _calculateCostWithWastage(
      double yy, double price, double wastage) {
    if (yy == 0 || price == 0) {
      return 0.0;
    }

    final double wastagePercent = wastage;
    final double wastageVal = wastagePercent / 100;

    final double baseCost = price * yy;
    final double wastageCost = baseCost * wastageVal;
    final double total = baseCost + wastageCost;

    return total;
  }

  @override
  double calculateFabricApprovedCostWithWastage(FabricItem fabric) {
    return _calculateCostWithWastage(fabric.yy, fabric.price, fabric.wastage);
  }

  @override
  double calculateTrimApprovedCostWithWastage(TremItem trim) {
    return _calculateCostWithWastage(trim.yy, trim.price, trim.wastage);
  }

  @override
  double calculatePackingApprovedCostWithWastage(PackingModel pack) {
    return _calculateCostWithWastage(pack.yy, pack.price, pack.wastage);
  }

  /// Total direct material cost = fabric + trim + packing + other + misc,
  /// each with wastage applied.
  @override
  double calculateTotalApprovedCost({
    required List<FabricItem> fabrics,
    required List<TremItem> trims,
    required List<PackingModel> packs,
    required List<OtherChargeModel> other,
    required List<MiscellaneousModel> mis,
  }) {
    final double fabricCost = fabrics.fold(
        0.0,
        (sum, item) => sum +
            _calculateCostWithWastage(item.yy, item.price, item.wastage));

    final double trimCost = trims.fold(
        0.0,
        (sum, item) => sum +
            _calculateCostWithWastage(item.yy, item.price, item.wastage));

    final double packingCost = packs.fold(
        0.0,
        (sum, item) => sum +
            _calculateCostWithWastage(item.yy, item.price, item.wastage));

    final double otherCharge = other.fold(
        0.0,
        (sum, item) => sum +
            _calculateCostWithWastage(item.yy, item.price, item.wastage));

    final double miscellaneous = mis.fold(
        0.0,
        (sum, item) => sum +
            _calculateCostWithWastage(item.yy, item.price, item.wastage));

    final double total =
        fabricCost + trimCost + packingCost + otherCharge + miscellaneous;

    return total == 0.0 ? 0.0 : total;
  }

  @override
  double calculateTargetPercent(SetModel model) {
    final double smv = model.setSMV;
    final double mc = model.setMC;

    if (smv == 0) {
      return 0.0;
    }

    return (60 / smv) * (mc + mc * 0.25) * 10;
  }

  @override
  double calculateTargetEfficiency(
      CostProductModel product, SetModel setModel, double targetPercent) {
    final int qty = product.qty;
    final double smv = setModel.setSMV;

    return avgEfficiency(qty, smv, targetPercent / 100);
  }

  @override
  double avgEfficiency(int orderQty, double smv, double dailyTargetFactor) {
    List<List<dynamic>> efficiencies = [
      [0, 60, 60, 65, 70, 75, 75, 75, 80, 80, 85],
      [4.51, 50, 55, 60, 70, 75, 75, 75, 75, 80, 80],
      [7.51, 45, 50, 60, 70, 75, 75, 75, 75, 75, 75],
      [11.51, 45, 50, 60, 65, 70, 70, 75, 75, 75, 75],
      [15.01, 40, 45, 55, 65, 65, 70, 70, 70, 70, 70],
      [18.51, 35, 40, 55, 60, 60, 60, 65, 65, 65, 65],
      [22.01, 35, 40, 50, 55, 55, 60, 65, 65, 65, 65],
      [25.01, 30, 40, 50, 55, 55, 55, 60, 60, 65, 65],
    ];

    int smvRow = 0;
    for (int i = efficiencies.length - 1; i >= 0; i--) {
      if (smv >= efficiencies[i][0]) {
        smvRow = i;
        break;
      }
    }

    int totalOutput = 0;
    double totalEfficiency = 0;
    int dayCount = 0;

    while (totalOutput < orderQty) {
      dayCount++;
      int dayIndex = dayCount <= 10 ? dayCount : 10;
      int efficiency = efficiencies[smvRow][dayIndex];
      int dailyOutput = (dailyTargetFactor * efficiency).round();
      totalOutput += dailyOutput;
      totalEfficiency += efficiency;
    }

    return (totalEfficiency / dayCount) / 100;
  }

  @override
  double calculateTargetValue(double targetPercent, double efficiency) {
    return targetPercent * efficiency;
  }

  @override
  double calculateReqDays({
    required int quantity,
    required double targetPercent,
    required double efficiency,
  }) {
    if (quantity == 0) return 0.0;

    final double target = calculateTargetValue(targetPercent, efficiency);
    if (target == 0) return 0.0;

    return quantity / target;
  }

  @override
  double calculateTargetCM(
      SetModel set, double targetPercent, double efficiency) {
    final setMC = set.setMC;

    final target = calculateTargetValue(targetPercent, efficiency);
    if (target <= 0) return 0.0;

    return 42 * setMC / target;
  }

  @override
  double calculateTotalTargetCM(
    List<SetModel> sets,
    double targetPercent,
    double efficiency,
  ) {
    double sum = 0;

    for (final set in sets) {
      sum += calculateTargetCM(set, targetPercent, efficiency);
    }

    return sum;
  }

  @override
  double calculateNormalTotalTargetCM(CostProductModel product) {
    if (product.avgProduction <= 0) return 0.0;
    return (42 * product.totalMC) / product.avgProduction;
  }

  @override
  double calculateRequiredCM(CostProductModel product, SetModel setModel) {
    final double mcCost = product.mcCost;
    final double setMC = setModel.setMC;
    final double targetPercent = calculateTargetPercent(setModel);

    if (targetPercent == 0) {
      return 0.0;
    }

    final double efficiency =
        calculateTargetEfficiency(product, setModel, targetPercent);
    if (efficiency == 0) return 0.0;

    final double target = calculateTargetValue(targetPercent, efficiency);
    if (target == 0) return 0.0;
    final reqcm = mcCost * setMC / target;

    return reqcm;
  }

  /// Total cost = direct cost + finance + commission.
  @override
  double calculateTotalCost(CostProductModel model) {
    try {
      final double directCost = model.directCost;
      final double finance = model.finance;
      final double commision = model.commision;

      return directCost + finance + commision;
    } catch (e) {
      return 0.0;
    }
  }

  /// CM = fob - totalCost.
  @override
  double calculateCM(CostProductModel model) {
    try {
      final double fob = model.fob;
      final double? totalCost = model.totalCost;

      if (totalCost == null) return 0.0;

      return fob - totalCost;
    } catch (e) {
      return 0.0;
    }
  }

  /// Finance = fob * commercial / 100.
  @override
  double calculateFinance(CostProductModel model) {
    try {
      final double fob = model.fob;
      final double commercial = model.commercial;

      return (fob * commercial) / 100;
    } catch (e) {
      return 0.0;
    }
  }

  @override
  CostProductModel recalculateTotalPiValueAll(CostProductModel model) {
    final fabricTotal =
        model.fabrics.fold<double>(0, (sum, item) => sum + item.totalPiValue);
    final misTotal =
        model.mis.fold<double>(0, (sum, item) => sum + item.totalPiValue);
    final otherTotal =
        model.other.fold<double>(0, (sum, item) => sum + item.totalPiValue);
    final packingTotal =
        model.packing.fold<double>(0, (sum, item) => sum + item.totalPiValue);
    final trimTotal =
        model.trims.fold<double>(0, (sum, item) => sum + item.totalPiValue);

    final grandTotal =
        fabricTotal + misTotal + otherTotal + packingTotal + trimTotal;

    return model.copyWith(
      totalPiValueAll: grandTotal,
    );
  }

  /// Commission = fob * buying / 100.
  @override
  double calculateCommission(CostProductModel model) {
    try {
      final double fob = model.fob;
      final double buying = model.buying;

      return (fob * buying) / 100;
    } catch (e) {
      return 0.0;
    }
  }

  /// Monthly machine cost = mcCost * 26.
  @override
  double calculateMonthlyMachineCost(CostProductModel model) {
    try {
      final double mcCost = model.mcCost;
      return mcCost * 26;
    } catch (e) {
      return 0.0;
    }
  }

  /// CM% = (cm / fob) * 100.
  @override
  double calculateCMPercent({required double cm, required double fob}) {
    if (fob == 0.0) return 0.0;
    return (cm / fob) * 100;
  }

  /// EPM = cm / smv.
  @override
  double calculateEPM(CostProductModel model) {
    try {
      final double cm = model.cm;
      final double smv = model.smv;

      if (smv == 0.0) return 0.0;
      return cm / smv;
    } catch (e) {
      return 0.0;
    }
  }

  @override
  double? calculateProductionDays(CostProductModel product) {
    final int qty = product.qty;
    final int plannedLine = product.plannedline;

    if (qty <= 0 || plannedLine <= 0) return null;

    final double avgProductionPerLine = product.avgProduction;

    if (avgProductionPerLine <= 0) return null;

    return qty / (avgProductionPerLine * plannedLine);
  }

  @override
  double? calculateAvgProductionPerLineCustomValue(List<SetModel> models) {
    double totalSMV = 0;
    double totalManpower = 0;

    for (var model in models) {
      final smv = model.setSMV;
      final mc = model.setMC;

      final helper = mc * 0.25;
      final manpower = mc + helper;

      totalSMV += smv;
      totalManpower += manpower;
    }

    if (totalSMV == 0) return null;

    final double dailyTarget = (60 / totalSMV) * totalManpower * 10;
    return dailyTarget;
  }

  @override
  double? calculateNormalizedEfficiency(CostProductModel product) {
    int orderQty = product.qty;
    if (orderQty == 0 || product.itemSets.isEmpty) return null;

    double totalSMV = 0;
    for (final set in product.itemSets) {
      totalSMV += set.setSMV;
    }

    final dailyTargetFactor =
        calculateAvgProductionPerLineCustomValue(product.itemSets);
    if (dailyTargetFactor == null || totalSMV == 0) return null;

    final rawEfficiency = avgEfficiencyByItemSets(orderQty, totalSMV, dailyTargetFactor);
    return rawEfficiency / 100;
  }

  @override
  double avgEfficiencyByItemSets(
      int orderQty, double smv, double dailyTargetFactor) {
    List<List<dynamic>> efficiencies = [
      [0, 60, 60, 65, 70, 75, 75, 75, 80, 80, 85],
      [4.51, 50, 55, 60, 70, 75, 75, 75, 75, 80, 80],
      [7.51, 45, 50, 60, 70, 75, 75, 75, 75, 75, 75],
      [11.51, 45, 50, 60, 65, 70, 70, 75, 75, 75, 75],
      [15.01, 40, 45, 55, 65, 65, 70, 70, 70, 70, 70],
      [18.51, 35, 40, 50, 55, 55, 60, 65, 65, 65, 65],
      [22.01, 35, 40, 50, 55, 55, 60, 65, 65, 65, 65],
      [25.01, 30, 40, 50, 55, 55, 55, 60, 60, 65, 65],
    ];

    int smvRow = 0;
    for (int i = efficiencies.length - 1; i >= 0; i--) {
      if (smv >= efficiencies[i][0]) {
        smvRow = i;
        break;
      }
    }

    int totalOutput = 0;
    double totalEfficiency = 0;
    int dayCount = 0;

    while (totalOutput < orderQty) {
      dayCount++;
      int dayIndex = dayCount <= 10 ? dayCount : 10;
      int efficiency = efficiencies[smvRow][dayIndex];
      int dailyOutput = (dailyTargetFactor * efficiency).round();
      totalOutput += dailyOutput;
      totalEfficiency += efficiency;
    }

    return totalEfficiency / dayCount;
  }

  @override
  double? calculateAvgProductionPerLine(CostProductModel product) {
    final dailyTargetFactor =
        calculateAvgProductionPerLineCustomValue(product.itemSets);
    final normalizedEfficiency = calculateNormalizedEfficiency(product);

    if (dailyTargetFactor == null || normalizedEfficiency == null) return null;
    return dailyTargetFactor * normalizedEfficiency;
  }

  /// Avg production/day for [product], via the feasibility projection
  /// ([performCalculations]) using the matching efficiency row and most
  /// recent rate settings.
  @override
  double calculateAvgProductionWithEff({
    required CostProductModel product,
    required List<EfficiencyReqModel> efficiencyReqs,
    required List<ChangeModel> changeReqs,
  }) {
    final matchedEfficiency = efficiencyReqs.firstWhere(
      (e) {
        final smv = product.smv;
        return smv >= e.minSMV && smv <= e.maxSMV;
      },
      orElse: () => EfficiencyReqModel(),
    );

    final matchedChange =
        changeReqs.isNotEmpty ? changeReqs.last : ChangeModel();

    final feasibilityResult = performCalculations(
      product: product,
      matchedEfficiency: matchedEfficiency,
      change: matchedChange,
    );

    return (feasibilityResult['avrprodDay'] ?? 0.0).toDouble();
  }

  @override
  int calculateTotalMisRequirement({
    required double yy,
    required double price,
    required double wastage,
    required int totalQty,
  }) {
    final double umcalc = yy + (yy * wastage / 100);
    final int umcalcint = umcalc.toInt();
    return totalQty * umcalcint;
  }

  @override
  double calculateTotalProjectedAmount({
    required double price,
    required int totalReq,
  }) {
    return price * totalReq;
  }

  @override
  double calculateProjectedAmountPercent({
    required double totalProjectedAmount,
    required double masterLc,
  }) {
    return masterLc != 0 ? (totalProjectedAmount / masterLc) * 100 : 0.0;
  }

  @override
  double calculateLineItemTotalCost({
    required double yy,
    required double price,
  }) {
    return yy * price;
  }

  /// Total CM earned = cm * avgProduction.
  @override
  double calculateTotalCmEarned(CostProductModel model) {
    try {
      final double cm = model.cm;
      final double avgProduction = model.avgProduction;

      return cm * avgProduction;
    } catch (e) {
      return 0.0;
    }
  }

  @override
  double calculateMcCost(CostProductModel model) {
    try {
      final double? totalCmEarn = model.totalCmEarn;
      final double totalMC = model.totalMC;
      final double pack = model.pack.toDouble();

      if (totalCmEarn == null || totalMC == 0 || pack == 0) {
        return 0.0;
      }

      return (totalCmEarn / totalMC) / pack;
    } catch (e) {
      return 0.0;
    }
  }

  /// Recalculate totalCmValuePtwo (Phase Two).
  @override
  CostProductModel recalculateTotalCmValuePtwo(CostProductModel model) {
    final double newTotalCmValuePtwo = model.masterLc -
        model.totalPiValueAll -
        model.totalCommercial -
        model.buyingComission;

    return model.copyWith(
      totalCmValuePtwo: newTotalCmValuePtwo,
    );
  }

  /// Per PCS CM (Phase Two).
  @override
  double perPcsCmPtwo(CostProductModel model) {
    if (model.qty == 0) return 0.0;
    return model.totalCmValuePtwo / model.qty;
  }

  /// Per DZN CM (Phase Two).
  @override
  double perDznCmPtwo(CostProductModel model) {
    return perPcsCmPtwo(model) * 12;
  }

  /// Total CM Earn (Phase Two).
  @override
  double totalCmEarnPtwo(CostProductModel model) {
    final perPackCm = perPcsCmPtwo(model);
    return perPackCm * model.avgProduction;
  }

  /// CM Percent (Phase Two).
  @override
  double cmPercentPtwo(CostProductModel model) {
    final perPackCm = perPcsCmPtwo(model);
    if (model.fob == 0) return 0.0;
    return (perPackCm / model.fob) * 100;
  }

  /// MC Earning / Day (Phase Two) -> mcCostPtwo.
  @override
  double mcCostPtwo(CostProductModel model) {
    final totalEarn = totalCmEarnPtwo(model);
    if (model.totalMC == 0 || model.pack == 0) return 0.0;
    return (totalEarn / model.totalMC) / model.pack;
  }

  /// Phase One totals (master LC, raw material, commercial, commission, CM)
  /// for [product], given [totalQty] and the direct-cost/finance/commission
  /// values and per-category projected-amount sums already computed.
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
  }) {
    final double masterLc = product.fob * totalQty;
    final double totalRawMat = fabricTotalProj +
        packTotalProj +
        trimTotalProj +
        misTotalProj +
        otherTotalProj;
    final double totalCommercial = updatedFinance * totalQty;
    final double buyingCommission = commission * totalQty;
    final double totalCm =
        masterLc - totalRawMat - totalCommercial - buyingCommission;
    final double perPcsCm = totalQty != 0 ? totalCm / totalQty : 0.0;
    final double perDznCm = perPcsCm * 12;

    return PhaseOneResult(
      masterLc: masterLc,
      totalRawMat: totalRawMat,
      totalCommercial: totalCommercial,
      buyingCommission: buyingCommission,
      totalCm: totalCm,
      perPcsCm: perPcsCm,
      perDznCm: perDznCm,
    );
  }

  // --- Fab/Pack/Trim/Mis/Other aggregate helpers ---

  @override
  double fabricTotalReqQty(List<FabricItem> items) =>
      items.fold(0, (sum, i) => sum + i.totalReq);
  @override
  double packingTotalReqQty(List<PackingModel> items) =>
      items.fold(0, (sum, i) => sum + i.totalReq);
  @override
  double trimTotalReqQty(List<TremItem> items) =>
      items.fold(0, (sum, i) => sum + i.totalReq);
  @override
  double misTotalReqQty(List<MiscellaneousModel> items) =>
      items.fold(0, (sum, i) => sum + i.totalReq);
  @override
  double otherTotalReqQty(List<OtherChargeModel> items) =>
      items.fold(0, (sum, i) => sum + i.totalReq);

  @override
  double fabricTotalProjected(List<FabricItem> items) =>
      items.fold(0, (sum, i) => sum + i.totalProjectedAmount);
  @override
  double packingTotalProjected(List<PackingModel> items) =>
      items.fold(0, (sum, i) => sum + i.totalProjectedAmount);
  @override
  double trimTotalProjected(List<TremItem> items) =>
      items.fold(0, (sum, i) => sum + i.totalProjectedAmount);
  @override
  double misTotalProjected(List<MiscellaneousModel> items) =>
      items.fold(0, (sum, i) => sum + i.totalProjectedAmount);
  @override
  double otherTotalProjected(List<OtherChargeModel> items) =>
      items.fold(0, (sum, i) => sum + i.totalProjectedAmount);

  @override
  double fabricTotalCost(List<FabricItem> items) =>
      items.fold(0, (sum, i) => sum + i.cost);
  @override
  double packingTotalCost(List<PackingModel> items) =>
      items.fold(0, (sum, i) => sum + i.cost);
  @override
  double trimTotalCost(List<TremItem> items) =>
      items.fold(0, (sum, i) => sum + i.cost);
  @override
  double misTotalCost(List<MiscellaneousModel> items) =>
      items.fold(0, (sum, i) => sum + i.cost);
  @override
  double otherTotalCost(List<OtherChargeModel> items) =>
      items.fold(0, (sum, i) => sum + i.cost);

  @override
  double? fabricAvgMatPrice(List<FabricItem> items) {
    double totalReqSum = items.fold(0, (sum, i) => sum + i.totalReq);
    double totalProjectedSum =
        items.fold(0, (sum, i) => sum + i.totalProjectedAmount);
    if (totalReqSum == 0) return null;
    return totalProjectedSum / totalReqSum;
  }

  @override
  double? packingAvgMatPrice(List<PackingModel> items) {
    double totalReqSum = items.fold(0, (sum, i) => sum + i.totalReq);
    double totalProjectedSum =
        items.fold(0, (sum, i) => sum + i.totalProjectedAmount);
    if (totalReqSum == 0) return null;
    return totalProjectedSum / totalReqSum;
  }

  @override
  double? trimAvgMatPrice(List<TremItem> items) {
    double totalReqSum = items.fold(0, (sum, i) => sum + i.totalReq);
    double totalProjectedSum =
        items.fold(0, (sum, i) => sum + i.totalProjectedAmount);
    if (totalReqSum == 0) return null;
    return totalProjectedSum / totalReqSum;
  }

  @override
  double? misAvgMatPrice(List<MiscellaneousModel> items) {
    double totalReqSum = items.fold(0, (sum, i) => sum + i.totalReq);
    double totalProjectedSum =
        items.fold(0, (sum, i) => sum + i.totalProjectedAmount);
    if (totalReqSum == 0) return null;
    return totalProjectedSum / totalReqSum;
  }

  @override
  double? otherAvgMatPrice(List<OtherChargeModel> items) {
    double totalReqSum = items.fold(0, (sum, i) => sum + i.totalReq);
    double totalProjectedSum =
        items.fold(0, (sum, i) => sum + i.totalProjectedAmount);
    if (totalReqSum == 0) return null;
    return totalProjectedSum / totalReqSum;
  }

  @override
  double? fabricSingleUnitPrice(double totalProj, int qty) {
    if (qty == 0) return null;
    return totalProj / qty;
  }

  @override
  double? packingSingleUnitPrice(double totalProj, int qty) {
    if (qty == 0) return null;
    return totalProj / qty;
  }

  @override
  double? trimSingleUnitPrice(double totalProj, int qty) {
    if (qty == 0) return null;
    return totalProj / qty;
  }

  @override
  double? misSingleUnitPrice(double totalProj, int qty) {
    if (qty == 0) return null;
    return totalProj / qty;
  }

  @override
  double? otherSingleUnitPrice(double totalProj, int qty) {
    if (qty == 0) return null;
    return totalProj / qty;
  }

  /// Recalculates fabric-related values for [product]: per-line totalReq,
  /// totalProjectedAmount and cost (with wastage), plus the aggregate sum
  /// and single unit price across all fabric lines.
  @override
  LineItemRecalculationResult<FabricItem> recalculateFabrics({
    required CostProductModel product,
  }) {
    final totalQty = product.qty;
    final masterLc = product.masterLc;

    final List<FabricItem> updatedFabrics = product.fabrics.map((fabric) {
      final double yy = fabric.yy;
      final double wastage = fabric.wastage;
      final double price = fabric.price;

      final double totalReq = totalQty * (yy + (yy * wastage / 100));
      final double totalProjectedAmount = price * totalReq;
      final double cost =
          masterLc != 0 ? (totalProjectedAmount / masterLc) * 100 : 0.0;
      final double perPcsValue =
          totalQty != 0 ? totalProjectedAmount / totalQty : 0.0;

      return fabric.copyWith(
        totalReq: totalReq,
        totalProjectedAmount: totalProjectedAmount,
        cost: cost,
        perPcsValue: perPcsValue,
      );
    }).toList();

    final double totalProjectedSum = fabricTotalProjected(updatedFabrics);
    final double singleUnitPrice =
        fabricSingleUnitPrice(totalProjectedSum, totalQty) ?? 0.0;

    return LineItemRecalculationResult(
      items: updatedFabrics,
      totalProjectedSum: totalProjectedSum,
      singleUnitPrice: singleUnitPrice,
    );
  }

  /// Recalculates trim-related values for [product] (see [recalculateFabrics]).
  @override
  LineItemRecalculationResult<TremItem> recalculateTrims({
    required CostProductModel product,
  }) {
    final int totalQty = product.qty;
    final double masterLc = product.masterLc;

    final List<TremItem> updatedTrims = product.trims.map((trim) {
      final double yy = trim.yy;
      final double wastage = trim.wastage;
      final double price = trim.price;

      final double totalReq = totalQty * (yy + (yy * wastage / 100));
      final double totalProjectedAmount = price * totalReq;
      final double cost =
          masterLc != 0 ? (totalProjectedAmount / masterLc) * 100 : 0.0;

      return trim.copyWith(
        totalReq: totalReq,
        totalProjectedAmount: totalProjectedAmount,
        cost: cost,
      );
    }).toList();

    final double tSumTotalProjectedAmount = trimTotalProjected(updatedTrims);
    final double tSingleUnitPrice =
        trimSingleUnitPrice(tSumTotalProjectedAmount, totalQty) ?? 0.0;

    return LineItemRecalculationResult(
      items: updatedTrims,
      totalProjectedSum: tSumTotalProjectedAmount,
      singleUnitPrice: tSingleUnitPrice,
    );
  }

  /// Recalculates packing-related values for [product] (see [recalculateFabrics]).
  @override
  LineItemRecalculationResult<PackingModel> recalculatePacking({
    required CostProductModel product,
  }) {
    final int totalQty = product.qty;
    final double masterLc = product.masterLc;

    final List<PackingModel> updatedPacking = product.packing.map((pack) {
      final double yy = pack.yy;
      final double wastage = pack.wastage;
      final double price = pack.price;

      final double totalReq = totalQty * (yy + (yy * wastage / 100));
      final double totalProjectedAmount = price * totalReq;
      final double cost =
          masterLc != 0 ? (totalProjectedAmount / masterLc) * 100 : 0.0;

      return pack.copyWith(
        totalReq: totalReq,
        totalProjectedAmount: totalProjectedAmount,
        cost: cost,
      );
    }).toList();

    final double pSumTotalProjectedAmount =
        packingTotalProjected(updatedPacking);
    final double pSingleUnitPrice =
        packingSingleUnitPrice(pSumTotalProjectedAmount, totalQty) ?? 0.0;

    return LineItemRecalculationResult(
      items: updatedPacking,
      totalProjectedSum: pSumTotalProjectedAmount,
      singleUnitPrice: pSingleUnitPrice,
    );
  }

  /// Recalculates "other charge" line items for [product] (see [recalculateFabrics]).
  @override
  LineItemRecalculationResult<OtherChargeModel> recalculateOther({
    required CostProductModel product,
  }) {
    final int totalQty = product.qty;
    final double masterLc = product.masterLc;

    final List<OtherChargeModel> updatedOther = product.other.map((other) {
      final double yy = other.yy;
      final double wastage = other.wastage;
      final double price = other.price;

      final double totalReq = totalQty * (yy + (yy * wastage / 100));
      final double totalProjectedAmount = price * totalReq;
      final double cost =
          masterLc != 0 ? (totalProjectedAmount / masterLc) * 100 : 0.0;

      return other.copyWith(
        totalReq: totalReq,
        totalProjectedAmount: totalProjectedAmount,
        cost: cost,
      );
    }).toList();

    final double oSumTotalProjectedAmount =
        otherTotalProjected(updatedOther);
    final double oSingleUnitPrice =
        otherSingleUnitPrice(oSumTotalProjectedAmount, totalQty) ?? 0.0;

    return LineItemRecalculationResult(
      items: updatedOther,
      totalProjectedSum: oSumTotalProjectedAmount,
      singleUnitPrice: oSingleUnitPrice,
    );
  }

  /// Recalculates miscellaneous line items for [product] (see [recalculateFabrics]).
  @override
  LineItemRecalculationResult<MiscellaneousModel> recalculateMisc({
    required CostProductModel product,
  }) {
    final int totalQty = product.qty;
    final double masterLc = product.masterLc;

    final List<MiscellaneousModel> updatedMis = product.mis.map((mis) {
      final double yy = mis.yy;
      final double wastage = mis.wastage;
      final double price = mis.price;

      final double totalReq = totalQty * (yy + (yy * wastage / 100));
      final double totalProjectedAmount = price * totalReq;
      final double cost =
          masterLc != 0 ? (totalProjectedAmount / masterLc) * 100 : 0.0;

      return mis.copyWith(
        totalReq: totalReq,
        totalProjectedAmount: totalProjectedAmount,
        cost: cost,
      );
    }).toList();

    final double mSumTotalProjectedAmount = misTotalProjected(updatedMis);
    final double mSingleUnitPrice =
        misSingleUnitPrice(mSumTotalProjectedAmount, totalQty) ?? 0.0;

    return LineItemRecalculationResult(
      items: updatedMis,
      totalProjectedSum: mSumTotalProjectedAmount,
      singleUnitPrice: mSingleUnitPrice,
    );
  }
}
