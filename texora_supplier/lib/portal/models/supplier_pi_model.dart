import 'package:texora_supplier/portal/models/supplier_booking_model.dart';

// The signed-in supplier's PIs
// (backend2/controllers/supplier_portal_pi_controller.go).

String _text(Map<String, dynamic> json, String key) =>
    json[key] as String? ?? '';
double _number(Map<String, dynamic> json, String key) =>
    (json[key] as num?)?.toDouble() ?? 0;

/// yyyy-MM-dd as the API takes it, '' for none.
String piIsoDate(DateTime? d) => d == null
    ? ''
    : '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

/// One booking on a PI, or one a PI can still be issued for.
class SupplierPiLine {
  SupplierPiLine({
    required this.bookingId,
    required this.bookingNo,
    required this.itemName,
    required this.usn,
    required this.bookingQty,
    required this.unit,
    required this.unitPrice,
    required this.currency,
    required this.paymentTerm,
    required this.requiredDate,
    required this.qty,
  });

  final int bookingId;
  final String bookingNo;
  final String itemName;
  final String usn;
  final double bookingQty;
  final String unit;
  final double unitPrice;
  final String currency;
  final String paymentTerm;
  final DateTime? requiredDate;

  /// The PI quantity; typed on the Issue PI page.
  double qty;

  double get value => qty * unitPrice;

  factory SupplierPiLine.fromJson(Map<String, dynamic> json) => SupplierPiLine(
    bookingId: (json['bookingId'] as num).toInt(),
    bookingNo: _text(json, 'bookingNo'),
    itemName: _text(json, 'itemName'),
    usn: _text(json, 'usn'),
    bookingQty: _number(json, 'bookingQty'),
    unit: _text(json, 'unit'),
    unitPrice: _number(json, 'unitPrice'),
    currency: _text(json, 'currency'),
    paymentTerm: _text(json, 'paymentTerm'),
    requiredDate: DateTime.tryParse(_text(json, 'requiredDate')),
    qty: _number(json, 'qty'),
  );
}

/// One additional charge (freight, handling...).
class PiCharge {
  PiCharge({this.name = '', this.amount});

  String name;
  double? amount;

  bool get isBlank => name.trim().isEmpty && amount == null;
}

/// A file uploaded with a PI.
class PiAttachment {
  const PiAttachment({required this.name, required this.url});

  final String name;
  final String url;
}

/// What the "PI details" card shows and edits.
class PiDetails {
  PiDetails({
    this.piNumber = '',
    this.piDate,
    this.validUntil,
    this.deliveryDate,
    this.bookingNos = '',
    this.paymentTerm = '',
    this.currency = 'USD',
  });

  String piNumber;
  DateTime? piDate;
  DateTime? validUntil;
  DateTime? deliveryDate;
  String bookingNos;
  String paymentTerm;
  String currency;
}

class SupplierPi {
  const SupplierPi({
    required this.id,
    required this.status,
    required this.details,
    required this.lines,
    required this.charges,
    required this.documents,
    required this.terms,
    required this.remarks,
    required this.totalValue,
    required this.submittedAt,
    required this.returnReason,
  });

  static const draft = 'Draft';
  static const submitted = 'Submitted';
  static const returned = 'Returned';
  static const approved = 'Approved';

  final int id;
  final String status;
  final PiDetails details;
  final List<SupplierPiLine> lines;
  final List<PiCharge> charges;
  final List<PiAttachment> documents;
  final String terms;
  final String remarks;

  /// The lines and the additional charges together.
  final double totalValue;
  final DateTime? submittedAt;

  /// Why a [returned] PI was returned.
  final String returnReason;

  bool get isReturned => status == returned;

  /// A draft, or a returned PI: it can be changed and sent.
  bool get isEditable => status == draft || isReturned;

  factory SupplierPi.fromJson(Map<String, dynamic> json) {
    Iterable<Map<String, dynamic>> maps(String key) =>
        (json[key] as List? ?? const []).cast<Map<String, dynamic>>();
    DateTime? date(String key) => DateTime.tryParse(_text(json, key));

    final lines = maps('lines').map(SupplierPiLine.fromJson).toList();
    return SupplierPi(
      id: (json['id'] as num).toInt(),
      status: _text(json, 'status'),
      details: PiDetails(
        piNumber: _text(json, 'piNumber'),
        piDate: date('piDate'),
        validUntil: date('validUntil'),
        deliveryDate: date('deliveryDate'),
        bookingNos: lines.map((l) => l.bookingNo).join(', '),
        paymentTerm: _text(json, 'paymentTerm'),
        currency: _text(json, 'currency'),
      ),
      lines: lines,
      charges: [
        for (final c in maps('charges'))
          PiCharge(name: _text(c, 'name'), amount: _number(c, 'amount')),
      ],
      documents: [
        for (final d in maps('documents'))
          PiAttachment(name: _text(d, 'name'), url: _text(d, 'url')),
      ],
      terms: _text(json, 'terms'),
      remarks: _text(json, 'remarks'),
      totalValue: _number(json, 'totalValue'),
      submittedAt: date('submittedAt')?.toLocal(),
      returnReason: _text(json, 'returnReason'),
    );
  }
}

/// The terms the merchandiser books with, plus [current] when it is another.
List<String> piPaymentTermOptions(String current) => [
  'LC 90 days',
  'LC 60 days',
  'LC at Sight',
  'TT Advance',
  if (current.isNotEmpty &&
      !const [
        'LC 90 days',
        'LC 60 days',
        'LC at Sight',
        'TT Advance',
      ].contains(current))
    current,
];

/// 2,244 PCS
String piQtyText(double qty, String unit) =>
    '${SupplierBooking.formatNumber(qty)} $unit'.trim();
