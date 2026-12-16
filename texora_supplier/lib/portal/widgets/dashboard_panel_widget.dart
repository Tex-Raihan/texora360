import 'package:flutter/material.dart';

import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';

/// White rounded dashboard panel with a title row (and an optional [action]
/// on the right, e.g. [DashboardViewAllButton]) above [child].
///
/// Give it a [height] for a fixed-height panel (the content then scrolls);
/// leave it null and the panel is as tall as its content.
class DashboardPanelWidget extends StatelessWidget {
  const DashboardPanelWidget({
    super.key,
    required this.title,
    required this.child,
    this.action,
    this.height,
  });

  final String title;
  final Widget child;
  final Widget? action;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final padding = isLaptop ? 12.0 : 16.0;
    final headerHeight = isLaptop ? 30.0 : 34.0;
    final gap = isLaptop ? 8.0 : 12.0;

    return Container(
      width: double.infinity,
      height: height,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            offset: Offset(0, 2),
            blurRadius: 6,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: height == null ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: headerHeight,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.sectionTitle.copyWith(
                      fontSize: isLaptop ? 14 : 18,
                      fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
                      color: const Color(0xFF2F2F2F),
                    ),
                  ),
                ),
                ?action,
              ],
            ),
          ),
          SizedBox(height: gap),
          if (height == null)
            child
          else
            Expanded(child: SingleChildScrollView(child: child)),
        ],
      ),
    );
  }
}

/// The "View All" text button at the right of a dashboard panel's title.
class DashboardViewAllButton extends StatelessWidget {
  const DashboardViewAllButton({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: isLaptop ? 66 : 78,
        height: isLaptop ? 30 : 34,
        alignment: Alignment.center,
        child: Text(
          'View All',
          style: TextStyle(
            fontSize: isLaptop ? 12 : 14,
            height: 1.2,
            fontWeight: FontWeight.w500,
            color: AppColors.buttonBg,
          ),
        ),
      ),
    );
  }
}
