import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/pages/dev/capacity_board/capacity_board_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/table_filter_store.dart';
import 'package:texora360/widgets/period_picker_widget.dart';
import 'package:texora360/widgets/toggle_button_widget.dart';

/// Renders the real page against a real backend2 response (the test
/// guide's dataset) at each breakpoint, so a layout overflow or a painter
/// crash with live numbers fails here rather than in the browser.
/// Flutter tests render text in a placeholder font whose glyphs are full
/// squares, which makes every label look far wider than it is and reports
/// overflows that don't happen in the app. Load the SDK's Roboto under the
/// names the app asks for (Material's default and GoogleFonts.inter's
/// per-weight families) so widths are realistic.
Future<void> _loadRealFonts() async {
  final dir =
      '${Platform.environment['FLUTTER_ROOT'] ?? '/Users/allan/Documents/flutter'}'
      '/bin/cache/artifacts/material_fonts';
  Future<ByteData> font(String file) async =>
      ByteData.sublistView(await File('$dir/$file').readAsBytes());
  final regular = font('Roboto-Regular.ttf');
  final medium = font('Roboto-Medium.ttf');
  final bold = font('Roboto-Bold.ttf');
  for (final (family, data) in [
    ('Roboto', [regular, medium, bold]),
    ('Inter_regular', [regular]),
    ('Inter_500', [medium]),
    ('Inter_600', [medium]),
    ('Inter_700', [bold]),
  ]) {
    final loader = FontLoader(family);
    for (final d in data) {
      loader.addFont(d);
    }
    await loader.load();
  }
}

/// The stat cards draw value + unit as one RichText.
Finder _rich(String text) => find.textContaining(text, findRichText: true);

final _factoryFilter = find.byKey(
  const ValueKey('capacity-board-factory-filter'),
);
final _buyerFilter = find.byKey(const ValueKey('capacity-board-buyer-filter'));

