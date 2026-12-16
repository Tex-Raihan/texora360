import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/models/cost_sheet_row_model.dart';
import 'package:texora360/models/order_model.dart';
import 'package:texora360/models/price_quotation_row_model.dart';
import 'package:texora360/services/table_filter_store.dart';
import 'package:texora360/widgets/filter_widget.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

// B3 in Filter_Issues_and_Fixes.docx: when the column filters leave no rows
// the table keeps its header (and filter icons) and says "No rows match the
// filters", with "Clear all" — on every list table.

class _Row {
  const _Row(this.name);

  final String name;
}

String _nameOf(_Row r) => r.name;

OrderRow _order(int i) => OrderRow(
  csNumber: 'OAN-$i',
  buyer: 'Alpha',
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
  buyer: 'Alpha',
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
  buyer: 'Alpha',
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

/// Filters [pageKey]'s [column] to a value no row has.
void _filterNothing(String pageKey, int column) {
  TableFilterStore.setFilters(pageKey, {
    column: {'Nobody'},
  });
  addTearDown(() => TableFilterStore.clearTable(pageKey));
}

Finder get _message => find.text('No rows match the filters');

/// The message's own "Clear all" (the chip bar has one too).
Finder get _messageClearAll => find.descendant(
  of: find.byType(TableEmptyFilterMessage),
  matching: find.text('Clear all'),
);

void main() {
  testWidgets('the generic table keeps its header, says why, and Clear all '
      'brings the rows back', (tester) async {
    _filterNothing('empty_test_generic', 0);
    await _pump(
      tester,
      const UniversalTableWidget<_Row>(
        pageKey: 'empty_test_generic',
        rows: [_Row('Alpha'), _Row('Beta')],
        columns: [
          UniversalListColumn<_Row>(
            label: 'Name',
            valueOf: _nameOf,
            hasFilter: true,
          ),
        ],
      ),
    );
    expect(find.text('Name'), findsOneWidget, reason: 'the header stays');
    expect(find.byType(ColumnFilterButton), findsOneWidget);
    expect(_message, findsOneWidget);
    expect(find.text('Alpha'), findsNothing);

    await tester.tap(_messageClearAll);
    await tester.pumpAndSettle();
    expect(_message, findsNothing);
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Beta'), findsOneWidget);
  });

  testWidgets('the Order Book table says why', (tester) async {
    _filterNothing('empty_test_order_book', 2);
    final rows = [_order(1), _order(2)];
    await _pump(
      tester,
      UniversalTableWidget(
        pageKey: 'empty_test_order_book',
        rows: rows,
        allRows: rows,
        totalRows: rows,
      ),
    );
    expect(find.text('Buyer'), findsOneWidget);
    expect(_message, findsOneWidget);
  });

  testWidgets('the Cost Sheet table says why', (tester) async {
    _filterNothing('empty_test_cost_sheet', 2);
    await _pump(
      tester,
      CostSheetTableWidget(
        pageKey: 'empty_test_cost_sheet',
        rows: [_costSheet(1)],
      ),
    );
    expect(find.text('Buyer'), findsOneWidget);
    expect(_message, findsOneWidget);
    await tester.tap(_messageClearAll);
    await tester.pumpAndSettle();
    expect(find.text('CS-1'), findsOneWidget);
  });

  testWidgets('the Price Quotation table says why', (tester) async {
    _filterNothing('empty_test_price_quotation', 2);
    await _pump(
      tester,
      PriceQuotationTableWidget(
        pageKey: 'empty_test_price_quotation',
        rows: [_quote(1)],
      ),
    );
    expect(find.text('Buyer'), findsOneWidget);
    expect(_message, findsOneWidget);
  });

  testWidgets('a page-filtered table says why; Clear all goes through the '
      'page', (tester) async {
    final cleared = <int>[];
    await _pump(
      tester,
      ForecastTableWidget(
        columns: const [
          ForecastTableColumn(label: 'SL'),
          ForecastTableColumn(label: 'Email'),
          ForecastTableColumn(label: 'Status'),
        ],
        rows: const [],
        activeFilters: const {
          1: {'a@x.test'},
          2: {'Pending'},
        },
        onFilterClear: cleared.add,
      ),
    );
    expect(find.text('Status'), findsOneWidget, reason: 'the header stays');
    expect(_message, findsOneWidget);
    await tester.tap(_messageClearAll);
    await tester.pumpAndSettle();
    expect(cleared, [1, 2]);
  });

  testWidgets('no filter, no message', (tester) async {
    await _pump(
      tester,
      const UniversalTableWidget<_Row>(
        pageKey: 'empty_test_plain',
        rows: [],
        columns: [
          UniversalListColumn<_Row>(
            label: 'Name',
            valueOf: _nameOf,
            hasFilter: true,
          ),
        ],
      ),
    );
    expect(_message, findsNothing);
  });
}
