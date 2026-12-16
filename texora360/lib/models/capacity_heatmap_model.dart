class CapacityHeatmapRow {
  final String label;
  final Map<String, int> monthlyValues; // e.g., {'Jul': 90, 'Aug': 78, ...}

  const CapacityHeatmapRow({
    required this.label,
    required this.monthlyValues,
  });
}