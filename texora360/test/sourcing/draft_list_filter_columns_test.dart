import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/pages/dev/bidding/wating_bid/draft_list_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('Draft List displays and filters created date and creator', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final api = FetchApi(
      client: MockClient((_) async {
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 1,
                'code': 'BE-0001',
                'status': 'draft',
                'source': 'uns_pool',
                'created_at': '2026-03-15T12:00:00Z',
                'createdByName': 'Raihan Mia',
                'items': [],
              },
            ],
            'page': 1,
            'pageSize': 25,
            'totalCount': 1,
            'unfilteredCount': 1,
            'filtered': false,
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppStateProvider()),
          ChangeNotifierProvider(create: (_) => NotificationsProvider()),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            initialLocation: '/drafts',
            routes: [
              GoRoute(
                path: '/drafts',
                builder: (_, _) => BidDraftListPage(api: api),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final table = tester.widget<UniversalTableWidget<BiddingEvent>>(
      find.byType(UniversalTableWidget<BiddingEvent>),
    );
    final createdDate = table.columns!.singleWhere(
      (column) => column.label == 'Created Date',
    );
    final createdBy = table.columns!.singleWhere(
      (column) => column.label == 'Created By',
    );
    final event = BiddingEvent.fromJson({
      'id': 1,
      'created_at': '2026-03-15T12:00:00Z',
      'createdByName': 'Raihan Mia',
    });

    expect(createdDate.filterKey, 'createdAt');
    expect(createdBy.filterKey, 'createdByName');
    expect(find.text(createdDate.valueOf(event)), findsOneWidget);
    expect(createdBy.valueOf(event), 'Raihan Mia');
    expect(find.text('Raihan Mia'), findsOneWidget);
  });
}
