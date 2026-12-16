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
import 'package:texora360/pages/dev/commercial/pi_approvals_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';

// Audit and the CEO approve or return suppliers' PIs, and a merchandiser
// corrects a returned one, on backend2's /supplier-pis endpoints.

void main() {
  late Map<String, dynamic> pi;
  late List<Map<String, dynamic>> queue;
  late List<(String, Map<String, dynamic>)> sent;
  late int code;
  late FetchApi api;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    pi = {
      'id': 4,
      'supplierId': 7,
      'supplierName': 'Prime Trims',
      'piNumber': 'E-1',
      'status': 'Pending Audit',
      'currency': 'USD',
      'totalValue': 77,
      'revision': 3,
      'approvePath': 'audit/approve',
      'returnPath': 'audit/return',
      'enteredBy': 'Rina',
      'receivedVia': 'email',
      'receivedDate': '2026-12-16',
      'piDate': '2026-12-10',
      'paymentTerm': 'LC 90 days',
      'submittedAt': '2026-12-16T10:00:00Z',
      'charges': [
        {'name': 'Freight', 'amount': 5},
      ],
      'documents': [
        {'name': 'pi.pdf', 'url': 'https://files.example/pi.pdf'},
      ],
      'steps': [
        {'action': 'submit', 'byName': 'Rina', 'at': '2026-12-16T10:00:00Z'},
      ],
      // 120 at 0.6, against an approved 0.5.
      'lines': [
        {
          'itemId': 2,
          'bookingId': 0,
          'bookingNo': '',
          'itemName': 'Zipper',
          'buyer': 'Acme',
          'qty': 120,
          'value': 72,
          'unitPrice': 0.6,
          'approvedPrice': 0.5,
          'overRequiredQty': 20,
        },
      ],
    };
    queue = [pi];
    sent = [];
    code = 200;
    api = FetchApi(
      client: MockClient((req) async {
        Object body = {};
        var status = 200;
        final path = req.url.path.split('/supplier-pis').last;
        if (req.method != 'GET') {
          sent.add((
            '${req.method} $path',
            jsonDecode(req.body) as Map<String, dynamic>,
          ));
          status = code;
          queue = [];
          if (code != 200) {
            body = {
              'error': {'code': 'pi_changed', 'message': 'this PI was changed'},
            };
          }
        } else if (path == '/approvals') {
          body = queue;
        } else if (path == '/4') {
          body = pi;
        } else if (path == '/awaiting') {
          expect(req.url.queryParameters['pi'], '4');
          body = [
            {
              'itemId': 2,
              'supplierId': 7,
              'supplierName': 'Prime Trims',
              'bookingId': 0,
              'itemName': 'Zipper',
              'currency': 'USD',
              'approvedPrice': 0.5,
              'qty': 100,
            },
          ];
        }
        return http.Response(
          jsonEncode(body),
          status,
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
                  body: Text('correct ${state.uri.queryParameters['pi']}'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Audit approves what it saw, warned of what is over', (
    tester,
  ) async {
    await open(tester, PiApprovalsPage(api: api));
    expect(find.textContaining('Over the approved price: Zipper'), findsOne);
    expect(find.textContaining('Over the required qty'), findsOne);
    expect(find.textContaining('No PI file'), findsNothing);
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(find.textContaining('goes to the CEO'), findsOne);
    await tester.tap(find.text('Approve').last);
    await tester.pumpAndSettle();
    expect(sent.single.$1, 'POST /4/audit/approve');
    expect(sent.single.$2, {'revision': 3, 'comment': ''});
    expect(find.text('PI E-1 sent to the CEO'), findsOne);
    expect(find.text('No PIs waiting for your approval'), findsOne);
  });

  testWidgets('a return needs a reason; the details can return it too', (
    tester,
  ) async {
    await open(tester, PiApprovalsPage(api: api));
    await tester.tap(find.text('View details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Submitted · Rina'), findsOne);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Return'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Return').last);
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    await tester.enterText(find.byType(TextField).last, 'Price is over');
    await tester.pump();
    await tester.tap(find.text('Return').last);
    await tester.pumpAndSettle();
    expect(sent.single.$1, 'POST /4/audit/return');
    expect(sent.single.$2['comment'], 'Price is over');
    expect(find.text('PI E-1 returned'), findsOne);
  });

  testWidgets('a PI changed meanwhile is loaded again', (tester) async {
    code = 409;
    await open(tester, PiApprovalsPage(api: api));
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve').last);
    await tester.pumpAndSettle();
    expect(find.text('this PI was changed'), findsOne);
    expect(find.text('No PIs waiting for your approval'), findsOne);
  });

  testWidgets('a returned PI is corrected from what it was', (tester) async {
    pi.addAll({
      'status': 'Returned',
      'returnReason': 'Price is over',
      'canCorrect': true,
      'approvePath': '',
      'returnPath': '',
    });
    await open(tester, AddPiPage(api: api, piId: 4));
    expect(find.text('Price is over'), findsOne);
    expect(find.text('pi.pdf'), findsOne);
    expect(find.text('E-1'), findsOne);
    await tester.enterText(find.byKey(const ValueKey('value-7-2-0')), '60');
    await tester.tap(find.text('Submit PI').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Submit'));
    await tester.pumpAndSettle();
    expect(sent.single.$1, 'PUT /4');
    final body = sent.single.$2;
    expect(body['piNumber'], 'E-1');
    expect(body['piDate'], '2026-12-10');
    expect(body['receivedVia'], 'email');
    expect(body['charges'], [
      {'name': 'Freight', 'amount': 5},
    ]);
    expect(body['lines'], [
      {'itemId': 2, 'bookingId': 0, 'piItemName': '', 'qty': 120, 'value': 60},
    ]);
    expect(find.text('the PI list'), findsOne);
  });

  testWidgets('a PI that was not returned is not opened for correction', (
    tester,
  ) async {
    await open(tester, AddPiPage(api: api, piId: 4));
    expect(find.textContaining('Only a returned PI'), findsOne);
    await tester.tap(find.text('Submit PI'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
  });
}
