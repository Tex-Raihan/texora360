import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// One month on the [PriceTrendChart]: [value] positions the point on the
/// y-axis, [tooltip] is the text shown while the point is hovered.
class PriceTrendPoint {
  final String label;
  final double value;
  final String tooltip;

  const PriceTrendPoint({
    required this.label,
    required this.value,
    required this.tooltip,
  });
}

/// "Historical Price Trend" card: title, average-price badge and a smoothed
/// line chart over a dashed grid. Hovering a month shows its tooltip.
class PriceTrendChart extends StatefulWidget {
  final String title;
  final String averageLabel;
  final List<PriceTrendPoint> points;
  final double maxValue;
  final double gridStep;

  const PriceTrendChart({
    super.key,
    this.title = 'Historical Price Trend',
    required this.averageLabel,
    required this.points,
    this.maxValue = 100,
    this.gridStep = 20,
  });

  @override
  State<PriceTrendChart> createState() => _PriceTrendChartState();
}

class _PriceTrendChartState extends State<PriceTrendChart> {
  static const _plotInsets = EdgeInsets.fromLTRB(40, 12, 8, 28);

  int? _hoveredIndex;

  void _onHover(Offset position, Size size) {
    final plotWidth = size.width - _plotInsets.horizontal;
    if (plotWidth <= 0 || widget.points.isEmpty) return;
    final cell = plotWidth / widget.points.length;
    final index = ((position.dx - _plotInsets.left) / cell).floor();
    final next = index >= 0 && index < widget.points.length ? index : null;
    if (next != _hoveredIndex) setState(() => _hoveredIndex = next);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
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
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: AppTextStyles.pageTitle.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0x1A2084FF),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  widget.averageLabel,
                  style: AppTextStyles.tableData.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 240),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest;
                  return MouseRegion(
                    onHover: (event) => _onHover(event.localPosition, size),
                    onExit: (_) => setState(() => _hoveredIndex = null),
                    child: CustomPaint(
                      size: size,
                      painter: _PriceTrendPainter(
                        points: widget.points,
                        maxValue: widget.maxValue,
                        gridStep: widget.gridStep,
                        insets: _plotInsets,
                        hoveredIndex: _hoveredIndex,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PriceTrendPainter extends CustomPainter {
  final List<PriceTrendPoint> points;
  final double maxValue;
  final double gridStep;
  final EdgeInsets insets;
  final int? hoveredIndex;

  const _PriceTrendPainter({
    required this.points,
    required this.maxValue,
    required this.gridStep,
    required this.insets,
    required this.hoveredIndex,
  });

  static const _gridColor = Color(0xFFD9D9D9);
  static const _axisTextStyle = TextStyle(
    fontFamily: 'Inter',
    fontSize: 11,
    color: Color(0xFF505050),
  );

  void _paintText(
    Canvas canvas,
    String text,
    Offset anchor, {
    TextStyle style = _axisTextStyle,
    Alignment alignment = Alignment.center,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(
      anchor.dx - painter.width * (alignment.x + 1) / 2,
      anchor.dy - painter.height * (alignment.y + 1) / 2,
    );
    painter.paint(canvas, Offset.zero);
    canvas.restore();
  }

  void _dashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dash = 3.0;
    const gap = 3.0;
    final vertical = a.dx == b.dx;
    final length = vertical ? (b.dy - a.dy).abs() : (b.dx - a.dx).abs();
    for (var d = 0.0; d < length; d += dash + gap) {
      final end = (d + dash).clamp(0.0, length);
      canvas.drawLine(
        vertical ? Offset(a.dx, a.dy + d) : Offset(a.dx + d, a.dy),
        vertical ? Offset(a.dx, a.dy + end) : Offset(a.dx + end, a.dy),
        paint,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final plot = Rect.fromLTRB(
      insets.left,
      insets.top,
      size.width - insets.right,
      size.height - insets.bottom,
    );
    final cell = plot.width / points.length;

    double yFor(double value) =>
        plot.bottom - (value / maxValue).clamp(0.0, 1.0) * plot.height;
    Offset pointAt(int i) =>
        Offset(plot.left + cell * (i + 0.5), yFor(points[i].value));

    final gridPaint = Paint()
      ..color = _gridColor
      ..strokeWidth = 1;

    // Horizontal grid + y-axis labels.
    for (var v = 0.0; v <= maxValue; v += gridStep) {
      final y = yFor(v);
      if (v > 0) {
        _dashedLine(
          canvas,
          Offset(plot.left, y),
          Offset(plot.right, y),
          gridPaint,
        );
      }
      _paintText(
        canvas,
        v.toStringAsFixed(0),
        Offset(plot.left - 8, y),
        alignment: Alignment.centerRight,
      );
    }
    // Vertical grid at month boundaries.
    for (var i = 0; i <= points.length; i++) {
      final x = plot.left + cell * i;
      _dashedLine(
        canvas,
        Offset(x, plot.top),
        Offset(x, plot.bottom),
        gridPaint,
      );
    }
    // Axes.
    final axisPaint = Paint()
      ..color = const Color(0xFFBDBDBD)
      ..strokeWidth = 1;
    canvas.drawLine(plot.bottomLeft, plot.bottomRight, axisPaint);
    canvas.drawLine(plot.topLeft, plot.bottomLeft, axisPaint);

    // X-axis labels.
    for (var i = 0; i < points.length; i++) {
      _paintText(
        canvas,
        points[i].label,
        Offset(pointAt(i).dx, plot.bottom + 14),
      );
    }

    // Smoothed line (Catmull-Rom converted to cubic beziers).
    final positions = [for (var i = 0; i < points.length; i++) pointAt(i)];
    final path = Path()..moveTo(positions.first.dx, positions.first.dy);
    for (var i = 0; i < positions.length - 1; i++) {
      final p0 = i == 0 ? positions[i] : positions[i - 1];
      final p1 = positions[i];
      final p2 = positions[i + 1];
      final p3 = i + 2 < positions.length ? positions[i + 2] : p2;
      path.cubicTo(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
        p2.dx,
        p2.dy,
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.primary.withValues(alpha: 0.2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Markers.
    for (final p in positions) {
      canvas.drawCircle(p, 3.5, Paint()..color = AppColors.surface);
      canvas.drawCircle(
        p,
        3.5,
        Paint()
          ..color = AppColors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    // Tooltip for the hovered month.
    final index = hoveredIndex;
    if (index != null) {
      _paintTooltip(canvas, positions[index], points[index]);
    }
  }

  void _paintTooltip(Canvas canvas, Offset anchor, PriceTrendPoint point) {
    final text = TextPainter(
      text: TextSpan(
        text: point.tooltip,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: Color(0xFF2F2F2F),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    // 60 x 35.95 overall: a 60 x 30 bubble plus a 5.95px pointer.
    const width = 60.0;
    const boxHeight = 30.0;
    const arrow = 5.95;
    final bottom = anchor.dy - 6 - arrow;
    final box = Rect.fromLTWH(
      anchor.dx - width / 2,
      bottom - boxHeight,
      width,
      boxHeight,
    );

    // One outline for bubble + pointer so the border has no seam.
    final bubble = Path.combine(
      PathOperation.union,
      Path()..addRRect(RRect.fromRectAndRadius(box, const Radius.circular(4))),
      Path()
        ..moveTo(anchor.dx - arrow, box.bottom - 0.5)
        ..lineTo(anchor.dx, box.bottom + arrow)
        ..lineTo(anchor.dx + arrow, box.bottom - 0.5)
        ..close(),
    );

    // Drop shadow: x 0, y 4, blur 4, black at 25%.
    canvas.drawPath(
      bubble.shift(const Offset(0, 4)),
      Paint()
        ..color = const Color(0x40000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawPath(bubble, Paint()..color = AppColors.surface);
    canvas.drawPath(
      bubble,
      Paint()
        ..color = const Color(0x1A000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    text.paint(
      canvas,
      Offset(box.center.dx - text.width / 2, box.center.dy - text.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _PriceTrendPainter old) =>
      old.points != points ||
      old.hoveredIndex != hoveredIndex ||
      old.maxValue != maxValue ||
      old.gridStep != gridStep;
}
