import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/list_query/list_query.dart';
import 'package:texora360/services/server_list_store.dart';
import 'package:texora360/services/table_filter_store.dart';
import 'package:texora360/widgets/server_table/server_filter_popup.dart';
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

// Server mode: the table asks the server for one page of the FILTERED
// list and draws what it gets — rows numbered from the page's first row,
// "Showing x–y of N (filtered from M)", chips, and the header kept with
// "No rows match the filters" when nothing matches.

class _Row {
  const _Row(this.name, this.buyer, this.qty);
  final String name;
  final String buyer;
  final int qty;
}

/// A fake listquery endpoint over 25 rows: buyer A on odd rows.
class _FakeServer {
  final all = [
    for (var i = 1; i <= 25; i++) _Row('Row $i', i.isOdd ? 'A' : 'B', i * 10),
  ];
  final queries = <ListQuery>[];

  Future<ListPage<_Row>> page(ListQuery q) async {
    queries.add(q);
    var rows = all.where((r) {
      final f = q.filters['buyer'];
      if (f?.values != null && !f!.values!.contains(r.buyer)) return false;
      return q.search.isEmpty || r.name.contains(q.search);
    }).toList();
    final start = ((q.page - 1) * q.pageSize).clamp(0, rows.length);
    final end = (start + q.pageSize).clamp(0, rows.length);
    return ListPage(
      items: rows.sublist(start, end),
      page: q.page,
      pageSize: q.pageSize,
      totalCount: rows.length,
      unfilteredCount: all.length,
      filtered: q.isFiltered,
    );
  }

  Future<ColumnValues> values(
    ListQuery q,
    String column, {
    String valueSearch = '',
  }) async => const ColumnValues(
    column: 'buyer',
    type: 'text',
    values: [
      ValueCount(value: 'A', count: 13),
      ValueCount(value: 'B', count: 12),
    ],
    truncated: false,
  );

  ServerListSource<_Row> get source =>
      ServerListSource(fetchPage: page, fetchValues: values);
}

