/// New values the package calculated for one material item.
class MaterialItemResult {
  final double totalReq; /// totalQty × (yy + yy × wastage / 100)
  final double totalProjectedAmount; /// price × totalReq 
  final double cost; /// totalProjectedAmount / masterLc × 100
  final double perPcsValue; /// totalProjectedAmount / totalQty

  const MaterialItemResult({
    required this.totalReq,
    required this.totalProjectedAmount,
    required this.cost,
    required this.perPcsValue,
  });
}

class MaterialAdapter<T> {
  final double Function(T item) yy;
  final double Function(T item) price;
  final double Function(T item) wastage;
  final double Function(T item) totalReq;
  final double Function(T item) totalProjectedAmount;
  final double Function(T item) cost;
  final double Function(T item) totalPiValue;
  final T Function(T item, MaterialItemResult result)? applyResult;

  const MaterialAdapter({
    required this.yy,
    required this.price,
    required this.wastage,
    this.totalReq = _zero,
    this.totalProjectedAmount = _zero,
    this.cost = _zero,
    this.totalPiValue = _zero,
    this.applyResult,
  });

  static double _zero(Object? _) => 0.0;
}
