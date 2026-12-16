import 'order_book_json_helpers.dart';

/// One Merchandising Dashboard "Order Breakdown" task — an order booked with
/// "Add size later" ([OrderBook.sizeLater]) whose size breakdown hasn't been
/// given yet. Mirrors backend2/dto/orderbook.go's
/// OrderBookPendingBreakdownDTO, served at GET /orderbook/pending-breakdown.
class OrderBookPendingBreakdown {
  final int orderBookId;
  final String csNumber;
  final String styleNum;
  final int buyerId;
  final String buyerName;
  final String brand;
  final String factory;
  final String status;
  final List<String> colour;
  final List<String> poNumbers;

  /// Σ the POs' colour-wise Order Qty.
  final int orderQty;

  /// Earliest PO PCD (ISO YYYY-MM-DD), or '' when the order has no PO yet.
  final String pcd;
  final String shipDate;
  final String salesContractNumber;
  final DateTime? createdAt;
  final String createdByName;

  /// Whole days since the order was created — the task's age.
  final int daysPending;

  const OrderBookPendingBreakdown({
    required this.orderBookId,
    this.csNumber = '',
    this.styleNum = '',
    this.buyerId = 0,
    this.buyerName = '',
    this.brand = '',
    this.factory = '',
    this.status = '',
    this.colour = const [],
    this.poNumbers = const [],
    this.orderQty = 0,
    this.pcd = '',
    this.shipDate = '',
    this.salesContractNumber = '',
    this.createdAt,
    this.createdByName = '',
    this.daysPending = 0,
  });

  factory OrderBookPendingBreakdown.fromJson(Map<String, dynamic> json) =>
      OrderBookPendingBreakdown(
        orderBookId: orderBookIntFrom(json['orderBookId']),
        csNumber: json['csNumber'] as String? ?? '',
        styleNum: json['styleNum'] as String? ?? '',
        buyerId: orderBookIntFrom(json['buyerId']),
        buyerName: json['buyerName'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        factory: json['factory'] as String? ?? '',
        status: json['status'] as String? ?? '',
        colour: orderBookStringListFrom(json['colour']),
        poNumbers: orderBookStringListFrom(json['poNumbers']),
        orderQty: orderBookIntFrom(json['orderQty']),
        pcd: json['pcd'] as String? ?? '',
        shipDate: json['shipDate'] as String? ?? '',
        salesContractNumber: json['salesContractNumber'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
        createdByName: json['createdByName'] as String? ?? '',
        daysPending: orderBookIntFrom(json['daysPending']),
      );
}
