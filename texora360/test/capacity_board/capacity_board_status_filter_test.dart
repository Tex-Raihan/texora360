import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/pages/dev/capacity_board/capacity_board_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/widgets/monthly_status_widget.dart';

// The All / Confirmed / Projection tabs on Buyer Wise Status and Product
// Category wise Status show that status's breakdown (#1439) — they used to
// stay on All whichever tab was picked.

/// [breakdown] with its rows relabelled [label] (one row kept).
Map<String, dynamic> _relabel(Map<String, dynamic> breakdown, String label) {
  final copy = jsonDecode(jsonEncode(breakdown)) as Map<String, dynamic>;
  final rows = (copy['rows'] as List).take(1).toList();
  (rows.first as Map<String, dynamic>)['label'] = label;
  copy['rows'] = rows;
  return copy;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('each card follows its own status tab', (tester) async {
    tester.view.physicalSize = const Size(2200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final onError = FlutterError.onError;
    FlutterError.onError = (details) {
      // The charts above overflow in the test font; not this test's business.
      if (details.exceptionAsString().contains('overflowed')) return;
      onError?.call(details);
    };
    addTearDown(() => FlutterError.onError = onError);

    final board =
        jsonDecode(
              File(
                'test/fixtures/capacity_board_fy2026.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final buyers = board['buyerWise'] as Map<String, dynamic>;
    final categories = board['categoryWise'] as Map<String, dynamic>;
    board
      ..['buyerWiseConfirmed'] = _relabel(buyers, 'Confirmed Buyer')
      ..['buyerWiseProjection'] = _relabel(buyers, 'Projected Buyer')
      ..['categoryWiseConfirmed'] = _relabel(categories, 'Confirmed Category')
      ..['categoryWiseProjection'] = _relabel(categories, 'Projected Category');
    final allBuyer = ((buyers['rows'] as List).first as Map)['label'] as String;

    final api = FetchApi(
      client: MockClient(
        (req) async => req.url.path.endsWith('/capacity-board')
            ? http.Response(jsonEncode(board), 200)
            : http.Response(jsonEncode({'items': []}), 200),
      ),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppStateProvider()),
          ChangeNotifierProvider(create: (_) => NotificationsProvider()),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            initialLocation: '/board',
            routes: [
              GoRoute(
                path: '/board',
                builder: (_, _) => CapacityBoardPage(fetchApi: api),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Finder card(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byType(MonthlyStatusWidget),
    );
    Finder inCard(String title, String text) =>
        find.descendant(of: card(title), matching: find.text(text));
    Future<void> pick(String title, String tab) async {
      await tester.ensureVisible(inCard(title, tab));
      await tester.tap(inCard(title, tab));
      await tester.pumpAndSettle();
    }

    const buyerCard = 'Buyer Wise Status';
    const categoryCard = 'Product Category wise Status';

    // All: the board's own buyer breakdown.
    expect(inCard(buyerCard, allBuyer), findsOneWidget);

    await pick(buyerCard, 'Confirmed');
    expect(inCard(buyerCard, 'Confirmed Buyer'), findsOneWidget);
    expect(inCard(buyerCard, allBuyer), findsNothing);

    await pick(buyerCard, 'Projection');
    expect(inCard(buyerCard, 'Projected Buyer'), findsOneWidget);
    expect(inCard(buyerCard, 'Confirmed Buyer'), findsNothing);

    // The category card has its own tab, still on All.
    expect(inCard(categoryCard, 'Projected Category'), findsNothing);
    await pick(categoryCard, 'Projection');
    expect(inCard(categoryCard, 'Projected Category'), findsOneWidget);
    await pick(categoryCard, 'Confirmed');
    expect(inCard(categoryCard, 'Confirmed Category'), findsOneWidget);

    // Back to All.
    await pick(buyerCard, 'All');
    expect(inCard(buyerCard, allBuyer), findsOneWidget);
  });
}
