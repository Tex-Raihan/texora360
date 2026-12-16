import 'package:flutter/material.dart';
import '../models/performance_overview_model.dart';

const Color _greenAccent = Color(0xFF22BB33);
const Color _greenTrack = Color(0xFF99E0A1);
const Color _redAccent = Color(0xFFE50000);
const Color _redTrack = Color(0xFFFF8A8A);

const List<PerformanceMetricData> mockPerformanceOverviewData = [
  PerformanceMetricData(
    title: 'Utilization %',
    value: '+70%',
    progress: 0.70,
    primaryColor: _greenAccent,
    trackColor: _greenTrack,
  ),
  PerformanceMetricData(
    title: 'Working Hour',
    value: '10.2 Hr',
    progress: 0.65,
    primaryColor: _greenAccent,
    trackColor: _greenTrack,
  ),
  PerformanceMetricData(
    title: 'EPM',
    value: '-\$0.075',
    progress: 0.75,
    primaryColor: _redAccent,
    trackColor: _redTrack,
  ),
  PerformanceMetricData(
    title: 'SMV',
    value: '+22.34',
    progress: 0.80,
    primaryColor: _greenAccent,
    trackColor: _greenTrack,
  ),
  PerformanceMetricData(
    title: 'Machine Earning',
    value: '+\$42',
    progress: 0.72,
    primaryColor: _greenAccent,
    trackColor: _greenTrack,
  ),
  PerformanceMetricData(
    title: 'Sales',
    value: '+\$40.3\nMafdASfefsf',
    progress: 0.82,
    primaryColor: _greenAccent,
    trackColor: _greenTrack,
  ),
  PerformanceMetricData(
    title: 'COGS',
    value: '+\$30.8\nM',
    progress: 0.78,
    primaryColor: _greenAccent,
    trackColor: _greenTrack,
  ),
  PerformanceMetricData(
    title: 'Expense',
    value: '+\$10.2\nM',
    progress: 0.75,
    primaryColor: _greenAccent,
    trackColor: _greenTrack,
  ),
  PerformanceMetricData(
    title: 'Others',
    value: '+\$1 M',
    progress: 0.85,
    primaryColor: _greenAccent,
    trackColor: _greenTrack,
  ),
  PerformanceMetricData(
    title: 'P&L',
    value: '\$0.05\nM',
    progress: 0.88,
    primaryColor: _greenAccent,
    trackColor: _greenTrack,
  ),
];