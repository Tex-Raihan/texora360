import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:texora360/utility/responsive.dart';
import '../models/performance_overview_model.dart';
import '../theme/app_colors.dart';

class PerformanceOverviewWidget extends StatelessWidget {
  final List<PerformanceMetricData> metrics;

  const PerformanceOverviewWidget({super.key, required this.metrics});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const _PerformanceOverviewHeader(),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final deviceType = Responsive.getDeviceType(context);

              // Laptop shows every card in a single row so nothing wraps.
              // Mobile, tablet and desktop keep the original column counts.
              final columns = switch (deviceType) {
                DeviceType.mobile => 2,
                DeviceType.tablet => 3,
                DeviceType.laptop => metrics.length,
                DeviceType.desktop => metrics.length,
              };

              const spacing = 8.0;

              final itemWidth = columns > 1
                  ? (constraints.maxWidth - spacing * (columns - 1)) / columns
                  : constraints.maxWidth;

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final metric in metrics)
                    SizedBox(
                      width: itemWidth,
                      child: _PerformanceMetricCard(data: metric),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PerformanceOverviewHeader extends StatelessWidget {
  const _PerformanceOverviewHeader();

  @override
  Widget build(BuildContext context) {
    // The design has only the title here (no legend). Laptop uses 14px like
    // the other section headers; other breakpoints keep 18px.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return Text(
      'Performance Overview (YTD)',
      style: TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: isLaptop ? 14 : 18,
        height: 1.2,
        color: const Color(0xFF2F2F2F),
      ),
    );
  }
}

// OLD header (commented out): it also showed the legend
// "Utilization % / Optimistic / Pessimistic", which the design does not have.
// class _PerformanceOverviewHeader extends StatelessWidget {
  // const _PerformanceOverviewHeader();

  // @override
  // Widget build(BuildContext context) {
    // // Laptop uses the same 14px title size as the other section headers
    // // on the page. Desktop, tablet and mobile keep the original 18px.
    // final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // return LayoutBuilder(
      // builder: (context, constraints) {
        // final title = Text(
          // 'Performance Overview (YTD)',
          // style: TextStyle(
            // fontWeight: FontWeight.w600,
            // fontSize: isLaptop ? 14 : 18,
            // height: 1.2,
            // color: const Color(0xFF2F2F2F),
          // ),
        // );

        // const legendItems = [
          // _HeaderLegendDot(color: Color(0xFF8979FF), label: 'Utilization %'),
          // _HeaderLegendDot(color: Color(0xFFFF8A8A), label: 'Optimistic'),
          // _HeaderLegendDot(color: Color(0xFF4FC3F7), label: 'Pessimistic'),
        // ];

        // if (constraints.maxWidth < 600) {
          // return Column(
            // crossAxisAlignment: CrossAxisAlignment.start,
            // children: [
              // title,
              // const SizedBox(height: 8),
              // Wrap(spacing: 8, runSpacing: 6, children: legendItems),
            // ],
          // );
        // }

        // return SizedBox(
          // height: 24,
          // child: Row(
            // mainAxisAlignment: MainAxisAlignment.spaceBetween,
            // crossAxisAlignment: CrossAxisAlignment.center,
            // children: [
              // title,
              // Padding(
                // padding: const EdgeInsets.symmetric(horizontal: 8),
                // child: Row(
                  // mainAxisSize: MainAxisSize.min,
                  // children: [
                    // legendItems[0],
                    // const SizedBox(width: 8),
                    // legendItems[1],
                    // const SizedBox(width: 8),
                    // legendItems[2],
                  // ],
                // ),
              // ),
            // ],
          // ),
        // );
      // },
    // );
  // }
// }

class _PerformanceMetricCard extends StatelessWidget {
  final PerformanceMetricData data;

  const _PerformanceMetricCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    const bool isActive = false;

    final bool isNegative = data.comparisonPositive == false;

    // Laptop packs ten cards into a single row, so each card is smaller.
    // Desktop, tablet and mobile keep the original sizes.
    final cardHeight = isLaptop ? 160.0 : 200.0;
    final cardPadding = isLaptop ? 10.0 : 16.0;
    final gaugeSize = isLaptop ? 80.0 : 100.0;
    final titleFontSize = isLaptop ? 11.0 : 14.0;
    final valueFontSize = isLaptop ? 12.0 : 16.0;
    final comparisonFontSize = isLaptop ? 10.0 : 12.0;
    final comparisonIconSize = isLaptop ? 16.0 : 20.0;

