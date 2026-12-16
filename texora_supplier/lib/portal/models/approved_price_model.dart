enum ApprovedPriceStatus {
  booked('Booked'),
  awaitingBooking('Awaiting booking');

  const ApprovedPriceStatus(this.label);
  final String label;
}

/// One row of the dashboard "Approved prices List" table.
class ApprovedPrice {
  final String quotationId;
  final String buyer;
  final String category;
  final String itemName;
  final String factory;
  final double unitPrice;

  /// Total quantity, in [unit].
  final int totalQty;
  final String unit;
  final DateTime approvedAt;
  final ApprovedPriceStatus status;

  const ApprovedPrice({
    required this.quotationId,
    required this.buyer,
    required this.category,
    required this.itemName,
    required this.factory,
    required this.unitPrice,
    required this.totalQty,
    this.unit = 'MTR',
    required this.approvedAt,
    required this.status,
  });
}
