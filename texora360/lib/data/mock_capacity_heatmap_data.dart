import '../models/capacity_heatmap_model.dart';

const List<String> mockHeatmapMonths = ['Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

const List<CapacityHeatmapRow> mockCapacityHeatmapData = [
  CapacityHeatmapRow(
    label: 'GEAL',
    monthlyValues: {'Jul': 90, 'Aug': 78, 'Sep': 60, 'Oct': 68, 'Nov': 70, 'Dec': 69},
  ),
  CapacityHeatmapRow(
    label: 'RAVN',
    monthlyValues: {'Jul': 85, 'Aug': 80, 'Sep': 55, 'Oct': 74, 'Nov': 68, 'Dec': 49},
  ),
  CapacityHeatmapRow(
    label: 'TRIX',
    monthlyValues: {'Jul': 88, 'Aug': 40, 'Sep': 62, 'Oct': 65, 'Nov': 73, 'Dec': 59},
  ),
  CapacityHeatmapRow(
    label: 'FOLK',
    monthlyValues: {'Jul': 92, 'Aug': 85, 'Sep': 58, 'Oct': 78, 'Nov': 44, 'Dec': 99},
  ),
];