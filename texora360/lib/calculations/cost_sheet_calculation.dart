import 'dart:math' as math;

import 'package:texora_equation/texora_equation.dart' as eq;
import '../model/cost_sheet/cost_sheet_model.dart';
import '../model/cost_sheet/revision_log_update_order_model.dart';
import '../model/status/statusmap.dart';

/// Display figures; calculation stays in [CostSheetCalculation].
typedef CostSheetPhaseFigures = ({
  double orderValue,
  double? cogs,
  double? commercial,
  double commission,
  double cm,
  double perPcsCm,
  double mcEarningDay,
  double mcEarningMonth,
  int lines,
  double machines,
});

/// Sewing minutes in one production day (a 10-hour shift) — the basis for
/// Avg. Production/Line.
const double costSheetWorkingMinutesPerDay = 600;

/// One Operational Breakdown row's derived figures.
class OperationalBreakdownFigures {
  final double avgProductionPerLine;
  final double requiredDays;
  final double cm;
  final double epm;
  final double revenuePerMc;
  final double totalCm;

  const OperationalBreakdownFigures({
    required this.avgProductionPerLine,
    required this.requiredDays,
    required this.cm,
    required this.epm,
    required this.revenuePerMc,
    required this.totalCm,
  });
}

class CostSheetCalculation {
  /// Order quantity in packs — FOB, COGS and CM are all per pack.
  final int orderQty;

  /// Pieces per pack (1–4); 0 when not chosen yet, read as 1.
  final int pack;
  final double fob;
  final int plannedLines;
  final List<CostSheetLine> items;
  final List<OperationalBreakdownLine> breakdown;
  final double? feasibilityEfficiencyPct;

  /// Feasibility report row 8: "Average Production Per Day".
  final double? feasibilityAverageProductionPerDay;

  /// Feasibility report's day-by-day learning-curve table, its "Days"
  /// total — how many days the order (in pieces) takes on each line.
  final double? feasibilityRequiredDays;
  final double commercialFinance;
  final double buyingCommission;

  /// While the Feasibility inputs (efficiencies) are still loading, the
  /// breakdown shows what was saved on each row instead of a figure worked
  /// out from a partial picture — which would flash a wrong Avg. Production
  /// before the real one arrives.
  final bool useSavedFigures;

  const CostSheetCalculation({
    required this.orderQty,
    this.pack = 0,
    required this.fob,
    required this.plannedLines,
    required this.items,
    required this.breakdown,
    this.feasibilityEfficiencyPct,
    this.feasibilityAverageProductionPerDay,
    this.feasibilityRequiredDays,
    this.commercialFinance = 0,
    this.buyingCommission = 0,
    this.useSavedFigures = false,
  });

  /// [row]'s efficiency % — the feasibility target when available.
  double efficiencyPctFor(OperationalBreakdownLine row) =>
      feasibilityEfficiencyPct ?? row.efficiencyPct;

  double requiredQty(CostSheetLine line) =>
      line.fixedQuantity ??
      line.consumption * orderQty * (1 + line.wastagePct / 100);

  double value(CostSheetLine line) => requiredQty(line) * line.price;
  double perPiece(CostSheetLine line) =>
      orderQty > 0 ? value(line) / orderQty : 0;

  /// A section's own lines, plus the "Add New Item" revisions Audit has
  /// accepted for it — an accepted new item is a line of that section
  /// from then on (CostSheetLine.isApprovedNewItem), so it belongs in its
  /// value as much as in its table.
  Iterable<CostSheetLine> _inCategory(String category) => items.where(
    (l) =>
        (l.category == category && !l.revision) ||
        (l.isApprovedNewItem && l.revisionSectionCategory == category),
  );
  double sectionValue(String category) =>
      _inCategory(category).fold(0, (sum, l) => sum + value(l));

  double sectionPerPiece(String category) =>
      orderQty > 0 ? sectionValue(category) / orderQty : 0;

  /// The Revision Log card's total — its approved lines, whichever of its
  /// categories they were saved under. Not part of any section's value
  /// above. A revision Audit has not accepted yet is shown in the card but
  /// counts for nothing (CostSheetLine.countsInCosting), so adding one
  /// moves no figure on the page.
  double get revisionLogValue => items
      .where((l) => l.inRevisionLog && l.countsInCosting)
      .fold(0, (sum, l) => sum + value(l));

  double get revisionLogPerPiece =>
      orderQty > 0 ? revisionLogValue / orderQty : 0;

