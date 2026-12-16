import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart';

/// Reusable donut KPI card for dashboard metrics such as PCD and Shipment.
class DashboardKpiDonutCard extends StatelessWidget {
  const DashboardKpiDonutCard({
    super.key,
    required this.title,
    required this.percentage,
    required this.primaryLabel,
    required this.primaryValue,
    required this.secondaryLabel,
    required this.secondaryValue,
    this.primaryColor = AppColors.kpiOnTime,
    this.secondaryColor = AppColors.kpiDelayed,
    this.height,
  });

  final String title;
  final int percentage;
  final String primaryLabel;
  final String primaryValue;
  final String secondaryLabel;
  final String secondaryValue;
  final Color primaryColor;
  final Color secondaryColor;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final chartHeight = isLaptop ? 119.0 : 120.0;
    return _DashboardKpiCard(
      height: height,
      compact: isLaptop,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTextStyles.sectionTitle.copyWith(
              fontSize: isLaptop ? 14 : 18,
              fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
          SizedBox(height: isLaptop ? 8 : 24),
          SizedBox(
            width: double.infinity,
            height: chartHeight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 292,
                height: 120,
                child: Row(
                  children: [
                    _DonutChart(
                      diameter: 120,
                      strokeWidth: 14,
                      segments: [
                        _DonutSegment(
                          value: percentage.toDouble(),
                          color: primaryColor,
                        ),
                        _DonutSegment(
                          value: (100 - percentage).toDouble(),
                          color: secondaryColor,
                        ),
                      ],
                      center: Text(
                        '$percentage%',
                        style: AppTextStyles.statCardValueLarge.copyWith(
                          fontSize: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _KpiLegendRow(
                            color: primaryColor,
                            label: primaryLabel,
                            value: primaryValue,
                          ),
                          const SizedBox(height: 12),
                          _KpiLegendRow(
                            color: secondaryColor,
                            label: secondaryLabel,
                            value: secondaryValue,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A dashboard card which displays a risk donut and its reusable legend data.
class DashboardRiskBreakdownCard extends StatelessWidget {
  const DashboardRiskBreakdownCard({
    super.key,
    this.title = 'Pending Task Risk Breakdown',
    required this.items,
    this.height,
  });

  final String title;
  final List<DashboardKpiLegendItem> items;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final chartHeight = isLaptop ? 119.0 : 120.0;
    return _DashboardKpiCard(
      height: height,
      compact: isLaptop,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTextStyles.sectionTitle.copyWith(
              fontSize: isLaptop ? 14 : 18,
              fontWeight: isLaptop ? FontWeight.w600 : null,
            ),
          ),
          SizedBox(height: isLaptop ? 8 : 24),
          SizedBox(
            height: chartHeight,
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                height: 120,
                width: 558,
                child: Row(
                  children: [
                    _DonutChart(
                      diameter: 120,
                      // The risk chart uses the wider ring shown in the design.
                      strokeWidth: 32,
                      segments: items
                          .map(
                            (item) => _DonutSegment(
                              value: item.value,
                              color: item.color,
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(width: 24),
                    SizedBox(
                      width: 414,
                      height: 56,
                      child: Row(
                        children: [
                          Expanded(
                            child: _RiskLegendColumn(
                              first: items[0],
                              second: items[2],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            width: 1,
                            height: 40,
                            color: AppColors.border,
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: _RiskLegendColumn(
                              first: items[1],
                              second: items[3],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Legend input for [DashboardRiskBreakdownCard].
class DashboardKpiLegendItem {
  const DashboardKpiLegendItem({
    required this.label,
    required this.value,
    required this.displayValue,
    required this.color,
  });

  final String label;
  final double value;
  final String displayValue;
  final Color color;
}

class _DashboardKpiCard extends StatelessWidget {
  const _DashboardKpiCard({
    required this.child,
    this.height,
    this.compact = false,
  });

  final Widget child;
  final double? height;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: height,
      padding: EdgeInsets.all(compact ? 12 : 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _KpiLegendRow extends StatelessWidget {
  const _KpiLegendRow({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.searchHint.copyWith(
              color: AppColors.textMuted,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          value,
          style: AppTextStyles.searchHint.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }
}

class _RiskLegendColumn extends StatelessWidget {
  const _RiskLegendColumn({required this.first, required this.second});

  final DashboardKpiLegendItem first;
  final DashboardKpiLegendItem second;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      _RiskLegendRow(item: first),
      _RiskLegendRow(item: second),
    ],
  );
}

class _RiskLegendRow extends StatelessWidget {
  const _RiskLegendRow({required this.item});

  final DashboardKpiLegendItem item;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: item.color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          item.label,
          style: AppTextStyles.activityText.copyWith(
            color: AppColors.textPrimary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      Text(
        item.displayValue,
        style: AppTextStyles.activityText.copyWith(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

class _DonutChart extends StatelessWidget {
  const _DonutChart({
    required this.segments,
    this.center,
    this.diameter = 92,
    this.strokeWidth = 12,
  });

  final List<_DonutSegment> segments;
  final Widget? center;
  final double diameter;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: diameter,
      height: diameter,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(diameter),
            painter: _DonutPainter(
              segments: segments,
              strokeWidth: strokeWidth,
            ),
          ),
          if (center case final Widget centerWidget) centerWidget,
        ],
      ),
    );
  }
}

class _DonutSegment {
  const _DonutSegment({required this.value, required this.color});

  final double value;
  final Color color;
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter({required this.segments, required this.strokeWidth});

  final List<_DonutSegment> segments;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final total = segments.fold<double>(0, (sum, item) => sum + item.value);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = AppColors.kpiTrack
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );

    if (total <= 0) return;

    // The reference starts the green arc at twelve o'clock and fills it
    // counter-clockwise (towards the left), not clockwise towards the right.
    var startAngle = -math.pi / 2;
    // Keep a small, crisp white separation between every KPI arc, including
    // the two-segment On-Time / Delayed donuts.
    final gap = 0.065;
    for (final segment in segments) {
      final sweep = (segment.value / total) * math.pi * 2;
      final visibleSweep = math.max(0, sweep - gap).toDouble();
      canvas.drawArc(
        rect,
        startAngle - gap / 2,
        -visibleSweep,
        false,
        Paint()
          ..color = segment.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.butt,
      );
      startAngle -= sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.segments != segments ||
      oldDelegate.strokeWidth != strokeWidth;
}
