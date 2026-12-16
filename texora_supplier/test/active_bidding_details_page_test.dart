import 'dart:async';
import 'package:texora360/services/sse_client.dart';
import 'package:texora_supplier/portal/supplier_bid_updates.dart';
import 'package:texora_supplier/portal/widgets/supplier_biddings_table.dart';
import 'package:texora_supplier/portal/widgets/bid_clock_widget.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora_supplier/portal/pages/bidding/active_bidding_details_page.dart';
import 'package:texora_supplier/supplier_paths.dart';

// A bid invitation email links an internal supplier to the bid on Active
// Bidding (?id=BE-...). One with no offer on it yet isn't an Active Bid: the
// page sends it on to the bid's Waiting for Bidding details.

FetchApi _api({
  required List<Map<String, Object?>> active,
  required List<Map<String, Object?>> waiting,
  Map<String, Object?>? detail,
  Future<Map<String, Object?>> Function()? readDetail,
}) => FetchApi(
  client: MockClient((req) async {
    switch (req.url.path) {
      case '/api/v0.1/supplier-portal/bids/active':
        return http.Response(jsonEncode({'items': active}), 200);
      case '/api/v0.1/supplier-portal/bids/waiting':
        return http.Response(jsonEncode({'items': waiting}), 200);
      case '/api/v0.1/supplier-portal/bids/7':
        return http.Response(
          jsonEncode(
            readDetail != null ? await readDetail() : detail ?? const {},
          ),
          200,
        );
    }
    return http.Response('{}', 404);
  }),
);

