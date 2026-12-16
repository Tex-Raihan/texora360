import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/pages/dev/commercial/add_pi_page.dart';
import 'package:texora360/pages/dev/commercial/awaiting_pi_submission_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';

// Entering a supplier's PI by hand, on backend2's /supplier-pis endpoints.

Map<String, dynamic> _row(int item, int supplier, {int booking = 0}) => {
  'itemId': item,
  'supplierId': supplier,
  'supplierName': 'Supplier $supplier',
  'bookingId': booking,
  'bookingNo': booking == 0 ? '' : 'BKN-$booking',
  'paymentTerm': booking == 0 ? '' : 'LC 90 days',
  'buyer': 'Buyer',
  'style': 'ST-$item',
  'csNumber': 'G26-$item',
  'usn': 'USN-$item',
  'itemName': 'Zipper $item',
  'unit': 'PCS',
  'currency': 'USD',
  'approvedPrice': 0.5,
  'qty': 100,
};

void main() {
  late List<Map<String, dynamic>> posts;
  late FetchApi api;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    posts = [];
    api = FetchApi(
      client: MockClient((req) async {
        Object body = {};
        if (req.url.path.endsWith('/supplier-pis/awaiting')) {
          body = [_row(1, 7, booking: 4512), _row(2, 7), _row(3, 8)];
        } else if (req.method == 'POST') {
          posts.add(jsonDecode(req.body) as Map<String, dynamic>);
        }
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });

  Future<void> open(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1920, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppStateProvider()),
          ChangeNotifierProvider(create: (_) => NotificationsProvider()),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => page),
              GoRoute(
                path: '/dev/pi-management',
                builder: (_, _) => const Scaffold(body: Text('the PI list')),
              ),
              GoRoute(
                path: '/dev/pi-management/add',
                builder: (_, state) => Scaffold(
                  body: Text('add ${state.uri.queryParameters['lines']}'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the ticked rows of one supplier go to Add PI', (tester) async {
    await open(tester, AwaitingPiSubmissionPage(api: api));
    expect(find.text('BKN-4512'), findsOneWidget);
    expect(find.text('No booking'), findsNWidgets(2));
    // The first checkbox is the header's.
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.tap(find.byType(Checkbox).at(3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add PI (2)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A PI is from one supplier'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).at(3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add PI (1)'));
    await tester.pumpAndSettle();
    expect(find.text('add 7-2-0'), findsOneWidget);
  });

  testWidgets('a PI without a booking is submitted with its own price', (
    tester,
  ) async {
    await open(tester, AddPiPage(api: api, lines: const ['7-2-0']));
    expect(find.text('Items (1)'), findsOneWidget);
    expect(find.text('No booking'), findsOneWidget);

    Future<void> submit() async {
      await tester.tap(find.text('Submit PI'));
      await tester.pumpAndSettle();
    }

    await submit();
    expect(find.text('Enter the PI number'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Enter PI number'),
      'E-1',
    );

    Future<void> choose(String placeholder, String option) async {
      await tester.tap(find.text(placeholder));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('Select source', 'Email');
    await choose('Select payment term', 'LC 90 days');
    await tester.tap(find.byIcon(Icons.calendar_today_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // 120 of the 100 awaited, at 0.6 against the approved 0.5.
    await tester.enterText(find.byKey(const ValueKey('qty-7-2-0')), '120');
    await tester.enterText(find.byKey(const ValueKey('value-7-2-0')), '72');
    await tester.pumpAndSettle();
    expect(find.text('+20'), findsOneWidget);
    expect(find.text('+12'), findsOneWidget);

    await submit();
    expect(find.textContaining('Over the approved price'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Submit'));
    await tester.pumpAndSettle();
    expect(find.text('the PI list'), findsOneWidget);
    final pi = posts.single;
    expect(pi['supplierId'], 7);
    expect(pi['piNumber'], 'E-1');
    expect(pi['receivedVia'], 'email');
    expect(pi['lines'], [
      {'itemId': 2, 'bookingId': 0, 'piItemName': '', 'qty': 120, 'value': 72},
    ]);
  });

  testWidgets("only the supplier's own items can be added", (tester) async {
    await open(tester, AddPiPage(api: api, lines: const ['7-1-4512']));
    expect(find.text('LC 90 days'), findsOneWidget);
    await tester.tap(find.text('Add item'));
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Items (2)'), findsOneWidget);
  });
}
