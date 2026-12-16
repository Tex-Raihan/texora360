import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texora360/providers/live_events_provider.dart';
import 'package:texora360/services/sse_client.dart';
import 'package:texora360/widgets/live_refresh.dart';

// #1464: the workflow boards refresh live — one app-wide SSE connection
// (LiveEvents), a re-fetch after every reconnect, and boards that reload
// their own data when what they show changes (LiveRefresh).

/// An [SseClient] whose connection the test drives.
class _FakeSse extends SseClient {
  Uri? uri;
  void Function()? _onOpen;
  final events = StreamController<SseEvent>();
  bool closed = false;

  void open() => _onOpen?.call();
  void emit(String name) => events.add(SseEvent(event: name, data: '{}'));

  @override
  Stream<SseEvent> connect(Uri uri, {void Function()? onOpen}) {
    this.uri = uri;
    _onOpen = onOpen;
    return events.stream;
  }

  @override
  void close() => closed = true;
}

/// A board that counts its loads.
class _Board extends StatefulWidget {
  const _Board({required this.loads});
  final List<DateTime> loads;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> with LiveRefresh<_Board> {
  @override
  void initState() {
    super.initState();
    listenLive(
      resources: const {'costsheet', 'poorderbook'},
      onChange: () => widget.loads.add(DateTime.now()),
    );
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// A board whose reload takes as long as the test says: it records how many
/// reloads ran at once and whether each knew it was a live refresh.
class _SlowBoard extends StatefulWidget {
  const _SlowBoard({required this.log});
  final _ReloadLog log;

  @override
  State<_SlowBoard> createState() => _SlowBoardState();
}

class _ReloadLog {
  int started = 0;
  int running = 0;
  int maxRunning = 0;
  final quiet = <bool>[];
  Completer<void>? pending;

  void finish() => pending?.complete();
}

class _SlowBoardState extends State<_SlowBoard> with LiveRefresh<_SlowBoard> {
  _ReloadLog get log => widget.log;

  @override
  void initState() {
    super.initState();
    listenLive(resources: const {'costsheet'}, onChange: reload);
  }

  Future<void> reload() async {
    log.started++;
    log.running++;
    log.quiet.add(liveRefreshing);
    if (log.running > log.maxRunning) log.maxRunning = log.running;
    final done = log.pending = Completer<void>();
    await done.future;
    log.running--;
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://test.local/api/v0.1');
  });

  test('the client says when it is connected, every time', () async {
    var connections = 0;
    final client = MockClient.streaming((request, body) async {
      connections++;
      final lines = connections == 1
          // The first connection carries one event, then the server drops it.
          ? ['event: costsheet.changed', 'data: {"id":1}', '', '']
          : [': heartbeat', ''];
      return http.StreamedResponse(
        Stream.value(utf8.encode(lines.join('\n'))),
        200,
      );
    });
    final sse = SseClient(client: client);
    var opens = 0;
    final events = <String>[];
    final sub = sse
        .connect(Uri.parse('http://test.local/events'), onOpen: () => opens++)
        .listen((e) => events.add(e.event));
    // The reconnect waits out a one-second backoff.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    // Closing ends the reconnect loop; only then does the stream finish.
    sse.close();
    unawaited(sub.cancel());
    expect(events, ['costsheet.changed']);
    expect(opens, greaterThanOrEqualTo(2), reason: 'opened, dropped, reopened');
    expect(opens, connections);
  });

  test(
    'LiveEvents subscribes to the workflow topics and relays changes',
    () async {
      final fake = _FakeSse();
      final live = LiveEvents(sseClient: () => fake, userId: () async => 5);
      await live.start();

      final topics = fake.uri!.queryParameters['topics']!.split(',');
      expect(
        topics,
        containsAll([
          'costsheet:all',
          'costsheet:owner:5',
          'poorderbook:owner:5',
          'bidding_event:all',
          'bid_quotation:all',
          'uns_pool:all',
          'item_group:all',
          'uns_verification:all',
        ]),
      );

      final changes = <String>[];
      var reconnects = 0;
      live.changes.listen(changes.add);
      live.reconnected.listen((_) => reconnects++);

      fake.open(); // the first connection: the boards have just loaded
      fake.emit('costsheet.changed');
      fake.emit('notification'); // not a change
      fake.emit('bidding_event.changed');
      fake.open(); // back after a drop
      await Future<void>.delayed(Duration.zero);

      expect(changes, ['costsheet', 'bidding_event']);
      expect(reconnects, 1);

      live.stop();
      expect(fake.closed, isTrue);
      live.dispose();
    },
  );

  testWidgets('a board reloads once per burst, only for what it shows', (
    tester,
  ) async {
    final fake = _FakeSse();
    final live = LiveEvents(sseClient: () => fake, userId: () async => 5);
    // Started inside the test's clock, so its events arrive there too.
    unawaited(live.start());
    await tester.pump();
    final loads = <DateTime>[];
    await tester.pumpWidget(
      ChangeNotifierProvider<LiveEvents>.value(
        value: live,
        child: _Board(loads: loads),
      ),
    );
    fake.open();

    // Three changes in a burst: one reload, after the debounce.
    fake
      ..emit('costsheet.changed')
      ..emit('poorderbook.changed')
      ..emit('costsheet.changed');
    await tester.pump(const Duration(milliseconds: 100));
    expect(loads, isEmpty);
    await tester.pump(LiveRefresh.liveRefreshWindow);
    expect(loads, hasLength(1));

    // Something the board doesn't show: no reload.
    fake.emit('bidding_event.changed');
    await tester.pump(const Duration(seconds: 1));
    expect(loads, hasLength(1));

    // Back after a drop: reload, whatever changed meanwhile.
    fake.open();
    await tester.pump(const Duration(seconds: 1));
    expect(loads, hasLength(2));

    // Gone from the screen: nothing more.
    await tester.pumpWidget(const SizedBox());
    fake.emit('costsheet.changed');
    await tester.pump(const Duration(seconds: 1));
    expect(loads, hasLength(2));
  });

  testWidgets('a steady stream of changes still reloads, once per window', (
    tester,
  ) async {
    final fake = _FakeSse();
    final live = LiveEvents(sseClient: () => fake, userId: () async => 5);
    unawaited(live.start());
    await tester.pump();
    final loads = <DateTime>[];
    await tester.pumpWidget(
      ChangeNotifierProvider<LiveEvents>.value(
        value: live,
        child: _Board(loads: loads),
      ),
    );
    fake.open();

    // A merchant submitting every 200 ms for 3 s: a debounce that restarts on
    // each change would never reload; the window does, about every 600 ms.
    for (var i = 0; i < 15; i++) {
      fake.emit('costsheet.changed');
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pump(const Duration(seconds: 1));
    expect(loads.length, inInclusiveRange(4, 6));
  });

  testWidgets('one reload at a time, with one follow-up', (tester) async {
    final fake = _FakeSse();
    final live = LiveEvents(sseClient: () => fake, userId: () async => 5);
    unawaited(live.start());
    await tester.pump();
    final log = _ReloadLog();
    await tester.pumpWidget(
      ChangeNotifierProvider<LiveEvents>.value(
        value: live,
        child: _SlowBoard(log: log),
      ),
    );
    fake.open();

    fake.emit('costsheet.changed');
    await tester.pump(LiveRefresh.liveRefreshWindow);
    expect(log.started, 1);

    // Many changes while the (slow) reload runs: no second one at once…
    for (var i = 0; i < 5; i++) {
      fake.emit('costsheet.changed');
      await tester.pump(LiveRefresh.liveRefreshWindow);
    }
    expect(log.started, 1);
    expect(log.maxRunning, 1);

    // …and a single follow-up once it finishes.
    log.finish();
    await tester.pump();
    await tester.pump(LiveRefresh.liveRefreshWindow);
    expect(log.started, 2);
    log.finish();
    await tester.pump(const Duration(seconds: 2));
    expect(log.started, 2);
    expect(log.maxRunning, 1);

    // The board knew both were live refreshes; a direct call is not.
    final state = tester.state<_SlowBoardState>(find.byType(_SlowBoard));
    unawaited(state.reload());
    expect(log.quiet, [true, true, false]);
    log.finish();
    await tester.pump();
  });

  testWidgets('a board without LiveEvents just never refreshes', (
    tester,
  ) async {
    final loads = <DateTime>[];
    await tester.pumpWidget(_Board(loads: loads));
    await tester.pump(const Duration(seconds: 1));
    expect(loads, isEmpty);
  });
}
