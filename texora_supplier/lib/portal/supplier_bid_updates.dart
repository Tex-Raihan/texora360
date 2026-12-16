import 'dart:async';
import 'dart:convert';
import 'package:texora360/config/api_config.dart';
import 'package:texora360/services/sse_client.dart';

/// Personal authenticated feed; polling remains the reconnect fallback.
class SupplierBidUpdates {
  SupplierBidUpdates({SseClient? client}) : _client = client ?? SseClient();

  final SseClient _client;
  StreamSubscription<SseEvent>? _subscription;
  void start(
    void Function(Map<String, dynamic>) onState, {
    void Function()? onOpen,
  }) {
    _subscription?.cancel();
    _subscription = _client
        .connect(
          apiUri('/supplier-portal/notifications/events'),
          onOpen: onOpen,
        )
        .listen((event) {
          if (event.event != 'notification') return;
          try {
            final data = jsonDecode(event.data);
            if (data is Map<String, dynamic> &&
                data['kind'] == 'supplier_bid.state')
              onState(data);
          } catch (_) {}
        }, onError: (_) {});
  }

  void close() {
    _subscription?.cancel();
    _client.close();
  }
}
