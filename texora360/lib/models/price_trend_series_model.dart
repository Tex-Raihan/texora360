import 'package:flutter/material.dart';

/// One reading on a time axis: [value] from [at] on, until the next point.
/// [tooltip] is what hovering the point shows.
class PriceTrendPoint {
  const PriceTrendPoint({
    required this.at,
    required this.value,
    this.tooltip = '',
  });

  final DateTime at;
  final double value;
  final String tooltip;
}

class PriceTrendSeries {
  const PriceTrendSeries({
    required this.label,
    required this.color,
    this.values = const [],
    this.points = const [],
  });

  final String label;
  final Color color;

  /// One value per x label. A null is a gap — no reading for that step,
  /// e.g. a day before the supplier placed their first bid — and the line
  /// breaks around it instead of dropping to zero.
  final List<double?> values;

  /// The readings on a time axis, oldest first — used instead of [values]
  /// when the chart is given a timeline.
  final List<PriceTrendPoint> points;
}
