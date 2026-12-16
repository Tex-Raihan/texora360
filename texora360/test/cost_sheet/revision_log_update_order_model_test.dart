import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/cost_sheet/revision_log_update_order_model.dart';
import 'package:texora360/model/status/statusmap.dart';

/// The frontend model mirrors backend2's models.RevisionLogUpdateOrder, so
/// these check it works out the same figures the server would store — a
/// row shown in the popup should read exactly like the row that comes
/// back from it.
void main() {
  group('RevisionLogUpdateOrderLine', () {
    test('an FOB row is costed the way the server costs it', () {
      final row = const RevisionLogUpdateOrderLine(
        costSheetId: 2,
        changeType: RevisionOrderChangeType.fobUpcharge,
        image: 'https://files/buyer-email.webp',
        source: 'Email',
        totalQty: 48000,
        currentFob: 5.15,
        latestFob: 5.25,
        // Carried over from an earlier pick of an SMV type.
        latestSmv: 19,
      ).recalculated();

      expect(row.itemName, 'FOB Upcharge');
      expect(row.measureLabel, 'FOB');
      expect(row.value, closeTo(252000, 0.0001)); // 48,000 × 5.25
      expect(row.deltaValue, closeTo(4800, 0.0001)); // 0.10 × 48,000
      expect(row.latestSmv, 0); // zeroed: wrong measure
      expect(row.isWrongWay, isFalse);
    });

    test('an SMV row carries no money, whichever way it goes', () {
      for (final changeType in [
        RevisionOrderChangeType.smvIncrease,
        RevisionOrderChangeType.smvDecrease,
      ]) {
        final row = RevisionLogUpdateOrderLine(
          costSheetId: 2,
          changeType: changeType,
          image: 'https://files/ie-sheet.webp',
          source: 'As per Garments',
          totalQty: 48000,
          currentSmv: 18,
          latestSmv: changeType == RevisionOrderChangeType.smvIncrease
              ? 19
              : 17,
          currentFob: 5.15,
          latestFob: 5.25,
        ).recalculated();

        expect(row.itemName, 'SMV Change', reason: changeType);
        expect(row.measureLabel, 'SMV', reason: changeType);
        expect(row.currentFob, 0, reason: changeType);
        expect(row.latestFob, 0, reason: changeType);
        expect(row.value, 0, reason: changeType);
        expect(row.deltaValue, 0, reason: changeType);
        expect(row.isWrongWay, isFalse, reason: changeType);
      }
    });

    test('isWrongWay matches the check the server enforces', () {
      RevisionLogUpdateOrderLine row(
        String changeType,
        double current,
        double latest,
      ) => RevisionOrderChangeType.isFob(changeType)
          ? RevisionLogUpdateOrderLine(
              changeType: changeType,
              currentFob: current,
              latestFob: latest,
            )
          : RevisionLogUpdateOrderLine(
              changeType: changeType,
              currentSmv: current,
              latestSmv: latest,
            );

      const upcharge = RevisionOrderChangeType.fobUpcharge;
      const deduction = RevisionOrderChangeType.fobDeduction;
      const increase = RevisionOrderChangeType.smvIncrease;
      const decrease = RevisionOrderChangeType.smvDecrease;

      expect(row(upcharge, 5.15, 5.25).isWrongWay, isFalse);
      expect(row(upcharge, 5.15, 5.00).isWrongWay, isTrue);
      expect(row(upcharge, 5.15, 5.15).isWrongWay, isTrue); // equal is not a change
      expect(row(deduction, 5.15, 5.00).isWrongWay, isFalse);
      expect(row(deduction, 5.15, 5.25).isWrongWay, isTrue);
      expect(row(increase, 18, 19).isWrongWay, isFalse);
      expect(row(increase, 18, 17).isWrongWay, isTrue);
      expect(row(decrease, 18, 17).isWrongWay, isFalse);
      expect(row(decrease, 18, 19).isWrongWay, isTrue);

      // Nothing entered yet is unfinished, not wrong.
      expect(row(upcharge, 5.15, 0).isWrongWay, isFalse);
    });

    test('toJson sends what the client owns and nothing the server sets', () {
      final json = const RevisionLogUpdateOrderLine(
        costSheetId: 2,
        orderBookId: 1047,
        usn: 'OI1047-7K3M9QXA',
        changeType: RevisionOrderChangeType.fobUpcharge,
        image: 'https://files/buyer-email.webp',
        source: 'Email',
        reason: 'Buyer upcharge for wash',
        totalQty: 48000,
        currentFob: 5.15,
        latestFob: 5.25,
      ).recalculated().toJson();

      expect(json['changeType'], RevisionOrderChangeType.fobUpcharge);
      expect(json['currentFob'], 5.15);
      expect(json['latestFob'], 5.25);
      // Server-derived or server-issued: never sent.
      expect(json.containsKey('usn'), isFalse);
      expect(json.containsKey('itemName'), isFalse);
      expect(json.containsKey('value'), isFalse);
      expect(json.containsKey('deltaValue'), isFalse);
      // The measure this row doesn't move is left out entirely.
      expect(json.containsKey('currentSmv'), isFalse);
      expect(json.containsKey('latestSmv'), isFalse);
      // An unsaved row sends no id or version.
      expect(json.containsKey('id'), isFalse);
      expect(json.containsKey('version'), isFalse);
    });

    test('fromJson reads a saved row back', () {
      final row = RevisionLogUpdateOrderLine.fromJson(const {
        'id': 12,
        'version': 3,
        'costSheetId': 2,
        'orderBookId': 1047,
        'usn': 'OI1047-7K3M9QXA',
        'changeType': 'fob_upcharge',
        'itemName': 'FOB Upcharge',
        'image': 'https://files/buyer-email.webp',
        'source': 'Email',
        'reason': 'Buyer upcharge for wash',
        'totalQty': 48000,
        'currentFob': 5.15,
        'latestFob': 5.25,
        'value': 252000,
        'deltaValue': 4800,
        'status': '510_cs_rev_order_draft',
        'created_at': '2026-11-15T04:00:00Z',
      });

      expect(row.id, 12);
      expect(row.version, 3);
      expect(row.usn, 'OI1047-7K3M9QXA');
      expect(row.isFob, isTrue);
      expect(row.current, 5.15);
      expect(row.latest, 5.25);
      expect(row.status, RevisionOrderStatus.draft);
      expect(row.statusLabel, RevisionOrderStatus.draft);
      expect(row.createdAt, isNotNull);

      // A row saved before the column existed reads back as version 1.
      expect(
        RevisionLogUpdateOrderLine.fromJson(const {
          'changeType': 'smv_increase',
        }).version,
        1,
      );
    });

    test('the type picker maps labels and codes both ways', () {
      expect(RevisionOrderChangeType.all.length, 4);
      for (final changeType in RevisionOrderChangeType.all) {
        final label = RevisionOrderChangeType.label(changeType);
        expect(label, isNotEmpty);
        expect(RevisionOrderChangeType.fromLabel(label), changeType);
      }
      expect(RevisionOrderChangeType.fromLabel('Nothing'), '');
      expect(
        RevisionOrderChangeType.itemName(RevisionOrderChangeType.smvDecrease),
        'SMV Change',
      );
    });
  });
}
