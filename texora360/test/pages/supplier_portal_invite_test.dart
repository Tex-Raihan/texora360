import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/pages/dev/supplier_list/supplier_details_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';

// An approved internal supplier gets a supplier-portal login: Source sends
// (or resends) its "Set your password" invite from Supplier Details.

Map<String, Object?> _supplier({
  required String type,
  required String status,
  String? invitedAt,
}) => {
  'id': 7,
  'version': 1,
  'supplierName': 'Acme Mills',
  'email': 'sales@acme.test',
  'supplierType': type,
  'status': status,
  'portalInvitedAt': invitedAt,
};

Future<List<http.Request>> _pump(
  WidgetTester tester,
  Map<String, Object?> supplier, {
  String role = 'Source',
}) async {
  tester.view.physicalSize = const Size(2200, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final onError = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    onError?.call(details);
  };
  addTearDown(() => FlutterError.onError = onError);
  SharedPreferences.setMockInitialValues({'auth_role': role});

  final requests = <http.Request>[];
  final api = FetchApi(
    client: MockClient((req) async {
      requests.add(req);
      final path = req.url.path.replaceFirst('/api/v0.1', '');
      if (path == '/suppliers/7') {
        return http.Response(jsonEncode(supplier), 200);
      }
      if (req.method == 'POST' && path == '/suppliers/7/portal-invite') {
        return http.Response(
          jsonEncode({...supplier, 'portalInvitedAt': '2026-11-23T10:00:00Z'}),
          200,
        );
      }
      return http.Response(jsonEncode({}), 200);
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
          initialLocation: '/details',
          routes: [
            GoRoute(
              path: '/details',
              builder: (_, _) => SupplierDetailsPage(supplierId: 7, api: api),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return requests;
}

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('Source sends an approved internal supplier its invite', (
    tester,
  ) async {
    final requests = await _pump(
      tester,
      _supplier(type: 'internal', status: supplierActiveStatus),
    );
    expect(find.text('Supplier portal: not invited yet.'), findsOneWidget);

    await tester.tap(find.text('Send portal invite'));
    await tester.pumpAndSettle();
    expect(find.textContaining('sales@acme.test'), findsWidgets);
    await tester.tap(find.text('YES'));
    await tester.pumpAndSettle();

    expect(
      requests.any(
        (r) =>
            r.method == 'POST' &&
            r.url.path.endsWith('/suppliers/7/portal-invite'),
      ),
      isTrue,
    );
    expect(find.text('Invite sent to sales@acme.test'), findsOneWidget);
    expect(find.text('Resend invite'), findsOneWidget);
    expect(find.textContaining('Supplier portal: invite sent'), findsOneWidget);
  });

  testWidgets('no invite before approval, nor for an external supplier', (
    tester,
  ) async {
    await _pump(tester, _supplier(type: 'internal', status: supplierAddStatus));
    expect(find.text('Send portal invite'), findsNothing);
    expect(
      find.textContaining('emailed once the CEO approves it'),
      findsOneWidget,
    );
  });

  testWidgets('an external supplier signs up itself', (tester) async {
    await _pump(
      tester,
      _supplier(type: 'external', status: supplierActiveStatus),
    );
    expect(find.text('Send portal invite'), findsNothing);
    expect(find.textContaining('Supplier portal:'), findsNothing);
  });

  testWidgets('only Source (or Admin) sends invites', (tester) async {
    await _pump(
      tester,
      _supplier(type: 'internal', status: supplierActiveStatus),
      role: 'Merchandiser',
    );
    expect(find.text('Send portal invite'), findsNothing);
  });
}