  /// The part of [revisionLogValue] that is not already inside a
  /// section's own total: an accepted "Add New Item" row moves into its
  /// section ([_inCategory]), so only the accepted "Change Existing Item"
  /// rows are added on top of the five sections. The Revision Log's own
  /// pill goes on showing every accepted revision — this is what the COGS
  /// sum uses, so a new item is counted once and not twice.
  double get revisionLogCostingValue => items
      .where(
        (l) => l.inRevisionLog && l.countsInCosting && !l.isApprovedNewItem,
      )
      .fold(0, (sum, l) => sum + value(l));

  /// Phase 1 COGS — texora_equation's PhaseOneCogsCalculator: Σ each
  /// section's total costing value (Fabric, Stitching Trims, Finishing &
  /// Packing Trims, Value Addition, Other Charge).
  double get totalCostingValue => eq.PhaseOneCogsCalculator.calculate(
    fabric: sectionValue(CostSheetCategory.fabric),
    stitchingTrims: sectionValue(CostSheetCategory.trim),
    packingTrims: sectionValue(CostSheetCategory.packing),
    valueAddition: sectionValue(CostSheetCategory.mis),
    otherCharge: sectionValue(CostSheetCategory.other),
    revisionLog: revisionLogCostingValue,
  );

  /// Every line's value, all sections — bar the revisions still waiting
  /// on Audit, which cost nothing until they are accepted.
  double get totalMaterialValue =>
      items.where((l) => l.countsInCosting).fold(0, (sum, l) => sum + value(l));

  /// One material section's lines for direct cost — the Revision Log is
  /// never part of it.
  List<CostSheetLine> _directCostLines(String category) =>
      items.where((l) => l.category == category && !l.inRevisionLog).toList();

  /// Direct cost per garment (the page's COGS) — texora_equation's
  /// TotalDirectCostCalculator: fabrics + trims + packing + other + mis,
  /// each section being Σ price × yy × (1 + wastage / 100) over its lines.
  double get directCost =>
      eq.TotalDirectCostCalculator.calculate(this, _costSheetAdapter);

  /// Direct cost as a share of FOB: (directCost / fob) × 100.
  double get directCostPercent => eq.DirectCostPercentCalculator.calculate(
    directCost: directCost,
    fob: fob,
  );

  /// Cost of goods per garment (COGS).
  double get costPerPiece => orderQty > 0 ? totalMaterialValue / orderQty : 0;

  /// COGS + Commercial & Finance + Buying Commission
  double get totalCostPerPiece => eq.TotalCostCalculator.calculate(
    directCost: directCost,
    finance: commercialFinance,
    commision: buyingCommission,
  );

  /// CM per garment: FOB − COGS − Commercial & Finance − Buying Commission
  double get cmPerPiece =>
      eq.NormalCMCalculator.calculate(fob: fob, totalCost: totalCostPerPiece);

  /// CM % = CM / FOB × 100 (texora_equation's CMPercentCalculator).
  double get cmPercent =>
      eq.CMPercentCalculator.calculate(cm: cmPerPiece, fob: fob);
  double get totalCmValue => cmPerPiece * orderQty;

  /// Pieces per pack, at least 1.
  int get _packSize => pack > 0 ? pack : 1;

  /// Order quantity in pieces (packs × pieces per pack) — what the sewing
  /// line turns out, and what Avg. Production is counted in.
  int get orderPcs => orderQty * _packSize;
  double get orderValue => fob * orderQty;
  double get _totalSmv => breakdown.fold(0, (sum, r) => sum + r.smv);
  int get _lines => math.max(plannedLines, 1);

  OperationalBreakdownFigures figuresFor(OperationalBreakdownLine row) {
    final avg =
        feasibilityAverageProductionPerDay ??
        (useSavedFigures && row.target > 0
            ? row.target
            : row.smv > 0
            ? row.mcPerLine *
                  costSheetWorkingMinutesPerDay *
                  (efficiencyPctFor(row) / 100) /
                  row.smv
            : 0.0);
    final cm = _totalSmv > 0 ? cmPerPiece * row.smv / _totalSmv : 0.0;
    final totalCm = eq.TotalCmCalculator.calculate(totalQty: orderQty, cm: cm);
    // The Feasibility report's day count when it is loaded; otherwise the
    // order's pieces (not packs — Avg. Production is pieces a day) over the
    // lines' daily production.
    final feasibilityDays = feasibilityRequiredDays;
    final requiredDays = feasibilityDays != null && feasibilityDays > 0
        ? feasibilityDays
        : eq.ProductionDaysCalculator.calculate(
                qty: orderPcs,
                plannedLine: _lines,
                avgProduction: avg,
              ) ??
              0;
    final machines = row.mcPerLine * _lines;
    return OperationalBreakdownFigures(
      avgProductionPerLine: avg,
      // Feasibility days, else Order Pcs / Line (Budget) / Avg. Production.
      requiredDays: requiredDays,
      cm: cm,
      epm: eq.EPMCalculator.calculate(cm: cm, smv: row.smv),
      // (Order Qty × CM) / (Required Day × total machines).
      revenuePerMc: requiredDays > 0 && machines > 0
          ? totalCm / (requiredDays * machines)
          : 0,
      totalCm: totalCm,
    );
  }

