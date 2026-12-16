import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/model/list_query/list_query.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/pages/dev/uns_pool/uns_list_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora360/services/server_list_store.dart';

// #1452 USN Pool corrections: the CS Number opens the cost sheet, Category
// uses the cost sheet's section names, Due Day counts the days since the
// cost sheet was approved, and bidding isn't launched from this page.

Map<String, Object?> _line(int id, String usn, String category) => {
  'itemId': id,
  'costSheetId': 1,
  'orderBookId': 42,
  'csNumber': 'G26-12',
  'buyer': 'Redtape',
  'category': category,
  'usn': usn,
  'itemName': 'Polyester Satin Care Label',
  'description': '',
  'qty': 100,
  'unit': 'PC',
  'price': 0.01,
  'totalValue': 1,
  'dueDays': 64, // days to the PCD date: no longer what Due Day shows
  'dueSince': 5, // days since the cost sheet was approved
  'groupable': true,
};

Future<void> _pump(
  WidgetTester tester, {
  List<Map<String, Object?>>? items,
  List<Uri>? requests,
}) async {
  final lines =
      items ??
      [
        _line(1, 'T12-K7FT3F7Y', 'trim'),
        _line(2, 'P12-ZXB6QKP3', 'packing'),
        _line(3, 'M12-UGRUNS7K', 'mis'),
      ];
  tester.view.physicalSize = const Size(2200, 1300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'auth_permissions': [PermissionCodes.csViewLess],
  });
  final permissions = PermissionService();
  await permissions.load();
  final api = FetchApi(
    client: MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v0.1', '');
      if (path == '/uns-pool/list') {
        requests?.add(req.url);
        // The server does the filtering; here only by Category.
        final filters = req.url.queryParameters['filters'];
        final wanted = [
          if (filters != null)
            for (final f in jsonDecode(filters) as List)
              if (f['col'] == 'category') ...f['values'] as List,
        ];
        final shown = [
          for (final l in lines)
            if (wanted.isEmpty || wanted.contains(l['category'])) l,
        ];
        return http.Response(
          jsonEncode({
            'items': shown,
            'page': 1,
            'pageSize': 20,
            'totalCount': shown.length,
            'unfilteredCount': lines.length,
            'filtered': wanted.isNotEmpty,
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'items': []}), 200);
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
          initialLocation: '/dev/uns-pool',
          routes: [
            GoRoute(
              path: '/dev/uns-pool',
              builder: (_, _) => UnsListPage(api: api),
            ),
            GoRoute(
              path: '/dev/cost-sheet/details',
              builder: (_, state) => Text('Cost sheet ${state.uri.query}'),
            ),
            GoRoute(
              path: '/dev/launch-bidding',
              builder: (_, state) => Text('Bidding ${state.uri.query}'),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('categories read as the cost sheet names them', (tester) async {
    await _pump(tester);
    expect(find.text('Stitching Trims'), findsOneWidget);
    expect(find.text('Finishing & Packing Trims'), findsOneWidget);
    expect(find.text('Value Addition'), findsOneWidget);
    expect(find.text('Trim'), findsNothing);
  });

  testWidgets('Due Day counts the days since approval', (tester) async {
    await _pump(tester);
    expect(find.text('5'), findsNWidgets(3));
    expect(find.text('64'), findsNothing);
  });

  // #1635: the whole row opens the cost sheet.
  testWidgets('no Launch Bidding here: a row click opens the cost sheet', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Launch Bidding'), findsNothing);
    await tester.tap(find.text('Polyester Satin Care Label').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Bidding '), findsNothing);
    expect(
      find.text('Cost sheet orderBookId=42&usn=T12-K7FT3F7Y'),
      findsOneWidget,
    );
  });

  // #1696: a column filter numbers its result from 01, not by the rows'
  // places in the whole list (it showed 02, 04).
  testWidgets('a filtered result is numbered from 01', (tester) async {
    ServerListStore.set(
      'uns_pool',
      const ListQuery(
        filters: {
          'category': ListFilter.values('category', ['mis']),
        },
      ),
    );
    addTearDown(() => ServerListStore.clear('uns_pool'));
    final requests = <Uri>[];
    await _pump(
      tester,
      requests: requests,
      items: [
        _line(1, 'T12-AAAA', 'trim'),
        _line(2, 'M12-BBBB', 'mis'),
        _line(3, 'T12-CCCC', 'trim'),
        _line(4, 'M12-DDDD', 'mis'),
      ],
    );

    // The saved filter goes to the server with the first request.
    expect(requests.first.queryParameters['filters'], contains('mis'));
    expect(find.text('M12-BBBB'), findsOneWidget);
    expect(find.text('M12-DDDD'), findsOneWidget);
    expect(find.text('T12-AAAA'), findsNothing);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('02'), findsOneWidget);
    expect(find.text('04'), findsNothing);
    expect(find.text('Showing 1–2 of 2 (filtered from 4)'), findsOneWidget);
  });

  testWidgets('the CS Number opens the cost sheet at that USN', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('G26-12').first);
    await tester.pumpAndSettle();
    expect(
      find.text('Cost sheet orderBookId=42&usn=T12-K7FT3F7Y'),
      findsOneWidget,
    );
  });
}