void main() {
  setUpAll(_loadRealFonts);

  final yearJson = File(
    'test/fixtures/capacity_board_year_fy2026.json',
  ).readAsStringSync();

  const savedKey = 'table_filter.capacity_board.pageFilters';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await TableFilterStore.init();
    await TableFilterStore.clearAll(); // drops the store's in-memory cache
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  /// Starts a test with these filters already saved from an earlier visit.
  Future<void> savedFilters(Map<String, Object?> filters) async {
    SharedPreferences.setMockInitialValues({savedKey: jsonEncode(filters)});
    await TableFilterStore.init();
  }

  Future<Map<String, Object?>?> storedFilters() async {
    final raw = (await SharedPreferences.getInstance()).getString(savedKey);
    return raw == null ? null : jsonDecode(raw) as Map<String, Object?>;
  }

  late List<Uri> requests;

  /// A GET /capacity-board response cut from the year fixture: the slice
  /// for exactly one factory / quarter / month (else all factories / the
  /// whole year), with the multi-select filters echoed back. An unknown
  /// factory is a 404, as backend2 answers.
  http.Response boardResponse(Uri url) {
    final yearBody = jsonDecode(yearJson) as Map<String, dynamic>;
    final q = url.queryParameters;
    List<int> ints(String key) =>
        (q[key] ?? '')
            .split(',')
            .where((s) => s.isNotEmpty)
            .map(int.parse)
            .toList()
          ..sort();
    final year = int.tryParse(q['year'] ?? '') ?? yearBody['year'] as int;
    final factoryIds = ints('factoryIds');
    final buyerIds = ints('buyerIds');
    final quarters = ints('quarters');
    final months = ints('months');

    final factories = (yearBody['factories'] as List).cast<Map>();
    if (factoryIds.any((id) => !factories.any((f) => f['id'] == id))) {
      return http.Response(
        '{"error":{"code":"factory_not_found","message":"factory not found"}}',
        404,
      );
    }
    final scopes = (yearBody['scopes'] as List).cast<Map<String, dynamic>>();
    final scope = factoryIds.length == 1
        ? scopes.firstWhere((s) => s['factoryId'] == factoryIds.single)
        : scopes.first;

    int fiscalIndex(int month) => (month - 4 + 12) % 12;
    final kpis = scope['kpis'] as Map<String, dynamic>;
    final performance = scope['performance'] as Map<String, dynamic>;
    var kpi = kpis['year'];
    var perf = performance['year'];
    if (months.length == 1) {
      kpi = (kpis['months'] as List)[fiscalIndex(months.single)];
      perf = (performance['months'] as List)[fiscalIndex(months.single)];
    } else if (months.isEmpty && quarters.length == 1) {
      kpi = (kpis['quarters'] as List)[quarters.single - 1];
      perf = (performance['quarters'] as List)[quarters.single - 1];
    }
    final period = months.isNotEmpty
        ? months
        : quarters.isNotEmpty
        ? [
            for (final qt in quarters)
              for (var i = 0; i < 3; i++) (4 + 3 * (qt - 1) + i - 1) % 12 + 1,
          ]
        : [for (var i = 0; i < 12; i++) (4 + i - 1) % 12 + 1];
    period.sort((a, b) => fiscalIndex(a).compareTo(fiscalIndex(b)));
    Map<String, int> ym(int m) => {'year': m < 4 ? year + 1 : year, 'month': m};

    final buyerWise = scopes.first['buyerWise'] as Map<String, dynamic>;
    return http.Response(
      jsonEncode({
        'filters': {
          'factoryId': factoryIds.length == 1 ? factoryIds.single : null,
          'factoryIds': factoryIds,
          'buyerIds': buyerIds,
          'year': year,
          'quarters': quarters,
          'months': months,
          'periodMonths': [for (final m in period) ym(m)],
          'periodFrom': ym(period.first),
          'periodTo': ym(period.last),
        },
        'unmatchedBookings': yearBody['unmatchedBookings'],
        'kpis': kpi,
        'months': scope['months'],
        'quarters': scope['quarters'],
        'heatmap': yearBody['heatmap'],
        'performance': perf,
        'buyerWise': scope['buyerWise'],
        'categoryWise': scope['categoryWise'],
        'factories': factories,
        'buyers': [
          for (final r in (buyerWise['rows'] as List).cast<Map>())
            if (r['id'] != null && r['id'] != 0)
              {'id': r['id'], 'name': r['label']},
        ],
      }),
      200,
    );
  }

  FetchApi fakeApi({int boardStatus = 200}) {
    requests = [];
    return FetchApi(
      client: MockClient((req) async {
        requests.add(req.url);
        if (boardStatus != 200) {
          return http.Response(
            '{"error":{"code":"capacity_board_query_failed",'
            '"message":"failed to load capacity board"}}',
            boardStatus,
          );
        }
        return boardResponse(req.url);
      }),
    );
  }

  Future<void> pumpPage(WidgetTester tester, Size size, FetchApi api) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppStateProvider()),
          ChangeNotifierProvider(create: (_) => NotificationsProvider()),
        ],
        // The sidebar inside PageLayout reads GoRouterState.
        child: MaterialApp.router(
          routerConfig: GoRouter(
            initialLocation: '/dev/capacity-board',
            routes: [
              GoRoute(
                path: '/dev/capacity-board',
                builder: (_, _) => CapacityBoardPage(fetchApi: api),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Opens the [button] dropdown, ticks [names], and applies.
  Future<void> pick(
    WidgetTester tester,
    Finder button,
    List<String> names,
  ) async {
    await tester.tap(button);
    await tester.pumpAndSettle();
    for (final name in names) {
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.textContaining('Apply ('));
    await tester.pumpAndSettle();
  }

  /// Opens the period picker from [button], taps [cells] (years, quarters,
  /// months) and applies.
  Future<void> pickPeriod(
    WidgetTester tester,
    String button,
    List<String> cells,
  ) async {
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
    expect(find.byType(CustomDateSelectorPopup), findsOneWidget);
    for (final cell in cells) {
      final f = find.text(cell).last; // the picker's, not the donut's/chart's
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.byType(CustomDateSelectorPopup), findsNothing);
  }

  for (final (name, size) in [
    ('desktop', const Size(1920, 1200)),
    ('laptop', const Size(1366, 900)),
    ('mobile', const Size(420, 900)),
  ]) {
    testWidgets('renders live figures on $name without layout errors', (
      tester,
    ) async {
      await pumpPage(tester, size, fakeApi());

      expect(tester.takeException(), isNull);
      expect(_rich('1.32 M'), findsOneWidget); // Total Available Capacity
      expect(_rich('47.12%'), findsOneWidget); // Utilization
      expect(find.text('FY 2026-27'), findsOneWidget); // period button
      expect(find.text('Factory'), findsOneWidget);
      expect(find.text('Buyer'), findsWidgets); // filter + table header
      expect(find.textContaining('Buyer Y'), findsWidgets);
      // One request for the whole page — filter options come with it.
      expect(requests, hasLength(1));
      expect(requests.single.path, endsWith('/capacity-board'));
      expect(requests.single.queryParameters, isEmpty);
    });
  }

  testWidgets('shows the backend error with a Retry button', (tester) async {
    await pumpPage(tester, const Size(1920, 1200), fakeApi(boardStatus: 500));

    expect(find.text('failed to load capacity board'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('several factories can be picked; boards seen are cached', (
    tester,
  ) async {
    await pumpPage(tester, const Size(1920, 1200), fakeApi());
    expect(_rich('1.32 M'), findsOneWidget);

    await pick(tester, _factoryFilter, ['TEST-A']);
    expect(requests, hasLength(2));
    expect(requests.last.queryParameters, {'year': '2026', 'factoryIds': '1'});
    expect(find.text('TEST-A'), findsOneWidget); // dropdown label
    expect(_rich('1.32 M'), findsNothing); // TEST-A's own (empty) figures

    await pick(tester, _factoryFilter, ['TEST-B']);
    expect(requests.last.queryParameters, {
      'year': '2026',
      'factoryIds': '1,2',
    });
    expect(find.text('2 Factories'), findsOneWidget);

    // Clearing the picks in the panel = all factories again — already loaded.
    await tester.tap(find.text('2 Factories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply (all)'));
    await tester.pumpAndSettle();
    expect(requests, hasLength(3), reason: 'all factories is cached');
    expect(find.text('Factory'), findsOneWidget);
    expect(_rich('1.32 M'), findsOneWidget);
  });

  testWidgets('buyer filter sits next to the factory filter', (tester) async {
    await pumpPage(tester, const Size(1920, 1200), fakeApi());

    final factoryX = tester.getTopLeft(find.text('Factory')).dx;
    final buyerButton = find.byKey(
      const ValueKey('capacity-board-buyer-filter'),
    );
    expect(tester.getTopLeft(buyerButton).dx, greaterThan(factoryX));

    await tester.tap(buyerButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buyer X').last);
    await tester.tap(find.text('Buyer Y').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply (2)'));
    await tester.pumpAndSettle();

    expect(requests.last.queryParameters, {'year': '2026', 'buyerIds': '1,2'});
    expect(find.text('2 Buyers'), findsOneWidget);
  });

  testWidgets('several quarters or months can be picked; months win', (
    tester,
  ) async {
    await pumpPage(tester, const Size(1920, 1200), fakeApi());

    await pickPeriod(tester, 'FY 2026-27', ['Q2']);
    expect(requests.last.queryParameters, {'year': '2026', 'quarters': '2'});
    expect(_rich('65%'), findsOneWidget); // Q2 line efficiency
    // The layout is unchanged — all 12 months, with "-" outside Jul–Sep.
    expect(find.text('Apr'), findsWidgets);
    expect(find.text('Q1'), findsOneWidget, reason: 'all 4 donuts stay');
    expect(find.text('-'), findsWidgets);

    await pickPeriod(tester, 'FY 2026-27 · Q2', ['Q3']);
    expect(requests.last.queryParameters, {'year': '2026', 'quarters': '2,3'});
    expect(find.text('FY 2026-27 · Q2, Q3'), findsOneWidget);

    await pickPeriod(tester, 'FY 2026-27 · Q2, Q3', ['Feb', 'Apr']);
    expect(requests.last.queryParameters, {
      'year': '2026',
      'quarters': '2,3',
      'months': '2,4',
    });
    expect(find.text('FY 2026-27 · Apr, Feb'), findsOneWidget);

    // Another fiscal year starts with no quarters/months picked.
    await pickPeriod(tester, 'FY 2026-27 · Apr, Feb', ['FY 2025']);
    expect(requests.last.queryParameters, {'year': '2025'});
    expect(find.text('FY 2025-26'), findsOneWidget);
  });

  testWidgets('filters are saved as they change', (tester) async {
    await pumpPage(tester, const Size(1920, 1200), fakeApi());

    await tester.tap(
      find.descendant(
        of: find.byType(UnitToggleButton), // the page toggle, not the table's
        matching: find.text('QTY'),
      ),
    );
    await tester.pumpAndSettle();
    await pick(tester, _factoryFilter, ['TEST-B']);
    await pick(tester, _buyerFilter, ['Buyer X']);

    expect(await storedFilters(), {
      'unit': 'QTY',
      'factoryIds': [2],
      'buyerIds': [1],
    });
  });

  testWidgets('saved filters come back on the next visit', (tester) async {
    await savedFilters({
      'unit': 'QTY',
      'factoryIds': [1],
      'year': 2025,
      'quarters': [2, 4],
    });
    await pumpPage(tester, const Size(1920, 1200), fakeApi());

    expect(requests.single.queryParameters, {
      'year': '2025',
      'factoryIds': '1',
      'quarters': '2,4',
    });
    expect(find.text('FY 2025-26 · Q2, Q4'), findsOneWidget);
    expect(find.text('TEST-A'), findsOneWidget);
    expect(_rich('Qty'), findsWidgets); // stat cards in pieces
  });

  testWidgets('filters saved by the single-select version still load', (
    tester,
  ) async {
    await savedFilters({'factoryId': 1, 'year': 2025, 'quarter': 2});
    await pumpPage(tester, const Size(1920, 1200), fakeApi());

    expect(requests.single.queryParameters, {
      'year': '2025',
      'factoryIds': '1',
      'quarters': '2',
    });
    expect(find.text('FY 2025-26 · Q2'), findsOneWidget);
  });

  testWidgets('only Clear filters wipes the saved filters', (tester) async {
    await savedFilters({
      'unit': 'QTY',
      'factoryIds': [1],
      'quarters': [2],
    });
    await pumpPage(tester, const Size(1920, 1200), fakeApi());
    expect(find.text('FY 2026-27 · Q2'), findsOneWidget);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();

    expect(await storedFilters(), isNull);
    expect(find.text('FY 2026-27'), findsOneWidget);
    expect(find.text('Apr'), findsWidgets); // the whole year again
    expect(find.text('Factory'), findsOneWidget);
    expect(_rich('1.32 M'), findsOneWidget);
    expect(requests.last.queryParameters, {'year': '2026'});
  });

  testWidgets('saved factories/buyers that no longer exist are dropped', (
    tester,
  ) async {
    await savedFilters({
      'factoryIds': [99],
      'buyerIds': [1, 99],
    });
    await pumpPage(tester, const Size(1920, 1200), fakeApi());

    expect(find.text('Factory'), findsOneWidget);
    expect(find.text('Buyer X'), findsWidgets); // the one buyer kept
    expect(requests.last.queryParameters, {'buyerIds': '1', 'year': '2026'});
    final stored = (await storedFilters())!;
    expect(stored.containsKey('factoryIds'), isFalse);
    expect(stored['buyerIds'], [1]);
  });
}
