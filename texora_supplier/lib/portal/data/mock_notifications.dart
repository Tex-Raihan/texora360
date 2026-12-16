import 'package:texora_supplier/portal/models/notification_item_model.dart';

DateTime _ago(int minutes) =>
    DateTime.now().subtract(Duration(minutes: minutes));

// Sample data until the notifications API / SSE stream is connected.
final List<NotificationItem> mockNotifications = [
  NotificationItem(
    id: 'n1',
    title: 'Bid invitation.',
    message:
        'OTN-245602 Snap Button opens in 5 hours. Link also sent to bids@etasia.com.',
    createdAt: _ago(5),
  ),
  NotificationItem(
    id: 'n2',
    title: 'Price approved.',
    message:
        'Metal Hook at \$0.19 was approved by management. Confirmation email sent.',
    createdAt: _ago(40),
  ),
  NotificationItem(
    id: 'n3',
    title: 'New booking.',
    message: 'BK-1219 for 9,500 pcs is ready for your PI.',
    createdAt: _ago(90),
  ),
  NotificationItem(
    id: 'n4',
    title: 'Bid invitation.',
    message:
        'OTN-245602 Snap Button opens in 5 hours. Link also sent to bids@etasia.com.',
    createdAt: _ago(180),
  ),
  NotificationItem(
    id: 'n5',
    title: 'Price approved.',
    message:
        'Metal Hook at \$0.19 was approved by management. Confirmation email sent.',
    createdAt: _ago(300),
  ),
  NotificationItem(
    id: 'n6',
    message: 'LC-245543 was accepted by the issuing bank.',
    createdAt: _ago(600),
    isRead: true,
  ),
];
