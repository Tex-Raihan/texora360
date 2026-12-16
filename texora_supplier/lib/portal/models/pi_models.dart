
import 'package:texora_supplier/portal/data/mock_active_bids.dart';

enum PiCheck { ok, issue }

class PiLine {
  final String itemName;
  final String usnNumber;
  final String poNo;
  final int bookingQty;
  final double approvedUnitPrice;
  final DateTime requiredDate;
  int piQty; // editable on the Issue PI page
  final PiCheck check;
  final String auditComment;

  PiLine({
    this.itemName = '',
    required this.usnNumber,
    required this.poNo,
    required this.bookingQty,
    required this.approvedUnitPrice,
    required this.requiredDate,
    required this.piQty,
    this.check = PiCheck.ok,
    this.auditComment = '-',
  });

  double get piValue => piQty * approvedUnitPrice;
}

class PiDetails {
  String piNumber;
  DateTime? piDate;
  DateTime? validUntil;
  String bookingId;
  String paymentTerm;
  String currency;
  DateTime? deliveryDate;

  PiDetails({
    this.piNumber = '',
    this.piDate,
    this.validUntil,
    this.bookingId = '',
    this.paymentTerm = 'LC at 90 days',
    this.currency = 'USD',
    this.deliveryDate,
  });
}

const List<String> piPaymentTerms = [
  'LC at 90 days',
  'LC at 60 days',
  'LC at sight',
  'TT in advance',
];

// ───────────────────────── formatting helpers ─────────────────────────

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String piFmtInt(int n) => n.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

/// 1,195.4200
String piFmtMoney(double v) {
  final parts = v.toStringAsFixed(4).split('.');
  return '${piFmtInt(int.parse(parts[0]))}.${parts[1]}';
}

/// 17 Nov 2026
String piFmtDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

/// 22/11/2026
String piFmtDateNumeric(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

// ───────────────────────── dummy data (frontend only) ─────────────────────────

const _issueComment =
    'Price is above the CEO approved price of \$.019. Please issue the PI at \$.019.';

/// 10 dummy lines. Rows 3, 6 and 8 have an issue, unless [allOk] is true.
List<PiLine> piLinesDummy({bool allOk = false}) {
  const qtys = [4000, 4500, 5000, 5500, 6000, 6500, 7000, 7500, 8000, 8500];
  const prices = [
    0.01970, 0.02000, 0.02030, 0.02050, 0.02070,
    0.02090, 0.02100, 0.02120, 0.02140, 0.02160,
  ];
  const issueRows = {2, 5, 7};
  return List.generate(10, (i) {
    final bad = !allOk && issueRows.contains(i);
    return PiLine(
      itemName: mockActiveBids.first.itemName,
      usnNumber: 'F591-ERYYT6',
      poNo: 'PO-3016-${(i + 1).toString().padLeft(3, '0')}',
      bookingQty: (i + 1) * 10100,
      approvedUnitPrice: prices[i],
      requiredDate: DateTime(2026, 11, 17),
      piQty: qtys[i],
      check: bad ? PiCheck.issue : PiCheck.ok,
      auditComment: bad ? _issueComment : '-',
    );
  });
}

PiDetails piDetailsDummy() => PiDetails(
  piNumber: 'PI-EIL-0318',
  piDate: DateTime(2026, 11, 22),
  validUntil: DateTime(2026, 12, 20),
  bookingId: 'BKN-2464317',
  paymentTerm: 'LC at 90 days',
  currency: 'USD',
  deliveryDate: DateTime(2026, 11, 30),
);