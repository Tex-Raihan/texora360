// Materials Booking (backend2/controllers/materials_booking_controller.go):
// the cost sheet lines that are ready to be booked, the suppliers the CEO
// approved for each, and the bookings made against them.

double _number(Object? v) => v is num ? v.toDouble() : 0;
int _int(Object? v) => v is num ? v.toInt() : 0;
String _text(Object? v) => v is String ? v : '';

/// A row's statuses, as backend2 sends them.
abstract final class MaterialsBookingStatus {
  static const waitingForBooking = 'Waiting for Booking';
  static const waitingSupplier = 'Waiting Supplier';
  static const supplierRejected = 'Supplier Rejected';
  static const partiallyBooked = 'Partially Booked';
  static const booked = 'Booked';
}

/// A supplier the line's approved quotation awarded it to.
class MaterialsBookingSupplier {
  final int supplierId;
  final String name;
  final double approvedPrice;
  final double awardedQty;

  const MaterialsBookingSupplier({
    required this.supplierId,
    required this.name,
    required this.approvedPrice,
    required this.awardedQty,
  });

  factory MaterialsBookingSupplier.fromJson(Map<String, dynamic> json) =>
      MaterialsBookingSupplier(
        supplierId: _int(json['supplierId']),
        name: _text(json['supplierName']),
        approvedPrice: _number(json['approvedPrice']),
        awardedQty: _number(json['awardedQty']),
      );
}

/// One booking made against a line.
class MaterialsBookingEntry {
  final String bookingNo;
  final int supplierId;
  final String supplierName;
  final double qty;
  final double unitPrice;
  final double value;
  final String currency;
  final String unit;
  final String deliveryLocation;
  final String deliveryDate;
  final String status;

  /// Why the supplier rejected it.
  final String rejectReason;

  /// The PI the supplier submitted for it; '' until then.
  final String piNumber;
  final String piSubmittedAt;

  /// Where its approval is, e.g. 'Pending Audit'.
  final String piStatus;
  final String createdByName;
  final String createdAt;

  const MaterialsBookingEntry({
    required this.bookingNo,
    required this.supplierId,
    required this.supplierName,
    required this.qty,
    required this.unitPrice,
    required this.value,
    required this.currency,
    required this.unit,
    required this.deliveryLocation,
    required this.deliveryDate,
    required this.status,
    required this.rejectReason,
    this.piNumber = '',
    this.piSubmittedAt = '',
    this.piStatus = '',
    required this.createdByName,
    required this.createdAt,
  });

  factory MaterialsBookingEntry.fromJson(Map<String, dynamic> json) =>
      MaterialsBookingEntry(
        bookingNo: _text(json['bookingNo']),
        supplierId: _int(json['supplierId']),
        supplierName: _text(json['supplierName']),
        qty: _number(json['qty']),
        unitPrice: _number(json['unitPrice']),
        value: _number(json['value']),
        currency: _text(json['currency']),
        unit: _text(json['unit']),
        deliveryLocation: _text(json['deliveryLocation']),
        deliveryDate: _text(json['deliveryDate']),
        status: _text(json['status']),
        rejectReason: _text(json['rejectReason']),
        piNumber: _text(json['piNumber']),
        piSubmittedAt: _text(json['piSubmittedAt']),
        piStatus: _text(json['piStatus']),
        createdByName: _text(json['createdByName']),
        createdAt: _text(json['createdAt']),
      );

  bool get isRejected => status == '7120_mb_supplier_rejected';

  String get statusLabel => switch (status) {
    '7100_mb_waiting_supplier' => MaterialsBookingStatus.waitingSupplier,
    '7110_mb_booked' => MaterialsBookingStatus.booked,
    '7120_mb_supplier_rejected' => MaterialsBookingStatus.supplierRejected,
    _ => status,
  };
}

/// The line's share of a PI entered without a booking; its qty counts as
/// booked.
class MaterialsBookingDirectPi {
  final int id;
  final String piNumber;
  final int supplierId;
  final String supplierName;
  final double qty;
  final double value;
  final String submittedAt;
  final String status;

  MaterialsBookingDirectPi.fromJson(Map<String, dynamic> json)
    : id = _int(json['id']),
      piNumber = _text(json['piNumber']),
      supplierId = _int(json['supplierId']),
      supplierName = _text(json['supplierName']),
      qty = _number(json['qty']),
      value = _number(json['value']),
      submittedAt = _text(json['submittedAt']),
      status = _text(json['status']);
}

/// One cost sheet line of the Materials Booking page. [bookings] is only
/// filled when the line was read on its own.
class MaterialsBookingItem {
  final int itemId;

  /// '' when not booked, the booking's own number with one booking, and
  /// `Booked-<count>` with several.
  final String bookingId;
  final int bookingCount;
  final String buyer;
  final String style;
  final String csNumber;
  final String usn;
  final String itemName;
  final String category;
  final String source;
  final String unit;
  final String currency;
  final String approvedSupplier;
  final String approvedPriceLabel;
  final List<MaterialsBookingSupplier> suppliers;
  final double orderQty;
  final double cadConsumption;
  final double cadWastage;
  final double requiredQty;
  final double bookingQty;
  final double balanceQty;
  final double balancePercent;
  final String status;
  final String statusDate;
  final List<MaterialsBookingEntry> bookings;
  final List<MaterialsBookingDirectPi> directPis;

