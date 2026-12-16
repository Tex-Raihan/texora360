import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/calculations/tna_calculation.dart';
import 'package:texora360/model/client/client.dart';
import 'package:texora360/models/order_model.dart';

ClientSamplingRequirement stage(
  String name, {
  int position = 0,
  String brand = '',
  int qty = 1,
  String uom = 'pcs',
  String pre1 = '',
  String pre2 = '',
  bool beforeBulk = false,
  bool colorWise = false,
}) => ClientSamplingRequirement(
  sampleStage: name,
  position: position,
  brand: brand,
  qty: qty,
  uom: uom,
  prerequisite1: pre1,
  prerequisite2: pre2,
  neededBeforeBulk: beforeBulk,
  colorWise: colorWise,
);

void main() {
  group('tnaSampleFlowFor', () {
    final rows = [
      stage('Fit', position: 2),
      stage('Proto', position: 1),
      stage('Kids Proto', position: 1, brand: 'Nordic Kids'),
      stage('', position: 3),
    ];

    test('takes the brand flow when the buyer has one', () {
      final flow = tnaSampleFlowFor(rows, ' nordic kids');
      expect(flow.map((r) => r.sampleStage), ['Kids Proto']);
    });

    test('else the general flow, in stage order, named stages only', () {
      final flow = tnaSampleFlowFor(rows, 'Nordic Men');
      expect(flow.map((r) => r.sampleStage), ['Proto', 'Fit']);
    });
  });

  group('tnaSampleLines', () {
    final pcd = DateTime(2026, 12, 31);

    test('plans back from the PCD along the prerequisites', () {
      final lines = tnaSampleLines([
        stage('Proto', position: 1),
        stage('Fit', position: 2, pre1: 'Proto'),
        stage('Size Set', position: 3, pre1: 'Fit', beforeBulk: true),
        stage('PP', position: 4, pre1: 'Fit', beforeBulk: true),
        stage('Shipment', position: 5),
      ], pcd: pcd);

      // Size Set and PP are due 15 days before the PCD; Fit 7 days before
      // the earlier of them, Proto 7 days before Fit.
      expect(lines.map((l) => l.plannedDate), [
        DateTime(2026, 12, 2),
        DateTime(2026, 12, 9),
        DateTime(2026, 12, 16),
        DateTime(2026, 12, 16),
        pcd,
      ]);
      // Everything bulk waits for carries a risk; the shipment sample,
      // planned on the PCD, doesn't.
      expect(lines.map((l) => l.risk), [
        OrderPriority.low,
        OrderPriority.low,
        OrderPriority.low,
        OrderPriority.low,
        null,
      ]);
      expect(lines[2].label, 'Size Set (after Fit · before bulk)');
      expect(lines[0].label, 'Proto');
    });

    test('a stage needed by two others is due before the earlier one', () {
      final lines = tnaSampleLines([
        stage('Proto', position: 1),
        stage('Fit', position: 2, pre1: 'Proto', beforeBulk: true),
        stage('Wash', position: 3, pre1: 'Proto'),
      ], pcd: pcd);
      // Fit is due Dec 16 (before bulk), Wash on the PCD: Proto by Dec 9.
      expect(lines[0].plannedDate, DateTime(2026, 12, 9));
      expect(lines[0].risk, OrderPriority.low);
      expect(lines[2].plannedDate, pcd);
      expect(lines[2].risk, isNull);
    });

    test('qty, unit and colour-wise qty', () {
      final lines = tnaSampleLines(
        [
          stage('Lab Dip', qty: 2, uom: 'sets', colorWise: true),
          stage('Proto', position: 1, qty: 3),
        ],
        pcd: pcd,
        colourCount: 4,
      );
      expect(lines[0].requiredQty, 8);
      expect(lines[0].unit, 'sets');
      expect(lines[0].label, 'Lab Dip (per colour)');
      expect(lines[1].requiredQty, 3);
    });

    test('unknown prerequisites are ignored, and no PCD means no dates', () {
      final lines = tnaSampleLines([
        stage('Fit', pre1: 'Nope', beforeBulk: true),
      ]);
      expect(lines.single.plannedDate, isNull);
      expect(lines.single.risk, isNull);
      expect(lines.single.label, 'Fit (before bulk)');
    });
  });
}
