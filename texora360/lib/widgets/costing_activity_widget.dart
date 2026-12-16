import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart'; // ← add
import 'icon_widgets.dart';

/// One stage in a [CostingActivityTimeline], e.g. "Created By" / Joybordhan /
/// 15 Oct 2026, 03:38 PM.
class CostingActivityStep {
  final String iconAsset;
  final String label;
  final String name;
  final String timestamp;

  const CostingActivityStep({
    required this.iconAsset,
    required this.label,
    required this.name,
    required this.timestamp,
  });
}

/// Horizontal stepper showing a cost sheet's approval trail.
class CostingActivityTimeline extends StatelessWidget {
  final String title;
  final List<CostingActivityStep> steps;
  final int completedThrough;

  /// Centers each step's label/name/timestamp under its icon instead of
  /// starting them at the step's left edge.
  final bool centerLabels;

  /// A fixed length for the line before the first step and after the last,
  /// so those steps sit near the ends and the rest of the width goes between
  /// the steps. Null (the default) shares the width equally.
  final double? endConnectorWidth;

  const CostingActivityTimeline({
    super.key,
    required this.title,
    required this.steps,
    this.completedThrough = 0,
    this.centerLabels = false,
    this.endConnectorWidth,
  });

  // ── Desktop (default) sizes ──────────────────────────────────
  static const double _iconSize = 44;
  static const double _lineThickness = 4;
  static const double _dotSize = 12;
  static const Color _activeColor = AppColors.statusApprovedText;
  static const double _stepWidth = 180;
  static const double _connectorWidth = 60;

  // ── Laptop sizes ─────────────────────────────────────────────
  static const double _iconSizeLaptop = 32;
  static const double _lineThicknessLaptop = 3;
  static const double _dotSizeLaptop = 9;
  static const double _stepWidthLaptop = 140;
  static const double _connectorWidthLaptop = 44;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // ── Resolve sizes ────────────────────────────────────────────
    final iconSize = isLaptop ? _iconSizeLaptop : _iconSize;
    final lineThickness = isLaptop ? _lineThicknessLaptop : _lineThickness;
    final dotSize = isLaptop ? _dotSizeLaptop : _dotSize;
    final stepWidth = isLaptop ? _stepWidthLaptop : _stepWidth;
    final connectorWidth = isLaptop ? _connectorWidthLaptop : _connectorWidth;

    final titleFont = isLaptop ? 13.0 : 16.0;
    final titleGap = isLaptop ? 16.0 : 24.0;
    final labelFont = isLaptop ? 12.0 : 14.0;
    final nameFont = isLaptop ? 11.0 : 14.0;
    final timestampFont = isLaptop ? 11.0 : 14.0;
    final iconLabelGap = isLaptop ? 8.0 : 10.0;
    final rowGap = isLaptop ? 2.0 : 4.0;

