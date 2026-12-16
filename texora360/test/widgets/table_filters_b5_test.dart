import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/pages/dev/order_projection/order_projection_page.dart';
import 'package:texora360/services/table_filter_store.dart';
import 'package:texora360/widgets/filter_widget.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

// B5 in Filter_Issues_and_Fixes.docx: the Order Projection / Projection
// History table now has column filters, and with them everything the other
// list tables do — the table pages a filtered result (SL from 01), shows the
// filters as chips, and keeps its header when nothing matches.

class _Row {
  const _Row(this.name, this.group);

  final String name;
  final String group;
}

// 25 rows; 13 of them (every other one) in group "A".
final _all = [
  for (var i = 1; i <= 25; i++) _Row('Row $i', i.isOdd ? 'A' : 'B'),
];

Widget _text(BuildContext context, String s) => Text(s);

List<OrderProjectionColumn<_Row>> get _columns => [
  OrderProjectionColumn<_Row>.serial(
    spec: const ForecastTableColumn(label: 'SL', minWidth: 40),
    builder: (context, n) => Text(n.toString().padLeft(2, '0')),
  ),
  OrderProjectionColumn<_Row>(
    spec: const ForecastTableColumn(label: 'Name', minWidth: 120),
    valueOf: (r) => r.name,
    cellBuilder: (context, r) => _text(context, r.name),
  ),
  OrderProjectionColumn<_Row>(
    spec: const ForecastTableColumn(label: 'Group', minWidth: 80),
    valueOf: (r) => r.group,
    cellBuilder: (context, r) => _text(context, r.group),
  ),
];

Future<void> _pump(WidgetTester tester, String pageKey) async {
  tester.view.physicalSize = const Size(1400, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: OrderProjectionTableWidget<_Row>(
            pageKey: pageKey,
            columns: _columns,
            rows: _all.sublist(0, 10),
            allRows: _all,
            pager: TablePager(
              page: 1,
              pageCount: 3,
              onPageChanged: (_) {},
              pageSize: 10,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('data columns have filters; SL does not', (tester) async {
    await _pump(tester, 'b5_test_plain');
    // Name and Group: one filter icon each.
    expect(find.byType(ColumnFilterButton), findsNWidgets(2));
    expect(find.text('01'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
  });

  testWidgets('a filtered result is paged from 01, with chips', (tester) async {
    const key = 'b5_test_filtered';
    TableFilterStore.setFilters(key, {
      2: {'A'},
    });
    addTearDown(() => TableFilterStore.clearTable(key));
    await _pump(tester, key);

    expect(find.text('Showing 1–10 of 13 (filtered from 25)'), findsOneWidget);
    expect(find.text('Row 1'), findsOneWidget);
    expect(find.text('Row 2'), findsNothing);
    expect(find.text('01'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Group: A'), findsOneWidget);
  });

  testWidgets('no match keeps the header and says why', (tester) async {
    const key = 'b5_test_empty';
    TableFilterStore.setFilters(key, {
      2: {'Nobody'},
    });
    addTearDown(() => TableFilterStore.clearTable(key));
    await _pump(tester, key);

    expect(find.text('Group'), findsOneWidget);
    expect(find.text('No rows match the filters'), findsOneWidget);
  });
}
