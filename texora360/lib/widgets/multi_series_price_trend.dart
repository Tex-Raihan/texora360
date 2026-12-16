import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/price_trend_series_model.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// The day boundaries of a time axis from [start] to [end]: local midnight
/// on or before [start], every midnight after it, and the first midnight
/// at or after [end]. So each gap between two ticks is one day, and both
/// moments fall inside the axis. Always at least two ticks.
List<DateTime> trendDayTicks(DateTime start, DateTime end) {
  final from = DateTime(start.year, start.month, start.day);
  final last = end.isAfter(start) ? end : start;
  final ticks = <DateTime>[from];
  var day = from;
  while (day.isBefore(last) || ticks.length < 2) {
    // Built from the date parts, so a DST change never shifts it off midnight.
    day = DateTime(day.year, day.month, day.day + 1);
    ticks.add(day);
  }
  return ticks;
}

/// Which of [count] evenly spaced day ticks [width] apart in total get a
/// label: every one, or every Nth when they'd sit closer than [minGap].
int trendLabelEvery(int count, double width, {double minGap = 56}) {
  if (count < 2 || width <= 0) return 1;
  final gap = width / (count - 1);
  return math.max(1, (minGap / gap).ceil());
}

/// [at]'s x on a time axis from [start] to [end], [width] wide.
double _timeX(DateTime at, DateTime start, DateTime end, double width) {
  final span = end.difference(start).inMilliseconds;
  if (span <= 0) return 0;
  final x = width * at.difference(start).inMilliseconds / span;
  return x.clamp(0, width).toDouble();
}

/// A chart's time axis: the ticks it spans, and the moment the lines run on
/// to after their last point.
class _Timeline {
  _Timeline(DateTime start, DateTime end, this.tailEnd)
    : ticks = trendDayTicks(start, end);

  final List<DateTime> ticks;
  final DateTime? tailEnd;

  DateTime get start => ticks.first;
  DateTime get end => ticks.last;

  double x(DateTime at, double width) => _timeX(at, start, end, width);
}

/// Shared plot for supplier Price Trend/Items and active bid price trends.
class MultiSeriesPriceTrendPlot extends StatelessWidget {
  const MultiSeriesPriceTrendPlot({
    super.key,
    required this.series,
    this.minValue = 0,
    this.maxValue = 100,
    this.targetValue,
    this.insetPoints = false,
    this.showLineShadow = false,
    this.seriesOpacity = const {},
    this.timelineStart,
    this.timelineEnd,
    this.tailEnd,
  });

  final List<PriceTrendSeries> series;
  final double minValue;
  final double maxValue;
  final double? targetValue;
  final bool insetPoints;
  final bool showLineShadow;
  final Map<String, double> seriesOpacity;

  /// When both are set, the x axis is time — see
  /// [MultiSeriesPriceTrendChart].
  final DateTime? timelineStart;
  final DateTime? timelineEnd;
  final DateTime? tailEnd;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _MultiSeriesPriceTrendPainter(
      series: series,
      minValue: minValue,
      maxValue: maxValue,
      targetValue: targetValue,
      insetPoints: insetPoints,
      showLineShadow: showLineShadow,
      seriesOpacity: seriesOpacity,
      timeline: timelineStart != null && timelineEnd != null
          ? _Timeline(timelineStart!, timelineEnd!, tailEnd)
          : null,
    ),
    child: const SizedBox.expand(),
  );
}

/// A price trend with one line per series and a clickable legend.
///
/// Two x axes:
/// - **Steps** (the default): one slot per entry of [labels], each series
///   giving one value per slot.
/// - **Time**, when [timelineStart] and [timelineEnd] are set: the axis runs
///   midnight to midnight across those moments, with a date at each
///   midnight, so the space between two dates is 24 hours. Each series'
///   `points` sit at their own time and the line steps — flat until the
///   next point, then straight to its price — running on flat to [tailEnd].
///   Hovering (or tapping) a point shows its tooltip. [labels] is unused.
class MultiSeriesPriceTrendChart extends StatefulWidget {
  const MultiSeriesPriceTrendChart({
    super.key,
    required this.series,
    this.labels = const [],
    this.minValue = 1.5,
    this.maxValue = 4,
    this.targetValue = 2,
    this.timelineStart,
    this.timelineEnd,
    this.tailEnd,
  });

