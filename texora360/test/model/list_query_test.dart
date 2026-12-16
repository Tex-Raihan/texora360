import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/list_query/list_query.dart';

void main() {
  group('ListQuery', () {
    test('any filter, search or sort change goes back to page 1', () {
      const q = ListQuery(page: 4);
      expect(
        q.withFilter(const ListFilter.values('buyer', ['Redtape'])).page,
        1,
      );
      expect(q.withSearch('x').page, 1);
      expect(q.withSort('qty').page, 1);
      expect(q.withoutFilter('buyer').page, 1);
      expect(q.withPage(3).page, 3);
    });

    test('encodes filters the way listquery reads them', () {
      final q = const ListQuery(pageSize: 20, extra: {'type': 'internal'})
          .withSearch('  acme ')
          .withSort('qty', descending: true)
          .withFilter(
            const ListFilter.values('buyer', ['Redtape'], blanks: true),
          )
          .withFilter(const ListFilter.condition('qty', ListFilterOp.gt, 100))
          .withFilter(ListFilter.between('pcd', from: DateTime(2026, 1, 5)));
      final p = q.toParams();
      expect(p['type'], 'internal');
      expect(p['page'], '1');
      expect(p['pageSize'], '20');
      expect(p['search'], 'acme');
      expect(p['sort'], 'qty');
      expect(p['order'], 'desc');
      expect(jsonDecode(p['filters']!), [
        {
          'col': 'buyer',
          'values': ['Redtape'],
          'blanks': true,
        },
        {'col': 'qty', 'op': 'gt', 'value': 100},
        {'col': 'pcd', 'op': 'between', 'from': '2026-01-05'},
      ]);
      expect(q.toParams(paged: false).containsKey('page'), isFalse);
    });

    test('a filter replaces the same column\'s earlier one', () {
      final q = const ListQuery()
          .withFilter(const ListFilter.values('buyer', ['A']))
          .withFilter(const ListFilter.values('buyer', ['B']));
      expect(q.filters.length, 1);
      expect(q.filters['buyer']!.values, ['B']);
    });

    test('cleared drops search and column filters, keeps sort and extra', () {
      final q = const ListQuery(pageSize: 25, extra: {'tab': 'pending'})
          .withSearch('x')
          .withSort('qty')
          .withFilter(const ListFilter.values('buyer', ['A']))
          .cleared();
      expect(q.isFiltered, isFalse);
      expect(q.sort, 'qty');
      expect(q.pageSize, 25);
      expect(q.extra, {'tab': 'pending'});
      expect(q.cleared(clearExtra: true).extra, isEmpty);
    });
  });

  group('ListPage', () {
    ListPage<int> page(Map<String, dynamic> json) =>
        ListPage.fromJson(json, (m) => m['id'] as int);

    test('showing label and SL start follow the filtered result', () {
      final p = page({
        'items': [
          for (var i = 11; i <= 20; i++) {'id': i},
        ],
        'page': 2,
        'pageSize': 10,
        'totalCount': 23,
        'unfilteredCount': 85,
        'filtered': true,
      });
      expect(p.serialStart, 10);
      expect(p.pageCount, 3);
      expect(p.showingLabel, 'Showing 11–20 of 23 (filtered from 85)');
    });

    test('empty and unfiltered labels', () {
      expect(
        page({
          'items': [],
          'page': 1,
          'pageSize': 10,
          'totalCount': 0,
          'unfilteredCount': 85,
          'filtered': true,
        }).showingLabel,
        'Showing 0 of 0 (filtered from 85)',
      );
      expect(
        page({
          'items': [
            {'id': 1},
          ],
          'page': 1,
          'pageSize': 10,
          'totalCount': 1,
          'unfilteredCount': 1,
          'filtered': false,
        }).showingLabel,
        'Showing 1–1 of 1',
      );
    });
  });

  test('ColumnValues labels blanks and counts', () {
    final v = ColumnValues.fromJson({
      'column': 'pcd',
      'type': 'date',
      'values': [
        {'value': '2026-01-05', 'count': 54},
        {'value': '', 'count': 3, 'blank': true},
      ],
      'truncated': false,
    });
    expect(v.isDate, isTrue);
    expect(v.values.first.label, '2026-01-05 (54)');
    expect(v.values.first.date, DateTime(2026, 1, 5));
    expect(v.values.last.label, '(Blanks) (3)');
    expect(v.values.last.date, isNull);
  });
}