    final minWidth =
        stepWidth * steps.length +
        connectorWidth * (steps.length - 1) +
        2 * (endConnectorWidth ?? connectorWidth);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTextStyles.pageTitle.copyWith(fontSize: titleFont),
        ),
        SizedBox(height: titleGap),
        LayoutBuilder(
          builder: (context, constraints) {
            final fitsFlex = constraints.maxWidth >= minWidth;

            final row = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _connector(
                  active: completedThrough >= 0,
                  leadingDot: true,
                  fixedWidth: endConnectorWidth,
                  fitsFlex: fitsFlex,
                  iconSize: iconSize,
                  lineThickness: lineThickness,
                  dotSize: dotSize,
                  connectorWidth: connectorWidth,
                ),
                for (var i = 0; i < steps.length; i++) ...[
                  _StepIcon(
                    step: steps[i],
                    lineColor: i <= completedThrough
                        ? _activeColor
                        : AppColors.border,
                    // Not on the last step once everything is done: the
                    // line carries on through it to the end.
                    roundRightCap:
                        i == completedThrough && i != steps.length - 1,
                    centerLabels: centerLabels,
                    stepWidth: stepWidth,
                    iconSize: iconSize,
                    lineThickness: lineThickness,
                    labelFont: labelFont,
                    nameFont: nameFont,
                    timestampFont: timestampFont,
                    iconLabelGap: iconLabelGap,
                    rowGap: rowGap,
                  ),
                  _connector(
                    // The connector after the last step fills up too once
                    // every step is done, like the one before the first.
                    active:
                        i < completedThrough ||
                        (i == steps.length - 1 &&
                            completedThrough >= steps.length - 1),
                    // Same dot the line starts with, closing it once done.
                    trailingDot:
                        i == steps.length - 1 &&
                        completedThrough >= steps.length - 1,
                    fixedWidth: i == steps.length - 1
                        ? endConnectorWidth
                        : null,
                    fitsFlex: fitsFlex,
                    iconSize: iconSize,
                    lineThickness: lineThickness,
                    dotSize: dotSize,
                    connectorWidth: connectorWidth,
                  ),
                ],
              ],
            );

            if (fitsFlex) return row;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(width: minWidth, child: row),
            );
          },
        ),
      ],
    );
  }

  Widget _connector({
    required bool active,
    bool leadingDot = false,
    bool trailingDot = false,
    required bool fitsFlex,
    required double iconSize,
    required double lineThickness,
    required double dotSize,
    required double connectorWidth,
    double? fixedWidth,
  }) {
    final color = active ? _activeColor : AppColors.border;
    final line = SizedBox(
      height: iconSize,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          Center(
            child: Container(
              width: double.infinity,
              height: lineThickness,
              color: color,
            ),
          ),
          if (leadingDot)
            Container(
              width: dotSize,
              height: dotSize,
              decoration: const BoxDecoration(
                color: _activeColor,
                shape: BoxShape.circle,
              ),
            ),
          if (trailingDot)
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                width: dotSize,
                height: dotSize,
                decoration: const BoxDecoration(
                  color: _activeColor,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
    if (fixedWidth != null) return SizedBox(width: fixedWidth, child: line);
    return fitsFlex
        ? Expanded(child: line)
        : SizedBox(width: connectorWidth, child: line);
  }
}

class _StepIcon extends StatelessWidget {
  final CostingActivityStep step;
  final Color lineColor;
  final bool roundRightCap;
  final bool centerLabels;

  // ── Layout values passed from parent ────────────────────────────
  final double stepWidth;
  final double iconSize;
  final double lineThickness;
  final double labelFont;
  final double nameFont;
  final double timestampFont;
  final double iconLabelGap;
  final double rowGap;

  const _StepIcon({
    required this.step,
    required this.lineColor,
    required this.roundRightCap,
    this.centerLabels = false,
    required this.stepWidth,
    required this.iconSize,
    required this.lineThickness,
    required this.labelFont,
    required this.nameFont,
    required this.timestampFont,
    required this.iconLabelGap,
    required this.rowGap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: stepWidth,
      child: Column(
        crossAxisAlignment: centerLabels
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: iconSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: double.infinity,
                  height: lineThickness,
                  decoration: BoxDecoration(
                    color: lineColor,
                    borderRadius: roundRightCap
                        ? BorderRadius.horizontal(
                            right: Radius.circular(lineThickness / 2),
                          )
                        : null,
                  ),
                ),
                CircleAssetIconBadge(asset: step.iconAsset, size: iconSize),
              ],
            ),
          ),
          SizedBox(height: iconLabelGap),
          Text(
            step.label,
            textAlign: centerLabels ? TextAlign.center : TextAlign.left,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.tableData.copyWith(
              color: AppColors.textPrimary,
              fontSize: labelFont,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          SizedBox(height: rowGap),
          Text(
            step.name,
            textAlign: centerLabels ? TextAlign.center : TextAlign.left,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.tableData.copyWith(
              color: AppColors.textMuted,
              fontSize: nameFont,
              fontWeight: FontWeight.w500,
              height: 1.2,
            ),
          ),
          SizedBox(height: rowGap),
          Text(
            step.timestamp,
            textAlign: centerLabels ? TextAlign.center : TextAlign.left,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.tableData.copyWith(
              color: AppColors.textSecondary,
              fontSize: timestampFont,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
