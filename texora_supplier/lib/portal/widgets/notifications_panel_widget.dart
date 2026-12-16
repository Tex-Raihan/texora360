import 'package:flutter/material.dart';

import 'package:texora_supplier/portal/models/notification_item_model.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'dashboard_panel_widget.dart';

/// Dashboard "Notifications" panel: unread items get a blue dot and a
/// bold lead-in; read items are plain muted text.
class NotificationsPanelWidget extends StatelessWidget {
  const NotificationsPanelWidget({
    super.key,
    required this.items,
    this.height,
    this.onMarkAllRead,
    this.onTapItem,
  });

  final List<NotificationItem> items;
  final double? height;
  final VoidCallback? onMarkAllRead;
  final ValueChanged<NotificationItem>? onTapItem;

  @override
  Widget build(BuildContext context) {
    final compact = Responsive.isLaptop(context);
    final hasUnread = items.any((n) => !n.isRead);

    return DashboardPanelWidget(
      title: 'Notifications',
      height: height,
      action: _MarkAllReadButton(onTap: hasUnread ? onMarkAllRead : null),
      child: items.isEmpty
          ? SizedBox(
              height: 120,
              child: Center(
                child: Text(
                  'No notifications',
                  style: AppTextStyles.dashboardTableData.copyWith(
                    fontSize: compact ? 10 : null,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < items.length; i++)
                  _NotificationTile(
                    item: items[i],
                    compact: compact,
                    showDivider: i != items.length - 1,
                    onTap: onTapItem == null
                        ? null
                        : () => onTapItem!(items[i]),
                  ),
              ],
            ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.compact,
    required this.showDivider,
    this.onTap,
  });

  final NotificationItem item;
  final bool compact;
  final bool showDivider;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final unread = !item.isRead;
    final base = AppTextStyles.dashboardTableData.copyWith(
      fontSize: compact ? 10 : null,
      height: 1.4,
      color: unread ? AppColors.textBody : AppColors.textMuted,
    );

    return InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(vertical: compact ? 6 : 8),
        decoration: BoxDecoration(
          border: showDivider
              ? const Border(bottom: BorderSide(color: AppColors.border))
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (unread)
              Padding(
                padding: EdgeInsets.only(top: compact ? 4 : 5, right: 8),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: base,
                  children: [
                    if (item.title != null)
                      TextSpan(
                        text: '${item.title} ',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    TextSpan(text: item.message),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarkAllReadButton extends StatelessWidget {
  const _MarkAllReadButton({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final compact = Responsive.isLaptop(context);
    final enabled = onTap != null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text(
          'Mark all read',
          style: TextStyle(
            fontSize: compact ? 11 : 12,
            fontWeight: FontWeight.w500,
            color: enabled ? AppColors.primary : AppColors.textMuted,
            decoration: enabled ? TextDecoration.underline : null,
            decorationColor: AppColors.primary,
          ),
        ),
      ),
    );
  }
}
