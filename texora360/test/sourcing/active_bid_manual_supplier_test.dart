import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/pages/dev/bidding/active_bid/bidding_details_loader.dart';
import 'package:texora360/pages/dev/bidding/live_biding/active_bid_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

// Active Bids: a supplier keyed in by hand (Offline) says who added it and
// when, can be edited and deleted (not a portal bid), and the (i) by the
// countdown opens the bid's on/off log.

/// A fake backend2 for one live bid (event 7): Montrims keyed in by hand,
/// Test Supplier bidding on the portal.
class _Backend {
  _Backend({this.paused = false});

  final bool paused;
  final requests = <http.Request>[];
  var offers = <Map<String, Object?>>[
    {
      'id': 41,
      'itemId': 100,
      'usn': 'F1-AAAA',
      'supplierId': 1,
      'supplierName': 'Montrims',
      'offerPrice': 1.2,
      'unitPrice': 1.2,
      'createdByName': 'Raihan Mia',
    },
    {
      'id': 42,
      'itemId': 100,
      'usn': 'F1-AAAA',
      'supplierId': 2,
      'supplierName': 'Test Supplier',
      'offerPrice': 1.41,
      'unitPrice': 1.41,
    },
  ];
  var invites = <Map<String, Object?>>[
    {'id': 1, 'supplierId': 1, 'supplierName': 'Montrims', 'source': 'offer'},
    {
      'id': 2,
      'supplierId': 2,
      'supplierName': 'Test Supplier',
      'source': 'system',
    },
  ];

  Map<String, Object?> _supplier(int rank, Map<String, Object?> offer) => {
    'rank': rank,
    'supplierId': offer['supplierId'],
    'supplierName': offer['supplierName'],
    'bidPrice': offer['unitPrice'],
    'totalBidValue': 100,
    'budgetValue': 120,
    'budgetDifference': -20,
    'offerIds': [offer['id']],
    if (offer['supplierId'] == 1) ...{
      'addedByName': 'Raihan Mia',
      'addedByRole': 'ADMIN',
      'addedAt': '2026-11-15T15:30:00Z',
      'updatedByName': 'Nadia',
      'updatedAt': '2026-11-15T16:00:00Z',
    },
  };

  Map<String, Object?> get details => {
    'event': {
      'id': 7,
      'code': 'BE-0007',
      'status': biddingStatusLive,
      'source': 'uns_pool',
      'items': [
        {'itemId': 100, 'itemName': 'Lawn', 'category': 'fabric'},
      ],
    },
    'summary': {
      'status': biddingStatusLive,
      'currency': 'USD',
      'paused': paused,
      'deadline': '2026-11-16T15:24:00Z',
      'remainingSeconds': 3600,
    },
    'suppliers': [
      for (var i = 0; i < offers.length; i++) _supplier(i + 1, offers[i]),
    ],
    'trend': {
      'labels': ['2026-11-15'],
      'series': [
        {
          'supplierId': 1,
          'supplierName': 'Montrims',
          'values': [1.2],
        },
        {
          'supplierId': 2,
          'supplierName': 'Test Supplier',
          'values': [1.41],
        },
      ],
    },
    'invites': invites,
    'log': [
      {
        'action': 'started',
        'at': '2026-11-15T15:24:00Z',
        'byName': 'Raihan Mia',
        'byRole': 'ADMIN',
      },
      {
        'action': 'paused',
        'at': '2026-11-15T17:00:00Z',
        'byName': 'Nadia',
        'byRole': 'Source',
      },
      {
        'action': 'resumed',
        'at': '2026-11-15T17:30:00Z',
        'byName': 'Raihan Mia',
        'byRole': 'ADMIN',
      },
    ],
  };

  late final api = FetchApi(
    client: MockClient((req) async {
      requests.add(req);
      final path = req.url.path.replaceFirst('/api/v0.1', '');
      http.Response json(Object body) => http.Response(jsonEncode(body), 200);
      switch ((req.method, path)) {
        case ('GET', '/bidding-events/7/details'):
          return json(details);
        case ('GET', '/uns-pool/100/status'):
          return json({
            'itemId': 100,
            'fields': [
              {'key': 'category', 'value': 'Woven Fabric'},
              {'key': 'type', 'value': 'Lawn'},
              {'key': 'compositions', 'value': 'Cotton'},
              {'key': 'countWarp', 'value': '40S'},
              {'key': 'countWeft', 'value': '30S'},
              {'key': 'epi', 'value': '120'},
              {'key': 'ppi', 'value': '80'},
              {'key': 'construction', 'value': 'Top Hanger with Sizer'},
              {'key': 'texFinish', 'value': 'Brushed'},
              {'key': 'gsm', 'value': '180'},
            ],
          });
        case ('GET', '/bidding-events/7/offers'):
          return json({'items': offers});
        // No approved internal supplier deals in the line's category.
        case ('GET', '/suppliers/summary'):
          return json([]);
        case ('DELETE', '/bidding-events/7/offers/41'):
          offers = [
            for (final o in offers)
              if (o['id'] != 41) o,
          ];
          return json({'items': offers});
        case ('DELETE', '/bidding-events/7/invites/1'):
          invites = [
            for (final i in invites)
              if (i['supplierId'] != 1) i,
          ];
          return json({'items': invites});
      }
      return http.Response('{}', 404);
    }),
  );

