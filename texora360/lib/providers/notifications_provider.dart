import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../config/api_config.dart';
import '../services/sse_client.dart';

/// Holds the live, in-session notification feed pushed over SSE from
/// backend2's GET /events/notifications (see backend2/controllers/
/// sse_controller.go). Follows the same ChangeNotifier-per-concern
/// convention as [BuyerListNotifier], but unlike it, this one owns a
/// standing connection rather than one-shot fetches — see
/// backend2/docs/sse.md for why a personal SSE feed is the deliberate
/// exception to this codebase's usual "no polling, no websocket/SSE" rule.
///
/// There is no backend2 `Notification` table (a deliberate scope decision —
/// see docs/sse.md): [items]/[hasUnread] only reflect events received while
/// this provider is alive this session, not a backlog from before the app
/// was opened or before the user last signed in.
class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider({SseClient? sseClient})
    : _sse = sseClient ?? SseClient();

  final SseClient _sse;
  StreamSubscription<SseEvent>? _sub;

  final List<Map<String, dynamic>> items = [];
  bool hasUnread = false;

  /// Opens the SSE connection. Safe to call more than once — only the first
  /// call actually subscribes.
  void start() {
    if (_sub != null) return;
    _sub = _sse.connect(apiUri('/events/notifications')).listen((evt) {
      if (evt.event != 'notification') return;
      try {
        final data = jsonDecode(evt.data) as Map<String, dynamic>;
        items.insert(0, data);
        hasUnread = true;
        notifyListeners();
      } catch (_) {
        // Malformed payload — ignore rather than crash the listener.
      }
    });
  }

  void markAllRead() {
    if (!hasUnread) return;
    hasUnread = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _sse.close();
    super.dispose();
  }
}