  final List<PriceTrendSeries> series;
  final List<String> labels;
  final double minValue;
  final double maxValue;
  final double targetValue;
  final DateTime? timelineStart;
  final DateTime? timelineEnd;
  final DateTime? tailEnd;

  @override
  State<MultiSeriesPriceTrendChart> createState() =>
      _MultiSeriesPriceTrendChartState();
}

class _MultiSeriesPriceTrendChartState extends State<MultiSeriesPriceTrendChart>
    with SingleTickerProviderStateMixin {
  String? _selectedSupplier;
  Map<String, double> _fromOpacity = {};
  Map<String, double> _toOpacity = {};
  late final AnimationController _dissolve = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
    value: 1,
  );

  double _opacity(String label) {
    final from = _fromOpacity[label] ?? 1;
    final to = _toOpacity[label] ?? 1;
    return from + (to - from) * Curves.easeInOut.transform(_dissolve.value);
  }

  void _selectSupplier(String? label) {
    if (_selectedSupplier == label) return;
    final from = {
      for (final series in widget.series) series.label: _opacity(series.label),
    };
    setState(() {
      _hover = null;
      _selectedSupplier = label;
      _fromOpacity = from;
      _toOpacity = {
        for (final series in widget.series)
          series.label: label == null || series.label == label ? 1.0 : 0.0,
      };
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _dissolve.value = 1;
    } else {
      _dissolve.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _dissolve.dispose();
    super.dispose();
  }

  _Timeline? get _timeline {
    final start = widget.timelineStart;
    final end = widget.timelineEnd;
    if (start == null || end == null) return null;
    return _Timeline(start, end, widget.tailEnd);
  }

  /// The point under the pointer, with where it sits on the plot.
  ({PriceTrendSeries series, PriceTrendPoint point, Offset at})? _hover;

  /// Shows the tooltip of the visible point nearest [position] (within a
  /// few pixels), or hides it.
  void _hoverAt(Offset position, Size size, _Timeline timeline) {
    ({PriceTrendSeries series, PriceTrendPoint point, Offset at})? nearest;
    var best = 12.0;
    for (final series in widget.series) {
      if (_opacity(series.label) <= 0.5) continue;
      for (final point in series.points) {
        final at = Offset(
          timeline.x(point.at, size.width),
          _plotY(point.value, size.height),
        );
        final distance = (at - position).distance;
        if (distance <= best) {
          best = distance;
          nearest = (series: series, point: point, at: at);
        }
      }
    }
    if (nearest?.point != _hover?.point) setState(() => _hover = nearest);
  }

  double _plotY(double value, double height) =>
      height *
      (1 - (value - widget.minValue) / (widget.maxValue - widget.minValue));

  int get _axisDecimals {
    final step = (widget.maxValue - widget.minValue).abs() / 5;
    if (step >= 0.1) return 2;
    if (step >= 0.01) return 3;
    if (step >= 0.001) return 4;
    return 5;
  }

  Widget _plot(TextStyle style) {
    final timeline = _timeline;
    final painter = AnimatedBuilder(
      animation: _dissolve,
      builder: (context, child) => MultiSeriesPriceTrendPlot(
        series: widget.series,
        seriesOpacity: {
          for (final series in widget.series)
            series.label: _opacity(series.label),
        },
        minValue: widget.minValue,
        maxValue: widget.maxValue,
        targetValue: widget.targetValue,
        insetPoints: true,
        showLineShadow: true,
        timelineStart: widget.timelineStart,
        timelineEnd: widget.timelineEnd,
        tailEnd: widget.tailEnd,
      ),
    );
    if (timeline == null) return painter;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final hover = _hover;
        return MouseRegion(
          onHover: (e) => _hoverAt(e.localPosition, size, timeline),
          onExit: (_) {
            if (_hover != null) setState(() => _hover = null);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (e) => _hoverAt(e.localPosition, size, timeline),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: painter),
                if (hover != null) ...[
                  Positioned(
                    left: hover.at.dx - 6,
                    top: hover.at.dy - 6,
                    child: IgnorePointer(
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: hover.series.color,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  _tooltip(hover.point.tooltip, hover.at, size, style),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// The hovered point's tooltip card, beside the point and kept inside
  /// the plot: right of it unless that would run off the edge, above it
  /// unless it's near the top.
  Widget _tooltip(String text, Offset at, Size size, TextStyle style) {
    const width = 190.0;
    const gap = 10.0;
    final right = at.dx + gap + width <= size.width;
    final below = at.dy < 70;
    return Positioned(
      left: right ? at.dx + gap : null,
      right: right ? null : size.width - at.dx + gap,
      top: below ? at.dy + gap : null,
      bottom: below ? null : size.height - at.dy + gap,
      child: IgnorePointer(
        child: Container(
          constraints: const BoxConstraints(maxWidth: width),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0x1A000000)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x26000000),
                offset: Offset(0, 2),
                blurRadius: 8,
              ),
            ],
          ),
          child: Text(text, style: style.copyWith(height: 1.4)),
        ),
      ),
    );
  }

  /// The x axis: one label per step, or a date at each midnight of the
  /// timeline (thinned out when the days are too narrow to fit one each).
  Widget _xLabels(TextStyle style) {
    final timeline = _timeline;
    if (timeline == null) {
      return Row(
        children: [
          for (final label in widget.labels)
            Expanded(
              child: Text(label, style: style, textAlign: TextAlign.center),
            ),
        ],
      );
    }
    const labelWidth = 56.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final ticks = timeline.ticks;
        final every = trendLabelEvery(ticks.length, width);
        return SizedBox(
          height: (style.fontSize ?? 12) * 1.6,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < ticks.length; i += every)
                Positioned(
                  left: timeline.x(ticks[i], width) - labelWidth / 2,
                  width: labelWidth,
                  child: Text(
                    '${ticks[i].day.toString().padLeft(2, '0')} '
                    '${_months[ticks[i].month - 1]}',
                    style: style,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  void didUpdateWidget(MultiSeriesPriceTrendChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    // New data may no longer have the hovered point where it was.
    if (oldWidget.series != widget.series) _hover = null;
  }

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.tableData.copyWith(
      fontSize: Responsive.isLaptop(context) ? 10 : 12,
      fontWeight: FontWeight.w400,
      color: const Color(0xFF3E3E3E),
    );
    final timeline = _timeline != null;
    final legend = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _legendItem(
          'ALL',
          null,
          style.copyWith(
            color: _selectedSupplier == null
                ? style.color
                : const Color(0xFFA7A7A7),
          ),
          () => _selectSupplier(null),
          selected: _selectedSupplier == null,
        ),
        for (final series in widget.series) ...[
          const SizedBox(width: 16),
          _legendItem(
            series.label,
            series.color,
            style.copyWith(
              color:
                  _selectedSupplier != null && _selectedSupplier != series.label
                  ? const Color(0xFFA7A7A7)
                  : style.color,
            ),
            () => _selectSupplier(series.label),
            selected: _selectedSupplier == series.label,
          ),
        ],
      ],
    );
    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 40,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var index = 0; index <= 5; index++)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          (widget.maxValue -
                                  index *
                                      (widget.maxValue - widget.minValue) /
                                      5)
                              .toStringAsFixed(_axisDecimals),
                          style: style.copyWith(
                            color:
                                (widget.maxValue -
                                            index *
                                                (widget.maxValue -
                                                    widget.minValue) /
                                                5 -
                                            widget.targetValue)
                                        .abs() <
                                    0.001
                                ? const Color(0xFF2084FF)
                                : style.color,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: (style.fontSize ?? 12) * 0.6,
                  ),
                  child: _plot(style),
                ),
              ),
              // Room for the last midnight's date, centred on the right edge.
              if (timeline) const SizedBox(width: 28),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: EdgeInsets.only(left: 40, right: timeline ? 28 : 0),
          child: _xLabels(style),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 32,
          width: double.infinity,
          child: FittedBox(fit: BoxFit.scaleDown, child: legend),
        ),
      ],
    );
  }

  Widget _legendItem(
    String label,
    Color? color,
    TextStyle style,
    VoidCallback onTap, {
    required bool selected,
  }) {
    final selectedStyle = style.copyWith(
      fontSize: (style.fontSize ?? 12) + 2,
      fontWeight: FontWeight.w600,
    );
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 400);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: AnimatedSize(
            duration: duration,
            reverseDuration: duration,
            curve: Curves.easeInOutCubic,
            alignment: Alignment.center,
            child: AnimatedSwitcher(
              duration: duration,
              reverseDuration: duration,
              switchInCurve: Curves.easeInOutCubic,
              switchOutCurve: Curves.easeInOutCubic,
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              // Both versions share a center, so expanding and contracting
              // dissolve equally in either selection direction.
              layoutBuilder: (currentChild, previousChildren) => Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  for (final previous in previousChildren)
                    Positioned.fill(
                      child: OverflowBox(
                        alignment: Alignment.center,
                        minWidth: 0,
                        maxWidth: double.infinity,
                        minHeight: 0,
                        maxHeight: double.infinity,
                        child: previous,
                      ),
                    ),
                  ?currentChild,
                ],
              ),
              child: Row(
                key: ValueKey(selected),
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: selected ? 22 : 20,
                    height: selected ? 14 : 12,
                    child: Center(
                      child: Opacity(
                        opacity: selected ? 1 : 0.55,
                        child: SizedBox(
                          width: selected ? 22 : 20,
                          height: selected ? 14 : 12,
                          child: CustomPaint(
                            painter: _TrendLegendPainter(
                              color,
                              selected: selected,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: selected ? selectedStyle : style,
                    maxLines: 1,
                    softWrap: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MultiSeriesPriceTrendPainter extends CustomPainter {
  const _MultiSeriesPriceTrendPainter({
    required this.series,
    required this.minValue,
    required this.maxValue,
    required this.targetValue,
    required this.insetPoints,
    required this.showLineShadow,
    required this.seriesOpacity,
    this.timeline,
  });

  final List<PriceTrendSeries> series;
  final double minValue;
  final double maxValue;
  final double? targetValue;
  final bool insetPoints;
  final bool showLineShadow;
  final Map<String, double> seriesOpacity;
  final _Timeline? timeline;

  void _dottedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint, {
    double dash = 2,
  }) {
    final distance = (end - start).distance;
    if (distance == 0) return;
    final direction = (end - start) / distance;
    for (var position = 0.0; position < distance; position += dash + 2) {
      canvas.drawLine(
        start + direction * position,
        start + direction * (position + dash).clamp(0, distance),
        paint,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || maxValue <= minValue) return;
    final grid = Paint()
      ..color = const Color(0x1A000000)
      ..strokeWidth = 1;
    final timeline = this.timeline;
    for (var index = 0; index <= 5; index++) {
      final step = index / 5;
      if (index != 5) {
        _dottedLine(
          canvas,
          Offset(0, size.height * step),
          Offset(size.width, size.height * step),
          grid,
        );
      }
      if (timeline == null) {
        _dottedLine(
          canvas,
          Offset(size.width * step, 0),
          Offset(size.width * step, size.height),
          grid,
        );
      }
    }
    // On a time axis the vertical gridlines are the midnights.
    if (timeline != null) {
      for (final tick in timeline.ticks) {
        final x = timeline.x(tick, size.width);
        _dottedLine(canvas, Offset(x, 0), Offset(x, size.height), grid);
      }
    }
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()
        ..color = const Color(0x4D00001A)
        ..strokeWidth = 1,
    );
    double y(double value) =>
        size.height * (1 - (value - minValue) / (maxValue - minValue));
    if (targetValue != null &&
        targetValue! >= minValue &&
        targetValue! <= maxValue) {
      _dottedLine(
        canvas,
        Offset(0, y(targetValue!)),
        Offset(size.width, y(targetValue!)),
        Paint()
          ..color = const Color(0xFF2084FF)
          ..strokeWidth = 1.5,
        dash: 3,
      );
    }
    for (final line in series) {
      if (timeline == null ? line.values.isEmpty : line.points.isEmpty) {
        continue;
      }
      final opacity = seriesOpacity[line.label] ?? 1;
      if (opacity <= 0) continue;
      final color = line.color.withValues(alpha: line.color.a * opacity);
      final points = <Offset>[];
      final path = Path();
      if (timeline != null) {
        // A step line: the price holds until the next point's time, then
        // moves straight to it; the last price holds on to the tail's end.
        for (final reading in line.points) {
          final point = Offset(
            timeline.x(reading.at, size.width),
            y(reading.value),
          );
          if (points.isEmpty) {
            path.moveTo(point.dx, point.dy);
          } else {
            path.lineTo(point.dx, points.last.dy);
            path.lineTo(point.dx, point.dy);
          }
          points.add(point);
        }
        final tailEnd = timeline.tailEnd;
        if (tailEnd != null && tailEnd.isAfter(line.points.last.at)) {
          path.lineTo(timeline.x(tailEnd, size.width), points.last.dy);
        }
      }
      // A null value is a gap, so the line is drawn as one subpath per run
      // of readings rather than one path through every step.
      var drawing = false;
      for (
        var index = 0;
        timeline == null && index < line.values.length;
        index++
      ) {
        final value = line.values[index];
        if (value == null) {
          drawing = false;
          continue;
        }
        final point = Offset(
          insetPoints
              ? size.width * (index + 0.5) / line.values.length
              : line.values.length == 1
              ? size.width / 2
              : size.width * index / (line.values.length - 1),
          y(value),
        );
        points.add(point);
        if (drawing) {
          path.lineTo(point.dx, point.dy);
        } else {
          path.moveTo(point.dx, point.dy);
          drawing = true;
        }
      }
      if (points.isEmpty) continue;
      if (showLineShadow) {
        canvas.drawPath(
          path,
          Paint()
            ..color = line.color.withValues(alpha: 0.22 * opacity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
        );
      }
      final stroke = Paint()
        ..color = color
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke;
      canvas.drawPath(path, stroke);
      for (final point in points) {
        canvas.drawCircle(
          point,
          showLineShadow ? 2.5 : 3,
          Paint()..color = Colors.white.withValues(alpha: opacity),
        );
        canvas.drawCircle(point, showLineShadow ? 2.5 : 3, stroke);
      }
    }
  }

  @override
  bool shouldRepaint(_MultiSeriesPriceTrendPainter oldDelegate) =>
      series != oldDelegate.series ||
      minValue != oldDelegate.minValue ||
      maxValue != oldDelegate.maxValue ||
      targetValue != oldDelegate.targetValue ||
      insetPoints != oldDelegate.insetPoints ||
      showLineShadow != oldDelegate.showLineShadow ||
      seriesOpacity != oldDelegate.seriesOpacity ||
      timeline?.start != oldDelegate.timeline?.start ||
      timeline?.end != oldDelegate.timeline?.end ||
      timeline?.tailEnd != oldDelegate.timeline?.tailEnd;
}

class _TrendLegendPainter extends CustomPainter {
  const _TrendLegendPainter(this.color, {this.selected = false});
  final Color? color;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    if (color == null) {
      const colors = [
        Color(0xFF8B7CFF),
        Color(0xFFFF8484),
        Color(0xFF4FD7F8),
        Color(0xFFFFA15B),
        Color(0xFF6680FF),
      ];
      for (var i = 0; i < colors.length; i++) {
        canvas.drawLine(
          Offset(0, 1 + i * (size.height - 2) / 4),
          Offset(size.width, 1 + i * (size.height - 2) / 4),
          Paint()
            ..color = colors[i]
            ..strokeWidth = selected ? 1.5 : 1,
        );
      }
      return;
    }
    final stroke = Paint()
      ..color = color!
      ..strokeWidth = selected ? 2 : 1.5;
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      stroke,
    );
    canvas.drawCircle(
      size.center(Offset.zero),
      selected ? 4 : 3,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      size.center(Offset.zero),
      selected ? 4 : 3,
      stroke..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_TrendLegendPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.selected != selected;
}
