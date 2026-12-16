/// One approved price of the supplier's (GET /supplier-portal/bookings/list),
/// and the row of the pages still on mock data (PO List, PI pages). Real
/// bookings are SupplierBooking.
class BookingRow {
  const BookingRow({
    required this.sl,
    required this.bookingId,
    required this.bidId,
    required this.buyer,
    required this.category,
    required this.itemName,
    required this.factory,
    required this.bookingDate,
    required this.quantity,
    this.unit = '',
    required this.requiredDate,
    required this.approved,
    required this.style,
    required this.garmentPo,
    required this.unitPrice,
    this.paymentTerm = 'LC 90 days',
    this.partialDelivery = 'Not allowed',
    this.transportMode = 'By Sea',
  });

  final int sl;
  final String bookingId;
  final String bidId;
  final String buyer;
  final String category;
  final String itemName;
  final String factory;
  final DateTime bookingDate;
  final double quantity;
  final String unit;
  final DateTime? requiredDate;
  final bool approved;
  final String style;
  final String garmentPo;
  final double unitPrice;
  final String paymentTerm;
  final String partialDelivery;
  final String transportMode;

  factory BookingRow.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(Object? value, String field) {
      final date = value is String ? DateTime.tryParse(value) : null;
      if (date == null) throw FormatException('Booking has invalid $field');
      return date;
    }

    DateTime? parseOptionalDate(Object? value) =>
        value is String ? DateTime.tryParse(value) : null;

    return BookingRow(
      sl: 0,
      bookingId: json['bookingId'] as String,
      bidId: json['bidId'] as String? ?? '',
      buyer: json['buyer'] as String? ?? '',
      category: json['category'] as String? ?? '',
      itemName: json['itemName'] as String? ?? '',
      factory: json['factory'] as String? ?? '',
      bookingDate: parseDate(json['bookingDate'], 'bookingDate'),
      quantity: (json['quantity'] as num).toDouble(),
      unit: json['unit'] as String? ?? '',
      requiredDate: parseOptionalDate(json['requiredDate']),
      approved: json['approved'] as bool? ?? false,
      style: json['style'] as String? ?? '',
      garmentPo: json['garmentPo'] as String? ?? '',
      unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? 0,
    );
  }
}