  /// What one line would turn out in a day at 100% efficiency:
  /// MC/Line × working minutes per day ÷ SMV. The Operational Breakdown
  /// popup's "100% Target" — [figuresFor]'s average production scaled up
  /// from the row's own efficiency.
  double hundredPercentTargetFor(OperationalBreakdownLine row) =>
      row.smv > 0 ? row.mcPerLine * costSheetWorkingMinutesPerDay / row.smv : 0;

  /// Garments one line completes per day — the slowest breakdown row.
  double get avgProductionPerLine {
    if (breakdown.isEmpty) return 0;
    return breakdown
        .map((r) => figuresFor(r).avgProductionPerLine)
        .reduce(math.min);
  }

  /// Machines on one line, across every breakdown row.
  double get machinesPerLine =>
      breakdown.fold(0, (sum, r) => sum + r.mcPerLine);

  double get totalMachines => machinesPerLine * _lines;

  double get productionDays => breakdown.isEmpty
      ? 0
      : breakdown.map((r) => figuresFor(r).requiredDays).reduce(math.max);

  /// Revenue Per MC summed over every Operational Breakdown row — what one
  /// machine earns in a day.
  double get revenuePerMc =>
      breakdown.fold(0, (sum, r) => sum + figuresFor(r).revenuePerMc);

  /// MC / Month — texora_equation's Σ Revenue Per MC (every Operational
  /// Breakdown row) × 26 working days.
  double get mcPerMonth => eq.McPerMonthCalculator.calculate(
    revenuePerMc: breakdown.map((r) => figuresFor(r).revenuePerMc),
  );

  /// CM each machine earns per day: CM per piece (CM per pack ÷ pack) ×
  /// garments/line/day ÷ machines/line.
  double get mcEarningPerDay => machinesPerLine > 0
      ? cmPerPiece / _packSize * avgProductionPerLine / machinesPerLine
      : 0;

  /// The existing Phase 1 comparison formulas, also saved as the approved
  /// baseline. This does not change the material or operational calculations.
  Map<String, dynamic> get phaseOneComparison {
    final cogs = totalCostingValue;
    final commercial = commercialFinance * orderQty;
    final commission = buyingCommission * orderQty;
    final cm = orderValue - (cogs + commercial + commission);
    return Map.unmodifiable({
      'orderValue': orderValue,
      'cogs': cogs,
      'commercial': commercial,
      'commission': commission,
      'cm': cm,
      'perPcsCm': orderQty > 0 ? cm / orderQty : 0.0,
      'mcEarningDay': revenuePerMc,
      'mcEarningMonth': mcPerMonth,
      'lines': plannedLines,
      'machines': totalMachines,
    });
  }

  /// An older approval uses its persisted budget, never the live order.
  static Map<String, dynamic> savedPhaseOneComparison(CostSheetDetail sheet) {
    final snapshot = sheet.financials['phaseOneComparison'];
    if (snapshot is Map<String, dynamic>) return Map.unmodifiable(snapshot);
    final orderValue = sheet.financial('fob') * sheet.qty;
    final cogs = sheet.financial('totalCost');
    final commercial = sheet.financial('commercial') * sheet.qty;
    final commission = sheet.financial('buying') * sheet.qty;
    final cm = orderValue - (cogs + commercial + commission);
    final rows = sheet.itemSets.where((row) => !row.revision).toList();
    final earning = rows.isEmpty
        ? sheet.financial('mcEarningPerDay')
        : rows.fold<double>(0, (sum, row) => sum + row.revenuePerMc);
    return Map.unmodifiable({
      'orderValue': orderValue,
      'cogs': cogs,
      'commercial': commercial,
      'commission': commission,
      'cm': cm,
      'perPcsCm': sheet.qty > 0 ? cm / sheet.qty : 0.0,
      'mcEarningDay': earning,
      'mcEarningMonth': eq.McPerMonthCalculator.calculate(
        revenuePerMc: [earning],
      ),
      'lines': sheet.plannedLines,
      'machines': sheet.financial('totalMC'),
    });
  }

