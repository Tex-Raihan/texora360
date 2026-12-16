import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/services/version_conflict.dart';

void main() {
  group('VersionConflictException.tryParse', () {
    final body = jsonEncode({
      'error': {
        'code': 'version_conflict',
        'message': 'Alice already updated this record (buyer).',
      },
      'details': {
        'currentVersion': 3,
        'yourVersion': 1,
        'fields': ['buyer', 'setSMV'],
        'updatedBy': 'Alice',
        'updatedAt': '2026-10-10T08:15:00Z',
        'row': {'resource': 'item', 'id': 12},
        'record': {'id': 7, 'version': 3},
      },
    });

    test('reads a version_conflict 409', () {
      final e = VersionConflictException.tryParse(409, body)!;
      expect(e.currentVersion, 3);
      expect(e.yourVersion, 1);
      expect(e.fields, ['buyer', 'setSMV']);
      expect(e.updatedBy, 'Alice');
      expect(e.updatedAt, DateTime.utc(2026, 10, 10, 8, 15));
      expect(e.rowResource, 'item');
      expect(e.rowId, 12);
      expect(e.record, {'id': 7, 'version': 3});
    });

    test('ignores every other response', () {
      expect(VersionConflictException.tryParse(200, body), isNull);
      expect(VersionConflictException.tryParse(409, ''), isNull);
      expect(VersionConflictException.tryParse(409, 'not json'), isNull);
      // A 409 that is not a version conflict (illegal status transition).
      expect(
        VersionConflictException.tryParse(
          409,
          jsonEncode({
            'error': {'code': 'illegal_transition', 'message': 'nope'},
          }),
        ),
        isNull,
      );
    });
  });

  group('friendlyMessage', () {
    test('names who changed it and which fields', () {
      const e = VersionConflictException(
        message: 'server text',
        updatedBy: 'Alice',
        fields: ['buyerName', 'qty'],
      );
      expect(e.friendlyMessage, contains('Alice already updated this record'));
      expect(e.friendlyMessage, contains('Buyer name, Qty'));
      expect(e.friendlyMessage, contains('Your change was not saved'));
    });

    test(
      'falls back to "Someone else" and omits the field list for a whole-record write',
      () {
        const e = VersionConflictException(message: '', fields: ['*']);
        expect(
          e.friendlyMessage,
          startsWith('Someone else already updated this record.'),
        );
      },
    );
  });

  test('humanizeFieldName', () {
    expect(humanizeFieldName('buyerName'), 'Buyer name');
    expect(humanizeFieldName('setSMV'), 'Set SMV');
    expect(humanizeFieldName('order_qty'), 'Order qty');
    expect(humanizeFieldName('qty'), 'Qty');
  });
}
