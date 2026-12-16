import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/calculations/cost_sheet_calculation.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_model.dart';
import 'package:texora360/model/status/statusmap.dart';

void main() {
  const fabric = CostSheetLine(
    category: CostSheetCategory.fabric,
    itemName: 'Twill',
    consumption: 1.5,
    wastagePct: 10,
    price: 2,
  );
  // An accepted revision: only once Audit approves one do its figures
  // reach the sheet's (CostSheetLine.countsInCosting).
  const revision = CostSheetLine(
    id: 7,
    category: CostSheetCategory.revision,
    itemName: 'Extra label',
    price: 0.5,
    extra: {'quantity': 100},
    revisionStatus: CostSheetRevisionStatus.approved,
  );
  const shirt = OperationalBreakdownLine(
    itemName: 'Shirt',
    smv: 20,
    mcPerLine: 40,
    efficiencyPct: 50,
  );

  final calc = CostSheetCalculation(
    orderQty: 1000,
    fob: 5,
    plannedLines: 2,
    items: const [fabric, revision],
    breakdown: const [shirt],
  );

  test('line quantity includes wastage; revision uses its own quantity', () {
    expect(calc.requiredQty(fabric), closeTo(1650, 1e-9)); // 1.5 x 1000 x 1.1
    expect(calc.value(fabric), closeTo(3300, 1e-9));
    expect(calc.requiredQty(revision), 100);
    expect(calc.value(revision), 50);
  });

  test('COGS and CM per piece', () {
    expect(calc.costPerPiece, closeTo(3.35, 1e-9)); // (3300 + 50) / 1000
    // CM comes from the direct cost, which leaves the Revision Log out.
    expect(calc.directCost, closeTo(3.3, 1e-9));
    expect(calc.cmPerPiece, closeTo(1.7, 1e-9));
    expect(calc.cmPercent, closeTo(34, 1e-9));
  });

  test('a revision costs nothing until it is accepted', () {
    // Raised and waiting on Audit, and the same row unsaved: neither
    // reaches the sheet's figures. Only the accepted one above does.
    const raised = CostSheetLine(
      id: 8,
      category: CostSheetCategory.revisionOld,
      itemName: 'Twill price change',
      price: 0.5,
      extra: {'quantity': 100},
      revisionStatus: CostSheetRevisionStatus.raised,
    );
    const unsaved = CostSheetLine(
      category: CostSheetCategory.revisionOld,
      itemName: 'Just added',
      price: 0.5,
      extra: {'quantity': 100},
    );
    final c = CostSheetCalculation(
      orderQty: 1000,
      fob: 5,
      plannedLines: 2,
      items: const [fabric, raised, unsaved],
      breakdown: const [],
    );
    expect(c.revisionLogValue, 0);
    expect(c.totalMaterialValue, closeTo(3300, 1e-9));
    expect(c.costPerPiece, closeTo(3.3, 1e-9));
  });

  test('approved existing-item revision is identified by its changed USN', () {
    const approved = CostSheetLine(
      id: 9,
      usn: 'USN-10',
      category: CostSheetCategory.revisionOld,
      itemName: 'Revised twill',
      // A generic revision flag must not turn revision_old into New Item.
      revision: true,
      extra: {'changesUsn': 'USN-10'},
      revisionStatus: CostSheetRevisionStatus.approved,
    );
    const waiting = CostSheetLine(
      id: 10,
      usn: 'USN-11',
      category: CostSheetCategory.revisionOld,
      itemName: 'Waiting twill',
      extra: {'changesUsn': 'USN-11'},
      revisionStatus: CostSheetRevisionStatus.ceo,
    );

    expect(approved.isApprovedExistingItem, isTrue);
    expect(approved.isApprovedItemRevision, isTrue);
    expect(approved.isNewItemRevision, isFalse);
    expect(approved.isApprovedNewItem, isFalse);
    expect(waiting.isApprovedExistingItem, isFalse);
    expect(waiting.isApprovedItemRevision, isFalse);
  });

  test('total costing value sums every section and the accepted revisions', () {
    const lines = [
      fabric, // 3300
      CostSheetLine(
        category: CostSheetCategory.trim,
        itemName: 'Button',
        consumption: 2,
        price: 0.1,
      ), // 200
      CostSheetLine(
        category: CostSheetCategory.packing,
        itemName: 'Poly',
        consumption: 1,
        price: 0.05,
      ), // 50
      CostSheetLine(
        category: CostSheetCategory.mis,
        itemName: 'Print',
        consumption: 1,
        price: 0.3,
      ), // 300
      CostSheetLine(
        category: CostSheetCategory.other,
        itemName: 'Test',
        consumption: 1,
        price: 0.12,
      ), // 120
      revision,
    ];
    final c = CostSheetCalculation(
      orderQty: 1000,
      fob: 5,
      plannedLines: 2,
      items: lines,
      breakdown: const [],
    );
    expect(c.totalCostingValue, closeTo(3300 + 200 + 50 + 300 + 120 + 50, 1e-9));
  });

  test('operational breakdown figures', () {
    final f = calc.figuresFor(shirt);
    // 40 MC x 600 min x 50% / 20 SMV
    expect(f.avgProductionPerLine, closeTo(600, 1e-9));
    // 1000 pcs / (600 x 2 lines)
    expect(f.requiredDays, closeTo(1000 / 1200, 1e-9));
    expect(f.cm, closeTo(1.7, 1e-9));
    expect(f.epm, closeTo(1.7 / 20, 1e-9));
    expect(f.revenuePerMc, closeTo(600 * 1.7 / 40, 1e-9));
    expect(calc.mcEarningPerDay, closeTo(600 * 1.7 / 40, 1e-9));
    expect(calc.totalMachines, 80);
  });

  group('pack quantity (issue: Required Day ignored pack)', () {
    // Order 8291 packs of 3 = 24873 pcs; FOB \$5 and CM \$1.77 per pack.
    const blouse = OperationalBreakdownLine(
      itemName: 'Short Sleeve Shirt',
      smv: 14.5,
      mcPerLine: 48,
      efficiencyPct: 69,
    );
    CostSheetCalculation packed({double? feasibilityDays}) =>
        CostSheetCalculation(
          orderQty: 8291,
          pack: 3,
          fob: 5,
          plannedLines: 1,
          items: const [
            CostSheetLine(
              category: CostSheetCategory.fabric,
              itemName: 'Muslin',
              consumption: 1,
              price: 2.83,
            ),
          ],
          breakdown: const [blouse],
          feasibilityAverageProductionPerDay: 1713,
          feasibilityRequiredDays: feasibilityDays,
          commercialFinance: 0.15,
          buyingCommission: 0.25,
        );

    test('Required Day is the Feasibility day count when loaded', () {
      final f = packed(feasibilityDays: 15).figuresFor(blouse);
      expect(f.requiredDays, 15);
      // 8291 × \$1.77 = 24873 × \$0.59 = \$14,675.07 over 15 × 48 MC-days.
      expect(f.totalCm, closeTo(14675.07, 1e-6));
      expect(f.revenuePerMc, closeTo(14675.07 / 720, 1e-6)); // ≈ \$20.38
    });

    test('without Feasibility days, Required Day counts pieces', () {
      final f = packed().figuresFor(blouse);
      expect(f.requiredDays, closeTo(24873 / 1713, 1e-9));
    });

    test('MC earning per day uses CM per piece', () {
      final c = packed(feasibilityDays: 15);
      expect(c.mcEarningPerDay, closeTo(1.77 / 3 * 1713 / 48, 1e-9));
    });
  });

  test('empty sheet has no divide-by-zero', () {
    const empty = CostSheetCalculation(
      orderQty: 0,
      fob: 0,
      plannedLines: 0,
      items: [],
      breakdown: [],
    );
    expect(empty.costPerPiece, 0);
    expect(empty.cmPercent, 0);
    expect(empty.productionDays, 0);
    expect(empty.mcEarningPerDay, 0);
    expect(empty.toSummaryJson()['totalRawMat'], 0);
  });
}
