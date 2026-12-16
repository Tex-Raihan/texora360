/// One of the signed-in supplier's material bookings
/// (backend2/controllers/supplier_portal_bookings_controller.go).
class SupplierBooking {
  const SupplierBooking({
    required this.id,
    required this.bookingNo,
    required this.bidId,
    required this.buyer,
    required this.style,
    required this.factory,
    required this.category,
    required this.usn,
    required this.itemName,
    required this.qty,
    required this.unit,
    required this.unitPrice,
    required this.value,
    required this.currency,
    required this.paymentTerm,
    required this.deliveryLocation,
    required this.partialDelivery,
    required this.transportMode,
    required this.deliveryDate,
    required this.bookedAt,
    required this.status,
    required this.rejectReason,
    required this.respondedAt,
    required this.piId,
    required this.piStatus,
    required this.piSubmittedAt,
  });

  static const waiting = 'Waiting for Confirmation';
  static const confirmed = 'Confirmed';
  static const rejected = 'Rejected';

  final int id;
  final String bookingNo;
  final String bidId;
  final String buyer;
  final String style;
  final String factory;
  final String category;
  final String usn;
  final String itemName;
  final double qty;
  final String unit;
  final double unitPrice;
  final double value;
  final String currency;
  final String paymentTerm;
  final String deliveryLocation;
  final String partialDelivery;
  final String transportMode;
  final DateTime? deliveryDate;
  final DateTime? bookedAt;
  final String status;
  final String rejectReason;
  final DateTime? respondedAt;

  /// The PI it is on (null without one), and when that was sent.
  final int? piId;
  final String piStatus;
  final DateTime? piSubmittedAt;

  bool get isWaiting => status == waiting;
  bool get isConfirmed => status == confirmed;

  factory SupplierBooking.fromJson(Map<String, dynamic> json) {
    String text(String key) => json[key] as String? ?? '';
    double number(String key) => (json[key] as num?)?.toDouble() ?? 0;
    DateTime? date(String key) => DateTime.tryParse(text(key))?.toLocal();

    return SupplierBooking(
      id: (json['id'] as num).toInt(),
      bookingNo: text('bookingNo'),
      bidId: text('bidId'),
      buyer: text('buyer'),
      style: text('style'),
      factory: text('factory'),
      category: text('category'),
      usn: text('usn'),
      itemName: text('itemName'),
      qty: number('qty'),
      unit: text('unit'),
      unitPrice: number('unitPrice'),
      value: number('value'),
      currency: text('currency'),
      paymentTerm: text('paymentTerm'),
      deliveryLocation: text('deliveryLocation'),
      partialDelivery: text('partialDelivery'),
      transportMode: text('transportMode'),
      deliveryDate: date('deliveryDate'),
      bookedAt: date('bookedAt'),
      status: text('status'),
      rejectReason: text('rejectReason'),
      respondedAt: date('respondedAt'),
      piId: (json['piId'] as num?)?.toInt(),
      piStatus: text('piStatus'),
      piSubmittedAt: date('piSubmittedAt'),
    );
  }

  String get qtyText => '${formatNumber(qty)} $unit'.trim();
  String get unitPriceText => _money(unitPrice, 4);
  String get valueText => _money(value, 2);

  String _money(double v, int decimals) =>
      '${currency.isEmpty || currency == 'USD' ? r'$' : currency} '
      '${formatNumber(v, decimals: decimals)}';

  /// [v] with thousands separators and no trailing zeros.
  static String formatNumber(double v, {int decimals = 4}) {
    final parts = v.toStringAsFixed(decimals).split('.');
    final whole = parts[0].replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    final fraction = parts.length > 1
        ? parts[1].replaceFirst(RegExp(r'0+$'), '')
        : '';
    return fraction.isEmpty ? whole : '$whole.$fraction';
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static String formatDate(DateTime? d) => d == null
      ? '-'
      : '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';
}