  /// Read an approved snapshot for display, or calculate the current budget.
  /// Maps are used only for saved JSON; the UI receives typed figures.
  CostSheetPhaseFigures phaseOneFigures({Map<String, dynamic>? approved}) {
    final saved = approved ?? phaseOneComparison;
    double number(String key) => (saved[key] as num?)?.toDouble() ?? 0;
    return (
      orderValue: number('orderValue'),
      cogs: number('cogs'),
      commercial: number('commercial'),
      commission: number('commission'),
      cm: number('cm'),
      perPcsCm: number('perPcsCm'),
      mcEarningDay: number('mcEarningDay'),
      mcEarningMonth: number('mcEarningMonth'),
      lines: number('lines').toInt(),
      machines: number('machines'),
    );
  }

  /// An approved Revision Log entry starts Phase 2. Pending and sent-back
  /// entries never activate it or contribute their requested figures.
  CostSheetPhaseFigures? phaseTwoFigures({
    required bool isApproved,
    List<RevisionLogUpdateOrderLine> orderRevisions = const [],
    Map<String, dynamic>? approvedPhaseOne,
    double? commercialCost,
  }) {
    if (!isApproved) return null;
    final approvedOrders =
        orderRevisions.where((row) => row.isApproved).toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    final hasApprovedRevision =
        approvedOrders.isNotEmpty ||
        items.any(
          (line) =>
              line.inRevisionLog &&
              line.revisionStatus == CostSheetRevisionStatus.approved,
        ) ||
        breakdown.any(
          (row) =>
              row.revision &&
              row.revisionStatus == CostSheetRevisionStatus.approved,
        );
    if (!hasApprovedRevision) return null;

    final budget = phaseOneFigures(approved: approvedPhaseOne);
    // The order reloads its latest FOB after revision approval. Phase 1's
    // saved order value remains untouched; Phase 2 uses the current FOB.
    final totalOrderValue = orderValue;
    final commercial = commercialCost ?? commercialFinance * orderQty;
    final commission = budget.commission;
    // PI COGS remains hidden. Until that integration is enabled, margins
    // follow the costing basis including only approved material revisions.
    final cm = totalOrderValue - (totalCostingValue + commercial + commission);
    final perPcsCm = orderQty > 0 ? cm / orderQty : 0.0;
    final smvChanges = approvedOrders.where((row) => !row.isFob).toList();
    final smvFactor =
        smvChanges.isNotEmpty && _totalSmv > 0 && smvChanges.last.latestSmv > 0
        ? smvChanges.last.latestSmv / _totalSmv
        : 1.0;
    final earnings = _phaseTwoMachineRevenue(
      perPcsCm: perPcsCm,
      lines: budget.lines,
      machines: budget.machines,
      smvFactor: smvFactor,
    );
    return (
      orderValue: totalOrderValue,
      cogs: null,
      commercial: commercial,
      commission: commission,
      cm: cm,
      perPcsCm: perPcsCm,
      mcEarningDay: earnings.fold<double>(0, (sum, value) => sum + value),
      mcEarningMonth: eq.McPerMonthCalculator.calculate(revenuePerMc: earnings),
      lines: budget.lines,
      machines: budget.machines,
    );
  }

  /// Phase 1's SMV allocation and Revenue/MC formulas with the revised CM.
  /// Line and machine totals retain the approved budget.
  List<double> _phaseTwoMachineRevenue({
    required double perPcsCm,
    required int lines,
    required double machines,
    required double smvFactor,
  }) {
    final earnings = <double>[];
    for (final row in breakdown) {
      if (row.revision) continue;
      final avg = figuresFor(row).avgProductionPerLine / smvFactor;
      final days =
          feasibilityRequiredDays != null && feasibilityRequiredDays! > 0
          ? feasibilityRequiredDays! * smvFactor
          : eq.ProductionDaysCalculator.calculate(
                  qty: orderPcs,
                  plannedLine: lines,
                  avgProduction: avg,
                ) ??
                0;
      final rowMachines = machinesPerLine > 0
          ? machines * row.mcPerLine / machinesPerLine
          : 0.0;
      final rowCm = _totalSmv > 0 ? perPcsCm * row.smv / _totalSmv : 0.0;
      final totalCm = eq.TotalCmCalculator.calculate(
        totalQty: orderQty,
        cm: rowCm,
      );
      earnings.add(
        days > 0 && rowMachines > 0 ? totalCm / (days * rowMachines) : 0.0,
      );
    }
    return earnings;
  }

