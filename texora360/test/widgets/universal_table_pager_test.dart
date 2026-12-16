import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/services/table_filter_store.dart';
import 'package:texora360/widgets/pagination_widget.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

// A list page hands the table its own paging (TablePager): with no column
// filter the table shows the page's rows and pages; with one, it pages the
// filtered result itself and numbers SL from 1 (B1 in
// Filter_Issues_and_Fixes.docx).

class _Row {
  const _Row(this.name, this.group);

  final String name;
  final String group;
}

String _nameOf(_Row r) => r.name;
String _groupOf(_Row r) => r.group;

// 25 rows; 13 of them (every other one) in group "A".
final _all = [
  for (var i = 1; i <= 25; i++) _Row('Row $i', i.isOdd ? 'A' : 'B'),
];

Future<void> _pump(
  WidgetTester tester, {
  required String pageKey,
  required int page,
  required ValueChanged<int> onPageChanged,
}) async {
  tester.view.physicalSize = const Size(1600, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: UniversalTableWidget<_Row>(
            pageKey: pageKey,
            rows: _all.sublist((page - 1) * 10, (page * 10).clamp(0, 25)),
            allRows: _all,
            pager: TablePager(
              page: page,
              pageCount: 3,
              onPageChanged: onPageChanged,
              pageSize: 10,
            ),
            columns: [
              UniversalListColumn<_Row>.serial(),
              const UniversalListColumn<_Row>(label: 'Name', valueOf: _nameOf),
              const UniversalListColumn<_Row>(
                label: 'Group',
                valueOf: _groupOf,
                hasFilter: true,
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
  testWidgets('a filtered result is paged by the table, SL from 1', (
    tester,
  ) async {
    TableFilterStore.setFilters('pager_test_filtered', {
      2: {'A'},
    });
    addTearDown(() => TableFilterStore.setFilters('pager_test_filtered', {}));
    var askedPage = 0;
    await _pump(
      tester,
      pageKey: 'pager_test_filtered',
      page: 1,
      onPageChanged: (p) => askedPage = p,
    );

    // Page 1 of the 13 matches: 10 rows, SL 01-10.
    expect(find.text('Showing 1–10 of 13 (filtered from 25)'), findsOneWidget);
    expect(find.text('Row 1'), findsOneWidget);
    expect(find.text('Row 19'), findsOneWidget); // the 10th match
    expect(find.text('Row 21'), findsNothing);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
    final pager = tester.widget<PaginationWidget>(
      find.byType(PaginationWidget),
    );
    expect(pager.totalPages, 2, reason: 'recounted for the 13 matches');
    expect(pager.currentPage, 1);

    // Page 2: the last 3 matches, SL 11-13, without asking the page.
    pager.onPageChanged(2);
    await tester.pumpAndSettle();
    expect(find.text('Showing 11–13 of 13 (filtered from 25)'), findsOneWidget);
    expect(find.text('Row 21'), findsOneWidget);
    expect(find.text('Row 25'), findsOneWidget);
    expect(find.text('Row 1'), findsNothing);
    expect(find.text('11'), findsOneWidget);
    expect(find.text('13'), findsOneWidget);
    expect(askedPage, 0, reason: "the page's own paging isn't used");
  });

  testWidgets('with no filter the page rows and pages are kept', (
    tester,
  ) async {
    var askedPage = 0;
    await _pump(
      tester,
      pageKey: 'pager_test_plain',
      page: 2,
      onPageChanged: (p) => askedPage = p,
    );

    // Page 2 of the page's own paging: rows 11-20, SL continuing, and the
    // count always shown (nothing filtered: no "filtered from").
    expect(find.text('Showing 11–20 of 25'), findsOneWidget);
    expect(find.text('Row 11'), findsOneWidget);
    expect(find.text('Row 20'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    final pager = tester.widget<PaginationWidget>(
      find.byType(PaginationWidget),
    );
    expect(pager.totalPages, 3);
    expect(pager.currentPage, 2);
    pager.onPageChanged(3);
    expect(askedPage, 3);
  });

  testWidgets('a page search shows "filtered from" and keeps the header', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var cleared = false;
    final matches = _all.where((r) => r.group == 'A').toList();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: UniversalTableWidget<_Row>(
              pageKey: 'pager_test_page_search',
              rows: matches.sublist(0, 10),
              allRows: matches,
              pageFiltered: true,
              unfilteredCount: _all.length,
              onClearAllFilters: () => cleared = true,
              pager: TablePager(
                page: 1,
                pageCount: 2,
                onPageChanged: (_) {},
                pageSize: 10,
              ),
              columns: _columns,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Showing 1–10 of 13 (filtered from 25)'), findsOneWidget);

    // Nothing left: the header stays, with why and a way back.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: UniversalTableWidget<_Row>(
              pageKey: 'pager_test_page_search',
              rows: const [],
              allRows: const [],
              pageFiltered: true,
              unfilteredCount: _all.length,
              onClearAllFilters: () => cleared = true,
              pager: TablePager(
                page: 1,
                pageCount: 1,
                onPageChanged: (_) {},
                pageSize: 10,
              ),
              columns: _columns,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Name'), findsOneWidget);
    expect(find.text('No rows match the filters'), findsOneWidget);
    await tester.tap(find.text('Clear all'));
    expect(cleared, isTrue);
  });
}

List<UniversalListColumn<_Row>> get _columns => [
  UniversalListColumn<_Row>.serial(),
  const UniversalListColumn<_Row>(label: 'Name', valueOf: _nameOf),
  const UniversalListColumn<_Row>(
    label: 'Group',
    valueOf: _groupOf,
    hasFilter: true,
  ),
];
