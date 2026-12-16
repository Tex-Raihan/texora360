import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/calculations/cost_sheet_calculation.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_model.dart';
import 'package:texora360/model/cost_sheet/revision_log_update_order_model.dart';
import 'package:texora360/model/status/statusmap.dart';

void main() {
  test('older approved sheets use saved financials instead of live FOB', () {
    const saved = CostSheetDetail(
      id: 3,
      qty: 1000,
      plannedLines: 2,
      financials: {
        'fob': 10,
        'totalCost': 3000,
        'commercial': 0.2,
        'buying': 0.1,
        'totalMC': 80,
        'mcEarningPerDay': 100.5,
      },
    );
    const live = CostSheetCalculation(
      orderQty: 2000,
      fob: 12,
      plannedLines: 9,
      items: [],
      breakdown: [],
    );
    final baseline = CostSheetCalculation.savedPhaseOneComparison(saved);
    final phaseOne = live.phaseOneFigures(approved: baseline);
    expect(phaseOne.orderValue, 10000);
    expect(phaseOne.cogs, 3000);
    expect(phaseOne.cm, 6700);
    expect(phaseOne.lines, 2);
    expect(phaseOne.machines, 80);
  });

  const fabric = CostSheetLine(
    category: CostSheetCategory.fabric,
    itemName: 'Fabric',
    consumption: 1,
    price: 3,
  );
  const sewing = OperationalBreakdownLine(
    itemName: 'Shirt',
    smv: 20,
    mcPerLine: 40,
    efficiencyPct: 50,
  );
  const original = CostSheetCalculation(
    orderQty: 1000,
    fob: 10,
    plannedLines: 2,
    commercialFinance: 0.2,
    buyingCommission: 0.1,
    items: [fabric],
    breakdown: [sewing],
  );
  final budget = original.phaseOneComparison;
  const approvedFob = RevisionLogUpdateOrderLine(
    id: 1,
    costSheetId: 3,
    changeType: RevisionOrderChangeType.fobUpcharge,
    currentFob: 10,
    latestFob: 12,
    status: RevisionOrderStatus.approved,
  );
  const revised = CostSheetCalculation(
    orderQty: 1000,
    fob: 12,
    plannedLines: 9,
    commercialFinance: 0.24,
    buyingCommission: 0.12,
    items: [fabric],
    breakdown: [sewing],
  );

  test('Phase 2 stays blank before sheet or revision approval', () {
    expect(
      original.phaseTwoFigures(isApproved: true, approvedPhaseOne: budget),
      isNull,
    );
    expect(
      revised.phaseTwoFigures(isApproved: false, orderRevisions: [approvedFob]),
      isNull,
    );
    expect(
      revised.phaseTwoFigures(
        isApproved: true,
        approvedPhaseOne: budget,
        orderRevisions: [approvedFob.copyWith(status: RevisionOrderStatus.ceo)],
      ),
      isNull,
    );
    // A changed live order alone must not bypass revision approval.
    expect(
      revised.phaseTwoFigures(isApproved: true, approvedPhaseOne: budget),
      isNull,
    );
  });

  test(
    'approved FOB recalculates CM and earnings; approved budget stays fixed',
    () {
      final result = revised.phaseTwoFigures(
        isApproved: true,
        orderRevisions: [approvedFob],
        approvedPhaseOne: budget,
        commercialCost: 400,
      )!;
      expect(result.orderValue, 12000);
      expect(result.cogs, isNull);
      expect(result.commercial, 400);
      expect(result.commission, 100);
      expect(result.cm, 8500);
      expect(result.perPcsCm, 8.5);
      expect(result.mcEarningDay, closeTo(127.5, 1e-9));
      expect(result.mcEarningMonth, closeTo(3315, 1e-9));
      expect(result.lines, 2);
      expect(result.machines, 80);
      final summary = revised.phaseTwoSummaryJson(
        isApproved: true,
        orderRevisions: [approvedFob],
        approvedPhaseOne: budget,
        commercialCost: 400,
      )!;
      expect(summary['fob'], 12);
      expect(summary['totalCmValue'], 8500);
      expect(summary['totalMC'], 80);
      expect(summary['phaseTwoComparison']['cogs'], isNull);
      expect(summary.containsKey('phaseOneComparison'), isFalse);
      final phaseOne = revised.phaseOneFigures(approved: budget);
      expect(phaseOne.orderValue, 10000);
      expect(phaseOne.cm, 6700);
      expect(phaseOne.lines, 2);
    },
  );

  test('commercial falls back to current financial percentage', () {
    final result = revised.phaseTwoFigures(
      isApproved: true,
      orderRevisions: [approvedFob],
      approvedPhaseOne: budget,
    )!;
    expect(result.commercial, 240);
    expect(result.cm, 8660);
  });

  test('pending materials do not activate Phase 2 or affect its margin', () {
    const pending = CostSheetLine(
      category: CostSheetCategory.revisionNew,
      itemName: 'Label',
      consumption: 1,
      price: 1,
      revisionStatus: CostSheetRevisionStatus.ceo,
      extra: {'revisionCategory': CostSheetCategory.trim, 'quantity': 1000},
    );
    const calc = CostSheetCalculation(
      orderQty: 1000,
      fob: 12,
      plannedLines: 2,
      items: [fabric, pending],
      breakdown: [sewing],
    );
    expect(
      calc.phaseTwoFigures(isApproved: true, approvedPhaseOne: budget),
      isNull,
    );
    final result = calc.phaseTwoFigures(
      isApproved: true,
      approvedPhaseOne: budget,
      orderRevisions: [approvedFob],
      commercialCost: 400,
    )!;
    expect(result.cm, 8500);
  });

  test('approved new material activates Phase 2 and reaches costing basis', () {
    const added = CostSheetLine(
      category: CostSheetCategory.revisionNew,
      itemName: 'Label',
      consumption: 1,
      price: 1,
      revisionStatus: CostSheetRevisionStatus.approved,
      extra: {'revisionCategory': CostSheetCategory.trim, 'quantity': 1000},
    );
    const calc = CostSheetCalculation(
      orderQty: 1000,
      fob: 10,
      plannedLines: 2,
      items: [fabric, added],
      breakdown: [sewing],
    );
    final result = calc.phaseTwoFigures(
      isApproved: true,
      approvedPhaseOne: budget,
      commercialCost: 200,
    )!;
    expect(result.orderValue, 10000);
    expect(result.cogs, isNull);
    expect(result.cm, 5700);
    expect(result.perPcsCm, 5.7);
    expect(budget['cogs'], 3000);
  });

  test('approved SMV changes machine earnings without changing CM', () {
    const smv = RevisionLogUpdateOrderLine(
      id: 2,
      changeType: RevisionOrderChangeType.smvIncrease,
      currentSmv: 20,
      latestSmv: 30,
      status: RevisionOrderStatus.approved,
    );
    final result = revised.phaseTwoFigures(
      isApproved: true,
      approvedPhaseOne: budget,
      orderRevisions: [approvedFob, smv],
      commercialCost: 400,
    )!;
    expect(result.cm, 8500);
    expect(result.mcEarningDay, closeTo(85, 1e-9));
    expect(result.mcEarningMonth, closeTo(2210, 1e-9));
  });

  test('zero production and quantity give finite zero earnings', () {
    const empty = CostSheetCalculation(
      orderQty: 0,
      fob: 10,
      plannedLines: 0,
      items: [],
      breakdown: [],
    );
    final result = empty.phaseTwoFigures(
      isApproved: true,
      orderRevisions: [approvedFob],
    )!;
    expect(result.orderValue, 0);
    expect(result.perPcsCm, 0);
    expect(result.mcEarningDay, 0);
    expect(result.mcEarningMonth, 0);
  });
}
