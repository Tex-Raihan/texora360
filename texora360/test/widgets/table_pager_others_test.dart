import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/models/cost_sheet_row_model.dart';
import 'package:texora360/models/order_model.dart';
import 'package:texora360/models/price_quotation_row_model.dart';
import 'package:texora360/services/table_filter_store.dart';
import 'package:texora360/widgets/pagination_widget.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

// The B1 audit: the Order Book, Cost Sheet and Price Quotation tables page a
// column-filtered result themselves, over every row (not just the page),
// numbered from 1 — like the generic table (universal_table_pager_test).

// 25 rows; 13 of them (every other one) from buyer "Alpha".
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

TablePager _pager() =>
    TablePager(page: 1, pageCount: 3, onPageChanged: (_) {}, pageSize: 10);

Future<void> _pump(WidgetTester tester, Widget table) async {
  tester.view.physicalSize = const Size(1600, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: table)),
    ),
  );
  await tester.pumpAndSettle();
}

/// Filters [pageKey]'s Buyer column (index 2 in all three tables) to Alpha.
void _filterAlpha(String pageKey) {
  TableFilterStore.setFilters(pageKey, {
    2: {'Alpha'},
  });
  addTearDown(() => TableFilterStore.clearTable(pageKey));
}

/// Page 1 of the 13 Alpha rows, then page 2.
Future<void> _expectPaged(WidgetTester tester, String prefix) async {
  expect(find.text('Showing 1–10 of 13 (filtered from 25)'), findsOneWidget);
  expect(find.textContaining('${prefix}1'), findsWidgets); // the first match
  expect(find.text('${prefix}21'), findsNothing); // 11th match: page 2
  expect(find.text('${prefix}2'), findsNothing); // Beta
  final pager = tester.widget<PaginationWidget>(find.byType(PaginationWidget));
  expect(pager.totalPages, 2, reason: 'recounted for the 13 matches');
  pager.onPageChanged(2);
  await tester.pumpAndSettle();
  expect(find.text('Showing 11–13 of 13 (filtered from 25)'), findsOneWidget);
  expect(find.text('${prefix}21'), findsOneWidget);
  expect(find.text('${prefix}25'), findsOneWidget);
}

void main() {
  final rows = [for (var i = 1; i <= 25; i++) i];

  testWidgets('Order Book pages a filtered result itself, SL from 01', (
    tester,
  ) async {
    _filterAlpha('pager_test_order_book');
    final all = [for (final i in rows) _order(i)];
    await _pump(
      tester,
      UniversalTableWidget(
        pageKey: 'pager_test_order_book',
        rows: all.sublist(0, 10),
        allRows: all,
        totalRows: all,
        serialStart: 0,
        pager: _pager(),
      ),
    );
    expect(find.text('01'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
    await _expectPaged(tester, 'OAN-');
    expect(find.text('11'), findsOneWidget);
    expect(find.text('13'), findsOneWidget);
  });

  testWidgets('the Cost Sheet table filters every row and pages them', (
    tester,
  ) async {
    _filterAlpha('pager_test_cost_sheet');
    final all = [for (final i in rows) _costSheet(i)];
    await _pump(
      tester,
      CostSheetTableWidget(
        pageKey: 'pager_test_cost_sheet',
        rows: all.sublist(0, 10),
        allRows: all,
        pager: _pager(),
      ),
    );
    await _expectPaged(tester, 'CS-');
  });

  testWidgets('the Price Quotation table filters every row and pages them', (
    tester,
  ) async {
    _filterAlpha('pager_test_price_quotation');
    final all = [for (final i in rows) _quote(i)];
    await _pump(
      tester,
      PriceQuotationTableWidget(
        pageKey: 'pager_test_price_quotation',
        rows: all.sublist(0, 10),
        allRows: all,
        pager: _pager(),
      ),
    );
    await _expectPaged(tester, 'PQ-');
  });
}
