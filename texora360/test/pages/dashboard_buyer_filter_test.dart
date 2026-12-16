import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/pages/dev/dashboard/dashboard_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';

// #1855: the Merchandising Dashboard's Buyer filter lists the buyers and
// asks the dashboard for the one picked, by id; Clear Filters goes back to
// all buyers.

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('picking a buyer reloads the dashboard for its id', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final onError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      onError?.call(details);
    };
    addTearDown(() => FlutterError.onError = onError);
    SharedPreferences.setMockInitialValues({'auth_role': 'Merchandiser'});

    final asked = <Uri>[];
    final api = FetchApi(
      client: MockClient((req) async {
        final path = req.url.path.replaceFirst('/api/v0.1', '');
        if (path.startsWith('/merchant/dashboard')) asked.add(req.url);
        return switch (path) {
          '/buyers/summary' => http.Response(
            jsonEncode([
              {'id': 3, 'buyerName': 'Zeta'},
              {'id': 2, 'buyerName': 'Nordic Wear'},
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
            initialLocation: '/dash',
            routes: [
              GoRoute(
                path: '/dash',
                builder: (_, _) => DashboardPage(api: api),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Iterable<String?> buyerIds() =>
        asked.map((u) => u.queryParameters['buyerId']);
    expect(asked, isNotEmpty);
    expect(buyerIds(), everyElement(isNull), reason: 'all buyers at first');

    final filter = find.byKey(const ValueKey('dashboard-buyer-filter'));
    await tester.tap(filter);
    await tester.pumpAndSettle();
    // By name, sorted; "All buyers" first.
    expect(find.text('All buyers'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Nordic Wear')).dy,
      lessThan(tester.getTopLeft(find.text('Zeta')).dy),
    );
    asked.clear();
    await tester.tap(find.text('Nordic Wear'));
    await tester.pumpAndSettle();

    // The dashboard and its stats are read again for buyer 2.
    expect(
      asked.map((u) => u.path).toSet(),
      containsAll([
        endsWith('/merchant/dashboard'),
        endsWith('/merchant/dashboard/stats'),
      ]),
    );
    expect(buyerIds(), everyElement('2'));
    expect(
      find.descendant(of: filter, matching: find.text('Nordic Wear')),
      findsOneWidget,
    );

    // Clear Filters: all buyers again.
    asked.clear();
    await tester.tap(find.text('Clear filters').first);
    await tester.pumpAndSettle();
    expect(asked, isNotEmpty);
    expect(buyerIds(), everyElement(isNull));
  });
}