Future<void> _pump(
  WidgetTester tester,
  FetchApi api,
  String code, {
  SupplierBidUpdates? updates,
}) async {
  tester.view.physicalSize = const Size(2560, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '${SupplierPaths.activeBiddingDetails}?id=$code',
    routes: [
      GoRoute(
        path: SupplierPaths.activeBiddingDetails,
        builder: (_, state) => ActiveBiddingDetailsPage(
          bidId: state.uri.queryParameters['id'],
          api: api,
          updates: updates,
        ),
      ),
      GoRoute(
        path: SupplierPaths.bidDetails,
        builder: (_, state) =>
            Text('Waiting details ${state.uri.queryParameters['id']}'),
      ),
    ],
  );
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => AppStateProvider(),
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

class _LiveFeed extends SseClient {
  final events = StreamController<SseEvent>();
  void Function()? opened;
  Uri? uri;
  @override
  Stream<SseEvent> connect(Uri value, {void Function()? onOpen}) {
    uri = value;
    opened = onOpen;
    return events.stream;
  }

  void push(Map<String, Object?> state) => events.add(
    SseEvent(
      event: 'notification',
      data: jsonEncode({'kind': 'supplier_bid.state', ...state}),
    ),
  );
  @override
  void close() {
    events.close();
    super.close();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'auth_role': 'Supplier'});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('a bid still waiting for the supplier opens on Waiting for '
      'Bidding', (tester) async {
    final api = _api(
      active: const [],
      waiting: const [
        {'id': 41, 'bidId': 'BE-0041'},
        {'id': 7, 'bidId': 'BE-0007'},
      ],
    );
    await _pump(tester, api, 'BE-0007');
    expect(find.text('Waiting details 7'), findsOneWidget);
  });

  testWidgets('a bid on neither list says it was not found', (tester) async {
    final api = _api(active: const [], waiting: const []);
    await _pump(tester, api, 'BE-0007');
    expect(find.textContaining('BE-0007'), findsWidgets);
    expect(find.textContaining('Waiting details'), findsNothing);
  });

  testWidgets('item information uses values supplied in the line spec', (
    tester,
  ) async {
    final api = _api(
      active: const [
        {
          'id': 7,
          'bidId': 'BE-0007',
          'buyer': 'TY',
          'category': 'Fabric',
          'itemName': 'Cotton',
          'quantity': 25,
          'unit': 'MTR',
          'deadline': '2026-11-30T12:00:00+06:00',
        },
      ],
      waiting: const [],
      detail: const {
        'id': 7,
        'bidId': 'BE-0007',
        'quantity': 45.5,
        'deadline': '2026-11-30T12:00:00+06:00',
        // The bid's own delivery date, not a line spec's.
        'deliveryDate': '2026-12-15',
        'lines': [
          {
            'buyer': 'TY',
            'category': 'Fabric',
            'itemName': 'Cotton',
            'description': 'Main fabric',
            'quantity': 25,
            'unit': 'MTR',
            'spec': [
              {'key': 'fiberComposition', 'value': 'Polyester'},
              {'key': 'countWarp', 'value': '40S'},
              {'key': 'countWeft', 'value': '50S'},
              {'key': 'epi', 'value': '120'},
              {'key': 'ppi', 'value': '80'},
              {'key': 'gsmBeforeWash', 'value': '170'},
              {'key': 'gsmAfterWash', 'value': '180'},
              {'key': 'shrinkageLength', 'value': '3%'},
              {'key': 'shrinkageWidth', 'value': '5%'},
              {'key': 'testRequirement', 'value': 'Wash; Shrinkage'},
              {'key': 'paymentTerms', 'value': 'Net 30'},
            ],
          },
          {
            'buyer': 'TY',
            'category': 'Fabric',
            'itemName': 'Cotton',
            'quantity': 20.5,
            'unit': 'MTR',
            'spec': [
              {'key': 'texFinish', 'value': 'Mechanical'},
            ],
          },
        ],
      },
    );

    await _pump(tester, api, 'BE-0007');

    expect(find.text('Main fabric'), findsOneWidget);
    expect(find.text('45.50 MTR'), findsOneWidget);
    expect(find.text('Polyester'), findsOneWidget);
    expect(find.text('EPI: 120 | PPI: 80'), findsOneWidget);
    expect(find.text('BW: 170 | AW: 180'), findsOneWidget);
    expect(find.text('Length: 3% | Width: 5%'), findsOneWidget);
    expect(find.text('WARP: 40S | WEFT: 50S'), findsOneWidget);
    expect(find.text('Mechanical'), findsOneWidget);
    expect(find.text('Wash'), findsOneWidget);
    // The Shrinkage row's own label, and one of the test requirements.
    expect(find.text('Shrinkage'), findsNWidgets(2));
    // Shown with the item and again in the bid's summary.
    expect(find.text('Net 30'), findsNWidgets(2));
    expect(find.text('15 Dec, 2026'), findsOneWidget);
  });
  testWidgets('open bid pauses and resumes without manual refresh', (
    tester,
  ) async {
    final detail = <String, Object?>{
      'id': 7,
      'bidId': 'BE-0007',
      'deadline': DateTime.now().add(const Duration(days: 2)).toIso8601String(),
      'paused': false,
      'remainingSeconds': 3600,
      'actions': {'canRevise': true, 'canWithdraw': true},
    };
    final api = _api(active: [detail], waiting: [], detail: detail);
    await _pump(tester, api, 'BE-0007');
    SupplierBiddingsTable table() =>
        tester.widget(find.byType(SupplierBiddingsTable));
    expect(table().onRevise, isNotNull);
    detail['paused'] = true;
    detail['actions'] = {'canRevise': false, 'canWithdraw': false};
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Bidding paused by buyer'), findsOneWidget);
    expect(table().onRevise, isNull);
    expect(table().onWithdraw, isNull);
    expect(
      tester.widget<BidClockWidget>(find.byType(BidClockWidget)).paused,
      isTrue,
    );
    final frozen = tester
        .widget<Semantics>(
          find
              .descendant(
                of: find.byType(BidClockWidget),
                matching: find.byType(Semantics),
              )
              .first,
        )
        .properties
        .label;
    await tester.pump(const Duration(seconds: 6));
    expect(
      tester
          .widget<Semantics>(
            find
                .descendant(
                  of: find.byType(BidClockWidget),
                  matching: find.byType(Semantics),
                )
                .first,
          )
          .properties
          .label,
      frozen,
    );
    detail['paused'] = false;
    detail['actions'] = {'canRevise': true, 'canWithdraw': true};
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Bidding paused by buyer'), findsNothing);
    expect(table().onRevise, isNotNull);
    expect(table().onWithdraw, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'live feed updates visible pause and ignores older in-flight reads',
    (tester) async {
      final deadline = DateTime.now().add(const Duration(days: 2));
      final detail = <String, Object?>{
        'id': 7,
        'bidId': 'BE-0007',
        'status': '6220_bid_live',
        'deadline': deadline.toIso8601String(),
        'paused': false,
        'myOffer': {'price': 1.2},
        'actions': {'canRevise': true, 'canWithdraw': true},
      };
      final stale = Completer<Map<String, Object?>>();
      var reads = 0;
      final feed = _LiveFeed();
      final api = _api(
        active: [detail],
        waiting: [],
        readDetail: () async {
          reads++;
          if (reads == 2) return stale.future;
          return Map.of(detail);
        },
      );
      await _pump(
        tester,
        api,
        'BE-0007',
        updates: SupplierBidUpdates(client: feed),
      );
      expect(feed.uri?.path, '/api/v0.1/supplier-portal/notifications/events');
      feed.opened!();
      await tester.pump();
      expect(reads, 2);
      feed.push({
        'id': 7,
        'paused': true,
        'status': '6220_bid_live',
        'remainingSeconds': 12345,
      });
      await tester.pumpAndSettle();
      expect(find.text('Bidding paused by buyer'), findsOneWidget);
      expect(
        tester
            .widget<SupplierBiddingsTable>(find.byType(SupplierBiddingsTable))
            .onRevise,
        isNull,
      );
      stale.complete(Map.of(detail));
      await tester.pumpAndSettle();
      expect(find.text('Bidding paused by buyer'), findsOneWidget);
      detail['paused'] = true;
      detail['remainingSeconds'] = 12345;
      detail['actions'] = {'canRevise': false, 'canWithdraw': false};
      feed.opened!(); // Reconnecting fetches events missed during a drop.
      await tester.pumpAndSettle();
      expect(reads, 3);
      detail['paused'] = false;
      detail['actions'] = {'canRevise': true, 'canWithdraw': true};
      feed.push({
        'id': 7,
        'paused': false,
        'status': '6220_bid_live',
        'deadline': deadline.toIso8601String(),
      });
      await tester.pumpAndSettle();
      expect(find.text('Bidding paused by buyer'), findsNothing);
      expect(
        tester
            .widget<SupplierBiddingsTable>(find.byType(SupplierBiddingsTable))
            .onRevise,
        isNotNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
