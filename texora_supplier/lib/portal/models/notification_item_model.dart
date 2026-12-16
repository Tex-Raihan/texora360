/// One row in the dashboard "Notifications" panel.
class NotificationItem {
  final String id;

  /// Bold lead-in, e.g. "Bid invitation." Null for plain messages.
  final String? title;
  final String message;
  final DateTime createdAt;
  final bool isRead;

  const NotificationItem({
    required this.id,
    this.title,
    required this.message,
    required this.createdAt,
    this.isRead = false,
  });

  NotificationItem copyWith({bool? isRead}) => NotificationItem(
    id: id,
    title: title,
    message: message,
    createdAt: createdAt,
    isRead: isRead ?? this.isRead,
  );
}
