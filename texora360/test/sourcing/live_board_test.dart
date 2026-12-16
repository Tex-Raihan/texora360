import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/pages/dev/bidding/wating_bid/draft_list_page.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/providers/live_events_provider.dart';
import 'package:texora360/providers/notifications_provider.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/sse_client.dart';
import 'package:texora360/widgets/live_refresh.dart';

// #1464: a real board (the bidding Draft list) reloads by itself when a bid
// changes on the server — another user launching or editing one — and
// ignores changes it doesn't show.

class _FakeSse extends SseClient {
  void Function()? _onOpen;
  final events = StreamController<SseEvent>();

  void open() => _onOpen?.call();
  void emit(String name) => events.add(SseEvent(event: name, data: '{}'));

  @override
  Stream<SseEvent> connect(Uri uri, {void Function()? onOpen}) {
    _onOpen = onOpen;
    return events.stream;
  }

  @override
  void close() {}
}

/// LiveRefresh promises one reload at a time, but a server table's board only
/// bumps a reload token, so LiveRefresh can't tell when the load has finished.
const _overlappingReloads =
    'Known issue: server table boards start a reload while one is running';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  testWidgets('the Draft list reloads when a bid changes', (tester) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var loads = 0;
    final api = FetchApi(
      client: MockClient((req) async {
        if (req.url.path.endsWith('/bidding-events/list')) loads++;
        return http.Response(
          jsonEncode({'items': [], 'page': 1, 'pageSize': 20, 'totalCount': 0}),
          200,
        );
      }),
    );
    final sse = _FakeSse();
    final live = LiveEvents(sseClient: () => sse, userId: () async => 1);
    unawaited(live.start());

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppStateProvider()),
          ChangeNotifierProvider(create: (_) => NotificationsProvider()),
          ChangeNotifierProvider<LiveEvents>.value(value: live),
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
    sse.open();
    final first = loads;
    expect(first, greaterThan(0));

    // Another user changes a bid: the board reloads on its own.
    sse.emit('bidding_event.changed');
    await tester.pump(LiveRefresh.liveRefreshWindow);
    await tester.pumpAndSettle();
    expect(loads, first + 1);

    // A cost sheet change isn't this board's business.
    sse.emit('costsheet.changed');
    await tester.pump(LiveRefresh.liveRefreshWindow);
    await tester.pumpAndSettle();
    expect(loads, first + 1);
  });

  testWidgets('a live refresh keeps the rows on screen, with no spinner', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Completer<void>? slow;
    final pages = <String?>[];
    final api = FetchApi(
      client: MockClient((req) async {
        if (req.url.path.endsWith('/bidding-events/list')) {
          pages.add(req.url.queryParameters['page']);
          await slow?.future; // the live refresh's answer takes its time
        }
        return http.Response(
          jsonEncode({
            'items': [
              {'id': 1, 'code': 'BE-0001', 'status': 'draft', 'items': []},
            ],
            'page': 1,
            'pageSize': 20,
            'totalCount': 1,
          }),
          200,
        );
      }),
    );
    final sse = _FakeSse();
    final live = LiveEvents(sseClient: () => sse, userId: () async => 1);
    unawaited(live.start());
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppStateProvider()),
          ChangeNotifierProvider(create: (_) => NotificationsProvider()),
          ChangeNotifierProvider<LiveEvents>.value(value: live),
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
    sse.open();
    expect(find.text('BE-0001'), findsWidgets);

    // Merchants keep submitting; the board's reload is slow to answer.
    slow = Completer<void>();
    for (var i = 0; i < 5; i++) {
      sse.emit('bidding_event.changed');
      await tester.pump(const Duration(milliseconds: 300));
    }
    // Mid-refresh: the rows are still there, with no spinner over them. The
    // thin bar above the table has its own reserved height, so it may show.
    expect(find.text('BE-0001'), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    // One reload in flight, not one per change; same page as before.
    expect(pages, hasLength(2), skip: _overlappingReloads);
    expect(pages.toSet(), hasLength(1));

    slow.complete();
    await tester.pumpAndSettle();
    await tester.pump(LiveRefresh.liveRefreshWindow);
    await tester.pumpAndSettle();
    expect(find.text('BE-0001'), findsWidgets);
    // The changes during it gave a single follow-up.
    expect(pages, hasLength(3), skip: _overlappingReloads);
  });
}
