double _number(Object? v) => v is num ? v.toDouble() : 0;
int _int(Object? v) => v is num ? v.toInt() : 0;
String _text(Object? v) => v is String ? v : '';

/// What a supplier's PI can be entered for (backend2 GET
/// /supplier-pis/awaiting): a booking without a PI, or with [bookingId] 0
/// what is left to book of a line with one of its approved suppliers.
class AwaitingPi {
  final int itemId;
  final int supplierId;
  final String supplierName;
  final int bookingId;
  final String bookingNo;
  final String bookingDate;
  final String deliveryDate;
  final String paymentTerm;
  final String buyer;
  final String style;
  final String csNumber;
  final String usn;
  final String itemName;
  final String unit;
  final String currency;
  final double approvedPrice;
  final double qty;

  AwaitingPi.fromJson(Map<String, dynamic> json)
    : itemId = _int(json['itemId']),
      supplierId = _int(json['supplierId']),
      supplierName = _text(json['supplierName']),
      bookingId = _int(json['bookingId']),
      bookingNo = _text(json['bookingNo']),
      bookingDate = _text(json['bookingDate']),
      deliveryDate = _text(json['deliveryDate']),
      paymentTerm = _text(json['paymentTerm']),
      buyer = _text(json['buyer']),
      style = _text(json['style']),
      csNumber = _text(json['csNumber']),
      usn = _text(json['usn']),
      itemName = _text(json['itemName']),
      unit = _text(json['unit']),
      currency = _text(json['currency']),
      approvedPrice = _number(json['approvedPrice']),
      qty = _number(json['qty']);

  /// Names it in the Add PI page's address.
  String get key => '$supplierId-$itemId-$bookingId';

  String get bookingLabel => bookingId == 0 ? 'No booking' : bookingNo;
}
