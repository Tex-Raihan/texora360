import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../models/chart_data_model.dart';
import '../theme/app_colors.dart';
import '../utility/responsive.dart';

class MonthlyProjectionChart extends StatelessWidget {
  final List<ChartData> data;

  const MonthlyProjectionChart({super.key, required this.data});

  static const int _gridRows = 6;

  /// The y-axis top: the tallest bar or capacity point, rounded up so each
  /// of the [_gridRows] steps is a round 1/2/2.5/5 × 10^n — axis labels
  /// stay readable at any scale (minutes run into the millions).
  double get _maxY {
    double peak = 0;
    for (final d in data) {
      final bar = d.confirmed + d.projection + d.openCapacity;
      peak = math.max(peak, math.max(bar, d.capacity));
    }
    if (peak <= 0) return _gridRows.toDouble();
    final rawStep = peak / _gridRows;
    final magnitude =
        math.pow(10, (math.log(rawStep) / math.ln10).floor()).toDouble();
    for (final m in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
      if (m * magnitude >= rawStep) return m * magnitude * _gridRows;
    }
    return 10 * magnitude * _gridRows;
  }

  /// 1250 → "1.3K", 2500000 → "2.5M".
  static String compact(double v) {
    String trim(double x) {
      final s = x.toStringAsFixed(x.abs() >= 100 ? 0 : 1);
      return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
    }

    final a = v.abs();
    if (a >= 1e9) return '${trim(v / 1e9)}B';
    if (a >= 1e6) return '${trim(v / 1e6)}M';
    if (a >= 1e3) return '${trim(v / 1e3)}K';
    return trim(v);
  }

