/// (buyer name, category name...), and the 12 months + total are pre-formatted display strings.
class MonthlyStatusData {
  final String label;
  final String jan;
  final String feb;
  final String mar;
  final String apr;
  final String may;
  final String jun;
  final String jul;
  final String aug;
  final String sep;
  final String oct;
  final String nov;
  final String dec;
  final String total;
  final bool isGrandTotal;

  const MonthlyStatusData({
    required this.label,
    required this.jan,
    required this.feb,
    required this.mar,
    required this.apr,
    required this.may,
    required this.jun,
    required this.jul,
    required this.aug,
    required this.sep,
    required this.oct,
    required this.nov,
    required this.dec,
    required this.total,
    this.isGrandTotal = false,
  });

  /// Builds a row from 12 values in display order — the widget's
  /// monthLabels decide which month each slot is, so a fiscal year
  /// (Apr … Mar) fills jan…dec positionally with Apr…Mar.
  factory MonthlyStatusData.fromValues({
    required String label,
    required List<String> values,
    required String total,
    bool isGrandTotal = false,
  }) {
    assert(values.length == 12, 'MonthlyStatusData needs 12 month values');
    final v = [...values, ...List.filled(12, '')].take(12).toList();
    return MonthlyStatusData(
      label: label,
      jan: v[0], feb: v[1], mar: v[2], apr: v[3], may: v[4], jun: v[5],
      jul: v[6], aug: v[7], sep: v[8], oct: v[9], nov: v[10], dec: v[11],
      total: total,
      isGrandTotal: isGrandTotal,
    );
  }

  List<String> get monthValues =>
      [jan, feb, mar, apr, may, jun, jul, aug, sep, oct, nov, dec];
}