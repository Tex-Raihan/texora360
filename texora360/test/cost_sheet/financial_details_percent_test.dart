import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/pages/dev/cost_sheet/cost_details_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/auth_storage.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/permission_service.dart';

/// Cost Details > Financial Details, "Commercial + Finance" and "Buying
/// Commission": the merchant types each as a percentage of FOB in the
/// right-hand box, the per-piece amount it works out to shows on the left,
/// and the row's save icon writes the percentage to the sheet.
///
/// FOB is $5 throughout, so 3% is $0.15 — the worked example these were
/// written against.

/// What the page's PATCHes carried, newest last.
late List<Map<String, dynamic>> _patches;

/// The sheet's stored financials, which a PATCH merges into — so a reload
/// sees what was saved, the way the backend behaves.
late Map<String, dynamic> _financials;

Map<String, dynamic> _orderCostSheet() => {
  'orderBook': {
    'id': 7,
    'buyerName': 'H&M',
    'styleNum': 'G26-585',
    'planedLine': 3,
    // $5 FOB: the denominator every percentage on this page divides by.
    'fob': 5.0,
    'department': 'Men',
  },
  'purchaseOrders': [
    {
      'id': 1,
      'orderBookId': 7,
      'matrix': [
        {'colour': 'Red', 'size': 'M', 'qty': 100, 'orderQty': 1000},
      ],
    },
  ],
  'costSheet': {
    'id': 3,
    'version': 1,
    'status': '100_cs_draft',
    'season': 'SS26',
    'qty': 1000,
    'financials': _financials,
    'itemSets': [],
    'items': [],
  },
};

FetchApi _fakeApi() => FetchApi(
  client: MockClient((req) async {
    final path = req.url.path;
    if (req.method == 'PATCH' && path.contains('/cost-sheets/3')) {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      _patches.add(body);
      // Merge, like the backend's applyTo: keys the patch omits survive.
      _financials.addAll(body);
      return http.Response(jsonEncode({'id': 3, 'version': 2}), 200);
    }
    if (path.endsWith('/cost-sheets/order-book/7')) {
      return http.Response(jsonEncode(_orderCostSheet()), 200);
    }
    // Everything else the page fetches on load (buyer, efficiencies,
    // trim master, activities…) is beside the point here.
    return http.Response('[]', 200);
  }),
);