  /// JSON is used only at the persistence boundary, after calculation.
  Map<String, dynamic>? phaseTwoSummaryJson({
    required bool isApproved,
    List<RevisionLogUpdateOrderLine> orderRevisions = const [],
    Map<String, dynamic>? approvedPhaseOne,
    double? commercialCost,
  }) {
    final figures = phaseTwoFigures(
      isApproved: isApproved,
      orderRevisions: orderRevisions,
      approvedPhaseOne: approvedPhaseOne,
      commercialCost: commercialCost,
    );
    if (figures == null) return null;
    return {
      ...toSummaryJson(),
      'cm': figures.perPcsCm,
      'cmPercent': eq.CMPercentCalculator.calculate(
        cm: figures.perPcsCm,
        fob: fob,
      ),
      'perPcsCm': figures.perPcsCm,
      'perDznCm': figures.perPcsCm * 12,
      'totalCmValue': figures.cm,
      'totalMC': figures.machines,
      'mcEarningPerDay': figures.mcEarningDay,
      'commercial': orderQty > 0 ? (figures.commercial ?? 0) / orderQty : 0.0,
      'buying': orderQty > 0 ? figures.commission / orderQty : 0.0,
      'phaseTwoComparison': {
        'orderValue': figures.orderValue,
        'cogs': figures.cogs,
        'commercial': figures.commercial,
        'commission': figures.commission,
        'cm': figures.cm,
        'perPcsCm': figures.perPcsCm,
        'mcEarningDay': figures.mcEarningDay,
        'mcEarningMonth': figures.mcEarningMonth,
        'lines': figures.lines,
        'machines': figures.machines,
      },
    };
  }

  Map<String, dynamic> toSummaryJson() => {
    'fob': fob,
    'cm': cmPerPiece,
    'cmPercent': cmPercent,
    'perPcsCm': cmPerPiece,
    'perDznCm': cmPerPiece * 12,
    'totalRawMat': math.max(costPerPiece, 0),
    'totalCost': math.max(totalMaterialValue, 0),
    'totalCmValue': totalCmValue,
    'productionDays': productionDays,
    'avgProduction': avgProductionPerLine,
    'totalMC': totalMachines,
    'mcEarningPerDay': mcEarningPerDay,
  };
}

/// texora_equation adapter for a cost sheet line: yy = consumption.
final eq.MaterialAdapter<CostSheetLine> costSheetLineMaterialAdapter =
    eq.MaterialAdapter<CostSheetLine>(
      yy: (l) => l.consumption,
      price: (l) => l.price,
      wastage: (l) => l.wastagePct,
    );

/// One texora_equation material section, read from [category]'s lines.
/// Only read for totals here, so writing back is a no-op.
eq.MaterialSection<CostSheetCalculation, CostSheetLine> _costSheetSection(
  String category,
) => eq.MaterialSection<CostSheetCalculation, CostSheetLine>(
  read: (calc) => calc._directCostLines(category),
  write: (calc, _) => calc,
  adapter: costSheetLineMaterialAdapter,
);

/// texora_equation's view of a cost sheet — what
/// [eq.TotalDirectCostCalculator] reads the five material sections from.
final eq.CostSheetAdapter<CostSheetCalculation> _costSheetAdapter =
    eq.CostSheetAdapter<CostSheetCalculation>(
      fob: (calc) => calc.fob,
      qty: (calc) => calc.orderQty,
      pack: (_) => 0,
      plannedLine: (calc) => calc.plannedLines,
      smv: (calc) => calc._totalSmv,
      totalMC: (calc) => calc.totalMachines,
      commercial: (calc) => calc.commercialFinance,
      buying: (calc) => calc.buyingCommission,
      fabrics: _costSheetSection(CostSheetCategory.fabric),
      trims: _costSheetSection(CostSheetCategory.trim),
      packing: _costSheetSection(CostSheetCategory.packing),
      other: _costSheetSection(CostSheetCategory.other),
      mis: _costSheetSection(CostSheetCategory.mis),
    );
