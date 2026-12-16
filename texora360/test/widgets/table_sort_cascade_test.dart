import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/models/cost_sheet_row_model.dart';
import 'package:texora360/services/table_filter_store.dart';
import 'package:texora360/widgets/filter_widget.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

// B4 in Filter_Issues_and_Fixes.docx: the filter popup lists numbers in
// numeric order and shows its value count in full; tables sort number
// columns numerically; and a column's values narrow to what the other
// filters leave (cascading).

CostSheetRow _costSheet(String cs, String buyer, String style, String qty) =>
    CostSheetRow(
      csNumber: cs,
      buyer: buyer,
      style: style,
      orderQty: qty,
      cm: '1',
      fob: '1',
      mcEarning: '1',
      createDate: '',
      shipDate: '',
      approveDate: '',
      orderLeadTime: '',
      status: CostSheetStatus.approved,
    );

Future<void> _pump(WidgetTester tester, Widget child, {double width = 1300}) {
  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

/// The texts' top-to-bottom order on screen.
List<String> _onScreenOrder(WidgetTester tester, List<String> texts) {
  final tops = {for (final t in texts) t: tester.getTopLeft(find.text(t)).dy};
  return [...texts]..sort((a, b) => tops[a]!.compareTo(tops[b]!));
}

void main() {
  testWidgets('the popup lists numbers in numeric order and shows the full '
      'value count', (tester) async {
    await _pump(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: ColumnFilterButton(
          values: const ['1031', '12', '1200', '130', '2000'],
          selected: null,
          active: false,
          onSort: (_) {},
          onApply: (_) {},
          onClear: () {},
        ),
      ),
    );
    await tester.tap(find.byType(ColumnFilterButton));
    await tester.pumpAndSettle();

    expect(_onScreenOrder(tester, ['1031', '12', '1200', '130', '2000']), [
      '12',
      '130',
      '1031',
      '1200',
      '2000',
    ]);
    final label = tester.renderObject<RenderParagraph>(find.text('5 values'));
    expect(label.didExceedMaxLines, isFalse, reason: 'not cut off');
  });

  testWidgets('the Cost Sheet table sorts a number column numerically', (
    tester,
  ) async {
    const key = 'sort_test_cost_sheet';
    TableFilterStore.setSort(key, 4, true); // Order Qty
    addTearDown(() => TableFilterStore.clearTable(key));
    await _pump(
      tester,
      CostSheetTableWidget(
        pageKey: key,
        rows: [
          _costSheet('CS-A', 'Alpha', 'S1', '1031'),
          _costSheet('CS-B', 'Alpha', 'S2', '12'),
          _costSheet('CS-C', 'Beta', 'S3', '130'),
        ],
      ),
      width: 1800,
    );
    await tester.pumpAndSettle();
    expect(_onScreenOrder(tester, ['CS-A', 'CS-B', 'CS-C']), [
      'CS-B', // 12
      'CS-C', // 130
      'CS-A', // 1031
    ]);
  });

  testWidgets("the Cost Sheet table's Style filter offers only the filtered "
      "buyer's styles", (tester) async {
    const key = 'cascade_test_cost_sheet';
    TableFilterStore.setFilters(key, {
      2: {'Alpha'}, // Buyer
    });
    addTearDown(() => TableFilterStore.clearTable(key));
    await _pump(
      tester,
      CostSheetTableWidget(
        pageKey: key,
        rows: [
          _costSheet('CS-A', 'Alpha', 'S1', '1'),
          _costSheet('CS-B', 'Alpha', 'S2', '1'),
          _costSheet('CS-C', 'Beta', 'S3', '1'),
        ],
      ),
      width: 1800,
    );
    await tester.pumpAndSettle();
    // Column 3 is Style.
    final style = tester
        .widgetList<ColumnFilterButton>(find.byType(ColumnFilterButton))
        .elementAt(2); // CS Number, Buyer, Style
    expect(style.values, unorderedEquals(['S1', 'S2']));
  });
}
