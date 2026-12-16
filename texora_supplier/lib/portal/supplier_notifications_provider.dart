import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora_supplier/portal/models/notification_item_model.dart';

final SupplierNotificationsProvider supplierNotifications =
    SupplierNotificationsProvider();

class SupplierNotificationsProvider extends ChangeNotifier {
  final FetchApi _api = FetchApi();
  Timer? _timer;
  bool _loading = false;
  List<NotificationItem> _items = [];
  List<NotificationItem> get items => List.unmodifiable(_items);
  bool get hasUnread => _items.any((n) => !n.isRead);

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_timer == null) start();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 5), (_) => refresh());
    Future.microtask(refresh);
  }

  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final response = await _api.fetchMySupplierNotifications();
      _items = [
        for (final row in (response['items'] as List? ?? []))
          NotificationItem(
            id: row['id'] as String,
            title: row['title'] as String?,
            message: row['message'] as String? ?? '',
            createdAt: DateTime.parse(row['createdAt'] as String).toLocal(),
            isRead: row['isRead'] == true,
          ),
      ];
      notifyListeners();
    } catch (_) {
      // Polling retries after sign-in or temporary network failure.
    } finally {
      _loading = false;
    }
  }

  Future<void> markAllRead() async {
    try {
      await _api.markMySupplierNotificationsRead();
      await refresh();
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    _api.close();
    super.dispose();
  }
}
