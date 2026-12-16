import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../providers/app_state_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart'; // 🆕 ADDED

/// Breadcrumb trail, e.g. "Dashboard > Order Book", with the final crumb
/// highlighted as the active page.
///
/// Pass [routes] to make earlier crumbs tappable: `routes[i]` is where
/// `crumbs[i]` navigates when tapped. Leave an entry `null` (or omit
/// [routes] entirely) to keep that crumb as plain text — the final crumb is
/// always plain text regardless of [routes], since it's the current page.
///
/// Laptop (1024-1440): crumb font 10px, chevron 10px, active w500.
/// Other breakpoints: unchanged (13/14px, chevron 14px).
class Breadcrumb extends StatelessWidget {
  final List<String> crumbs;
  final List<String?>? routes;
  final ValueChanged<int>? onCrumbTap;

  const Breadcrumb({
    super.key,
    required this.crumbs,
    this.routes,
    this.onCrumbTap,
  });

  @override
  Widget build(BuildContext context) {
    // 🆕 CHANGED: laptop (1024-1440) → crumb font 10px, chevron 10px.
    //    Other breakpoints keep their original AppTextStyles values.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final children = <Widget>[];
    for (var i = 0; i < crumbs.length; i++) {
      final isLast = i == crumbs.length - 1;
      // The last crumb is normally plain text (it's the current page), but
      // an explicit route for it is honored — e.g. a details page's parent
      // list crumb, which is also its last crumb when there's no separate
      // "current page" crumb after it.
      final route = routes == null || i >= routes!.length
          ? null
          : routes![i];

      // 🆕 laptop → 10px; active also w500. Non-laptop → null override,
      //    so the original AppTextStyles values stay untouched.
      final crumbStyle = isLast
          ? AppTextStyles.breadcrumbActive.copyWith(
              fontSize: isLaptop ? 10 : null,
              fontWeight: isLaptop ? FontWeight.w500 : null,
            )
          : AppTextStyles.breadcrumb.copyWith(fontSize: isLaptop ? 10 : null);

      Widget crumb = Text(crumbs[i], style: crumbStyle);
      if (route != null || (onCrumbTap != null && !isLast)) {
        crumb = InkWell(
          onTap: () async {
            if (route != null) {
              final guard = context
                  .read<AppStateProvider>()
                  .unsavedChangesGuard;
              if (guard != null) {
                final canLeave = await guard();
                if (!canLeave || !context.mounted) return;
              }
              context.go(route);
            } else {
              onCrumbTap!(i);
            }
          },
          borderRadius: BorderRadius.circular(4),
          child: crumb,
        );
      }
      children.add(crumb);

      if (!isLast) {
        children.add(
          // 🆕 laptop → chevron 10px; others → 14px.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: Icon(
              Icons.chevron_right,
              size: isLaptop ? 10 : 14,
              color: AppColors.textSecondary,
            ),
          ),
        );
      }
    }
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}
