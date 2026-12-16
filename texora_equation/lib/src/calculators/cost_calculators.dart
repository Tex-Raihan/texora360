// Pure costsheet formulas. Every function takes plain numbers, so any
// project can call them with values read from its own models.

/// price × yy plus wastage %. Returns 0 when yy or price is 0.
class CostCalculatorHelper {
  static double costWithWastage(double yy, double price, double wastage) {
    if (yy == 0 || price == 0) return 0.0;
    final double baseCost = price * yy;
    final double wastageCost = baseCost * (wastage / 100);
    return baseCost + wastageCost;
  }
}

class ChargeMisCalculator {
  /// um × price. Returns 0 when um or price is 0.
  static double calculate(double um, double price) {
    if (um == 0 || price == 0) return 0.0;
    return um * price;
  }
}

class FinanceCalculator {
  /// finance = fob × commercial / 100
  static double calculate({required double fob, required double commercial}) {
    return (fob * commercial) / 100;
  }
}

class CommisionCalculator {
  /// commision = fob × buying / 100
  static double calculate({required double fob, required double buying}) {
    return (fob * buying) / 100;
  }
}

class TotalCostCalculator {
  /// totalCost = directCost + finance + commision
  static double calculate({
    required double directCost,
    required double finance,
    required double commision,
  }) {
    return directCost + finance + commision;
  }
}

class NormalCMCalculator {
  /// cm = fob − totalCost (0 when totalCost is null)
  static double calculate({required double fob, required double? totalCost}) {
    if (totalCost == null) return 0.0;
    return fob - totalCost;
  }
}

class CMPercentCalculator {
  /// CM% = cm / fob × 100
  static double calculate({required double cm, required double fob}) {
    if (fob == 0.0) return 0.0;
    return (cm / fob) * 100;
  }
}

class DirectCostPercentCalculator {
  /// directCost% = directCost / fob × 100
  static double calculate({required double directCost, required double fob}) {
    if (fob == 0.0) return 0.0;
    return (directCost / fob) * 100;
  }
}

class CommercialPercentCalculator {
  /// commercial% = commercial / fob × 100
  static double calculate({required double commercial, required double fob}) {
    if (fob == 0.0) return 0.0;
    return (commercial / fob) * 100;
  }
}

class BuyingCommissionPercentCalculator {
  /// commission% = commission / fob × 100
  static double calculate({required double commission, required double fob}) {
    if (fob == 0.0) return 0.0;
    return (commission / fob) * 100;
  }
}

class McPerMonthCalculator {
  /// Working days in a month used for MC / Month.
  static const int workDays = 26;

  /// MC / Month = Σ revenuePerMc × [workDays]
  /// (one Revenue Per MC per operational breakdown row).
  static double calculate({
    required Iterable<double> revenuePerMc,
    int days = workDays,
  }) {
    final double total = revenuePerMc.fold(0.0, (sum, v) => sum + v);
    return total * days;
  }
}

class TotalCmCalculator {
  /// totalCm = totalQty × per pcs CM
  static double calculate({required int totalQty, required double cm}) {
    return totalQty * cm;
  }
}

class RevenuePerMcCalculator {
  /// revenuePerMc = totalCm / (mcPerLine × lines). 0 when there are no
  /// machines.
  static double calculate({
    required double totalCm,
    required double mcPerLine,
    required int lines,
  }) {
    final double machines = mcPerLine * lines;
    if (machines == 0) return 0.0;
    return totalCm / machines;
  }
}

class EPMCalculator {
  /// EPM = cm / smv
  static double calculate({required double cm, required double smv}) {
    if (smv == 0.0) return 0.0;
    return cm / smv;
  }
}

class TotalCmEarnedCalculator {
  /// totalCmEarn = cm × avgProduction
  static double calculate({required double cm, required double avgProduction}) {
    return cm * avgProduction;
  }
}

class McCostCalculator {
  /// mcCost = (totalCmEarn / totalMC) / pack
  static double calculate({
    required double? totalCmEarn,
    required double totalMC,
    required num pack,
  }) {
    if (totalCmEarn == null || totalMC == 0 || pack == 0) return 0.0;
    return (totalCmEarn / totalMC) / pack;
  }
}

class MachineCostMonthCalculator {
  /// monthly machine cost = mcCost × 26
  static double calculate({required double mcCost}) => mcCost * 26;
}

class ProductionDaysCalculator {
  /// qty / (avgProduction × plannedLine). Null when inputs are not positive.
  static double? calculate({
    required int qty,
    required int plannedLine,
    required double avgProduction,
  }) {
    if (qty <= 0 || plannedLine <= 0) return null;
    if (avgProduction <= 0) return null;
    return qty / (avgProduction * plannedLine);
  }
}

class NormalTotalTargetCM {
  /// 42 × totalMC / avgProduction
  static double calculate({required double totalMC, required double avgProduction}) {
    if (avgProduction <= 0) return 0.0;
    return (42 * totalMC) / avgProduction;
  }
}

class SingleUnitPriceCalculator {
  /// totalProjected / qty. Null when qty is 0.
  static double? calculate(double totalProj, int qty) {
    if (qty == 0) return null;
    return totalProj / qty;
  }
}

class PhaseOneCogsCalculator {
  /// Phase 1 COGS = Σ each section's total costing value:
  /// fabric + stitching trims + finishing & packing trims
  /// + value addition + other charge + revision log.
  static double calculate({
    required double fabric,
    required double stitchingTrims,
    required double packingTrims,
    required double valueAddition,
    required double otherCharge,
    double revisionLog = 0,
  }) {
    return fabric +
        stitchingTrims +
        packingTrims +
        valueAddition +
        otherCharge +
        revisionLog;
  }
}

