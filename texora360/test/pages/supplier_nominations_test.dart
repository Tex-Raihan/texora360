import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/data/nomination_options.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/pages/dev/supplier_list/add_supplier_page.dart';
import 'package:texora360/pages/dev/supplier_list/supplier_details_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';

// #1853d: a supplier's nominations are the buyers' Nominated items rows
// naming it, picked from the buyer list, each single or multiple nominated;
// the ones the supplier declared itself stay until linked to a buyer.

const _nominations = {
  'nominations': [
    {
      'nominationId': 11,
      'buyerId': 2,
      'buyerCode': 'BY-0002',
      'buyerName': 'Nordic Wear',
      'itemCategory': 'Zipper',
      'brand': 'Nordic Kids',
      'validityDate': '2099-12-31',
      'verificationStatus': 'verified',
      'nominationType': 'single',
      'supplierCount': 1,
    },
    {
      'nominationId': 12,
      'buyerId': 2,
      'buyerCode': 'BY-0002',
      'buyerName': 'Nordic Wear',
      'itemCategory': 'Button',
      'brand': '',
      'verificationStatus': 'verified',
      'nominationType': 'multiple',
      'supplierCount': 3,
    },
    {
      'nominationId': 13,
      'buyerId': 2,
      'buyerCode': 'BY-0002',
      'buyerName': 'Nordic Wear',
      'itemCategory': 'ALL',
      'brand': '',
      'validityDate': '2020-01-31',
      'verificationStatus': 'verified',
      'expired': true,
    },
  ],
  'declared': [
    {
      'id': 5,
      'productCategory': 'Woven',
      'buyerName': 'nordic wear',
      'brand': 'Nordic Men',
    },
    {'id': 6, 'productCategory': 'Knit', 'buyerName': 'Somebody Else'},
  ],
};

Future<void> _pump(WidgetTester tester, Widget Function(FetchApi) page) async {
  tester.view.physicalSize = const Size(2400, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final onError = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    onError?.call(details);
  };
  addTearDown(() => FlutterError.onError = onError);
  SharedPreferences.setMockInitialValues({'auth_role': 'Source'});

  final api = FetchApi(
    client: MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v0.1', '');
      return switch (path) {
        '/suppliers/7' => http.Response(
          jsonEncode({
            'id': 7,
            'version': 1,
            'supplierName': 'Zip Co',
            'supplierType': 'internal',
            'status': supplierActiveStatus,
          }),
          200,
        ),
        '/suppliers/7/buyer-nominations' => http.Response(
          jsonEncode(_nominations),
          200,
        ),
        '/buyers/summary' => http.Response(
          jsonEncode([
            {
              'id': 2,
              'buyerName': 'Nordic Wear',
              'brands': ['Nordic Kids', 'Nordic Men'],
            },
            {'id': 3, 'buyerName': 'Acme'},
          ]),
          200,
        ),
        _ => http.Response(jsonEncode({}), 200),
      };
    }),
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        ChangeNotifierProvider(create: (_) => NotificationsProvider()),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          initialLocation: '/page',
          routes: [GoRoute(path: '/page', builder: (_, _) => page(api))],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  test('rows of one buyer, scope and brand share a key', () {
    expect(
      nominationShareKey(' Zipper ', ''),
      nominationShareKey('zipper', ''),
    );
    expect(
      nominationShareKey('All Fabric', ''),
      nominationShareKey('all fabrics', ''),
    );
    expect(
      nominationShareKey('Zipper', 'Kids'),
      isNot(nominationShareKey('Zipper', '')),
    );
    expect(
      nominationShareKey('Fabric', ''),
      isNot(nominationShareKey('Woven Fabric', '')),
    );
    final today = DateTime(2026, 12, 13);
    expect(nominationLive(null, today), isTrue);
    expect(nominationLive(DateTime(2026, 12, 13), today), isTrue);
    expect(nominationLive(DateTime(2026, 12, 12), today), isFalse);
    final options = nominationScopeOptions(['Zipper', 'zipper', 'Button']);
    expect(options.first, 'ALL');
    expect(options.where((o) => o.toLowerCase() == 'zipper'), hasLength(1));
  });

  testWidgets('the details page lists the buyers that nominate the supplier', (
    tester,
  ) async {
    await _pump(tester, (api) => SupplierDetailsPage(supplierId: 7, api: api));
    expect(find.text('Buyer Nominations'), findsOneWidget);
    expect(find.text('BY-0002 · Nordic Wear'), findsNWidgets(3));
    expect(find.text('Single'), findsOneWidget);
    expect(find.text('Multiple (3)'), findsOneWidget);
    expect(find.text('Expired'), findsOneWidget);
    expect(find.text('Verified'), findsNWidgets(2));
    expect(find.text('All brands'), findsNWidgets(2));
    expect(
      find.text('Declared by Supplier (not linked to a buyer)'),
      findsOneWidget,
    );
    expect(find.text('Somebody Else'), findsOneWidget);
  });

  testWidgets('the edit page picks buyers from the buyer list', (tester) async {
    await _pump(tester, (api) => AddSupplierPage(supplierId: 7, api: api));
    // Three of Nordic's rows, and the declared row naming it.
    expect(find.text('Nordic Wear'), findsNWidgets(4));
    expect(find.text('Nordic Kids'), findsOneWidget);
    expect(find.text('Nordic Men'), findsOneWidget, reason: 'its brand too');
    expect(find.text('Declared: Woven'), findsOneWidget);
    // The declared row naming no buyer on the list keeps its text as hint.
    expect(find.text('Declared: Somebody Else'), findsOneWidget);
    expect(find.text('Single'), findsOneWidget);
    expect(find.text('Multiple (3)'), findsOneWidget);
    expect(find.textContaining("buyers' Nominated items"), findsOneWidget);
  });
}
