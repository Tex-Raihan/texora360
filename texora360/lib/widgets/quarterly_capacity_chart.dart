import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/quarter_capacity_model.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart';

class QuarterlyCapacityChart extends StatelessWidget {
  final List<QuarterCapacityData> data;

  const QuarterlyCapacityChart({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final resolvedHeight = isLaptop ? 320.0 : 411.0;
    final resolvedPadding = isLaptop ? 12.0 : 16.0;
    // Laptop: no cap. Up to ~1484 the half-width column is narrower than
    // the old 560 cap anyway, so the 1440 design is unchanged; above it
    // the card fills its column instead of leaving a strip of background
    // beside it.
    final resolvedMaxWidth = isLaptop ? double.infinity : 786.0;
    final titleFontSize = isLaptop ? 14.0 : 18.0;
    final legendFontSize = isLaptop ? 10.0 : 12.0;
    final legendDotSize = isLaptop ? 8.0 : 10.0;
    final headerGap = isLaptop ? 12.0 : 20.0;

    return Container(
      width: double.infinity,
      height: resolvedHeight,
      constraints: BoxConstraints(maxWidth: resolvedMaxWidth),
      padding: EdgeInsets.all(resolvedPadding),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(9),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── HEADER (title + legend) ──
          LayoutBuilder(
            builder: (context, constraints) {
              final bool isSmallScreen =
                  !isLaptop && constraints.maxWidth < 600;

              if (isSmallScreen) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Capacity Trend (Quarterly) - vs Last Year',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.pageTitle.copyWith(
                        fontSize: titleFontSize,
                        height: 1.2,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _LegendDot(
                          color: AppColors.chartConfirmed,
                          label: 'Confirmed',
                          fontSize: legendFontSize,
                          dotSize: legendDotSize,
                        ),
                        _LegendDot(
                          color: AppColors.chartProjectionLight,
                          label: 'Projection',
                          fontSize: legendFontSize,
                          dotSize: legendDotSize,
                        ),
                        _LegendDot(
                          color: AppColors.chartOpenRed,
                          label: 'Open',
                          fontSize: legendFontSize,
                          dotSize: legendDotSize,
                        ),
                      ],
                    ),
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      'Capacity Trend (Quarterly) - vs Last Year',
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.pageTitle.copyWith(
                        fontSize: titleFontSize,
                        height: 1.2,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  _LegendDot(
                    color: AppColors.chartConfirmed,
                    label: 'Confirmed',
                    fontSize: legendFontSize,
                    dotSize: legendDotSize,
                  ),
                  SizedBox(width: isLaptop ? 8 : 14),
                  _LegendDot(
                    color: AppColors.chartProjectionLight,
                    label: 'Projection',
                    fontSize: legendFontSize,
                    dotSize: legendDotSize,
                  ),
                  SizedBox(width: isLaptop ? 8 : 14),
                  _LegendDot(
                    color: AppColors.chartOpenRed,
                    label: 'Open',
                    fontSize: legendFontSize,
                    dotSize: legendDotSize,
                  ),
                ],
              );
            },
          ),

          SizedBox(height: headerGap),

          // ── QUARTER CARDS ──
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final double spacing = isLaptop ? 8.0 : 12.0;
                final bool isSmallScreen =
                    !isLaptop && constraints.maxWidth < 600;

