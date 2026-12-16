import '../calculators/material_calculators.dart';
import 'material_adapter.dart';

class CostSheetResult {
  final double masterLc;
  final double directCost;
  final double finance;
  final double commision;
  final double totalCost;
  final double cm;
  final double cmPercent;
  final double epm;
  final double avgProduction;
  final double totalCmEarn;
  final double mcCost;
  final double? productionDays;
  final double machineCost; /// Monthly machine cost (mcCost × 26).

  // Phase one
  final double totalRawMat;
  final double totalCommercial;
  final double buyingComission;
  final double totalCmValue;
  final double perPcsCm;
  final double perDznCm;

  // Phase two
  final double totalPiValueAll;
  final double totalCmValuePtwo;
  final double perPcsCmPtwo;
  final double perDznCmPtwo;
  final double totalCmEarnPtwo;
  final double cmPercentPtwo;
  final double mcCostPtwo;

  // Material section totals
  final MaterialSectionSummary fabric;
  final MaterialSectionSummary trim;
  final MaterialSectionSummary packing;
  final MaterialSectionSummary other;
  final MaterialSectionSummary mis;

  const CostSheetResult({
    required this.masterLc,
    required this.directCost,
    required this.finance,
    required this.commision,
    required this.totalCost,
    required this.cm,
    required this.cmPercent,
    required this.epm,
    required this.avgProduction,
    required this.totalCmEarn,
    required this.mcCost,
    required this.productionDays,
    required this.machineCost,
    required this.totalRawMat,
    required this.totalCommercial,
    required this.buyingComission,
    required this.totalCmValue,
    required this.perPcsCm,
    required this.perDznCm,
    required this.totalPiValueAll,
    required this.totalCmValuePtwo,
    required this.perPcsCmPtwo,
    required this.perDznCmPtwo,
    required this.totalCmEarnPtwo,
    required this.cmPercentPtwo,
    required this.mcCostPtwo,
    required this.fabric,
    required this.trim,
    required this.packing,
    required this.other,
    required this.mis,
  });
}

/// Totals of one material section (fabric, trim, ...).
class MaterialSectionSummary {
  final double totalProjectedSum;
  final double singleUnitPrice; /// Σ totalProjectedAmount / qty
  final double totalReq; /// Σ totalReq (also used as the section's total qty)
  final double? avgMatPrice;
  final double totalCost;
  final double totalPiValue;

  const MaterialSectionSummary({
    required this.totalProjectedSum,
    required this.singleUnitPrice,
    required this.totalReq,
    required this.avgMatPrice,
    required this.totalCost,
    required this.totalPiValue,
  });

  static const empty = MaterialSectionSummary(
    totalProjectedSum: 0,
    singleUnitPrice: 0,
    totalReq: 0,
    avgMatPrice: null,
    totalCost: 0,
    totalPiValue: 0,
  );
}

class MaterialSection<P, T> {
  final List<T> Function(P product) _read;
  final P Function(P product, List<T> items) _write;
  final MaterialAdapter<T> _adapter;

  const MaterialSection({
    required List<T> Function(P product) read,
    required P Function(P product, List<T> items) write,
    required MaterialAdapter<T> adapter,
  })  : _read = read,
        _write = write,
        _adapter = adapter;

  double directCost(P product) =>
      MaterialCalculator.totalApprovedCost(_read(product), _adapter);

  double totalPiValue(P product) =>
      MaterialCalculator.totalPiValue(_read(product), _adapter);

  (P, MaterialSectionSummary) recalculate(P product, int totalQty, double masterLc) {
    final result = MaterialCalculator.recalculate(
      items: _read(product),
      adapter: _adapter,
      totalQty: totalQty,
      masterLc: masterLc,
    );
    final items = result.items;
    final summary = MaterialSectionSummary(
      totalProjectedSum: result.totalProjectedSum,
      singleUnitPrice: result.singleUnitPrice,
      totalReq: MaterialCalculator.totalReq(items, _adapter),
      avgMatPrice: MaterialCalculator.avgMatPrice(items, _adapter),
      totalCost: MaterialCalculator.totalCost(items, _adapter),
      totalPiValue: MaterialCalculator.totalPiValue(items, _adapter),
    );
    return (_write(product, items), summary);
  }
}

class CostSheetAdapter<P> {
  final double Function(P p) fob;
  final int Function(P p) qty;
  final int Function(P p) pack;
  final int Function(P p) plannedLine;
  final double Function(P p) smv;
  final double Function(P p) totalMC;
  final double Function(P p) commercial;
  final double Function(P p) buying;
  final double Function(P p) additionalEff;
  final double Function(P p) cm;

  /// Material lists. Leave null for a section your model does not have.
  final MaterialSection<P, dynamic>? fabrics;
  final MaterialSection<P, dynamic>? trims;
  final MaterialSection<P, dynamic>? packing;
  final MaterialSection<P, dynamic>? other;
  final MaterialSection<P, dynamic>? mis;

  /// Copy the calculated values into your model (needed for recalculation).
  final P Function(P p, CostSheetResult result)? applyResult;

  const CostSheetAdapter({
    required this.fob,
    required this.qty,
    required this.pack,
    required this.plannedLine,
    required this.smv,
    required this.totalMC,
    required this.commercial,
    required this.buying,
    this.additionalEff = _zero,
    this.cm = _zero,
    this.fabrics,
    this.trims,
    this.packing,
    this.other,
    this.mis,
    this.applyResult,
  });

  static double _zero(Object? _) => 0.0;
}