Future<void> _pump(
  WidgetTester tester,
  _FakeServer server, {
  String search = '',
  String key = 'srv',
  VoidCallback? onClearAllFilters,
}) async {
  tester.view.physicalSize = const Size(1600, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: UniversalTableWidget<_Row>(
            pageKey: key,
            rows: const [],
            server: server.source,
            serverSearch: search,
            onClearAllFilters: onClearAllFilters,
            columns: [
              UniversalListColumn<_Row>.serial(),
              UniversalListColumn<_Row>(label: 'Name', valueOf: (r) => r.name),
              UniversalListColumn<_Row>(
                label: 'Buyer',
                valueOf: (r) => r.buyer,
                filterKey: 'buyer',
              ),
              UniversalListColumn<_Row>(
                label: 'Qty',
                valueOf: (r) => '${r.qty}',
                filterKey: 'qty',
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(ServerListStore.clearAll);

  testWidgets('shows the server page with its count and filter icons', (
    tester,
  ) async {
    final server = _FakeServer();
    await _pump(tester, server);
    expect(find.text('Row 1'), findsOneWidget);
    expect(find.text('Row 11'), findsNothing);
    expect(find.text('Showing 1–10 of 25'), findsOneWidget);
    expect(find.byType(ServerColumnFilterButton), findsNWidgets(2));
    expect(server.queries.single.page, 1);
  });

  testWidgets(
    'a column filter refetches page 1, numbers SL from 1 and shows a chip',
    (tester) async {
      final server = _FakeServer();
      await _pump(tester, server);
      // Go to page 2 first.
      await tester.tap(find.text('2').last);
      await tester.pumpAndSettle();
      expect(server.queries.last.page, 2);
      expect(find.text('Row 11'), findsOneWidget);

      final state = tester.state(find.byType(UniversalTableWidget<_Row>));
      // Apply Buyer = A the way the popup does.
      final button = tester.widget<ServerColumnFilterButton>(
        find.byType(ServerColumnFilterButton).first,
      );
      button.onApply(const ListFilter.values('buyer', ['A']));
      await tester.pumpAndSettle();
      expect(state.mounted, isTrue);

      expect(server.queries.last.page, 1);
      expect(server.queries.last.filters['buyer']!.values, ['A']);
      expect(
        find.text('Showing 1–10 of 13 (filtered from 25)'),
        findsOneWidget,
      );
      expect(find.text('01'), findsOneWidget); // SL restarts at 1
      expect(find.text('Buyer: A'), findsOneWidget); // chip
    },
  );

  testWidgets('no match keeps the header with the message; Clear all resets', (
    tester,
  ) async {
    final server = _FakeServer();
    var pageCleared = false;
    await _pump(tester, server, search: 'nothing-matches');
    expect(find.text('No rows match the filters'), findsOneWidget);
    expect(find.text('Buyer'), findsOneWidget); // header still there

    final button = tester.widget<ServerColumnFilterButton>(
      find.byType(ServerColumnFilterButton).first,
    );
    button.onApply(const ListFilter.values('buyer', ['B']));
    await tester.pumpAndSettle();
    expect(find.text('Buyer: B'), findsOneWidget);

    TableFilterStore.clearTable('srv');
    await tester.pumpAndSettle();
    expect(find.text('Buyer: B'), findsNothing);
    expect(server.queries.last.filters, isEmpty);
    expect(pageCleared, isFalse);
  });

  testWidgets(
    'filters survive leaving and coming Back, and clear on menu change',
    (tester) async {
      final server = _FakeServer();
      await _pump(tester, server, key: 'back');
      tester
          .widget<ServerColumnFilterButton>(
            find.byType(ServerColumnFilterButton).first,
          )
          .onApply(const ListFilter.values('buyer', ['A']));
      await tester.pumpAndSettle();

      // Leave (the table is disposed) and come back.
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await _pump(tester, server, key: 'back');
      expect(server.queries.last.filters['buyer']!.values, ['A']);
      expect(find.text('Buyer: A'), findsOneWidget);

      // A menu change clears it.
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      TableFilterStore.clearAllTables();
      await _pump(tester, server, key: 'back');
      expect(server.queries.last.filters, isEmpty);
    },
  );

  testWidgets('the popup lists values with counts and applies the ticks', (
    tester,
  ) async {
    final server = _FakeServer();
    await _pump(tester, server);
    await tester.tap(find.byType(ServerColumnFilterButton).first);
    await tester.pumpAndSettle();
    expect(find.text('A (13)'), findsOneWidget);
    expect(find.text('B (12)'), findsOneWidget);
    await tester.tap(find.text('B (12)'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(server.queries.last.filters['buyer']!.values, ['A']);
    expect(find.text('Showing 1–10 of 13 (filtered from 25)'), findsOneWidget);
  });

  test('describeListFilter names values and conditions', () {
    expect(
      describeListFilter(
        'Buyer',
        const ListFilter.values('buyer', ['A', 'B', 'C'], blanks: true),
      ),
      'Buyer: A, B +2',
    );
    expect(
      describeListFilter(
        'Qty',
        const ListFilter.condition('qty', ListFilterOp.gt, 100),
      ),
      'Qty: > 100',
    );
    expect(
      describeListFilter(
        'PCD',
        const ListFilter.between('pcd', from: '2026-01-01', to: '2026-03-31'),
      ),
      'PCD: 2026-01-01 – 2026-03-31',
    );
  });

  testWidgets('"Clear filters" shows for a search alone and clears the page', (
    tester,
  ) async {
    final server = _FakeServer();
    var cleared = 0;
    await _pump(
      tester,
      server,
      search: 'Row 1',
      onClearAllFilters: () => cleared++,
    );
    // No column filter (no chips), only the page's search box: the toolbar
    // still offers "Clear filters" (B2).
    expect(find.text('Clear filters'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(cleared, 1);
  });

  testWidgets('no "Clear filters" when nothing narrows the list', (
    tester,
  ) async {
    await _pump(tester, _FakeServer());
    expect(find.text('Clear filters'), findsNothing);
  });

  test(
    'typing then deleting within the debounce does not apply the text',
    () async {
      final server = _FakeServer();
      final c = ServerListController<_Row>(
        pageKey: 'srv-debounce',
        source: server.source,
        pageSize: 10,
      );
      await c.refresh();
      c.setSearch('Row 2');
      c.setSearch('');
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(c.query.search, '');
      expect(server.queries.length, 1);
      c.dispose();
    },
  );
}
