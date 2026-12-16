import 'package:flutter/material.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';

/// Put the jacket image from Figma here. If the file is missing, a
/// placeholder icon is shown instead.
const String kStyleThumbAsset = 'assets/images/style_thumb.png';

/// The four top-bar tabs, in order. Set a route when its page exists
/// (null = the tab does nothing yet).
const List<({String label, int count, String? route})> costingReviewTabs = [
  (label: 'Pending List', count: 24, route: '/dev/costing-review/pending'),
  (label: 'Re-submitted', count: 24, route: '/dev/costing-review/resubmitted'),
  (label: 'Approved List', count: 24, route: '/dev/costing-review/approved'),
  (label: 'Send Back List', count: 24, route: '/dev/costing-review/send-back'),
];

/// Table cell text: Inter, w500, 12px, line-height 120%, letter-spacing 0.
TextStyle get costingCellStyle => AppTextStyles.tableData.copyWith(
  fontWeight: FontWeight.w500,
  fontSize: 12,
  height: 1.2,
  letterSpacing: 0,
  color: AppColors.textPrimary,
);

class CostingBadge extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;

  const CostingBadge(this.label, this.bg, this.fg, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        label,
        style: AppTextStyles.statusPillText.copyWith(color: fg),
      ),
    );
  }
}

class CostingStyleThumb extends StatelessWidget {
  const CostingStyleThumb({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 24,
      height: 30,
      child: Image.asset(
        kStyleThumbAsset,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Icon(
          Icons.checkroom_outlined,
          size: 20,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

/// Top-bar tab: solid blue with a white count pill when [active], grey with
/// a darker grey count pill otherwise.
class CostingTabPill extends StatelessWidget {
  final String label;
  final int count;
  final bool active;
  final bool isLaptop;
  final VoidCallback? onTap;

  const CostingTabPill({
    super.key,
    required this.label,
    required this.count,
    required this.isLaptop,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : AppColors.textPrimary;
    final radius = BorderRadius.circular(isLaptop ? 4 : 6);

    return Material(
      color: active ? AppColors.primary : AppColors.buttonSecondaryBg,
      borderRadius: radius,
      child: InkWell(
         borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: isLaptop ? 8 : 11,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppTextStyles.tableData.copyWith(
                  color: fg,
                  fontSize: isLaptop ? 12 : 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: active ? Colors.white : AppColors.border,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: AppTextStyles.tableData.copyWith(
                    color: active ? AppColors.primary : AppColors.textPrimary,
                    fontSize: isLaptop ? 10 : 12,
                    fontWeight: FontWeight.w600,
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