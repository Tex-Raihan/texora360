import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:texora_supplier/portal/supplier_notifications_provider.dart';
import 'package:texora360/widgets/icon_widgets.dart';

/// The portal's notification bell: the shared [NotificationIconButton], fed
/// from [SupplierNotificationsProvider] instead of the staff app's SSE
/// feed, so its dot matches the dashboard's Notifications panel.
class SupplierNotificationButton extends StatelessWidget {
  const SupplierNotificationButton({super.key});

  @override
  Widget build(BuildContext context) {
    final notifications = context.watch<SupplierNotificationsProvider>();
    return NotificationIconButton(
      hasUnread: notifications.hasUnread,
      onTap: notifications.markAllRead,
    );
  }
}
