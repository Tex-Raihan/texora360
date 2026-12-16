import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../config/api_config.dart';
import '../services/sse_client.dart';

/// Mixes standing SSE list-sync into a per-page [ChangeNotifier], generalizing
/// the pattern this codebase's `NotificationsProvider` already uses for its
/// app-wide feed — but scoped to one page's lifetime (start in the host's
/// constructor, stop in its `dispose()`), like `BuyerListNotifier` already is
/// for its one-shot fetches.
///
/// Backend counterpart: backend2/controllers/sse_publish.go's
/// `publishResourceChange`, which emits `{"action","id","data"}` envelopes on
/// `"<resource>.changed"` events. A host class implements [eventName]/[topic]/
/// [fromJson]/[idOf] and reads/writes [items] as its backing list (typically
/// re-exposed under a more specific public name — see
/// `BuyerListNotifier.buyers`).
///
/// A mixin (not an abstract base class) so a host can still extend
/// `ChangeNotifier` directly — `ChangeNotifierProvider` needs the concrete
/// runtime type, and Dart's single-inheritance rule would otherwise force
/// every future live-list notifier through one shared class hierarchy.
mixin LiveListSync<T> on ChangeNotifier {
  SseClient? _sse;
  StreamSubscription<SseEvent>? _sub;

  /// The live list. Hosts read/write this directly (typically in their own
  /// fetch()) and usually re-expose it under a more specific getter name.
  List<T> items = [];

  /// The SSE `event:` name this resource publishes, e.g. `"buyer.changed"`.
  String get eventName;

  /// The topic to request from `GET /events?topics=...`, e.g. `"buyer:all"`.
  String get topic;

  T fromJson(Map<String, dynamic> json);
  Object idOf(T item);

  /// Opens the SSE connection. Safe to call more than once — only the first
  /// call actually subscribes. Call from the host's constructor.
  void startLiveSync({SseClient? sseClient}) {
    if (_sub != null) return;
    _sse = sseClient ?? SseClient();
    _sub = _sse!.connect(apiUri('/events', {'topics': topic})).listen(_onEvent);
  }

  void _onEvent(SseEvent evt) {
    if (evt.event != eventName) return;
    try {
      final envelope = jsonDecode(evt.data) as Map<String, dynamic>;
      final action = envelope['action'] as String?;
      final id = envelope['id'];
      switch (action) {
        case 'create':
          final data = envelope['data'] as Map<String, dynamic>?;
          if (data == null) return;
          items = [...items, fromJson(data)];
        case 'update':
        case 'patch':
          final data = envelope['data'] as Map<String, dynamic>?;
          if (data == null) return;
          final updated = fromJson(data);
          items = [
            for (final it in items) if (idOf(it) == id) updated else it,
          ];
        case 'delete':
          items = items.where((it) => idOf(it) != id).toList();
        default:
          return; // unrecognized action — ignore rather than guess
      }
      notifyListeners();
    } catch (_) {
      // Malformed payload — ignore rather than crash the listener, same
      // convention as NotificationsProvider.
    }
  }

  /// Stops reconnecting and releases the SSE connection. Call from the
  /// host's `dispose()`.
  void stopLiveSync() {
    _sub?.cancel();
    _sub = null;
    _sse?.close();
    _sse = null;
  }
}