    final Color comparisonColor = isNegative
        ? const Color(0xFFE50000)
        : data.comparisonPositive == true
        ? AppColors.chartConfirmed
        : const Color(0xFF707070);

    return Container(
      height: cardHeight,
      padding: EdgeInsets.all(cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: Text(
              data.title,
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: titleFontSize,
                height: 1.2,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              return SizedBox(
                width: gaugeSize,
                height: gaugeSize,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: Size(gaugeSize, gaugeSize),
                      painter: _GaugeDonutPainter(
                        progress: data.progress.abs(),
                        primaryColor: isNegative
                            ? const Color(0xFFE50000)
                            : data.primaryColor,
                        trackColor: data.trackColor,
                        isNegative: isNegative,
                      ),
                    ),

                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Builder(
                        builder: (context) {
                          // Clean any newlines down to spaces, then split
                          // into number and unit.
                          final cleaned = data.value
                              .replaceAll('\n', ' ')
                              .trim();
                          final match = RegExp(
                            r'^(\S+)\s+(.+)$',
                          ).firstMatch(cleaned);

                          final numberText = match?.group(1) ?? cleaned;
                          final unitText = match?.group(2) ?? '';

                          final style = TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: valueFontSize,
                            height: 1.1,
                            color: data.primaryColor,
                          );

                          // Titles that should always stay on ONE line.
                          const oneLineTitles = {'Others', 'Working Hour'};
                          final bool keepOnOneLine = oneLineTitles.contains(
                            data.title,
                          );

                          if (keepOnOneLine || unitText.isEmpty) {
                            return Text(
                              cleaned,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              softWrap: false,
                              style: style,
                            );
                          }

                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                numberText,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                softWrap: false,
                                style: style,
                              ),
                              Text(
                                unitText,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                softWrap: false,
                                style: style,
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (data.comparisonPositive != null)
                Icon(
                  data.comparisonPositive!
                      ? Icons.arrow_drop_up
                      : Icons.arrow_drop_down,
                  size: comparisonIconSize,
                  color: data.comparisonPositive!
                      ? AppColors.chartConfirmed
                      : const Color(0xFFE50000),
                ),
              if (data.comparisonPositive != null) const SizedBox(width: 0),
              Text(
                data.comparisonText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: comparisonFontSize,
                  fontWeight: FontWeight.w500,
                  color: data.comparisonPositive == null
                      ? const Color(0xFF707070)
                      : data.comparisonPositive!
                      ? AppColors.chartConfirmed
                      : const Color(0xFFE50000),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderLegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _HeaderLegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    // Laptop uses the same legend size as the quarterly capacity chart:
    // 8x8 dot, 10px label, 6px gap. Desktop, tablet and mobile keep the
    // original 12x8 dot with a 12px label.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final dotWidth = isLaptop ? 8.0 : 12.0;
    final dotHeight = isLaptop ? 8.0 : 8.0;
    final labelFontSize = isLaptop ? 10.0 : 12.0;
    final gap = isLaptop ? 6.0 : 4.0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: dotWidth,
          height: dotHeight,
          child: CustomPaint(painter: _LegendIconPainter(color)),
        ),
        SizedBox(width: gap),
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w400,
            fontSize: labelFontSize,
            height: 1,
            color: const Color(0xFF3E3E3E),
          ),
        ),
      ],
    );
  }
}

class _LegendIconPainter extends CustomPainter {
  final Color color;

  _LegendIconPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final center = Offset(size.width / 2, size.height / 2);

    canvas.drawLine(
      Offset(0, center.dy),
      Offset(size.width, center.dy),
      linePaint,
    );

    canvas.drawCircle(
      center,
      3,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill,
    );

    canvas.drawCircle(center, 3, linePaint);
  }

  @override
  bool shouldRepaint(covariant _LegendIconPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _GaugeDonutPainter extends CustomPainter {
  final double progress;
  final Color primaryColor;
  final Color trackColor;
  final bool isNegative;

  _GaugeDonutPainter({
    required this.progress,
    required this.primaryColor,
    required this.trackColor,
    required this.isNegative,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double strokeWidth = 9.0;

    final Rect rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );

    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    const double startAngle = -math.pi / 2;

    paint.color = trackColor;

    canvas.drawArc(rect, startAngle, 2 * math.pi, false, paint);

    final double sweepAngle = 2 * math.pi * progress.clamp(0.0, 1.0);

    paint.color = primaryColor;

    canvas.drawArc(
      rect,
      startAngle,
      isNegative ? -sweepAngle : sweepAngle,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _GaugeDonutPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.isNegative != isNegative;
  }
}