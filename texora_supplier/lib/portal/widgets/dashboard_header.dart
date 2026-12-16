import 'package:flutter/material.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora_supplier/portal/widgets/supplier_notification_button.dart';

class DashboardHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool? hasUnreadNotifications;
  final bool hasUnreadChat;
  final VoidCallback? onNotificationTap;
  final VoidCallback? onChatTap;

  const DashboardHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.hasUnreadNotifications,
    this.hasUnreadChat = false,
    this.onNotificationTap,
    this.onChatTap,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: title),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTextStyles.sectionTitle.copyWith(
                  fontSize: isLaptop ? 12 : 14,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        // Left unset, the bell follows the portal's own notifications
        // (SupplierNotificationsProvider), not the staff app's feed.
        hasUnreadNotifications == null && onNotificationTap == null
            ? const SupplierNotificationButton()
            : NotificationIconButton(
                hasUnread: hasUnreadNotifications,
                onTap: onNotificationTap,
              ),
        SizedBox(width: isLaptop ? 4 : 8),
        ChatIconButton(hasUnread: hasUnreadChat, onTap: onChatTap),
      ],
    );
  }
}
