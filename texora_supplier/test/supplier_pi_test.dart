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
import 'package:texora_supplier/portal/pages/pi_submission_list/issue_pi_page.dart';
import 'package:texora_supplier/portal/pages/pi_submission_list/pi_status_page.dart';
import 'package:texora_supplier/portal/pages/pi_submission_list/pi_submission_list_page.dart';
import 'package:texora_supplier/supplier_paths.dart';

// The supplier issues PIs for the bookings it confirmed.

Map<String, Object?> _line(int id, String no, {String currency = 'USD'}) => {
  'bookingId': id,
  'bookingNo': no,
  'itemName': 'Zipper',
  'usn': 'T1-$id',
  'bookingQty': 1000,
  'unit': 'PCS',
  'unitPrice': 0.4,
  'currency': currency,
  'paymentTerm': 'LC 60 days',
  'requiredDate': '2027-01-15',
  'qty': 1000,
};

class _Server {
  final free = [
    _line(5, 'BKN-1005'),
    _line(6, 'BKN-1006'),
    _line(7, 'BKN-1007', currency: 'EUR'),
  ];

  /// What the next save is refused with.
  String? refusal;
  final saves = <(String, Map<String, dynamic>)>[];
  Map<String, Object?>? pi;

  late final api = FetchApi(
    client: MockClient((req) async {
      const base = '/api/v0.1/supplier-portal/pi-submissions';
      Object body = {};
      var code = 200;
      if (req.method == 'POST' || req.method == 'PUT') {
        final sent = jsonDecode(req.body) as Map<String, dynamic>;
        saves.add(('${req.method} ${req.url.path}', sent));
        if (refusal != null) {
          code = 422;
          body = {
            'error': {'code': 'invalid_pi', 'message': refusal},
          };
        } else {
          pi = {
            ...sent,
            'id': 9,
            'status': sent['submit'] == true ? 'Submitted' : 'Draft',
            'currency': 'USD',
            'lines': [
              for (final l in sent['lines'] as List)
                {
                  ...free.firstWhere((f) => f['bookingId'] == l['bookingId']),
                  'qty': l['qty'],
                },
            ],
          };
          body = pi!;
        }
      } else if (req.url.path == '$base/bookings') {
        body = free;
      } else if (req.url.path == '$base/9' && pi != null) {
        body = pi!;
      } else if (req.url.path == '$base/list') {
        body = {
          'items': [
            for (final (i, status) in const [
              'Pending PI',
              'Draft',
              'Submitted',
              'Returned',
              'Approved',
            ].indexed)
              {
                'id': 5 + i,
                'bookingId': 'BKN-100${5 + i}',
                'piId': i == 0 ? null : 9,
                'piStatus': status,
              },
          ],
          'page': 1,
          'pageSize': 10,
          'totalCount': 5,
        };
      } else {
        code = 404;
      }
      return http.Response(jsonEncode(body), code);
    }),
  );
}

