import 'package:flutter/material.dart';

class PerformanceMetricData {
  final String title;
  final String value;
  final double progress; // 0.0 to 1.0 representation
  final Color primaryColor;
  final Color trackColor;
  final String comparisonText;
  final bool? comparisonPositive; // null = gray, true = green, false = red

  const PerformanceMetricData({
    required this.title,
    required this.value,
    required this.progress,
    required this.primaryColor,
    required this.trackColor,
    this.comparisonText = '+vs Last year',
    this.comparisonPositive,
  });
}