import '../adapters/material_adapter.dart';
import 'cost_calculators.dart';

class MaterialCalculator {
  /// price × yy plus wastage for one item.
  static double approvedCostWithWastage<T>(T item, MaterialAdapter<T> adapter) {
    return CostCalculatorHelper.costWithWastage(
      adapter.yy(item),
      adapter.price(item),
      adapter.wastage(item),
    );
  }

  /// Sum of [approvedCostWithWastage] for a list.
  static double totalApprovedCost<T>(Iterable<T> items, MaterialAdapter<T> adapter) {
    return items.fold(0.0, (sum, item) => sum + approvedCostWithWastage(item, adapter));
  }

  /// New values for one item, from plain numbers.
  static MaterialItemResult calculateItem({
    required double yy,
    required double price,
    required double wastage,
    required int totalQty,
    required double masterLc,
  }) {
    final double totalReq = totalQty * (yy + (yy * wastage / 100));
    final double totalProjectedAmount = price * totalReq;
    final double cost = masterLc != 0 ? (totalProjectedAmount / masterLc) * 100 : 0.0;
    final double perPcsValue = totalQty != 0 ? totalProjectedAmount / totalQty : 0.0;

    return MaterialItemResult(
      totalReq: totalReq,
      totalProjectedAmount: totalProjectedAmount,
      cost: cost,
      perPcsValue: perPcsValue,
    );
  }
  
  static MaterialRecalculationResult<T> recalculate<T>({
    required List<T> items,
    required MaterialAdapter<T> adapter,
    required int totalQty,
    required double masterLc,
  }) {
    final apply = adapter.applyResult;
    if (apply == null) {
      throw StateError('MaterialAdapter<$T>.applyResult is required for recalculate');
    }

    final List<T> updated = items.map((item) {
      final result = calculateItem(
        yy: adapter.yy(item),
        price: adapter.price(item),
        wastage: adapter.wastage(item),
        totalQty: totalQty,
        masterLc: masterLc,
      );
      return apply(item, result);
    }).toList();

    final totalProjectedSum = totalProjected(updated, adapter);
    return MaterialRecalculationResult<T>(
      items: updated,
      totalProjectedSum: totalProjectedSum,
      singleUnitPrice:
          SingleUnitPriceCalculator.calculate(totalProjectedSum, totalQty) ?? 0.0,
    );
  }

  static double totalReq<T>(Iterable<T> items, MaterialAdapter<T> adapter) {
    return items.fold(0.0, (sum, i) => sum + adapter.totalReq(i));
  }

  static double totalProjected<T>(Iterable<T> items, MaterialAdapter<T> adapter) {
    return items.fold(0.0, (sum, i) => sum + adapter.totalProjectedAmount(i));
  }

  static double totalCost<T>(Iterable<T> items, MaterialAdapter<T> adapter) {
    return items.fold(0.0, (sum, i) => sum + adapter.cost(i));
  }

  static double totalPiValue<T>(Iterable<T> items, MaterialAdapter<T> adapter) {
    return items.fold(0.0, (sum, i) => sum + adapter.totalPiValue(i));
  }

  /// Σ totalProjectedAmount / Σ totalReq. Null when Σ totalReq is 0.
  static double? avgMatPrice<T>(Iterable<T> items, MaterialAdapter<T> adapter) {
    final double reqSum = totalReq(items, adapter);
    if (reqSum == 0) return null;
    return totalProjected(items, adapter) / reqSum;
  }
}

class MaterialRecalculationResult<T> {
  /// Your own item objects, updated through [MaterialAdapter.applyResult].
  final List<T> items;
  final double totalProjectedSum;
  final double singleUnitPrice;

  const MaterialRecalculationResult({
    required this.items,
    required this.totalProjectedSum,
    required this.singleUnitPrice,
  });
}
