/// Result of [CostSheetCalculator.calculatePhaseOne].
class PhaseOneResult {
  final double masterLc;
  final double totalRawMat;
  final double totalCommercial;
  final double buyingCommission;
  final double totalCm;
  final double perPcsCm;
  final double perDznCm;

  const PhaseOneResult({
    required this.masterLc,
    required this.totalRawMat,
    required this.totalCommercial,
    required this.buyingCommission,
    required this.totalCm,
    required this.perPcsCm,
    required this.perDznCm,
  });
}

/// Result of a per-category line-item recalculation (fabric/trim/packing/
/// other/misc): the updated item list plus its aggregate projected-amount
/// sum and single unit price.
class LineItemRecalculationResult<T> {
  final List<T> items;
  final double totalProjectedSum;
  final double singleUnitPrice;

  const LineItemRecalculationResult({
    required this.items,
    required this.totalProjectedSum,
    required this.singleUnitPrice,
  });
}