Future<GoRouter> _open(WidgetTester tester, _Server s, String location) async {
  tester.view.physicalSize = const Size(2560, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  int? id(GoRouterState state, String key) =>
      int.tryParse(state.uri.queryParameters[key] ?? '');
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: SupplierPaths.piSubmission,
        builder: (_, _) => PiSubmissionListPage(api: s.api),
      ),
      GoRoute(
        path: SupplierPaths.createBulkPi,
        builder: (_, _) => IssuePiPage(api: s.api),
      ),
      GoRoute(
        path: SupplierPaths.issuePi,
        builder: (_, state) => IssuePiPage(
          bookingId: id(state, 'booking'),
          piId: id(state, 'pi'),
          api: s.api,
        ),
      ),
      GoRoute(
        path: SupplierPaths.piStatus,
        builder: (_, state) => PiStatusPage(piId: id(state, 'pi'), api: s.api),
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
  return router;
}

Finder _hint(String hint) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == hint,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=http://localhost:8080/api/v0.1',
    );
  });

  testWidgets('a draft is saved, then sent once, for one booking', (
    tester,
  ) async {
    final s = _Server();
    final router = await _open(tester, s, '${SupplierPaths.issuePi}?booking=5');

    // What the booking says is filled in.
    expect(find.text('LC 60 days'), findsOneWidget);
    expect(find.text('15/01/2027'), findsOneWidget);
    expect(find.text('400.0000'), findsWidgets);

    await tester.enterText(_hint('Enter your pi number'), 'PI-7');
    await tester.enterText(find.widgetWithText(TextField, '1000'), '250.5');
    await tester.enterText(_hint('Enter additional charge name'), 'Freight');
    await tester.enterText(_hint('Your price'), '2.5');
    await tester.pump();
    expect(find.text('100.2000'), findsWidgets);

    await tester.tap(find.text('Save as draft').first);
    await tester.pumpAndSettle();
    expect(find.text('Draft saved'), findsOneWidget);
    final (path, body) = s.saves.single;
    expect(path, 'POST /api/v0.1/supplier-portal/pi-submissions');
    expect(body['submit'], false);
    expect(body['piNumber'], 'PI-7');
    expect(body['deliveryDate'], '2027-01-15');
    expect(body['lines'], [
      {'bookingId': 5, 'qty': 250.5},
    ]);
    expect(body['charges'], [
      {'name': 'Freight', 'amount': 2.5},
    ]);

    // A refusal is shown and leaves the form as it was.
    s.refusal = 'PI date is required';
    await tester.tap(find.text('Send PI').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('USD 102.7000'), findsOneWidget);
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('PI date is required'), findsOneWidget);
    expect(find.text('PI-7'), findsOneWidget);

    // The same draft is sent, not a second PI.
    s.refusal = null;
    await tester.tap(find.text('Send PI').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(s.saves.last.$1, 'PUT /api/v0.1/supplier-portal/pi-submissions/9');
    expect(s.saves.last.$2['submit'], true);
    expect(router.state.uri.toString(), '${SupplierPaths.piStatus}?pi=9');
    expect(find.text('Submitted'), findsOneWidget);
    expect(find.text('Send PI'), findsNothing);
    expect(find.text('250.5'), findsWidgets);
  });

  testWidgets('a bulk PI takes the picked bookings of one currency', (
    tester,
  ) async {
    final s = _Server();
    await _open(tester, s, SupplierPaths.createBulkPi);
    Future<void> pick(List<String> nos) async {
      await tester.tap(find.byIcon(Icons.arrow_drop_down).first);
      await tester.pumpAndSettle();
      for (final no in nos) {
        await tester.tap(find.widgetWithText(CheckboxListTile, no));
        await tester.pump();
      }
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
    }

    await pick(['BKN-1005', 'BKN-1007']);
    expect(find.textContaining('the same currency'), findsOneWidget);
    await pick(['BKN-1005', 'BKN-1006']);
    await tester.tap(find.text('Save as draft').first);
    await tester.pumpAndSettle();
    expect(s.saves.single.$2['lines'], [
      {'bookingId': 5, 'qty': 1000.0},
      {'bookingId': 6, 'qty': 1000.0},
    ]);
  });

  testWidgets('a booking that already has a PI gets no form', (tester) async {
    await _open(tester, _Server(), '${SupplierPaths.issuePi}?booking=99');
    expect(find.textContaining('already has a PI'), findsOneWidget);
    expect(find.text('Send PI'), findsNothing);
  });

  testWidgets('the list opens each booking at its stage', (tester) async {
    for (final (button, location) in [
      ('Issue PI', '${SupplierPaths.issuePi}?booking=5'),
      ('Continue PI', '${SupplierPaths.issuePi}?pi=9'),
      ('Correct PI', '${SupplierPaths.issuePi}?pi=9'),
      ('View PI', '${SupplierPaths.piStatus}?pi=9'),
    ]) {
      final router = await _open(tester, _Server(), SupplierPaths.piSubmission);
      await tester.tap(find.text(button).first);
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), location);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a returned PI shows why, and is corrected and sent again', (
    tester,
  ) async {
    final s = _Server();
    s.pi = {
      'id': 9,
      'status': 'Returned',
      'returnReason': 'Wrong bank',
      'piNumber': 'PI-7',
      'currency': 'USD',
      'lines': [s.free.first],
    };
    final router = await _open(tester, s, '${SupplierPaths.piStatus}?pi=9');
    expect(find.textContaining('Wrong bank'), findsOneWidget);
    await tester.tap(find.text('Correct PI'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Wrong bank'), findsOneWidget);
    expect(find.text('Save changes'), findsWidgets);
    await tester.tap(find.text('Send PI').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(s.saves.single.$1, 'PUT /api/v0.1/supplier-portal/pi-submissions/9');
    expect(s.saves.single.$2['submit'], true);
    expect(router.state.uri.toString(), '${SupplierPaths.piStatus}?pi=9');
    expect(find.textContaining('Wrong bank'), findsNothing);
  });
}
