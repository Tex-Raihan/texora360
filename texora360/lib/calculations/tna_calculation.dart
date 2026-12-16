import '../model/buyer/buyer_material_model.dart';
import '../model/client/client.dart';
import '../model/cost_sheet/cost_sheet_model.dart';
import '../models/order_model.dart';
import '../services/fetchapi.dart';
import 'cost_sheet_calculation.dart';

class TnaLine {
  final String usn;
  final String name;
  final String unit;
  final double? requiredQty; // null shows "-"
  final DateTime? plannedDate;
  final String status;
  final OrderPriority? risk;

  /// A sample stage's place in the buyer's sample flow, e.g. "after Proto
  /// & Fit · before bulk"; '' for other items.
  final String note;

  const TnaLine({
    this.usn = '',
    required this.name,
    this.unit = '',
    this.requiredQty,
    this.plannedDate,
    this.status = '',
    this.risk,
    this.note = '',
  });

  /// The name as the T&A tables show it, with the [note] when there is one:
  /// "Size Set (after Fit · before bulk)".
  String get label {
    final n = name.trim();
    return note.isEmpty || n.isEmpty ? n : '$n ($note)';
  }

  bool get isCompleted => tnaStatusIsCompleted(status);
  bool get isInProgress => tnaStatusIsInProgress(status);
}

/// One T&A card / table group, e.g. "Sample" or "Fabric".
class TnaSection {
  final String label;
  final List<TnaLine> lines;

  const TnaSection(this.label, this.lines);
}

// T&A card titles.
const String tnaSampleLabel = 'Sample';
const String tnaFabricLabel = 'Fabric';
const String tnaStitchingTrimsLabel = 'Stitching Trims';
const String tnaFinishingTrimsLabel = 'Finishing Trims';
const String tnaFileApprovalsLabel = 'File & Approvals';
const String tnaTestingLabel = 'Testing';

/// Days before the PCD each card's items are planned.
const int _samplePlanLeadDays = 15;
const int _materialPlanLeadDays = 15; // Fabric, Stitching Trims
const int _finishingPlanLeadDays = 3; // Finishing Trims, Testing
const int _approvalPlanLeadDays = 7; // File & Approvals

/// Days the PCD falls after the plan date: 15+ is Low, 4–14 is Medium,
/// 3 or fewer (or a plan date past the PCD) is High.
OrderPriority tnaRiskFor(DateTime pcd, DateTime plannedDate) {
  final gapDays = pcd.difference(plannedDate).inDays;
  if (gapDays >= 15) return OrderPriority.low;
  if (gapDays > 3) return OrderPriority.medium;
  return OrderPriority.high;
}

/// Saved statuses that count an item as done.
bool tnaStatusIsCompleted(String status) => const {
  'approved',
  'received',
  'done',
}.contains(status.trim().toLowerCase());

/// Saved statuses that count an item as started but not done.
bool tnaStatusIsInProgress(String status) => const {
  'submitted',
  'partial',
  'waiting',
}.contains(status.trim().toLowerCase());

/// Every cost sheet section, in Cost Details order.
const List<String> _costSheetCategories = [
  CostSheetCategory.fabric,
  CostSheetCategory.trim,
  CostSheetCategory.packing,
  CostSheetCategory.mis,
  CostSheetCategory.other,
];

/// Cost sheet sections that get their own T&A card: title and plan lead.
const List<(String, String, int)> _costSheetSections = [
  (CostSheetCategory.fabric, tnaFabricLabel, _materialPlanLeadDays),
  (CostSheetCategory.trim, tnaStitchingTrimsLabel, _materialPlanLeadDays),
  (CostSheetCategory.packing, tnaFinishingTrimsLabel, _finishingPlanLeadDays),
];

/// Days a sample stage is planned before the stage that needs it (its
/// prerequisite's planned date = the stage's − this).
const int _sampleStageGapDays = 7;

