
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../utility/responsive.dart';

/// How one day looks on the Line Planning Board.
/// good = green, warning = orange, critical = red, off = grey (no work day).
enum DailyLoadStatus { good, warning, critical, off }

/// One bar of the chart: a day of the month and its loading (0-100).
class DailyLoadData {
  final int day;
  final double percent;
  final DailyLoadStatus status;

  const DailyLoadData({
    required this.day,
    required this.percent,
    required this.status,
  });
}

/// "Daily loading · from Line Planning Board" — one bar per day.
class DailyLoadingChart extends StatelessWidget {
  final List<DailyLoadData> data;

  /// "Open Line Planning Board →" button. Null = button does nothing.
  final VoidCallback? onOpenBoard;

  /// Calendar button (choose the month). Null = button does nothing.
  final VoidCallback? onPickDate;

  const DailyLoadingChart({
    super.key,
    required this.data,
    this.onOpenBoard,
    this.onPickDate,
  });

  static const double _maxY = 100;
  static const int _gridRows = 5; // labels 100, 80, 60, 40, 20, 0
  static const double _xAxisGap = 8;

  static const Color _goodColor = Color(0xFF4ECF7D);
  static const Color _warningColor = Color(0xFFF7B03B);
  static const Color _criticalColor = Color(0xFFE05252);
  static const Color _offColor = Color(0xFFE8E8EC);

  Color _colorFor(DailyLoadStatus status) => switch (status) {
    DailyLoadStatus.good => _goodColor,
    DailyLoadStatus.warning => _warningColor,
    DailyLoadStatus.critical => _criticalColor,
    DailyLoadStatus.off => _offColor,
  };

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final resolvedPadding = isLaptop ? 12.0 : 16.0;
    final titleFontSize = isLaptop ? 14.0 : 18.0;
    final labelFontSize = isLaptop ? 10.0 : 12.0;
    final plotHeight = isLaptop ? 160.0 : 220.0;
    final headerGap = isLaptop ? 12.0 : 20.0;
    final yAxisWidth = isLaptop ? 28.0 : 34.0;

    final title = Text(
      'Daily loading · from Line Planning Board',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: titleFontSize,
        height: 1.2,
        color: AppColors.textPrimary,
      ),
    );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Calendar button (grey square).
        Material(
          color: const Color(0xFFEDEDED),
          borderRadius: BorderRadius.circular(6),
          child: InkWell(
            onTap: onPickDate,
            borderRadius: BorderRadius.circular(6),
            child: const SizedBox(
              width: 36,
              height: 36,
              child: Icon(
                Icons.calendar_today_outlined,
                size: 16,
                color: Color(0xFF2F2F2F),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          onPressed: onOpenBoard,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            side: const BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Open Line Planning Board',
                style: TextStyle(
                  fontSize: isLaptop ? 12.0 : 14.0,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward, size: 18),
            ],
          ),
        ),
      ],
    );

    return Container(
      width: double.infinity,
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
          // ── Header: title on the left, buttons on the right ──
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 600) {
                // Narrow screens: buttons go under the title.
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [title, const SizedBox(height: 12), actions],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 16),
                  actions,
                ],
              );
            },
          ),
          SizedBox(height: headerGap),

          // ── Chart ──
          if (data.isEmpty)
            SizedBox(
              height: plotHeight,
              child: const Center(child: Text('No daily loading data')),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Y axis labels (100 ... 0).
                SizedBox(
                  width: yAxisWidth,
                  height: plotHeight,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (int i = 0; i <= _gridRows; i++)
                        Positioned(
                          left: 0,
                          top: (plotHeight / _gridRows) * i - 7,
                          child: Text(
                            '${(_maxY * (_gridRows - i) / _gridRows).round()}',
                            style: TextStyle(
                              fontSize: labelFontSize,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      SizedBox(
                        height: plotHeight,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final slotWidth =
                                constraints.maxWidth / data.length;
                            final double barWidth = (slotWidth - 6).clamp(
                              4.0,
                              42.0,
                            );
                            return Stack(
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _DailyGridPainter(
                                      rows: _gridRows,
                                      columns: data.length,
                                    ),
                                  ),
                                ),
                                Positioned.fill(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      for (final d in data)
                                        Expanded(
                                          child: Align(
                                            alignment: Alignment.bottomCenter,
                                            child: Tooltip(
                                              message:
                                                  'Day ${d.day.toString().padLeft(2, '0')}: '
                                                  '${d.percent.round()}%',
                                              child: Container(
                                                width: barWidth,
                                                height:
                                                    (d.percent.clamp(
                                                          0.0,
                                                          _maxY,
                                                        ) /
                                                        _maxY) *
                                                    plotHeight,
                                                decoration: BoxDecoration(
                                                  color: _colorFor(d.status),
                                                  borderRadius:
                                                      const BorderRadius.vertical(
                                                        top: Radius.circular(3),
                                                      ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      // Baseline under the bars.
                      Container(
                        height: 1.5,
                        width: double.infinity,
                        color: AppColors.border,
                      ),
                      const SizedBox(height: _xAxisGap),
                      // Day numbers: 01 ... 30.
                      Row(
                        children: [
                          for (final d in data)
                            Expanded(
                              child: Text(
                                d.day.toString().padLeft(2, '0'),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                style: TextStyle(
                                  fontSize: labelFontSize,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Dotted grid behind the bars: horizontal lines + one vertical line per day.
class _DailyGridPainter extends CustomPainter {
  final int rows;
  final int columns;

  _DailyGridPainter({required this.rows, required this.columns});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.border.withOpacity(0.6)
      ..strokeWidth = 1;

    final rowHeight = size.height / rows;
    for (int i = 0; i <= rows; i++) {
      final y = i * rowHeight;
      _drawDottedLine(canvas, Offset(0, y), Offset(size.width, y), paint);
    }

    final colWidth = size.width / columns;
    for (int i = 0; i < columns; i++) {
      final x = (i * colWidth) + (colWidth / 2);
      _drawDottedLine(canvas, Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  void _drawDottedLine(Canvas canvas, Offset start, Offset end, Paint paint) {
    const double dashWidth = 2.0;
    const double dashSpace = 3.0;
    final distance = (end - start).distance;
    if (distance == 0) return;
    final direction = (end - start) / distance;
    double drawn = 0.0;

    while (drawn < distance) {
      final currentStart = start + direction * drawn;
      final currentEnd =
          start + direction * (drawn + dashWidth).clamp(0.0, distance);
      canvas.drawLine(currentStart, currentEnd, paint);
      drawn += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _DailyGridPainter oldDelegate) =>
      oldDelegate.rows != rows || oldDelegate.columns != columns;
}