  @override
  Widget build(BuildContext context) {
    final maxY = _maxY;
    // 🆕 laptop (1024-1440) → 320 height, 12 padding, 14 title, 10 labels.
    //    Other breakpoints → original 411 / 16 / 18 / 12.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final resolvedHeight = isLaptop ? 320.0 : 411.0;
    final resolvedPadding = isLaptop ? 12.0 : 16.0;
    // Laptop: no cap — see QuarterlyCapacityChart. The 1440 design is
    // unchanged (the column is narrower than the old 560 cap there); wider
    // laptop screens let the card fill its column so both charts in the
    // row stay the same width.
    final resolvedMaxWidth = isLaptop ? double.infinity : 786.0;
    final titleFontSize = isLaptop ? 14.0 : 18.0;
    final labelFontSize = isLaptop ? 10.0 : 12.0;
    final headerGap = isLaptop ? 12.0 : 20.0;

    // 🆕 Fixed visual gap between bars — deterministic (not a ratio).
    //    Laptop → 8px gap; Desktop → 14px gap. Clamped so bars never
    //    overflow and never go below 4px wide.
    final double gapPx = isLaptop ? 8.0 : 14.0;
    const double maxBarWidth = 42.0;

    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxWidth: resolvedMaxWidth),
      height: resolvedHeight,
      padding: EdgeInsets.all(resolvedPadding),
      decoration: BoxDecoration(
        color: AppColors.surface,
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Monthly Projection & Open Capacity',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: titleFontSize,
                    height: 1.2,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
          SizedBox(height: headerGap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: isLaptop ? 32 : 40,
                  child: _MonthlyYAxis(
                    fontSize: labelFontSize,
                    maxY: maxY,
                    rows: _gridRows,
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final double chartWidth = constraints.maxWidth;
                            final double chartHeight = constraints.maxHeight;

                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                CustomPaint(
                                  size: Size(chartWidth, chartHeight),
                                  painter: _ChartGridPainter(
                                    columns: data.length,
                                  ),
                                ),
                                CustomPaint(
                                  size: Size(chartWidth, chartHeight),
                                  painter: _CapacityLinePainter(
                                    data: data,
                                    maxY: maxY,
                                  ),
                                ),
                                Positioned.fill(
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: data.map((d) {
                                      final totalVal = d.confirmed +
                                          d.projection +
                                          d.openCapacity;
                                      final totalHeight =
                                          (totalVal / maxY) * chartHeight;
                                      final confirmedHeight =
                                          (d.confirmed / maxY) * chartHeight;
                                      final projHeight =
                                          (d.projection / maxY) * chartHeight;
                                      final openHeight =
                                          (d.openCapacity / maxY) * chartHeight;
                                      final double slotWidth =
                                          chartWidth / data.length;
                                      // 🆕 deterministic gap-based width.
                                      final double barWidth =
                                          (slotWidth - gapPx).clamp(
                                            4.0,
                                            maxBarWidth,
                                          );

                                      return Expanded(
                                        child: Align(
                                          alignment: Alignment.bottomCenter,
                                          child: SizedBox(
                                            width: barWidth,
                                            height: chartHeight,
                                            child: Stack(
                                              alignment: Alignment.bottomCenter,
                                              clipBehavior: Clip.none,
                                              children: [
                                                if (totalHeight > 0)
                                                  SizedBox(
                                                    width: barWidth,
                                                    height: totalHeight,
                                                    child: Column(
                                                      children: [
                                                        Container(
                                                          height: openHeight,
                                                          color: AppColors
                                                              .chartOpenRed,
                                                        ),
                                                        Container(
                                                          height: projHeight,
                                                          color: AppColors
                                                              .chartProjectionLight,
                                                        ),
                                                        Container(
                                                          height:
                                                              confirmedHeight,
                                                          color: AppColors
                                                              .chartConfirmed,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                if (totalVal > 0)
                                                  Positioned(
                                                    bottom: totalHeight + 4,
                                                    child: Text(
                                                      compact(totalVal),
                                                      style: TextStyle(
                                                        fontSize: labelFontSize,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: AppColors
                                                            .textPrimary,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      Container(
                        height: 1.5,
                        width: double.infinity,
                        color: AppColors.border,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: data.map((d) {
                          return Expanded(
                            child: Text(
                              d.month,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: labelFontSize,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: headerGap),
          Center(
            child: Wrap(
              spacing: 20,
              runSpacing: 8,
              children: [
                _LegendItem(
                  color: AppColors.chartConfirmed,
                  label: 'Confirmed',
                  fontSize: labelFontSize,
                ),
                _LegendItem(
                  color: AppColors.chartProjectionLight,
                  label: 'Projection',
                  fontSize: labelFontSize,
                ),
                _LegendItem(
                  color: AppColors.chartOpenRed,
                  label: 'Open capacity',
                  fontSize: labelFontSize,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 12, height: 2, color: AppColors.primary),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.primary,
                          width: 1.5,
                        ),
                        color: Colors.white,
                      ),
                    ),
                    Container(width: 12, height: 2, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Text(
                      'Capacity',
                      style: TextStyle(
                        fontSize: labelFontSize,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthlyYAxis extends StatelessWidget {
  final double fontSize;
  final double maxY;
  final int rows;

  const _MonthlyYAxis({
    required this.fontSize,
    required this.maxY,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const double baselineHeight = 1.5;
        const double baselineGap = 8;
        const double xAxisHeight = 14.4;

        final double chartHeight =
            constraints.maxHeight -
            baselineHeight -
            baselineGap -
            xAxisHeight;

        final labels = [
          for (int i = 0; i < rows; i++)
            MonthlyProjectionChart.compact(maxY * (rows - i) / rows),
        ];

        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (int i = 0; i < labels.length; i++)
              Positioned(
                left: 0,
                top: (chartHeight / rows) * i - 7,
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: fontSize,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            Positioned(
              left: 20,
              top: chartHeight - 10,
              child: Text(
                '0',
                style: TextStyle(
                  fontSize: fontSize,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final double fontSize;

  const _LegendItem({
    required this.color,
    required this.label,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(width: 8, height: 8, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: fontSize,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _ChartGridPainter extends CustomPainter {
  final int columns;

  _ChartGridPainter({required this.columns});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.border.withOpacity(0.6)
      ..strokeWidth = 1;

    final double rowHeight = size.height / 6;
    for (int i = 0; i <= 6; i++) {
      final double y = i * rowHeight;
      _drawDottedLine(canvas, Offset(0, y), Offset(size.width, y), paint);
    }

    final double colWidth = size.width / columns;
    for (int i = 0; i < columns; i++) {
      final double x = (i * colWidth) + (colWidth / 2);
      _drawDottedLine(canvas, Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  void _drawDottedLine(Canvas canvas, Offset start, Offset end, Paint paint) {
    const double dashWidth = 2.0;
    const double dashSpace = 3.0;
    double distance = (end - start).distance;
    double drawn = 0.0;
    final direction = (end - start) / distance;

    while (drawn < distance) {
      final currentStart = start + direction * drawn;
      final currentEnd =
          start + direction * (drawn + dashWidth).clamp(0.0, distance);
      canvas.drawLine(currentStart, currentEnd, paint);
      drawn += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _ChartGridPainter oldDelegate) =>
      oldDelegate.columns != columns;
}

class _CapacityLinePainter extends CustomPainter {
  final List<ChartData> data;
  final double maxY;

  _CapacityLinePainter({required this.data, required this.maxY});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    final linePaint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final fillPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        Offset(0, size.height),
        [
          AppColors.primary.withOpacity(0.12),
          AppColors.primary.withOpacity(0.0),
        ],
        [0.0, 0.45],
      )
      ..style = PaintingStyle.fill;

    final dotPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final dotBorderPaint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final path = Path();
    final fillPath = Path();
    final sectionWidth = size.width / data.length;

    for (int i = 0; i < data.length; i++) {
      final x = (i * sectionWidth) + (sectionWidth / 2);
      final y = size.height - ((data[i].capacity / maxY) * size.height);

      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }

    fillPath.lineTo(
      ((data.length - 1) * sectionWidth) + (sectionWidth / 2),
      size.height,
    );
    fillPath.close();

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, linePaint);

    final firstX = sectionWidth / 2;
    final firstY =
        size.height - ((data.first.capacity / maxY) * size.height);
    canvas.drawCircle(Offset(firstX, firstY), 3.5, dotPaint);
    canvas.drawCircle(Offset(firstX, firstY), 3.5, dotBorderPaint);

    final lastX = ((data.length - 1) * sectionWidth) + (sectionWidth / 2);
    final lastY = size.height - ((data.last.capacity / maxY) * size.height);
    canvas.drawCircle(Offset(lastX, lastY), 3.5, dotPaint);
    canvas.drawCircle(Offset(lastX, lastY), 3.5, dotBorderPaint);
  }

  // Repaint when the data or scale changes (new filter / unit), not only
  // on first build.
  @override
  bool shouldRepaint(covariant _CapacityLinePainter oldDelegate) =>
      oldDelegate.maxY != maxY || !identical(oldDelegate.data, data);
}