/// lib/models/chart_data_model.dart

class ChartData {
  final String month;
  final double confirmed;
  final double projection;
  final double openCapacity;
  final double capacity;

  const ChartData({
    required this.month,
    this.confirmed = 0,
    required this.projection,
    required this.openCapacity,
    required this.capacity,
  });
}