/// A merchandiser's keys — what gates the two boxes being editable at all
/// (see _CostDetailsPageState._canEdit).
Future<PermissionService> _merchantPermissions() async {
  await AuthStorage.savePermissions(const ['cs_patch_less', 'cs_view_all']);
  final permissions = PermissionService();
  await permissions.load();
  return permissions;
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final permissions = await _merchantPermissions();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        ChangeNotifierProvider(create: (_) => NotificationsProvider()),
        ChangeNotifierProvider<PermissionService>.value(value: permissions),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          initialLocation: '/c',
          routes: [
            GoRoute(
              path: '/c',
              builder: (_, _) =>
                  CostDetailsPage(orderBookId: 7, fetchApi: _fakeApi()),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The Financial Details row labelled [label] — its innermost enclosing
/// Row, which is the one _rowShell builds with the label on one side and
/// the value on the other.
Finder _row(String label) =>
    find.ancestor(of: find.text(label).first, matching: find.byType(Row)).first;

/// The percentage box on [label]'s row — the only TextField in it.
Finder _boxIn(String label) =>
    find.descendant(of: _row(label), matching: find.byType(TextField));

/// The save icon on [label]'s row.
Finder _saveIn(String label) => find.descendant(
  of: _row(label),
  matching: find.byIcon(Icons.save_outlined),
);

/// [text] as it appears on [label]'s row, so an identical figure on some
/// other row can't satisfy the expectation by accident.
Finder _textIn(String label, String text) =>
    find.descendant(of: _row(label), matching: find.text(text));

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    GoogleFonts.config.allowRuntimeFetching = false;
    _patches = [];
    _financials = <String, dynamic>{};
  });

  testWidgets('both rows start blank — nothing comes from the buyer', (
    tester,
  ) async {
    await _pump(tester);
    expect(tester.takeException(), isNull);
    // Nothing is read off the buyer any more: both boxes open empty and
    // neither row shows an amount — not even $0.00.
    for (final row in ['Commercial + Finance', 'Buying Commission']) {
      expect(
        tester.widget<TextField>(_boxIn(row)).controller?.text,
        '',
        reason: row,
      );
      expect(_textIn(row, r'$0.00'), findsNothing, reason: row);
      // "-" twice: the amount cell, and the empty box's hint.
      expect(_textIn(row, '-'), findsNWidgets(2), reason: row);
    }
  });

  // Both rows are the same mechanism — the same widget, the same
  // percent × FOB / 100 — differing only in which pair of keys they save
  // under. So each case runs over both, and a change that quietly breaks
  // one of them cannot hide behind the other.
  for (final (row, percentKey, amountKey) in [
    ('Commercial + Finance', 'commercialPercent', 'commercial'),
    ('Buying Commission', 'buyingCommissionPercent', 'buying'),
  ]) {
    testWidgets('$row: 3% of a \$5 FOB reads \$0.15 as it is typed', (
      tester,
    ) async {
      await _pump(tester);

      await tester.enterText(_boxIn(row), '3');
      await tester.pump();

      // The amount appears before anything is saved.
      expect(_textIn(row, r'$0.15'), findsOneWidget);
      expect(_patches, isEmpty, reason: 'typing alone must not save');
    });

    testWidgets('$row: the save icon writes the percentage to the sheet', (
      tester,
    ) async {
      await _pump(tester);

      await tester.enterText(_boxIn(row), '3');
      await tester.pump();
      await tester.tap(_saveIn(row));
      await tester.pumpAndSettle();

      expect(_patches, hasLength(1));
      expect(_patches.single[percentKey], 3.0);
      // The per-piece amount rides along for everything already reading
      // financials.commercial / financials.buying: 3% of $5.
      expect(_patches.single[amountKey], closeTo(0.15, 1e-9));
      // And it is still on screen afterwards.
      expect(_textIn(row, r'$0.15'), findsOneWidget);
    });

    testWidgets('$row: a saved percentage survives a reload', (tester) async {
      _financials = {percentKey: 3.0, amountKey: 0.15};
      await _pump(tester);

      expect(_textIn(row, r'$0.15'), findsOneWidget);
      // "3", not "3.00": retyping a one-digit figure should not mean
      // clearing four characters first.
      expect(tester.widget<TextField>(_boxIn(row)).controller?.text, '3');
    });

    testWidgets('$row: a fractional percentage keeps its decimals', (
      tester,
    ) async {
      _financials = {percentKey: 3.25, amountKey: 0.1625};
      await _pump(tester);

      expect(tester.widget<TextField>(_boxIn(row)).controller?.text, '3.25');
      // 3.25% of $5, rounded for display.
      expect(_textIn(row, r'$0.16'), findsOneWidget);
    });

    testWidgets('$row: focusing the box selects what is in it', (tester) async {
      _financials = {percentKey: 3.0, amountKey: 0.15};
      await _pump(tester);

      await tester.tap(_boxIn(row));
      await tester.pump();

      // The whole value is selected, so the next keystroke replaces it
      // rather than appending to it.
      final selection = tester
          .widget<TextField>(_boxIn(row))
          .controller!
          .selection;
      expect(selection.start, 0);
      expect(selection.end, 1);
    });

    testWidgets('$row: the box refuses input that is not a percentage', (
      tester,
    ) async {
      await _pump(tester);

      for (final junk in ['3..5', '3.255', 'abc']) {
        await tester.enterText(_boxIn(row), junk);
        await tester.pump();
        expect(
          tester.widget<TextField>(_boxIn(row)).controller?.text,
          isNot(junk),
          reason: junk,
        );
      }
    });
  }

  testWidgets('the two rows are independent', (tester) async {
    await _pump(tester);

    await tester.enterText(_boxIn('Commercial + Finance'), '10');
    await tester.pump();

    // 10% of $5, and Buying Commission untouched beside it.
    expect(_textIn('Commercial + Finance', r'$0.50'), findsOneWidget);
    expect(
      tester.widget<TextField>(_boxIn('Buying Commission')).controller?.text,
      '',
    );
    expect(_textIn('Buying Commission', r'$0.15'), findsNothing);
  });
}
