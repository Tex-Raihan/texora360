import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/po_order_book/po_order_book_model.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

/// Changing the size list (Size popup, or Department / Product Category
/// pruning sizes) must keep the POs and quantities already entered.
void main() {
  testWidgets('size change keeps PO data and remaining quantities', (
    tester,
  ) async {
    final key = GlobalKey<AddPoSectionState>();
    var sizes = ['S', 'M', 'L'];
    late StateSetter setOuter;

    tester.view.physicalSize = const Size(2400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) {
                setOuter = setState;
                return AddPoSection(
                  key: key,
                  sizes: List.of(sizes),
                  colours: const ['Red'],
                  initialPurchaseOrders: [
                    PoOrderBook(
                      poNumber: 'PO-1',
                      destination: 'USA',
                      matrix: const [
                        PoOrderBookMatrixEntry(
                          colour: 'Red',
                          size: 'S',
                          qty: 10,
                          orderQty: 30,
                        ),
                        PoOrderBookMatrixEntry(
                          colour: 'Red',
                          size: 'M',
                          qty: 20,
                          orderQty: 30,
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    final before = key.currentState!;
    expect(before.sizesWithQty, {'S', 'M'});

    setOuter(() => sizes = ['S', 'M', 'XL']);
    await tester.pump();
    await tester.pump();

    expect(identical(key.currentState, before), isTrue);
    final po = key.currentState!
        .buildPoOrderBooks(orderBookId: 1, buyerId: 1)
        .single;
    expect(po.poNumber, 'PO-1');
    expect({for (final e in po.matrix) e.size: e.qty}, {'S': 10, 'M': 20});
  });

  testWidgets('order quantity can be overridden and restored to size total', (
    tester,
  ) async {
    final key = GlobalKey<AddPoSectionState>();
    tester.view.physicalSize = const Size(2400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AddPoSection(
              key: key,
              sizes: const ['S', 'M'],
              colours: const ['Red'],
              initialPurchaseOrders: [
                PoOrderBook(
                  poNumber: 'PO-1',
                  matrix: const [
                    PoOrderBookMatrixEntry(
                      colour: 'Red',
                      size: 'S',
                      qty: 10,
                      orderQty: 30,
                    ),
                    PoOrderBookMatrixEntry(
                      colour: 'Red',
                      size: 'M',
                      qty: 20,
                      orderQty: 30,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Finder orderQtyField() => find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.controller?.text == '30' &&
          widget.decoration?.hintText == 'Enter qty',
    );
    final mediumQtyField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.hintText == 'Enter M',
    );

    await tester.enterText(orderQtyField(), '45');
    await tester.pump();

    var po = key.currentState!
        .buildPoOrderBooks(orderBookId: 1, buyerId: 1)
        .single;
    expect(po.matrix.map((entry) => entry.orderQty), everyElement(45));

    await tester.enterText(mediumQtyField, '25');
    await tester.pump();
    po = key.currentState!.buildPoOrderBooks(orderBookId: 1, buyerId: 1).single;
    expect(po.matrix.map((entry) => entry.orderQty), everyElement(45));

    await tester.tap(find.byTooltip('Use size total'));
    await tester.pump();
    po = key.currentState!.buildPoOrderBooks(orderBookId: 1, buyerId: 1).single;
    expect(po.matrix.map((entry) => entry.orderQty), everyElement(35));
  });
}
