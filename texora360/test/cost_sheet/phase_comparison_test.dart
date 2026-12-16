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
import 'package:texora360/pages/dev/cost_sheet/cost_details_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/auth_storage.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/permission_service.dart';

void main() {
  for (final changed in [false, true]) {
    testWidgets('Phase 2 appears after approval only when changed: $changed', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
      GoogleFonts.config.allowRuntimeFetching = false;
      await AuthStorage.savePermissions(const ['cs_view_all']);
      final permissions = PermissionService();
      await permissions.load();
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = FetchApi(
        client: MockClient((req) async {
          if (req.url.path.endsWith('/order-revisions')) {
            return http.Response(
              jsonEncode(
                changed
                    ? [
                        {
                          'id': 1,
                          'costSheetId': 3,
                          'changeType': 'fob_upcharge',
                          'currentFob': 10,
                          'latestFob': 20,
                          'status': '610_cs_rev_order_approved',
                        },
                      ]
                    : [],
              ),
              200,
            );
          }
          if (req.url.path.endsWith('/cost-sheets/order-book/7')) {
            return http.Response(
              jsonEncode({
                // Live order values differ from the approved budget.
                'orderBook': {
                  'id': 7,
                  'buyerName': 'Buyer',
                  'fob': 20,
                  'planedLine': 9,
                },
                'purchaseOrders': [
                  {
                    'id': 1,
                    'orderBookId': 7,
                    'matrix': [
                      {
                        'colour': 'Red',
                        'size': 'M',
                        'qty': 1000,
                        'orderQty': 1000,
                      },
                    ],
                  },
                ],
                'costSheet': {
                  'id': 3,
                  'version': 1,
                  'status': '400_cs_ceo_approved',
                  'financials': {
                    'phaseOneComparison': {
                      'orderValue': changed ? 10000 : 20000,
                      'cogs': changed ? 3000 : 0,
                      'commercial': changed ? 200 : 0,
                      'commission': changed ? 100 : 0,
                      'cm': 6700,
                      'perPcsCm': 6.7,
                      'mcEarningDay': 100.5,
                      'mcEarningMonth': 2613,
                      'lines': changed ? 2 : 9,
                      'machines': changed ? 80 : 0,
                    },
                  },
                  'items': [],
                  'itemSets': [],
                },
              }),
              200,
            );
          }
          return http.Response('[]', 200);
        }),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AppStateProvider()),
            ChangeNotifierProvider(create: (_) => NotificationsProvider()),
            ChangeNotifierProvider<PermissionService>.value(value: permissions),
          ],
          child: MaterialApp.router(
            routerConfig: GoRouter(
              initialLocation: '/c',
              routes: [
                GoRoute(
                  path: '/c',
                  builder: (_, _) => CostDetailsPage(
                    orderBookId: 7,
                    fetchApi: api,
                    phaseTwoCommercialCost: 400,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Finder card(String title) => find.ancestor(
        of: find.text(title),
        matching: find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == '_PhaseCard',
        ),
      );
      Finder row(Finder parent, String label) => find
          .ancestor(
            of: find.descendant(of: parent, matching: find.text(label)),
            matching: find.byType(Row),
          )
          .first;
      void expectValue(String phase, String label, String value) {
        expect(
          find.descendant(
            of: row(card(phase), label),
            matching: find.text(value),
          ),
          findsOneWidget,
        );
      }

      if (changed) {
        expectValue('Phase 1', 'Total Order Value', r'$10,000.0000');
        expectValue('Phase 1', 'COGS', r'$3,000.0000');
        expectValue('Phase 1', 'Planned Line', '2');
        expectValue('Phase 1', 'Planned Machine', '80');
        expectValue('Phase 2', 'Total Order Value', r'$20,000.0000');
        expectValue('Phase 2', 'Buying Commission', r'$100.0000');
        expectValue('Phase 2', 'Commercial & Interest', r'$400.0000');
        expectValue('Phase 2', 'COGS', '—');
        expectValue('Phase 2', 'CM', r'$19,500.0000');
        expectValue('Phase 2', 'Per Pcs CM', r'$19.5000');
        expectValue('Phase 2', 'Actual Line', '2');
        expectValue('Phase 2', 'Actual Machine', '80');
      } else {
        expectValue('Phase 1', 'Total Order Value', r'$20,000.0000');
        for (final label in [
          'Total Order Value',
          'COGS',
          'Commercial & Interest',
          'Buying Commission',
          'CM',
          'Per Pcs CM',
          'MC Earning/Day',
          'MC Earning/Month',
          'Actual Line',
          'Actual Machine',
        ]) {
          expectValue('Phase 2', label, '—');
        }
      }
    });
  }
}
