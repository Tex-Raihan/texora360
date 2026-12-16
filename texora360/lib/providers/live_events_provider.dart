import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/api_config.dart';
import '../services/auth_storage.dart';
import '../services/sse_client.dart';

/// The app's live workflow feed (#1464): one standing SSE connection to
/// backend2's `GET /events`, subscribed to every workflow resource, so the
/// boards (cost sheets, the USN Pool and groups, bidding, quotations, POs,
/// the order book) refresh when anyone moves a record along — without a
/// reload. Boards listen through the [LiveRefresh] mixin
/// (`widgets/live_refresh.dart`).
///
/// - [changes] carries the resource of each `<resource>.changed` event
///   ("costsheet", "bidding_event", …; see backend2's
///   controllers/sse_publish.go).
/// - [reconnected] fires each time the connection comes back after a drop:
///   events from the gap are not replayed, so every board re-fetches.
///
/// The topic list asks for everything; backend2 silently leaves out the
/// topics the user may not see (a merchant gets `costsheet:owner:<me>`
/// rather than `costsheet:all`).
class LiveEvents extends ChangeNotifier {
  LiveEvents({SseClient Function()? sseClient, Future<int?> Function()? userId})
    : _newClient = sseClient ?? SseClient.new,
      _userId = userId ?? (() => AuthStorage.userId);

  final SseClient Function() _newClient;
  final Future<int?> Function() _userId;

  /// The resources whose list topic is open to every staff user.
  static const staffTopics = [
    'bidding_event',
    'bidding_offer',
    'bidding_invite',
    'bid_quotation',
    'uns_pool',
    'item_group',
    'uns_verification',
    'supplier',
    'material_request',
  ];

  /// The resources gated by the cost sheet's view.all / view.less: asked for
  /// as `<resource>:all` and as `<resource>:owner:<me>`.
  static const ownedTopics = ['costsheet', 'orderbook', 'poorderbook'];

  final _changes = StreamController<String>.broadcast();
  final _reconnected = StreamController<void>.broadcast();
  SseClient? _sse;
  StreamSubscription<SseEvent>? _sub;
  bool _opened = false;

  /// The resource of each `<resource>.changed` event.
  Stream<String> get changes => _changes.stream;

  /// Fires when the connection comes back after a drop (not on the first
  /// connection, when every board has just loaded anyway).
  Stream<void> get reconnected => _reconnected.stream;

  /// The topics to subscribe to, for user [userId] (null when unknown).
  static List<String> topicsFor(int? userId) => [
    for (final r in staffTopics) '$r:all',
    for (final r in ownedTopics) ...[
      '$r:all',
      if (userId != null) '$r:owner:$userId',
    ],
  ];

  /// Opens the connection. Safe to call more than once.
  Future<void> start() async {
    if (_sub != null) return;
    final topics = topicsFor(await _userId());
    if (_sub != null) return; // started meanwhile
    final sse = _sse = _newClient();
    _sub = sse
        .connect(
          apiUri('/events', {'topics': topics.join(',')}),
          onOpen: _onOpen,
        )
        .listen(_onEvent, onError: (_) {});
  }

  void _onOpen() {
    if (_opened) _reconnected.add(null);
    _opened = true;
  }

  void _onEvent(SseEvent event) {
    const suffix = '.changed';
    if (!event.event.endsWith(suffix)) return;
    _changes.add(event.event.substring(0, event.event.length - suffix.length));
  }

  /// Closes the connection (signing out); [start] opens a new one.
  void stop() {
    _sub?.cancel();
    _sub = null;
    _sse?.close();
    _sse = null;
    _opened = false;
  }

  @override
  void dispose() {
    stop();
    _changes.close();
    _reconnected.close();
    super.dispose();
  }
}
