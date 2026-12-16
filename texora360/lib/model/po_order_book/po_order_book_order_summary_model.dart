import 'po_order_book_json_helpers.dart';

/// One Order Book row's own POs, rolled up — mirrors backend2/dto/
/// po_orderbook.go's PoOrderBookOrderSummaryDTO. Used by the Order Book
/// list page (GET /po-orderbook/summary) instead of fetching every PO row
/// and correlating them by orderBookId client-side, which silently drops
/// an order's data once total POs exceed one page.
class PoOrderBookOrderSummary {
  final int orderBookId;
  final List<String> poNumbers; //poNumbers

  /// Σ each PO's colour rows, counting each colour once per PO (see
  /// PoOrderBookMatrixEntry.orderQty).
  final int orderQty;

  /// The part of [orderQty] the cost sheet is costed on: the POs that count
  /// (approved, or booked with the order before costing). The rest is still
  /// waiting for PO approval.
  final int costedQty;

  /// Earliest of the order's POs (ISO YYYY-MM-DD), or '' if it has none.
  final String pcd;
  final String shipDate;

  /// Σ the order's PO values (each PO's qty × its own PO FOB).
  final double totalPoValue;

  /// How many of the order's POs sit in each PO status ([PoStatus] code).
  final Map<String, int> statusCounts;

  const PoOrderBookOrderSummary({
    required this.orderBookId,
    this.poNumbers = const [],
    this.orderQty = 0,
    this.costedQty = 0,
    this.pcd = '',
    this.shipDate = '',
    this.totalPoValue = 0,
    this.statusCounts = const {},
  });

  factory PoOrderBookOrderSummary.fromJson(Map<String, dynamic> json) =>
      PoOrderBookOrderSummary(
        orderBookId: poOrderBookIntFrom(json['orderBookId']),
        poNumbers: json['poNumbers'] == null
            ? const []
            : (json['poNumbers'] as List).map((e) => e as String).toList(),
        orderQty: poOrderBookIntFrom(json['orderQty']),
        costedQty: poOrderBookIntFrom(json['costedQty']),
        pcd: json['pcd'] as String? ?? '',
        shipDate: json['shipDate'] as String? ?? '',
        totalPoValue: poOrderBookDoubleFrom(json['totalPoValue']),
        statusCounts: json['statusCounts'] is Map
            ? {
                for (final e in (json['statusCounts'] as Map).entries)
                  e.key.toString(): poOrderBookIntFrom(e.value),
              }
            : const {},
      );
}