  const MaterialsBookingItem({
    required this.itemId,
    required this.bookingId,
    required this.bookingCount,
    required this.buyer,
    required this.style,
    required this.csNumber,
    required this.usn,
    required this.itemName,
    required this.category,
    required this.source,
    required this.unit,
    required this.currency,
    required this.approvedSupplier,
    required this.approvedPriceLabel,
    required this.suppliers,
    required this.orderQty,
    required this.cadConsumption,
    required this.cadWastage,
    required this.requiredQty,
    required this.bookingQty,
    required this.balanceQty,
    required this.balancePercent,
    required this.status,
    required this.statusDate,
    required this.bookings,
    this.directPis = const [],
  });

  factory MaterialsBookingItem.fromJson(Map<String, dynamic> json) =>
      MaterialsBookingItem(
        itemId: _int(json['itemId']),
        bookingId: _text(json['bookingId']),
        bookingCount: _int(json['bookingCount']),
        buyer: _text(json['buyer']),
        style: _text(json['style']),
        csNumber: _text(json['csNumber']),
        usn: _text(json['usn']),
        itemName: _text(json['itemName']),
        category: _text(json['category']),
        source: _text(json['source']),
        unit: _text(json['unit']),
        currency: _text(json['currency']),
        approvedSupplier: _text(json['approvedSupplier']),
        approvedPriceLabel: _text(json['approvedPriceLabel']),
        suppliers: [
          for (final s in json['suppliers'] as List? ?? const [])
            MaterialsBookingSupplier.fromJson(s as Map<String, dynamic>),
        ],
        orderQty: _number(json['orderQty']),
        cadConsumption: _number(json['cadConsumption']),
        cadWastage: _number(json['cadWastage']),
        requiredQty: _number(json['requiredQty']),
        bookingQty: _number(json['bookingQty']),
        balanceQty: _number(json['balanceQty']),
        balancePercent: _number(json['balancePercent']),
        status: _text(json['status']),
        statusDate: _text(json['statusDate']),
        bookings: [
          for (final b in json['bookings'] as List? ?? const [])
            MaterialsBookingEntry.fromJson(b as Map<String, dynamic>),
        ],
        directPis: [
          for (final p in json['directPis'] as List? ?? const [])
            MaterialsBookingDirectPi.fromJson(p as Map<String, dynamic>),
        ],
      );

  /// There is still something left to book.
  bool get canBook => suppliers.isNotEmpty && bookableQty(balanceQty) > 0;

  MaterialsBookingSupplier? supplier(int? id) {
    for (final s in suppliers) {
      if (s.supplierId == id) return s;
    }
    return null;
  }

  /// The quantity to offer first for [s]: what is left of its award, never
  /// more than the line's balance.
  double suggestedQty(MaterialsBookingSupplier s) {
    final booked = bookings
        .where((b) => b.supplierId == s.supplierId && !b.isRejected)
        .fold<double>(0, (sum, b) => sum + b.qty);
    final direct = directPis
        .where((p) => p.supplierId == s.supplierId)
        .fold<double>(0, (sum, p) => sum + p.qty);
    final left = s.awardedQty - booked - direct;
    return bookableQty(left > 0 && left < balanceQty ? left : balanceQty);
  }
}

/// [qty] cut to the 4 decimals a booking stores, never rounded up past it,
/// so a full balance is not refused as "over balance".
double bookableQty(double qty) =>
    qty <= 0 ? 0 : (qty * 10000 + 0.001).floor() / 10000;

/// What the merchant enters once for the booking(s) being made.
class MaterialsBookingTerms {
  final String paymentTerm;
  final String deliveryLocation;
  final String partialDelivery;
  final String transportMode;
  final DateTime? deliveryDate;

  const MaterialsBookingTerms({
    this.paymentTerm = 'LC 90 days',
    this.deliveryLocation = '',
    this.partialDelivery = 'Not allowed',
    this.transportMode = '',
    this.deliveryDate,
  });

  MaterialsBookingTerms copyWith({
    String? paymentTerm,
    String? deliveryLocation,
    String? partialDelivery,
    String? transportMode,
    DateTime? deliveryDate,
  }) => MaterialsBookingTerms(
    paymentTerm: paymentTerm ?? this.paymentTerm,
    deliveryLocation: deliveryLocation ?? this.deliveryLocation,
    partialDelivery: partialDelivery ?? this.partialDelivery,
    transportMode: transportMode ?? this.transportMode,
    deliveryDate: deliveryDate ?? this.deliveryDate,
  );

  static const paymentTerms = [
    'LC 90 days',
    'LC 60 days',
    'LC at Sight',
    'TT Advance',
  ];
  static const partialDeliveries = ['Not allowed', 'Allowed'];
  static const transportModes = [
    'Sea Freight',
    'Air Freight',
    'Road Transport',
    'Courier',
  ];

  Map<String, dynamic> toJson() {
    final d = deliveryDate;
    return {
      'paymentTerm': paymentTerm,
      'deliveryLocation': deliveryLocation,
      'partialDelivery': partialDelivery,
      'transportMode': transportMode,
      'deliveryDate': d == null
          ? ''
          : '${d.year.toString().padLeft(4, '0')}-'
                '${d.month.toString().padLeft(2, '0')}-'
                '${d.day.toString().padLeft(2, '0')}',
    };
  }
}