                if (isSmallScreen) {
                  final double cardWidth = (constraints.maxWidth - spacing) / 2;

                  return SingleChildScrollView(
                    child: Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: [
                        for (final quarter in data)
                          SizedBox(
                            width: cardWidth,
                            child: _QuarterCard(
                              data: quarter,
                              isLaptop: isLaptop,
                              // Inside a scroll view there is no height to
                              // fill — size to content instead.
                              fillHeight: false,
                            ),
                          ),
                      ],
                    ),
                  );
                }

                final double cardWidth =
                    (constraints.maxWidth - spacing * (data.length - 1)) /
                    data.length;

                return Row(
                  // 🆕 stretch → all 4 cards share the same height, so their bottom
                  //    cards sit at the same Y position.
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < data.length; i++) ...[
                      if (i > 0) SizedBox(width: spacing),
                      SizedBox(
                        width: cardWidth,
                        child: _QuarterCard(data: data[i], isLaptop: isLaptop),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// 🆕 _QuarterCard widget — this was missing from the last paste.
class _QuarterCard extends StatefulWidget {
  final QuarterCapacityData data;
  final bool isLaptop;

  /// Stretch to the row's height (side-by-side layout). False in the
  /// small-screen Wrap, whose scroll view gives unbounded height.
  final bool fillHeight;

  const _QuarterCard({
    required this.data,
    required this.isLaptop,
    this.fillHeight = true,
  });

  @override
  State<_QuarterCard> createState() => _QuarterCardState();
}

class _QuarterCardState extends State<_QuarterCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final bool isActive = widget.data.isSelected || _isHovered;

    final isLaptop = widget.isLaptop;
    final cardPadding = isLaptop ? 6.0 : 12.0;
    final donutSize = isLaptop ? 110.0 : 140.0;
    final quarterFontSize = isLaptop ? 12.0 : 18.0;
    final monthsFontSize = isLaptop ? 9.0 : 12.0;
    final availableFontSize = isLaptop ? 9.0 : 12.0;
    final utilizationFontSize = isLaptop ? 12.0 : 18.0;
    final utilizationLabelFontSize = isLaptop ? 9.0 : 14.0;
    final bottomValueFontSize = isLaptop ? 9.0 : 12.0;
    final bottomYearFontSize = isLaptop ? 8.0 : 10.0;
    final bottomDetailsFontSize = isLaptop ? 9.0 : 12.0;
    final comparisonColor = switch (widget.data.comparisonPositive) {
      true => AppColors.chartConfirmed,
      false => const Color(0xFFE50000),
      null => AppColors.textSecondary,
    };

    return MouseRegion(
      onEnter: (_) {
        setState(() => _isHovered = true);
      },
      onExit: (_) {
        setState(() => _isHovered = false);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: widget.fillHeight ? double.infinity : null,
        padding: EdgeInsets.all(cardPadding),
        decoration: BoxDecoration(
          color: isActive ? AppColors.cardSelectedBg : AppColors.surface,
          borderRadius: BorderRadius.circular(isLaptop ? 6 : 8),
          border: Border.all(
            color: isActive ? AppColors.cardSelectedBorder : AppColors.border,
            width: 1,
          ),
        ),
        child: Column(
          // 🆕 laptop → start (all extra space drops to the bottom via
          //    the Spacer below the sub card); desktop → original
          //    spaceBetween.
          mainAxisAlignment: isLaptop
              ? MainAxisAlignment.start
              : MainAxisAlignment.spaceBetween,
          children: [
            // ── Header ──
            Column(
              children: [
                Text(
                  widget.data.quarter,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: quarterFontSize,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: isLaptop ? 2 : 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        widget.data.monthsRange,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: monthsFontSize,
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    SizedBox(width: isLaptop ? 4 : 8),
                    Icon(
                      Icons.arrow_drop_down,
                      size: isLaptop ? 12 : 20,
                      color: const Color(0xFF3E3E3E),
                    ),
                  ],
                ),
                SizedBox(height: isLaptop ? 2 : 4),
                Text(
                  widget.data.availableText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: availableFontSize,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),

            // 🆕 laptop-only FIXED gap: header → donut. Anchors donut
            //    at this Y position — changing the sub-card gap below
            //    won't move it.
            if (isLaptop) const SizedBox(height: 20),

            // ── Donut (fixed position, anchored by the fixed gap above) ──
            SizedBox(
              width: donutSize,
              height: donutSize,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: Size(donutSize, donutSize),
                    painter: _DonutChartPainter(
                      confirmed: widget.data.confirmedPercentage,
                      projection: widget.data.projectionPercentage,
                      open: widget.data.openPercentage,
                      strokeWidth: isLaptop ? 9 : 13,
                    ),
                  ),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${widget.data.utilizationPercentage}%',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: utilizationFontSize,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'Utilization',
                        style: TextStyle(
                          fontSize: utilizationLabelFontSize,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 🆕 laptop-only FIXED gap: donut → sub card. Change THIS
            //    number to move ONLY the sub card (donut stays put).
            if (isLaptop) const SizedBox(height: 24),

            // ── Bottom metric card ──
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                vertical: isLaptop ? 4 : 6,
                horizontal: 4,
              ),
              decoration: BoxDecoration(
                color: isActive ? Colors.transparent : AppColors.surface,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AppColors.border.withOpacity(0.6)),
              ),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (widget.data.comparisonPositive != null)
                          Icon(
                            widget.data.comparisonPositive!
                                ? Icons.arrow_drop_up
                                : Icons.arrow_drop_down,
                            size: isLaptop ? 11 : 14,
                            color: comparisonColor,
                          ),
                        Text(
                          widget.data.comparisonValue,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: bottomValueFontSize,
                            fontWeight: FontWeight.w500,
                            color: comparisonColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.data.comparisonYear,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: bottomYearFontSize,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.data.comparisonDetails,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: bottomDetailsFontSize,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textLabel,
                    ),
                  ),
                ],
              ),
            ),
            if (isLaptop) const Spacer(),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final double fontSize;
  final double dotSize;

  const _LegendDot({
    required this.color,
    required this.label,
    required this.fontSize,
    required this.dotSize,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: dotSize, height: dotSize, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: fontSize, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final double confirmed;
  final double projection;
  final double open;
  final double strokeWidth;

  _DonutChartPainter({
    required this.confirmed,
    required this.projection,
    required this.open,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );

    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    const double gapAngle = 0.05;

    // Shares can be 0 (an empty quarter) or add up past 1 (an over-booked
    // quarter: confirmed alone can exceed capacity), so draw each segment
    // as its part of the total, and a plain track when there's nothing.
    final segments = [
      (confirmed.clamp(0.0, double.infinity), AppColors.chartConfirmed),
      (projection.clamp(0.0, double.infinity), AppColors.chartProjectionLight),
      (open.clamp(0.0, double.infinity), AppColors.chartOpenRed),
    ].where((s) => s.$1 > 0.0001).toList();
    final total = segments.fold<double>(0, (sum, s) => sum + s.$1);

    if (total == 0) {
      paint.color = AppColors.border;
      canvas.drawArc(rect, 0, 2 * math.pi, false, paint);
      return;
    }

    final scale = total > 1 ? 1 / total : 1.0;
    final gap = segments.length > 1 ? gapAngle : 0.0;
    double startAngle = -math.pi / 2;
    for (final (share, color) in segments) {
      final sweep = 2 * math.pi * share * scale - gap;
      if (sweep > 0) {
        paint.color = color;
        canvas.drawArc(rect, startAngle, sweep, false, paint);
      }
      startAngle += sweep + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) =>
      oldDelegate.confirmed != confirmed ||
      oldDelegate.projection != projection ||
      oldDelegate.open != open ||
      oldDelegate.strokeWidth != strokeWidth;
}
