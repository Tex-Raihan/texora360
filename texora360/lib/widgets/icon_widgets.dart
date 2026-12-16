import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:texora360/utility/responsive.dart';
import '../providers/notifications_provider.dart';
import '../theme/app_colors.dart';
import 'conversation_popup.dart';

/// Notification bell icon with a small red "unread" indicator dot,
/// used in the top bar's global icon cluster.
///
/// [hasUnread] left null (every real call site) reads live state from
/// [NotificationsProvider] instead of a fixed value, so the dot reflects
/// backend2's SSE-pushed notifications (see notifications_provider.dart)
/// without each of this widget's ~14 call sites needing to thread that
/// state through itself. Passing an explicit [hasUnread] (only the
/// widget-catalog demo page does) overrides that and shows a fixed value.
class NotificationIconButton extends StatelessWidget {
  final VoidCallback? onTap;
  final bool? hasUnread;

  const NotificationIconButton({super.key, this.onTap, this.hasUnread});

  @override
  Widget build(BuildContext context) {
    // 🆕 laptop → 16px icon; others → 22px icon. Container unchanged.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final iconSize = isLaptop ? 16.0 : 22.0;

    final unread =
        hasUnread ?? context.watch<NotificationsProvider>().hasUnread;
    return _CircleIconButton(
      onTap: onTap ?? () => context.read<NotificationsProvider>().markAllRead(),
      icon: Image.asset(
        'assets/icons/notification.png',
        width: iconSize,
        height: iconSize,
      ),
      badge: unread,
    );
  }
}

/// Chat bubble icon used in the top bar's global icon cluster.
class ChatIconButton extends StatelessWidget {
  final VoidCallback? onTap;

  /// Shows the unread dot (the supplier portal's dashboard sets it).
  final bool hasUnread;

  const ChatIconButton({super.key, this.onTap, this.hasUnread = false});

  @override
  Widget build(BuildContext context) {
    // 🆕 laptop → 16px icon; others → 22px icon. Container unchanged.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final iconSize = isLaptop ? 16.0 : 22.0;

    return _CircleIconButton(
      onTap: onTap ?? () => ConversationPopup.show(context),
      icon: Image.asset(
        'assets/icons/message.png',
        width: iconSize,
        height: iconSize,
      ),
      badge: hasUnread,
    );
  }
}

/// Settings gear sized and spaced like [NotificationIconButton] and
/// [ChatIconButton] so the three sit evenly in a page's top-bar cluster.
class SettingsIconButton extends StatelessWidget {
  final VoidCallback? onTap;

  const SettingsIconButton({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final iconSize = isLaptop ? 16.0 : 22.0;

    return _CircleIconButton(
      onTap: onTap,
      icon: Icon(
        Icons.settings_outlined,
        size: iconSize,
        color: AppColors.textPrimary,
      ),
      badge: false,
    );
  }
}

/// Small solid-blue circular "+" trigger, e.g. "Add PO" next to a section
/// title, or "add a size/color column" in a table header.
class SmallAddCircleButton extends StatelessWidget {
  final VoidCallback? onTap;
  final double size;

  const SmallAddCircleButton({super.key, this.onTap, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(Icons.add, size: size * 0.65, color: Colors.white),
        ),
      ),
    );
  }
}

/// Raised white circular badge for a flat PNG icon asset, e.g. each stage's
/// icon in a [CostingActivityTimeline] ("Created", "Submitted", "Approved"
/// ...). Opaque so it sits on top of a progress line drawn behind it,
/// hiding the segment underneath rather than leaving a gap on either side.
class CircleAssetIconBadge extends StatelessWidget {
  final String asset;
  final double size;
  final double iconPadding;

  const CircleAssetIconBadge({
    super.key,
    required this.asset,
    this.size = 44,
    this.iconPadding = 10,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(iconPadding),
      decoration: BoxDecoration(
        color: AppColors.timelineIconBg,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.timelineIconBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: AppColors.timelineIconShadow,
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Image.asset(asset, fit: BoxFit.contain),
    );
  }
}

/// Small message icon with an "unread"-style red dot, e.g. a section
/// header's comment affordance or an [AddTableRowsDialog] row's Action cell.
class FeedbackDotIcon extends StatelessWidget {
  final VoidCallback? onTap;
  final double size;

  /// Overrides [size] for the icon's height when it is not square (the item
  /// popup header draws it 18.61 × 17). Null keeps it square.
  final double? height;

  const FeedbackDotIcon({super.key, this.onTap, this.size = 16, this.height});

  @override
  Widget build(BuildContext context) {
    final icon = Stack(
      clipBehavior: Clip.none,
      children: [
        Image.asset(
          'assets/icons/message.png',
          width: size,
          height: height ?? size,
          fit: BoxFit.contain,
          color: AppColors.textSecondary,
        ),
        Positioned(
          top: -2,
          right: -2,
          child: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.notificationDot,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ],
    );
    return onTap == null ? icon : InkWell(onTap: onTap, child: icon);
  }
}

/// Small red delete/trash trigger, e.g. removing a row from an
/// [AddTableRowsDialog].
class DeleteIconButton extends StatelessWidget {
  final VoidCallback? onTap;
  final double size;

  /// Draws the trash icon in white on a red circle (32px, 6px padding).
  final bool filled;

  const DeleteIconButton({
    super.key,
    this.onTap,
    this.size = 18,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    if (filled) {
      return InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Opacity(
          opacity: onTap == null ? 0.35 : 1,
          child: Container(
            width: 32,
            height: 32,
            padding: const EdgeInsets.all(6),
            decoration: const BoxDecoration(
              color: Color(0xFFFF383C),
              shape: BoxShape.circle,
            ),
            child: Image.asset('assets/icons/delete.png', color: Colors.white),
          ),
        ),
      );
    }
    return InkWell(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.35 : 1,
        child: Image.asset(
          'assets/icons/delete.png',
          width: size,
          height: size,
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  final VoidCallback? onTap;
  final Widget icon;
  final bool badge;

  const _CircleIconButton({
    required this.onTap,
    required this.icon,
    required this.badge,
  });

  @override
  Widget build(BuildContext context) {
    // 🆕 Laptop (1024-1440) → tighter 32×32 box so icons in the top bar
    //    cluster closer together. Other breakpoints → original 44×44.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final boxSize = isLaptop ? 32.0 : 44.0;

    // 🆕 Badge position scales with the box on laptop.
    final badgeTop = isLaptop ? 5.0 : 10.0;
    final badgeRight = isLaptop ? 5.0 : 11.0;

    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: boxSize,
          height: boxSize,
          child: Stack(
            alignment: Alignment.center,
            children: [
              icon,
              if (badge)
                Positioned(
                  top: badgeTop,
                  right: badgeRight,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.notificationDot,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
