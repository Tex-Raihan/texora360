import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/materials_booking/materials_booking_model.dart';
import 'package:texora360/pages/dev/merchandiser/create_booking_page.dart';
import 'package:texora360/pages/dev/merchandiser/create_bulk_booking_page.dart';
import 'package:texora360/pages/dev/merchandiser/materials_booking_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';

// The Materials Booking pages on backend2's /materials-bookings endpoints.

Map<String, dynamic> _item(
  int id, {
  double balance = 100.5,
  List<Map<String, dynamic>> bookings = const [],
  String status = 'Waiting for Booking',
}) => {
  'itemId': id,
  'bookingId': bookings.isEmpty ? '' : bookings.last['bookingNo'],
  'bookingCount': bookings.length,
  'buyer': 'Buyer $id',
  'style': 'ST-$id',
  'csNumber': 'G26-$id',
  'usn': 'USN-$id',
  'itemName': 'Zipper $id',
  'category': 'Trim',
  'source': 'Nominated',
  'unit': 'PCS',
  'currency': 'USD',
  'approvedSupplier': 'Prime Trims',
  'approvedPriceLabel': '0.4',
  'suppliers': [
    {
      'supplierId': 7,
      'supplierName': 'Prime Trims',
      'approvedPrice': 0.4,
      'awardedQty': 500,
    },
  ],
  'orderQty': 100,
  'cadConsumption': 1,
  'cadWastage': 0.5,
  'requiredQty': 100.5,
  'bookingQty': 100.5 - balance,
  'balanceQty': balance,
  'balancePercent': balance / 100.5 * 100,
  'status': status,
  'statusDate': '',
  'bookings': bookings,
};

Map<String, dynamic> _booking(double qty) => {
  'bookingNo': 'BKN-4512',
  'supplierId': 7,
  'supplierName': 'Prime Trims',
  'qty': qty,
  'unitPrice': 0.4,
  'value': qty * 0.4,
  'currency': 'USD',
  'unit': 'PCS',
  'status': '7100_mb_waiting_supplier',
  'createdByName': 'Dev Admin',
  'createdAt': '2026-12-16T10:00:00+06:00',
};

class _Server {
  final posts = <Map<String, dynamic>>[];
  final refused = <int>{};

  late final api = FetchApi(
    client: MockClient((req) async {
      final path = req.url.path;
      if (req.method == 'POST' && path.endsWith('/materials-bookings')) {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        posts.add(body);
        final id = body['itemId'] as int;
        if (refused.contains(id)) {
          return _json({'error': "qty is more than the line's balance qty"}, 422);
        }
        final qty = (body['qty'] as num).toDouble();
        return _json({
          'item': _item(
            id,
            balance: 100.5 - qty,
            bookings: [_booking(qty)],
            status: 'Waiting Supplier',
          ),
        }, 201);
      }
      if (path.endsWith('/materials-bookings/items/list')) {
        return _json({
          'items': [_item(1), _item(2), _item(3, balance: 0)],
          'page': 1,
          'pageSize': 100,
          'totalCount': 3,
        });
      }
      if (path.contains('/materials-bookings/items/')) {
        return _json(_item(int.parse(req.url.pathSegments.last)));
      }
      if (path.endsWith('/factories')) return _json([]);
      return _json({});
    }),
  );

  static http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );
}

Future<void> _open(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1920, 1200);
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
              path: '/dev/materials-booking/create',
              builder: (_, state) => Scaffold(
                body: Text('opened ${state.uri.queryParameters['item']}'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _qtyField(int itemId) => find.descendant(
  of: find.byKey(ValueKey('qty-$itemId-7')),
  matching: find.byType(TextField),
);

void main() {
  late _Server server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    server = _Server();
  });

  test('a quantity is cut to 4 decimals, never rounded past the balance', () {
    expect(bookableQty(10.00009), 10.0);
    expect(bookableQty(1285.4 - 0.4), 1285.0);
    expect(bookableQty(-1), 0);
  });

  testWidgets('the list shows the server rows and opens one by its item', (
    tester,
  ) async {
    await _open(tester, MaterialsBookingPage(api: server.api));
    expect(find.text('USN-1'), findsOneWidget);
    await tester.tap(find.text('USN-2'));
    await tester.pumpAndSettle();
    expect(find.text('opened 2'), findsOneWidget);
  });

  testWidgets('Create Booking saves the typed quantity and shows the booking', (
    tester,
  ) async {
    await _open(tester, CreateBookingPage(itemId: 1, api: server.api));
    await tester.enterText(_qtyField(1), '40.25');
    await tester.tap(find.text('Send to supplier'));
    await tester.pumpAndSettle();
    expect(server.posts, isEmpty, reason: 'asks first');
    await tester.tap(find.text('Book'));
    await tester.pumpAndSettle();

    expect(server.posts.single['itemId'], 1);
    expect(server.posts.single['supplierId'], 7);
    expect(server.posts.single['qty'], 40.25);
    expect(find.text('BKN-4512'), findsOneWidget);
    expect(find.text('Waiting Supplier'), findsWidgets);
  });

  testWidgets('Create Booking refuses more than the balance', (tester) async {
    await _open(tester, CreateBookingPage(itemId: 1, api: server.api));
    await tester.enterText(_qtyField(1), '101');
    await tester.tap(find.text('Send to supplier'));
    await tester.pumpAndSettle();
    expect(find.textContaining('more than the balance'), findsWidgets);
    expect(server.posts, isEmpty);
  });

  testWidgets('Bulk Booking sends ticked lines only and keeps a refused one', (
    tester,
  ) async {
    server.refused.add(2);
    await _open(tester, CreateBulkBookingPage(api: server.api));
    await tester.tap(find.text('Select supplier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prime Trims').last);
    await tester.pumpAndSettle();

    expect(find.text('USN-3'), findsNothing, reason: 'nothing left to book');
    await tester.tap(find.text('Send to supplier'));
    await tester.pump();
    expect(server.posts, isEmpty, reason: 'nothing ticked');

    await tester.tap(find.text('Select all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send to supplier'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Book'));
    await tester.pumpAndSettle();

    expect([for (final p in server.posts) p['itemId']], [1, 2]);
    expect(find.text('1 saved, 1 not saved'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('USN-1'), findsNothing);
    expect(find.text('USN-2'), findsOneWidget);
  });
}