/// The buyer's sample flow for [brand] (Buyer Profile "Sampling
/// requirements", spec §5): the rows for that brand when the buyer has
/// any, else the rows for no brand in particular. Stages keep the buyer's
/// order (Position); rows without a stage name are left out.
List<ClientSamplingRequirement> tnaSampleFlowFor(
  List<ClientSamplingRequirement> rows,
  String brand,
) {
  String key(String s) => s.trim().toLowerCase();
  final named = [
    for (final r in rows)
      if (r.sampleStage.trim().isNotEmpty) r,
  ];
  final forBrand = [
    for (final r in named)
      if (key(brand).isNotEmpty && key(r.brand) == key(brand)) r,
  ];
  final flow = forBrand.isNotEmpty
      ? forBrand
      : [
          for (final r in named)
            if (key(r.brand).isEmpty) r,
        ];
  final indexed = flow.indexed.toList()
    ..sort((a, b) {
      final byPosition = a.$2.position.compareTo(b.$2.position);
      return byPosition != 0 ? byPosition : a.$1.compareTo(b.$1);
    });
  return [for (final (_, r) in indexed) r];
}

/// The Sample card's stage lines, planned back from the PCD along the
/// buyer's sample flow:
///
///   - a stage needed before bulk is due [_samplePlanLeadDays] before the
///     PCD;
///   - a prerequisite is due [_sampleStageGapDays] before the earliest
///     stage that needs it;
///   - any other stage (e.g. a shipment sample, not needed before bulk and
///     needed by nothing) is planned on the PCD, and carries no risk —
///     bulk doesn't wait for it.
///
/// Qty is per colour for a colour-wise stage ([colourCount] colours). The
/// buyer form only lets a prerequisite name an earlier stage, so the flow
/// has no cycles; a prerequisite that isn't one of the flow's stages is
/// ignored.
List<TnaLine> tnaSampleLines(
  List<ClientSamplingRequirement> flow, {
  DateTime? pcd,
  int colourCount = 0,
}) {
  String key(String s) => s.trim().toLowerCase();
  final indexOf = <String, int>{};
  for (final (i, r) in flow.indexed) {
    indexOf.putIfAbsent(key(r.sampleStage), () => i);
  }
  List<int> prerequisitesOf(ClientSamplingRequirement r) => [
    for (final p in [r.prerequisite1, r.prerequisite2]) ?indexOf[key(p)],
  ];

  // Walk back from the last stage: every stage that needs a prerequisite
  // comes after it, so its date is known by the time the prerequisite's is.
  final due = List<DateTime?>.filled(flow.length, null);
  final critical = List<bool>.filled(flow.length, false);
  if (pcd != null) {
    for (var i = flow.length - 1; i >= 0; i--) {
      final r = flow[i];
      if (r.neededBeforeBulk) {
        final bulkDue = pcd.subtract(const Duration(days: _samplePlanLeadDays));
        if (due[i] == null || bulkDue.isBefore(due[i]!)) due[i] = bulkDue;
        critical[i] = true;
      }
      due[i] ??= pcd;
      for (final p in prerequisitesOf(r)) {
        if (p >= i) continue;
        final before = due[i]!.subtract(
          const Duration(days: _sampleStageGapDays),
        );
        if (due[p] == null || before.isBefore(due[p]!)) due[p] = before;
        critical[p] = critical[p] || critical[i];
      }
    }
  }

  return [
    for (final (i, r) in flow.indexed)
      TnaLine(
        name: r.sampleStage.trim(),
        unit: r.uom.trim(),
        requiredQty:
            (r.colorWise && colourCount > 0 ? r.qty * colourCount : r.qty)
                .toDouble(),
        plannedDate: due[i],
        risk: pcd == null || due[i] == null || !critical[i]
            ? null
            : tnaRiskFor(pcd, due[i]!),
        note: [
          if (prerequisitesOf(r).isNotEmpty)
            'after ${prerequisitesOf(r).map((p) => flow[p].sampleStage.trim()).join(' & ')}',
          if (r.neededBeforeBulk) 'before bulk',
          if (r.colorWise) 'per colour',
        ].join(' · '),
      ),
  ];
}

/// What a T&A needs from the order's buyer: its sampling requirements and
/// its Materials List.
typedef TnaBuyerRows = (
  List<ClientSamplingRequirement> samplingRequirements,
  List<BuyerMaterial> materials,
);

