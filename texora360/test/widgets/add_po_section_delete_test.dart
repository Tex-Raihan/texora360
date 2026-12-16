import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texora360/model/po_order_book/po_order_book_model.dart';
import 'package:texora360/model/po_order_book/po_order_book_record_meta_model.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

/// Deleting a whole PO card from the Add PO form. The rule being pinned
/// down: a card that was never saved is a front-end-only removal, while a
/// card loaded from the database is deleted there first (and stays put if
/// that call fails), so a dropped card can never leave a stored PO behind —
/// the save path only creates and patches, it never deletes what's missing.
void main() {
  PoOrderBook savedPo({required int id, required String poNumber}) {
    return PoOrderBook(
      meta: PoOrderBookRecordMeta(id: id),
      // Only a Draft or Rejected PO may be deleted; an approved one needs a
      // cancellation request.
      workflow: const PoWorkflow(status: PoStatus.draft),
      orderBookId: 7,
      buyerId: 3,
      poNumber: poNumber,
      destination: 'Hamburg',
      pcd: '2026-02-01',
      shipDate: '2026-01-10',
      poSheet: 'https://example.test/po.xlsx',
      salesContractNumber: 'SC-1',
      salesContract: 'https://example.test/sc.pdf',
      matrix: const [
        PoOrderBookMatrixEntry(colour: 'Black', size: 'M', qty: 4, orderQty: 9),
        PoOrderBookMatrixEntry(colour: 'Black', size: 'L', qty: 5, orderQty: 9),
      ],
    );
  }

  Future<void> pump(
    WidgetTester tester, {
    List<PoOrderBook> initialPurchaseOrders = const [],
    VoidCallback? onDeleteSection,
    Future<bool> Function(int poId)? onDeleteSavedPo,
  }) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AddPoSection(
              sizes: const ['S', 'M', 'L'],
              colours: const ['Black', 'White'],
              destinations: const ['Hamburg', 'Oslo'],
              initialPurchaseOrders: initialPurchaseOrders,
              onDeleteSection: onDeleteSection,
              onDeleteSavedPo: onDeleteSavedPo,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder deleteButtons() => find.byTooltip('Delete this PO');

  Future<void> confirmDelete(WidgetTester tester, {bool yes = true}) async {
    await tester.tap(deleteButtons().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(yes ? 'YES' : 'NO'));
    await tester.pumpAndSettle();
  }

  // Every card has one "+" button, whether its title is "PO" or "Add PO".
  int cardCount(WidgetTester tester) =>
      find.byTooltip('Add a new PO').evaluate().length;

  testWidgets('no delete button on a lone card with no section hook', (
    tester,
  ) async {
    await pump(tester);

    expect(cardCount(tester), 1);
    expect(deleteButtons(), findsNothing);
  });

  testWidgets('an unsaved card is removed without touching the database', (
    tester,
  ) async {
    var serverDeletes = 0;
    await pump(
      tester,
      onDeleteSavedPo: (_) async {
        serverDeletes++;
        return true;
      },
    );

    // Add a second card so the first becomes deletable.
    await tester.tap(find.byTooltip('Add a new PO'));
    await tester.pumpAndSettle();
    expect(cardCount(tester), 2);
    expect(deleteButtons(), findsNWidgets(2));

    await confirmDelete(tester);

    expect(cardCount(tester), 1);
    // Neither card was ever saved, so nothing should have been deleted
    // server-side.
    expect(serverDeletes, 0);
  });

  testWidgets('declining the confirmation keeps the card', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Add a new PO'));
    await tester.pumpAndSettle();

    await confirmDelete(tester, yes: false);

    expect(cardCount(tester), 2);
  });

  testWidgets('a saved card is deleted in the database by its id', (
    tester,
  ) async {
    final deletedIds = <int>[];
    var sectionDropped = false;
    await pump(
      tester,
      initialPurchaseOrders: [savedPo(id: 42, poNumber: 'PO-42')],
      onDeleteSection: () => sectionDropped = true,
      onDeleteSavedPo: (poId) async {
        deletedIds.add(poId);
        return true;
      },
    );

    expect(cardCount(tester), 1);
    // onDeleteSection is wired, so even the last card can go.
    expect(deleteButtons(), findsOneWidget);

    await confirmDelete(tester);

    // The stored PO — and with it every matrix row, which lives in the same
    // po_orderbook.matrix jsonb column — is deleted by id.
    expect(deletedIds, [42]);
    expect(cardCount(tester), 0);
    expect(sectionDropped, isTrue);
  });

  testWidgets('a failed database delete leaves the card in place', (
    tester,
  ) async {
    var attempts = 0;
    await pump(
      tester,
      initialPurchaseOrders: [savedPo(id: 42, poNumber: 'PO-42')],
      onDeleteSection: () {},
      onDeleteSavedPo: (_) async {
        attempts++;
        return false;
      },
    );

    await confirmDelete(tester);

    expect(attempts, 1);
    expect(cardCount(tester), 1);
  });

  testWidgets('deleting a saved card leaves the other cards alone', (
    tester,
  ) async {
    final deletedIds = <int>[];
    await pump(
      tester,
      initialPurchaseOrders: [
        savedPo(id: 11, poNumber: 'PO-11'),
        savedPo(id: 22, poNumber: 'PO-22'),
      ],
      onDeleteSavedPo: (poId) async {
        deletedIds.add(poId);
        return true;
      },
    );

    expect(cardCount(tester), 2);
    expect(find.text('PO-11'), findsOneWidget);
    expect(find.text('PO-22'), findsOneWidget);

    await confirmDelete(tester);

    expect(deletedIds, [11]);
    expect(cardCount(tester), 1);
    expect(find.text('PO-11'), findsNothing);
    expect(find.text('PO-22'), findsOneWidget);
  });

  testWidgets('a card copied from a saved one deletes front-end only', (
    tester,
  ) async {
    final deletedIds = <int>[];
    await pump(
      tester,
      initialPurchaseOrders: [savedPo(id: 42, poNumber: 'PO-42')],
      onDeleteSavedPo: (poId) async {
        deletedIds.add(poId);
        return true;
      },
    );

    // "Add a new PO" seeds the new card from the saved one. It must not
    // inherit its id, or deleting the copy would delete the stored PO.
    await tester.tap(find.byTooltip('Add a new PO'));
    await tester.pumpAndSettle();
    expect(cardCount(tester), 2);

    // Delete the second (copied) card.
    await tester.tap(deleteButtons().last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('YES'));
    await tester.pumpAndSettle();

    expect(deletedIds, isEmpty);
    expect(cardCount(tester), 1);
  });

  testWidgets('the saved card still submits as a patch after a sibling goes', (
    tester,
  ) async {
    final key = GlobalKey<AddPoSectionState>();
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AddPoSection(
              key: key,
              sizes: const ['S', 'M', 'L'],
              colours: const ['Black', 'White'],
              destinations: const ['Hamburg'],
              initialPurchaseOrders: [savedPo(id: 42, poNumber: 'PO-42')],
              onDeleteSavedPo: (_) async => true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add a new PO'));
    await tester.pumpAndSettle();
    await tester.tap(deleteButtons().last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('YES'));
    await tester.pumpAndSettle();

    final built = key.currentState!.buildPoOrderBooks(
      orderBookId: 7,
      buyerId: 3,
    );

    expect(built, hasLength(1));
    expect(built.single.id, 42);
    expect(built.single.isNew, isFalse);
  });
}