  bool asked(String method, String path) =>
      requests.any((r) => r.method == method && r.url.path.endsWith(path));
}

Future<void> _pump(
  WidgetTester tester,
  _Backend backend, {
  String role = 'Source',
  String name = 'Raihan Mia',
  List<String> codes = const [],
}) async {
  tester.view.physicalSize = const Size(2200, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The Summary Insights rows overflow in the test font, whose glyphs are
  // wider than real text; that layout is not what these tests are about.
  final onError = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('RenderFlex overflowed')) return;
    onError?.call(details);
  };
  addTearDown(() => FlutterError.onError = onError);
  SharedPreferences.setMockInitialValues({
    'auth_permissions': [PermissionCodes.srcManageBid, ...codes],
    'auth_role': role,
    'auth_name': name,
  });
  final permissions = PermissionService();
  await permissions.load();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        ChangeNotifierProvider(create: (_) => NotificationsProvider()),
        ChangeNotifierProvider<PermissionService>.value(value: permissions),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          initialLocation: '/bid',
          routes: [
            GoRoute(
              path: '/bid',
              // As SingleGroupBidPage, without the live server connection.
              builder: (_, _) => BiddingDetailsLoader(
                eventId: 7,
                api: backend.api,
                liveSync: false,
                builder: (context, view) => ActiveBidPage(
                  details: view.details,
                  fabricInfo: view.fabricInfo,
                  onToggleBid: view.toggleBid,
                  onAddSupplier: view.addSupplier,
                  onEditSupplier: view.editSupplier,
                  onDeleteSupplier: view.deleteSupplier,
                  offerChangesBlocked: view.offerChangesBlocked,
                ),
              ),
            ),
          ],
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

  test('details item label keeps distinct real line names', () {
    final details = BiddingDetails.fromJson({
      'event': {
        'id': 7,
        'items': [
          {'itemId': 100, 'itemName': 'Lawn'},
          {'itemId': 101, 'itemName': 'Piece Dye Rib'},
          {'itemId': 102, 'itemName': 'lawn'},
        ],
      },
      'summary': {'itemName': ''},
    });

    expect(details.itemNameLabel, 'Lawn, Piece Dye Rib');
  });

  testWidgets('staff offer for an invited supplier is offline', (tester) async {
    final backend = _Backend();
    backend.invites[0]['source'] = 'system';
    await _pump(tester, backend);

    expect(find.text('Offline'), findsOneWidget);
    expect(find.byTooltip('Edit Montrims'), findsOneWidget);
    expect(find.byTooltip('Edit Test Supplier'), findsNothing);
  });

  test('portal author takes precedence over the original offer invite', () {
    final details = BiddingDetails.fromJson({
      'suppliers': [
        {'supplierId': 1, 'addedByRole': 'Supplier'},
      ],
      'invites': [
        {'supplierId': 1, 'source': 'offer'},
      ],
    });
    expect(details.isOffline(1), isFalse);
  });

  testWidgets('supplier total includes manually added suppliers', (tester) async {
    await _pump(tester, _Backend());
    expect(find.textContaining('System Invited Supplier: 2'), findsOneWidget);
  });

  testWidgets('fabric information uses the bid item status, not demo data', (
    tester,
  ) async {
    final backend = _Backend();
    await _pump(tester, backend);

    // Both the system invite and the offline Add Supplier invite count.
    expect(find.textContaining('System Invited Supplier: 2'), findsOneWidget);
    // The summary omits itemName, so the details card uses the real line.
    // (The group table below has two Item Name columns of its own.)
    expect(find.text('Item Name'), findsNWidgets(3));
    expect(find.text('Lawn'), findsWidgets);
    // Each status field has its own row, as in the USN's details popup.
    expect(find.text('Woven Fabric'), findsOneWidget);
    expect(find.text('Cotton'), findsOneWidget);
    expect(find.text('40S'), findsOneWidget);
    expect(find.text('30S'), findsOneWidget);
    expect(find.text('Top Hanger with Sizer'), findsOneWidget);
    expect(find.text('Brushed'), findsOneWidget);
    expect(find.text('180'), findsOneWidget);
    expect(find.text('Denim Types | Rigid Denim'), findsNothing);
  });

  testWidgets('a hand-keyed supplier says who added it, edits and deletes', (
    tester,
  ) async {
    final backend = _Backend();
    await _pump(tester, backend);

    // Who keyed Montrims in, and when; the portal bid has no actions.
    expect(find.textContaining('Added by Raihan Mia ·'), findsOneWidget);
    expect(find.byTooltip('Edit Montrims'), findsOneWidget);
    expect(find.byTooltip('Delete Montrims'), findsOneWidget);
    expect(find.byTooltip('Edit Test Supplier'), findsNothing);

    // Edit opens the offer in the Add Supplier popup.
    await tester.tap(find.byTooltip('Edit Montrims'));
    await tester.pumpAndSettle();
    expect(backend.asked('GET', '/bidding-events/7/offers'), isTrue);
    expect(find.text('Edit Supplier Offer'), findsOneWidget);
    // The picker asks for approved internal suppliers in the line's
    // category; the offer's own supplier stays shown even when none is.
    final summary = backend.requests.lastWhere(
      (r) => r.url.path.endsWith('/suppliers/summary'),
    );
    expect(summary.url.queryParameters['type'], 'internal');
    expect(summary.url.queryParameters['status'], supplierActiveStatus);
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('Montrims')),
      findsOneWidget,
    );
    Navigator.of(tester.element(find.text('Edit Supplier Offer'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Edit Supplier Offer'), findsNothing);

    // Delete asks first, then removes the offer and the invite it made.
    await tester.tap(find.byTooltip('Delete Montrims'));
    await tester.pumpAndSettle();
    expect(find.text("Remove Montrims's offer for F1-AAAA?"), findsOneWidget);
    await tester.tap(find.text('YES'));
    await tester.pumpAndSettle();
    expect(backend.asked('DELETE', '/bidding-events/7/offers/41'), isTrue);
    expect(backend.asked('DELETE', '/bidding-events/7/invites/1'), isTrue);
    expect(find.text('Montrims'), findsNothing);
  });

  testWidgets('non-CEO sees all rows but only their own added bid values', (
    tester,
  ) async {
    await _pump(tester, _Backend());

    final table = find.byType(ForecastTableWidget);
    expect(
      find.descendant(of: table, matching: find.text('Montrims')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text('Test Supplier')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text(r'$1.2000')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text(r'$1.4100')),
      findsNothing,
    );
    expect(
      find.descendant(of: table, matching: find.text(r'$00,000.00')),
      findsNWidgets(3),
    );
    // The graph contains only the supplier this user added.
    expect(find.text('Montrims'), findsNWidgets(2));
    expect(find.text('Test Supplier'), findsOneWidget);
  });

  testWidgets('non-CEO gets blurred values for bids entered by another user', (
    tester,
  ) async {
    await _pump(tester, _Backend(), name: 'Nadia');

    final table = find.byType(ForecastTableWidget);
    expect(
      find.descendant(of: table, matching: find.text('Montrims')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text('Test Supplier')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text(r'$1.2000')),
      findsNothing,
    );
    expect(
      find.descendant(of: table, matching: find.text(r'$1.4100')),
      findsNothing,
    );
    expect(
      find.descendant(of: table, matching: find.text(r'$00,000.00')),
      findsNWidgets(6),
    );
    // Nadia added neither supplier, so neither graph series is rendered.
    expect(find.text('Montrims'), findsOneWidget);
    expect(find.text('Test Supplier'), findsOneWidget);
    // The graph remains available with its target line for adding a supplier.
    expect(find.text('No bids yet'), findsNothing);
  });

  // Each value column has its own permission on the role.
  testWidgets('the bid value permissions show every supplier bid', (
    tester,
  ) async {
    await _pump(
      tester,
      _Backend(),
      role: 'CEO',
      name: 'Chief Executive',
      codes: [
        PermissionCodes.srcViewBidPrice,
        PermissionCodes.srcViewBidTotal,
        PermissionCodes.srcViewBidPnl,
      ],
    );

    final table = find.byType(ForecastTableWidget);
    expect(
      find.descendant(of: table, matching: find.text('Montrims')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text('Test Supplier')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text(r'$1.2000')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text(r'$1.4100')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: table, matching: find.text(r'$00,000.00')),
      findsNothing,
    );
    // CEO retains access to every graph series.
    expect(find.text('Montrims'), findsNWidgets(2));
    expect(find.text('Test Supplier'), findsNWidgets(2));
  });

  testWidgets('while the bid is off the actions say why', (tester) async {
    await _pump(tester, _Backend(paused: true));
    expect(find.byTooltip('Turn the bid on to edit offers'), findsNWidgets(2));
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Edit Supplier Offer'), findsNothing);
  });

  testWidgets('Bidding activity shows the bid log and its deadline', (
    tester,
  ) async {
    await _pump(tester, _Backend());
    await tester.tap(find.byTooltip('Bidding activity'));
    await tester.pumpAndSettle();
    expect(find.text('Bidding Activity'), findsOneWidget);
    // One card per step; the first is open, so its title ends in a colon.
    expect(find.text('Bid Start:'), findsOneWidget);
    expect(find.text('Bid Off'), findsOneWidget);
    expect(find.text('Bid On'), findsOneWidget);
    expect(find.text('Bid End (deadline)'), findsOneWidget);
    expect(find.textContaining('Raihan Mia ('), findsOneWidget);
    // A closed card says who did it once opened.
    expect(find.text('Nadia (Source)'), findsNothing);
    await tester.tap(find.text('Bid Off'));
    await tester.pumpAndSettle();
    expect(find.text('Nadia (Source)'), findsOneWidget);
  });
}