/// Builds one cost sheet's T&A cards: Sample, Fabric, Stitching Trims,
/// Finishing Trims, File & Approvals, Testing.
List<TnaSection> buildTnaSections(
  OrderCostSheet data,
  List<ClientSamplingRequirement> samplingRequirements,
  List<BuyerMaterial> materials,
) {
  final lines = [
    for (final line in data.costSheet?.items ?? const <CostSheetLine>[])
      if (!line.inRevisionLog) line,
  ];
  // Same Required Qty as the Cost Details tables: yy × order qty × wastage.
  final calc = CostSheetCalculation(
    orderQty: data.orderQty,
    fob: data.orderBook.fob,
    plannedLines: data.orderBook.planedLine,
    items: lines,
    breakdown: const [],
  );
  // PCD comes from the order's POs (Order Book → Add PO), as YYYY-MM-DD.
  final pcd = DateTime.tryParse(data.pcd.trim());
  DateTime? plannedDateFor(int leadDays) =>
      pcd?.subtract(Duration(days: leadDays));
  OrderPriority? riskFor(DateTime? plannedDate) =>
      pcd == null || plannedDate == null ? null : tnaRiskFor(pcd, plannedDate);
  final plannedDate = plannedDateFor(_samplePlanLeadDays);
  final risk = riskFor(plannedDate);
  final testingPlannedDate = plannedDateFor(_finishingPlanLeadDays);
  final testingRisk = riskFor(testingPlannedDate);
  final approvalPlannedDate = plannedDateFor(_approvalPlanLeadDays);
  final approvalRisk = riskFor(approvalPlannedDate);
  final materialsListLines = [
    for (final category in _costSheetCategories)
      for (final line in lines)
        if (line.category == category && line.materialsList) line,
  ];
  // Materials List lines are seeded by material name (see Cost Details'
  // _seedLinesFromBuyer), so the name finds the buyer material again.
  final testRequirementsByName = <String, List<String>>{};
  for (final material in materials) {
    if (!material.isActive) continue;
    testRequirementsByName.putIfAbsent(
      material.materialName.trim().toLowerCase(),
      () => [
        for (final test in material.testRequirementOverrides)
          if (test.trim().isNotEmpty) test.trim(),
      ],
    );
  }
  return [
    TnaSection(tnaSampleLabel, [
      // The buyer's sample flow for the order's brand, in its stage order.
      ...tnaSampleLines(
        tnaSampleFlowFor(samplingRequirements, data.orderBook.brand),
        pcd: pcd,
        colourCount: data.orderBook.colour
            .where((c) => c.trim().isNotEmpty)
            .length,
      ),
      // Lines seeded from the buyer's Materials List, in section order.
      for (final line in materialsListLines)
        TnaLine(
          usn: line.usn,
          name: line.itemName,
          unit: line.um,
          requiredQty: calc.requiredQty(line),
          plannedDate: plannedDate,
          status: line.status,
          risk: risk,
        ),
    ]),
    // Lines added by hand on the cost sheet; Materials List lines are in
    // the Sample card above.
    for (final (category, label, leadDays) in _costSheetSections)
      TnaSection(label, [
        for (final line in lines)
          if (line.category == category && !line.materialsList)
            TnaLine(
              usn: line.usn,
              name: line.itemName,
              unit: line.um,
              requiredQty: calc.requiredQty(line),
              plannedDate: plannedDateFor(leadDays),
              status: line.status,
              risk: riskFor(plannedDateFor(leadDays)),
            ),
      ]),
    // Saved with the cost sheet (backend2 models.FileApproval), which
    // issues each FA usn.
    TnaSection(tnaFileApprovalsLabel, [
      for (final row
          in data.costSheet?.fileApprovals ?? const <FileApprovalLine>[])
        TnaLine(
          usn: row.usn,
          name: row.itemName,
          plannedDate: approvalPlannedDate,
          status: row.status,
          risk: approvalRisk,
        ),
    ]),
    // The Sample card's Materials List rows again, one per test requirement
    // of the line's buyer material, named after the test.
    TnaSection(tnaTestingLabel, [
      for (final line in materialsListLines)
        for (final test
            in testRequirementsByName[line.itemName.trim().toLowerCase()] ??
                const <String>[])
          TnaLine(
            usn: line.usn,
            name: test,
            unit: line.um,
            requiredQty: calc.requiredQty(line),
            plannedDate: testingPlannedDate,
            status: line.status,
            risk: testingRisk,
          ),
    ]),
  ];
}

