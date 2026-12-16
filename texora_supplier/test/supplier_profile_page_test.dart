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
import 'package:texora_supplier/portal/pages/profile/supplier_profile_page.dart';
import 'package:texora_supplier/supplier_paths.dart';

// The sidebar's profile picture opens the supplier's own Supplier Details:
// the staff page's sections, loaded from GET /supplier-portal/me, without
// the staff approval buttons.

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('shows the signed-in supplier from /supplier-portal/me', (
    tester,
  ) async {
    // Wide enough for the shared overview cards in the test font, whose
    // glyphs are wider than real text.
    tester.view.physicalSize = const Size(2560, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final requested = <String>[];
    final api = FetchApi(
      client: MockClient((req) async {
        requested.add('${req.method} ${req.url.path}');
        if (req.url.path == '/api/v0.1/supplier-portal/me') {
          return http.Response(
            jsonEncode({
              'id': 7,
              'supplierName': 'Montrims Ltd',
              'status': '32_supplier_active',
              'supplierType': 'external',
              'businessConfigs': [
                {
                  'itemCategory': 'trim',
                  'itemSubCategory': 'Main Label',
                  'itemType': 'Woven',
                  'itemName': 'Woven Main Label',
                  'monthlyCapacityQty': 5000,
                },
              ],
              'certifications': [
                {'certificateName': 'OEKO-TEX', 'expiryDate': '2027-01-31'},
              ],
              'nominations': [],
            }),
            200,
          );
        }
        if (req.url.path == '/api/v0.1/suppliers/7/insights') {
          return http.Response(
            jsonEncode({
              'averageApprovedPrice': 1.25,
              'engagement': {
                'eventsAttended': 4,
                'quotationsSubmitted': 3,
                'leadsWon': 1,
                'liveBids': 2,
              },
              'orderHistory': [
                {
                  'quotationId': 'QT-101',
                  'bidId': 'BID-55',
                  'buyer': 'Acme Buyer',
                  'category': 'Trim',
                  'itemName': 'Woven Main Label',
                  'usn': 'USN-9001',
                  'factory': 'Gazipur Factory',
                  'unitPrice': 1.25,
                  'currency': 'USD',
                  'totalQty': 1000,
                  'unit': 'pcs',
                  'totalValue': 1250,
                  'approvedAt': '2026-11-20T10:00:00Z',
                  'statusLabel': 'Approved',
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      }),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppStateProvider(),
        // The sidebar navigates with GoRouter.
        child: MaterialApp.router(
          routerConfig: GoRouter(
            initialLocation: SupplierPaths.profile,
            routes: [
              GoRoute(
                path: SupplierPaths.profile,
                builder: (context, state) => SupplierProfilePage(api: api),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(requested, contains('GET /api/v0.1/supplier-portal/me'));
    expect(requested, contains('GET /api/v0.1/suppliers/7/insights'));
    expect(find.text('Supplier Details'), findsWidgets);
    expect(find.text('Montrims Ltd'), findsWidgets);
    expect(find.text('Business Configuration'), findsOneWidget);
    expect(find.text('Woven Main Label'), findsWidgets);
    expect(find.text('5,000'), findsOneWidget);
    expect(find.text('OEKO-TEX'), findsWidgets);
    expect(find.text('USN-9001'), findsOneWidget);
    expect(find.text('Acme Buyer'), findsOneWidget);
    // No staff approval actions on the supplier's own page.
    for (final label in ['Review Supplier', 'Submit for Approval', 'Approve']) {
      expect(find.text(label), findsNothing);
    }
  });
}