/// Phase one values (from FOB and projected material amounts).
class PhaseOne {
  final double fob;
  final int totalQty;
  final double finance;
  final double commission;
  final double fabricTotalProj;
  final double packTotalProj;
  final double trimTotalProj;
  final double misTotalProj;
  final double otherTotalProj;

  const PhaseOne({
    required this.fob,
    required this.totalQty,
    required this.finance,
    required this.commission,
    required this.fabricTotalProj,
    required this.packTotalProj,
    required this.trimTotalProj,
    required this.misTotalProj,
    required this.otherTotalProj,
  });

  double get masterLc => fob * totalQty;
  double get totalRawMat =>
      fabricTotalProj + packTotalProj + trimTotalProj + misTotalProj + otherTotalProj;
  double get totalCommercial => finance * totalQty;
  double get buyingCommission => commission * totalQty;
  double get totalCm => masterLc - totalRawMat - totalCommercial - buyingCommission;
  double get perPcsCm => totalQty != 0 ? totalCm / totalQty : 0.0;
  double get perDznCm => perPcsCm * 12;
}

/// Phase two values (from actual PI values).
class PhaseTwoCalculator {
  /// masterLc − totalPiValueAll − totalCommercial − buyingComission
  static double totalCmValuePtwo({
    required double masterLc,
    required double totalPiValueAll,
    required double totalCommercial,
    required double buyingComission,
  }) {
    return masterLc - totalPiValueAll - totalCommercial - buyingComission;
  }

  static double perPcsCmPtwo({required double totalCmValuePtwo, required int qty}) {
    if (qty == 0) return 0.0;
    return totalCmValuePtwo / qty;
  }

  static double perDznCmPtwo({required double totalCmValuePtwo, required int qty}) {
    return perPcsCmPtwo(totalCmValuePtwo: totalCmValuePtwo, qty: qty) * 12;
  }

  static double totalCmEarn({required double perPcsCmPtwo, required double avgProduction}) {
    return perPcsCmPtwo * avgProduction;
  }

  static double cmPercent({required double perPcsCmPtwo, required double fob}) {
    if (fob == 0) return 0.0;
    return (perPcsCmPtwo / fob) * 100;
  }

  static double mcCostPtwo({
    required double perPcsCmPtwo,
    required double avgProduction,
    required double totalMC,
    required num pack,
  }) {
    if (totalMC == 0 || pack == 0) return 0.0;
    return (perPcsCmPtwo * avgProduction / totalMC) / pack;
  }
}

class othermisCalculator {
  static int calculateTotalMisRequirement({
    required double yy,
    required double price,
    required double wastage,
    required int totalQty,
  }) {
    final double umcalc = yy + (yy * wastage / 100);
    return totalQty * umcalc.toInt();
  }

  static double calculatetotalProjectedAmount({required double price, required int totalReq}) {
    return price * totalReq;
  }

  static double calculate({required double totalProjectedAmount, required double masterLc}) {
    return masterLc != 0 ? (totalProjectedAmount / masterLc) * 100 : 0.0;
  }

  static double calculateTotalCost({required double yy, required double price}) {
    return yy * price;
  }
}

// Kept from merchant equation.dart (commented reference formulas, unchanged).
/////////////////////-----DO------NOT-------DELETE-----////////////////
// class FinanceCalculator {
//   final CostProductModel model;

//   FinanceCalculator(this.model);

//   /// Computes: directCost * (commercial / 100)
//   /// where 'commercial' is a percentage (e.g., 10 means 10%)
//   double calculateTotalCost() {
//     try {
//       final double directCost = (model.directCost);
//       final double commercialPercent = (model.commercial);

//       print('\n\n********directCost: $directCost');
//       print('********commercialPercent: $commercialPercent\n\n');

//       // Treat commercial as a percentage
//       return directCost * (commercialPercent / 100);
//     } catch (e) {
//       // In production, consider logging the error
//       return 0.0;
//     }
//   }
// }

// class FobCalculator {
//   final CostProductModel model;
//   FobCalculator(this.model);
//   double calculateFob() {
//     try {
//       final double cm = (model.cm);
//       final double directCost = (model.directCost);
//       final double finance = (model.finance);
//       final double buyingPercent = (model.buying);

//       final double buying = buyingPercent / 100;
//       final double denominator = 100 * buying;
//       print('\n\n********cm: $cm');
//       print('********directCost: $directCost');
//       print('********finance: $finance');
//       print('********buying: $buying');
//       print('********denominator: $denominator\n\n');
//       return (cm + directCost + finance) * (100/(100 - denominator));

//     } catch (e) {
//       print("FOB Calculation error: $e");
//       return 0.0;
//     }
//   }
// }

// class CommisionCalculator {
//   final CostProductModel model;

//   CommisionCalculator(this.model);

//   /// Calculates commission = fob - (cm + directCost + finance)
//   double calculateCommission() {
//     try {
//       final double fob = (model.fob);
//       final double cm = (model.cm);
//       final double directCost = (model.directCost);
//       final double finance = (model.finance);

//       final comission = fob - (cm + directCost + finance);

//       print('********fob: $fob');
//       print('********cm: $cm');
//       print('********directCost: $directCost');
//       print('********finance: $finance');
//       print('********comission: $comission');

//       return comission;
//     } catch (e) {
//       // Handle or log the error
//       return 0.0;
//     }
//   }
// }
/////////////////////-----DO------NOT-------DELETE-----////////////////