/// One cost sheet's T&A: its order/cost sheet and the cards built from it.
class TnaReport {
  final OrderCostSheet data;
  final List<TnaSection> sections;

  const TnaReport({required this.data, required this.sections});

  List<TnaLine> get lines => [for (final s in sections) ...s.lines];

  TnaSection? section(String label) {
    for (final s in sections) {
      if (s.label == label) return s;
    }
    return null;
  }

  int get completedCount => lines.where((l) => l.isCompleted).length;
  int get inProgressCount => lines.where((l) => l.isInProgress).length;

  /// The stat cards above the T&A tables: (label, value) pairs.
  List<(String, String)> get stats {
    final total = lines.length;
    String share(int count) =>
        '$count (${total == 0 ? 0 : (count * 100 / total).round()}%)';
    return [
      ('Total Items', '$total'),
      ('Completed', share(completedCount)),
      ('In Progress', share(inProgressCount)),
      // Nothing records actual dates or delays yet.
      ('Delayed / At Risk', share(0)),
    ];
  }

  /// The highest risk of any item still open; null when none has a risk.
  OrderPriority? get overallRisk =>
      tnaHighestRisk(lines.where((l) => !l.isCompleted));

  /// Loads [orderBookId]'s cost sheet plus its buyer's sampling
  /// requirements (order-context's sampling plan, in stage order) and
  /// Materials List, and builds the cards. [buyerCache] lets a caller
  /// loading several reports fetch each buyer once.
  static Future<TnaReport> load(
    FetchApi api,
    int orderBookId, {
    Map<int, Future<TnaBuyerRows>>? buyerCache,
  }) async {
    final data = await api.fetchOrderCostSheet(orderBookId);
    final buyerId = data.orderBook.buyerId;
    TnaBuyerRows buyerRows = (
      const <ClientSamplingRequirement>[],
      const <BuyerMaterial>[],
    );
    if (buyerId != 0) {
      Future<TnaBuyerRows> fetch() async {
        // Each part on its own: a failure leaves that part empty, and the
        // cost sheet cards still load.
        final (samples, materials) = await (
          api
              .fetchOrderContext(buyerId)
              .then((c) => c.samplingPlan)
              .catchError((_) => const <ClientSamplingRequirement>[]),
          api
              .fetchBuyer(buyerId)
              .then((b) => b.materials)
              .catchError((_) => const <BuyerMaterial>[]),
        ).wait;
        return (samples, materials);
      }

      buyerRows = await (buyerCache == null
          ? fetch()
          : buyerCache.putIfAbsent(buyerId, fetch));
    }
    return TnaReport(
      data: data,
      sections: buildTnaSections(data, buyerRows.$1, buyerRows.$2),
    );
  }
}

/// The highest [TnaLine.risk] among [lines]; null when none has one.
OrderPriority? tnaHighestRisk(Iterable<TnaLine> lines) {
  OrderPriority? highest;
  for (final line in lines) {
    final risk = line.risk;
    if (risk != null && (highest == null || risk.index > highest.index)) {
      highest = risk;
    }
  }
  return highest;
}

const List<String> _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// 2026-07-30 -> "30 Jul, 2026".
String formatTnaDate(DateTime? date) => date == null
    ? '-'
    : '${date.day.toString().padLeft(2, '0')} '
          '${_monthNames[date.month - 1]}, ${date.year}';

/// 2500 -> "2,500", 12.5 -> "12.50".
String formatTnaQty(double value) {
  final fixed = value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return parts.length > 1 ? '$whole.${parts[1]}' : whole;
}
