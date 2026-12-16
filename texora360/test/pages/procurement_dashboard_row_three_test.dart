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
import 'package:texora360/pages/dev/dashboard/Prprocurement_dashpoard_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';

// Row three of the Procurement Dashboard: Upcoming Bidding Releases and
// Consolidation Opportunities, and where each of their buttons leads.

/// backend2 for the dashboard's reads: one scheduled release (event 7) and
/// two consolidation opportunities, one with an open group (5) and one
/// without; every list read answers an empty page.
FetchApi _api() => FetchApi(
  client: MockClient((req) async {
    final path = req.url.path.replaceFirst('/api/v0.1', '');
    http.Response json(Object body) => http.Response(jsonEncode(body), 200);
    switch (path) {
      case '/procurement/dashboard':
        return json({
          'stats': {},
          'timeline': [],
          'upcomingReleases': [
            {
              'eventId': 7,
              'eventCode': 'BE-0007',
              'releaseAt': '2030-01-05T10:00:00Z',
              'category': 'Stitching Trims',
              'groupCount': 1,
              'usnCount': 2,
              'totalValue': 20,
              'currency': 'USD',
              'status': 'Scheduled',
            },
          ],
          'consolidationOpportunities': [
            {
              'category': 'Stitching Trims',
              'itemName': 'Button',
              'description': 'Button',
              'usnCount': 2,
              'poolCount': 2,
              'groupedCount': 1,
              'totalQty': 150,
              'unit': 'PCS',
              'matchPercent': 100,
              'groupId': 5,
              'groupCode': 'BG-TRM-005',
              'groupCount': 1,
            },
            {
              'category': 'Fabric',
              'itemName': '100% Cotton',
              'description': '100% Cotton',
              'usnCount': 2,
              'poolCount': 2,
              'totalQty': 15,
              'unit': 'MTR',
              'matchPercent': 100,
            },
          ],
          'dateOptions': {'dates': [], 'hasBlanks': false},
        });
      case '/factories':
        return json([]);
    }
    return json({'items': [], 'page': 1, 'pageSize': 10, 'totalCount': 0});
  }),
);

/// Pumps the dashboard; any other route shows "Landed" and its URI.
Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1920, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  const home = '/dev/procurement-dashboard';
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        ChangeNotifierProvider(create: (_) => NotificationsProvider()),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          initialLocation: home,
          routes: [
            GoRoute(
              path: home,
              builder: (_, _) => ProcurementDashboardPage(api: _api()),
            ),
            for (final p in [
              '/dev/schedule-bid-list',
              '/dev/schedule-bid-list/details',
              '/dev/items-groups',
              '/dev/launch-bidding',
            ])
              GoRoute(
                path: p,
                builder: (_, state) => Text('Landed ${state.uri}'),
              ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapAndExpect(
  WidgetTester tester,
  Finder button,
  String landed,
) async {
  await _pump(tester);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
  expect(find.text('Landed $landed'), findsOneWidget);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Consolidation shows the Group Item Summary', (tester) async {
    await _pump(tester);
    for (final header in ['Item Description', 'Total QTY', 'Match %']) {
      expect(find.text(header), findsWidgets);
    }
    expect(find.text('In Pool'), findsNothing);
    expect(find.text('In Group'), findsNothing);
    // Pool USNs only: Button 2 (its 1 in BG-TRM-005 not counted), Cotton 2.
    expect(find.text('2'), findsWidgets);
    expect(find.text('3'), findsNothing);
    expect(find.text('100%'), findsNWidgets(2));
    // On one line, not cut off.
    expect(find.text('View Group'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
  });

  testWidgets('Review opens the scheduled bid details', (tester) async {
    await _tapAndExpect(
      tester,
      find.text('Review'),
      '/dev/schedule-bid-list/details?event=7',
    );
  });

  testWidgets('Releases View All opens the Schedule Bid List', (tester) async {
    await _tapAndExpect(
      tester,
      find.byKey(const ValueKey('releases-view-all')),
      '/dev/schedule-bid-list',
    );
  });

  testWidgets('Consolidation View All opens Item\'s Groups', (tester) async {
    await _tapAndExpect(
      tester,
      find.byKey(const ValueKey('opportunities-view-all')),
      '/dev/items-groups',
    );
  });

  testWidgets('View Group opens the open group', (tester) async {
    await _tapAndExpect(
      tester,
      find.text('View Group'),
      '/dev/launch-bidding?source=item_groups&groups=5',
    );
  });

  testWidgets('View without a group opens Item\'s Groups searched', (
    tester,
  ) async {
    await _tapAndExpect(
      tester,
      find.text('View'),
      '/dev/items-groups?search=100%25+Cotton',
    );
  });
}
