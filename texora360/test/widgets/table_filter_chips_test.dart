import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/models/cost_sheet_row_model.dart';
import 'package:texora360/models/order_model.dart';
import 'package:texora360/models/price_quotation_row_model.dart';
import 'package:texora360/services/table_filter_store.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

// B2 across the frontend: every list table shows its active column filters
// as chips ("Buyer: Alpha ✕", "Clear all"), and a page's "Clear filters"
// (TableFilterStore.clearTable) resets the table on screen.

String _buyer(int i) => i.isOdd ? 'Alpha' : 'Beta';

OrderRow _order(int i) => OrderRow(
  csNumber: 'OAN-$i',
  buyer: _buyer(i),
  brand: 'B',
  style: 'S',
  po: 'P',
  orderQty: '1',
  shipDate: '',
  predShipDate: '',
  predShipDelta: '',
  predShipDeltaStatus: ShipDeltaStatus.onTime,
  pcdDate: '',
  alert: '',
  tna: '',
);

CostSheetRow _costSheet(int i) => CostSheetRow(
  csNumber: 'CS-$i',
  buyer: _buyer(i),
  style: 'S',
  orderQty: '1',
  cm: '1',
  fob: '1',
  mcEarning: '1',
  createDate: '',
  shipDate: '',
  approveDate: '',
  orderLeadTime: '',
  status: CostSheetStatus.approved,
);

PriceQuotationRow _quote(int i) => PriceQuotationRow(
  csNumber: 'PQ-$i',
  buyer: _buyer(i),
  style: 'S',
  itemName: 'I',
  itemDescription: 'D',
  source: 'X',
  costPrice: '1',
  approvedPrice: '1',
  status: PriceQuotationStatus.approved,
);

Future<void> _pump(WidgetTester tester, Widget table) async {
  tester.view.physicalSize = const Size(1600, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: table)),
    ),
  );
  await tester.pumpAndSettle();
}

/// Filters [pageKey]'s Buyer column (index 2 in these tables) to Alpha.
void _filterAlpha(String pageKey) {
  TableFilterStore.setFilters(pageKey, {
    2: {'Alpha'},
  });
  addTearDown(() => TableFilterStore.clearTable(pageKey));
}

Finder get _chip => find.widgetWithText(InputChip, 'Buyer: Alpha');

void main() {
  final ids = [for (var i = 1; i <= 4; i++) i];

  testWidgets('a page-filtered table shows chips through onFilterClear', (
    tester,
  ) async {
    final cleared = <int>[];
    var active = <int, Set<String>>{
      1: {'Alpha'},
      2: {'x'},
    };
    await _pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => ForecastTableWidget(
          columns: const [
            ForecastTableColumn(label: 'SL'),
            ForecastTableColumn(label: 'Buyer'),
            ForecastTableColumn(label: 'Style'),
          ],
          rows: const [
            [Text('01'), Text('Alpha'), Text('x')],
          ],
          activeFilters: active,
          onFilterClear: (column) => setState(() {
            cleared.add(column);
            active = {...active}..remove(column);
          }),
        ),
      ),
    );
    expect(_chip, findsOneWidget);
    expect(find.widgetWithText(InputChip, 'Style: x'), findsOneWidget);

    await tester.tap(
      find.descendant(of: _chip, matching: find.byTooltip('Remove filter')),
    );
    await tester.pumpAndSettle();
    expect(cleared, [1]);
    expect(_chip, findsNothing);

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(cleared, [1, 2]);
    expect(find.byType(InputChip), findsNothing);
  });

  testWidgets('the Order Book table shows chips; Clear all brings every row '
      'back', (tester) async {
    _filterAlpha('chips_test_order_book');
    final all = [for (final i in ids) _order(i)];
    await _pump(
      tester,
      UniversalTableWidget(
        pageKey: 'chips_test_order_book',
        rows: all,
        allRows: all,
        totalRows: all,
      ),
    );
    expect(_chip, findsOneWidget);
    expect(find.text('OAN-2'), findsNothing);

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(find.byType(InputChip), findsNothing);
    expect(find.text('OAN-2'), findsOneWidget);
    expect(TableFilterStore.getFilters('chips_test_order_book'), isEmpty);
  });

  testWidgets("the Cost Sheet table shows chips and the page's Clear filters "
      'resets it', (tester) async {
    _filterAlpha('chips_test_cost_sheet');
    final all = [for (final i in ids) _costSheet(i)];
    await _pump(
      tester,
      CostSheetTableWidget(pageKey: 'chips_test_cost_sheet', rows: all),
    );
    expect(_chip, findsOneWidget);
    expect(find.text('CS-2'), findsNothing);

    TableFilterStore.clearTable('chips_test_cost_sheet');
    await tester.pumpAndSettle();
    expect(find.byType(InputChip), findsNothing);
    expect(find.text('CS-2'), findsOneWidget);
  });

  testWidgets('the Price Quotation table: chip ✕ and Clear all', (
    tester,
  ) async {
    _filterAlpha('chips_test_price_quotation');
    TableFilterStore.setSort('chips_test_price_quotation', 1, false);
    final all = [for (final i in ids) _quote(i)];
    await _pump(
      tester,
      PriceQuotationTableWidget(
        pageKey: 'chips_test_price_quotation',
        rows: all,
      ),
    );
    expect(_chip, findsOneWidget);

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(find.byType(InputChip), findsNothing);
    expect(find.text('PQ-2'), findsOneWidget);
    expect(TableFilterStore.getFilters('chips_test_price_quotation'), isEmpty);
    expect(
      TableFilterStore.getSort('chips_test_price_quotation').columnIndex,
      isNull,
    );
  });
}
