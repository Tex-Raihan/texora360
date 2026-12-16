import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_activity_model.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_row_history.dart';
import 'package:texora360/model/status/statusmap.dart';

CostSheetActivity _a(
  int id,
  String actor,
  List<ActivityChange> changes, {
  String role = '',
  String action = 'update',
}) => CostSheetActivity(
  id: id,
  actorName: actor,
  actorRole: role,
  action: action,
  createdAt: DateTime(2026, 11, 30, 12, id),
  changes: changes,
);

ActivityChange _c(String path, String action, [Object? from, Object? to]) =>
    ActivityChange(
      path: path,
      field: path.split('.').last,
      action: action,
      oldValue: from,
      newValue: to,
    );

String _date(DateTime d) => '${d.hour}:${d.minute}';

void main() {
  test('a Revision Log row: raised, edited, submitted, approved', () {
    final history = costSheetRowHistory(CostSheetRowTable.items, 9, [
      // Newest first, as the server sends them.
      _a(5, 'Audit', [
        _c(
          'items[id=9].revisionStatus',
          'updated',
          CostSheetRevisionStatus.submitted,
          CostSheetRevisionStatus.ceo,
        ),
      ], role: 'Audit'),
      _a(4, 'allen', [
        _c(
          'items[id=9].revisionStatus',
          'updated',
          CostSheetRevisionStatus.raised,
          CostSheetRevisionStatus.submitted,
        ),
        // Another row in the same save is not this row's history.
        _c('items[id=10].price', 'updated', 1, 2),
      ], role: 'Merchandiser'),
      _a(3, 'allen', [
        _c('costSheet.items[id=9].shrinkageLength', 'updated', 5, 0),
        _c('items[id=9].updatedByName', 'updated', 'a', 'allen'),
      ]),
      _a(2, 'Someone', [_c('text', 'added', null, 'hi')], action: 'message'),
      _a(1, 'allen', [
        _c('items[id=9].usn', 'added', null, 'F3-W842QFUP'),
        _c('items[id=9].revision', 'added', null, true),
        _c('items[id=9].itemName', 'added', null, 'Yarn Dye'),
        _c(
          'items[id=9].revisionStatus',
          'added',
          null,
          CostSheetRevisionStatus.raised,
        ),
      ], action: 'create'),
      _a(0, 'x', [_c('items[id=99].price', 'updated', 1, 2)]),
    ], formatDate: _date);

    expect(history.map((e) => '${e.authorName}: ${e.change}'), [
      'Audit (Audit): Approved by Audit, sent to CEO '
          '(501_cs_revision_audit → 502_cs_revision_ceo)',
      'allen (Merchandiser): Submitted to Audit '
          '(500_cs_revision → 501_cs_revision_audit)',
      'allen: Change Shrinkage Length 5 To 0',
      'allen: Raised this revision — Item Name Yarn Dye',
    ]);
    expect(history.first.when, '12:5');
  });

  test('removed row and order revision rows', () {
    expect(
      costSheetRowHistory(CostSheetRowTable.items, 9, [
        _a(1, 'allen', [_c('items[id=9].visibility', 'updated', true, false)]),
      ], formatDate: _date).single.change,
      'Removed this line',
    );
    expect(
      costSheetRowHistory(CostSheetRowTable.orderRevisions, 3, [
        _a(1, 'CEO', [
          _c(
            'orderRevisions[id=3].status',
            'updated',
            RevisionOrderStatus.ceo,
            RevisionOrderStatus.approved,
          ),
        ]),
      ], formatDate: _date).single.change,
      startsWith('Approved by CEO'),
    );
  });

  test('row id is matched exactly, not as a prefix', () {
    expect(
      costSheetRowHistory(CostSheetRowTable.items, 9, [
        _a(1, 'x', [_c('items[id=91].price', 'updated', 1, 2)]),
      ], formatDate: _date),
      isEmpty,
    );
  });

  test('a send-back comment is shown in full, however long', () {
    const comment =
        'audit send back revision log item because of item information '
        'not yet properly added, please check the price and quantity again';
    expect(comment.length, greaterThan(80));
    final history = costSheetRowHistory(CostSheetRowTable.items, 9, [
      _a(1, 'Dev Audit', [
        _c(
          'items[id=9].revisionStatus',
          'updated',
          CostSheetRevisionStatus.submitted,
          CostSheetRevisionStatus.rejected,
        ),
        _c('items[id=9].comment', 'added', null, comment),
      ], role: 'Audit'),
    ], formatDate: _date);

    expect(history.map((e) => e.change), contains('Set Comment to $comment'));
  });
}
