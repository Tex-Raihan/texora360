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
import 'package:texora_supplier/portal/pages/booking_list/booking_list_details_page.dart';
import 'package:texora_supplier/portal/pages/booking_list/booking_list_page.dart';
import 'package:texora_supplier/supplier_paths.dart';

// The supplier sees the bookings made with it, and accepts or rejects them.

class _Server {
  var status = 'Waiting for Confirmation';
  var reason = '';

  /// Another tab answered first: the next answer is refused.
  var answeredElsewhere = false;
  final posts = <String>[];

  Map<String, Object?> get _booking => {
    'id': 5,
    'bookingNo': 'BKN-4512',
    'bidId': 'BE-0007',
    'buyer': 'Acme',
    'itemName': 'Zipper',
    'qty': 2244,
    'unit': 'PCS',
    'unitPrice': 0.4,
    'value': 897.6,
    'currency': 'USD',
    'bookedAt': '2026-12-16T10:00:00+06:00',
    'status': status,
    'rejectReason': reason,
  };

  late final api = FetchApi(
    client: MockClient((req) async {
      const base = '/api/v0.1/supplier-portal/material-bookings';
      Object body = {};
      var code = 200;
      if (req.method == 'POST') {
        posts.add(req.url.path);
        if (answeredElsewhere) {
          status = 'Confirmed';
          code = 409;
          body = {
            'error': {
              'code': 'already_answered',
              'message': 'already answered',
            },
          };
        } else {
          final confirm = req.url.path == '$base/5/confirm';
          status = confirm ? 'Confirmed' : 'Rejected';
          if (!confirm) reason = (jsonDecode(req.body) as Map)['reason'];
          body = _booking;
        }
      } else if (req.url.path == '$base/list') {
        body = {
          'items': [_booking],
          'page': 1,
          'pageSize': 20,
          'totalCount': 1,
        };
      } else if (req.url.path == '$base/5') {
        body = _booking;
      } else {
        code = 404;
      }
      return http.Response(jsonEncode(body), code);
    }),
  );
}

Future<void> _open(WidgetTester tester, _Server server, String location) async {
  tester.view.physicalSize = const Size(2560, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => AppStateProvider(),
      child: MaterialApp.router(
        routerConfig: GoRouter(
          initialLocation: location,
          routes: [
            GoRoute(
              path: SupplierPaths.bookingList,
              builder: (_, _) => BookingListPage(api: server.api),
            ),
            GoRoute(
              path: SupplierPaths.bookingDetails,
              builder: (_, state) => BookingListDetailsPage(
                bookingId: state.uri.queryParameters['id'],
                api: server.api,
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
  late _Server server;
  const details = '${SupplierPaths.bookingDetails}?id=5';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    server = _Server();
  });

  testWidgets('a booking opens from the list and is accepted once', (
    tester,
  ) async {
    await _open(tester, server, SupplierPaths.bookingList);
    await tester.tap(find.text('BKN-4512'));
    await tester.pumpAndSettle();
    expect(find.text('2,244 PCS'), findsOneWidget);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(server.posts, isEmpty, reason: 'asks first');
    await tester.tap(find.text('Accept booking').last);
    await tester.pumpAndSettle();

    expect(server.posts.single, endsWith('/material-bookings/5/confirm'));
    expect(find.text('BKN-4512: Confirmed'), findsOneWidget);
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
    expect(find.text('Reject'), findsNothing);
  });

  testWidgets('rejecting needs a reason', (tester) async {
    await _open(tester, server, details);
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reject booking'));
    await tester.pumpAndSettle();
    expect(server.posts, isEmpty);

    await tester.enterText(find.byType(TextField), 'No stock');
    await tester.pump();
    await tester.tap(find.text('Reject booking'));
    await tester.pumpAndSettle();
    expect(server.posts.single, endsWith('/material-bookings/5/reject'));
    expect(find.text('BKN-4512: Rejected'), findsOneWidget);
    expect(find.text('Reject reason: No stock'), findsOneWidget);
  });

  testWidgets('a booking answered elsewhere shows its real status', (
    tester,
  ) async {
    server.answeredElsewhere = true;
    await _open(tester, server, details);
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accept booking').last);
    await tester.pumpAndSettle();
    expect(find.text('already answered'), findsOneWidget);
    expect(find.text('Confirmed'), findsOneWidget);
  });
}
