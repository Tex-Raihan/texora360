import 'package:texora_supplier/portal/models/pi_models.dart';
// import 'package:texora_supplier/portal/pages/booking_list/booking_list_page.dart';
import 'package:texora_supplier/portal/data/mock_bookings.dart';
/// Delivery & billing workflow state of a supplier PO.
enum PoListStatus {
  toAcknowledge('PO to acknowledge'),
  partDelivered('Part delivered'),
  deliveredBillSubmitted('Delivered, bill submitted'),
  paid('Paid');

  const PoListStatus(this.label);
  final String label;
}

/// One row in the Supplier Portal "PO list" table.
class PoListRow {
  const PoListRow({
    required this.sl,
    required this.poNumber,
    required this.poDate,
    required this.piNumber,
    required this.bookingId,
    required this.itemName,
    required this.factory,
    required this.poQty,
    required this.poValue,
    required this.deliveryDate,
    required this.deliveredPercent,
    required this.status,
  });

  final int sl;
  final String poNumber;
  final DateTime poDate;
  final String piNumber;
  final String bookingId;
  final String itemName;
  final String factory;
  final int poQty;
  final double poValue;
  final DateTime deliveryDate;
  final int deliveredPercent;
  final PoListStatus status;
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Formats  for the PO Delivery date column.
String poFmtShortDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]}';

/// Formats  using the shared PI date formatter.
String poFmtFullDate(DateTime d) => piFmtDate(d);

/// Formats  for PO Value.
String poFmtCurrency(double v) => '\$${v.toStringAsFixed(2)}';

/// Formats  using the shared integer formatter.
String poFmtQty(int qty) => '${piFmtInt(qty)} PCs';

// ───────────────────────── dummy data (frontend only) ─────────────────────────

typedef _PoSeed = (
  String itemName,
  String factory,
  int qty,
  double value,
  DateTime deliveryDate,
  int delivered,
  PoListStatus status,
);

final List<_PoSeed> _seed = [
  (
    'Non-Woven Interlining',
    'GEAL',
    5780,
    275.40,
    DateTime(2026, 12, 20),
    0,
    PoListStatus.toAcknowledge,
  ),
  (
    'Polyester Fabric',
    'PABL',
    3200,
    150.25,
    DateTime(2026, 12, 22),
    50,
    PoListStatus.partDelivered,
  ),
  (
    'Cotton Twill',
    'GEAL',
    4000,
    320.00,
    DateTime(2026, 12, 25),
    100,
    PoListStatus.deliveredBillSubmitted,
  ),
  (
    'Linen Blend',
    'PABL',
    5500,
    400.75,
    DateTime(2026, 12, 30),
    100,
    PoListStatus.paid,
  ),
  (
    'Silk Satin',
    'GEAL',
    2800,
    600.00,
    DateTime(2027, 1, 1),
    0,
    PoListStatus.toAcknowledge,
  ),
  (
    'Nylon Mesh',
    'PABL',
    1500,
    210.50,
    DateTime(2027, 1, 5),
    100,
    PoListStatus.deliveredBillSubmitted,
  ),
  (
    'Acetate',
    'GEAL',
    3700,
    480.20,
    DateTime(2027, 1, 10),
    50,
    PoListStatus.partDelivered,
  ),
  (
    'Rayon',
    'GEAL',
    6000,
    350.10,
    DateTime(2027, 1, 15),
    0,
    PoListStatus.toAcknowledge,
  ),
  (
    'Wool Blend',
    'GEAL',
    4200,
    720.00,
    DateTime(2027, 1, 20),
    50,
    PoListStatus.partDelivered,
  ),
  (
    'Corduroy',
    'GEAL',
    3000,
    300.00,
    DateTime(2027, 1, 25),
    100,
    PoListStatus.paid,
  ),
  (
    'Taffeta',
    'PABL',
    2500,
    260.40,
    DateTime(2027, 1, 30),
    0,
    PoListStatus.toAcknowledge,
  ),
  (
    'Georgette',
    'GEAL',
    3600,
    370.15,
    DateTime(2027, 2, 5),
    50,
    PoListStatus.partDelivered,
  ),
  (
    'Muslin',
    'GEAL',
    4800,
    425.55,
    DateTime(2027, 2, 10),
    100,
    PoListStatus.paid,
  ),
  (
    'Bamboo Fabric',
    'GEAL',
    3400,
    295.80,
    DateTime(2027, 2, 15),
    100,
    PoListStatus.deliveredBillSubmitted,
  ),
  (
    'Hemp',
    'GEAL',
    2900,
    180.65,
    DateTime(2027, 2, 20),
    100,
    PoListStatus.paid,
  ),
  (
    'Fleece',
    'PABL',
    5100,
    395.25,
    DateTime(2027, 2, 25),
    50,
    PoListStatus.partDelivered,
  ),
  (
    'Velvet',
    'GEAL',
    2200,
    560.90,
    DateTime(2027, 3, 1),
    100,
    PoListStatus.paid,
  ),
  (
    'Tweed',
    'GEAL',
    6300,
    625.00,
    DateTime(2027, 3, 15),
    0,
    PoListStatus.toAcknowledge,
  ),
  (
    'Satin',
    'GEAL',
    4700,
    490.75,
    DateTime(2027, 3, 20),
    100,
    PoListStatus.deliveredBillSubmitted,
  ),
  (
    'Spandex',
    'PABL',
    3900,
    240.00,
    DateTime(2027, 3, 25),
    100,
    PoListStatus.paid,
  ),
];

/// 100 rows (5 pages of 20), reusing [bookingMockData] IDs and dates.
final List<PoListRow> poListDummyRows = List.generate(100, (i) {
  final seed = _seed[i % _seed.length];
  final booking = bookingMockData[i % bookingMockData.length];
  final bookingNum = 2464317 + i;
  final deliveryCycle = i ~/ _seed.length;
  final delivery = DateTime(
    seed.$5.year,
    seed.$5.month + deliveryCycle * 3,
    seed.$5.day,
  );
  return PoListRow(
    sl: i + 1,
    poNumber: 'PO-$bookingNum',
    poDate: (booking.requiredDate ?? booking.bookingDate).add(Duration(days: deliveryCycle * 20)),
    piNumber: 'PI-EIL-${(328 + i).toString().padLeft(4, '0')}',
    bookingId: 'BKN-$bookingNum',
    itemName: seed.$1,
    factory: seed.$2,
    poQty: seed.$3,
    poValue: seed.$4,
    deliveryDate: delivery,
    deliveredPercent: seed.$6,
    status: seed.$7,
  );
});

PoListRow? findPo(String? poNumber) {
  if (poNumber == null || poNumber.isEmpty) return null;
  for (final row in poListDummyRows) {
    if (row.poNumber == poNumber) return row;
  }
  return null;
}

/// One line inside the PO Details "Booking Breakdown" table.
class PoBreakdownLine {
  const PoBreakdownLine({
    required this.sl,
    required this.usn,
    required this.poNo,
    required this.bookingQty,
    required this.approvedUnitPrice,
    required this.requiredDate,
    required this.piQty,
    required this.piUnitPrice,
    required this.currency,
  });

  final int sl;
  final String usn;
  final String poNo;
  final int bookingQty;
  final double approvedUnitPrice;
  final DateTime requiredDate;
  final int piQty;
  final double piUnitPrice;
  final String currency;

  double get piValue => piQty * piUnitPrice;
}


class PoDetailsData {
  const PoDetailsData({
    required this.po,
    required this.companyName,
    required this.companyLogoAsset,
    required this.companyAddress,
    required this.phone,
    required this.email,
    required this.invoiceToName,
    required this.invoiceToAddress,
    required this.shippingName,
    required this.shippingAddress,
    required this.contactPerson,
    required this.deliveryLocation,
    required this.paymentTerms,
    required this.qrData,
    required this.lines,
  });

  final PoListRow po;
  final String companyName;
  final String companyLogoAsset;
  final String companyAddress;
  final String phone;
  final String email;
  final String invoiceToName;
  final String invoiceToAddress;
  final String shippingName;
  final String shippingAddress;
  final String contactPerson;
  final String deliveryLocation;
  final List<String> paymentTerms;
  final String qrData;
  final List<PoBreakdownLine> lines;
}

const _goodEarthAddress =
    'House # 39, Level: 4-7, Sonargaon Janapath Road,\nSector-12, Uttara, Dhaka-1230';

const _pablAddress =
    'Plot # 14, BSCIC Industrial Estate, Tongi,\nGazipur-1710, Bangladesh';

const List<String> _poPaymentTerms = [
  'Payment must be made in USD through RTGS or via Irrevocable Letter of Credit (L/C) at 60/90 days sight from the date of shipment.',
  'Payment must be settled on or before the maturity date. In case of delayed payment, the applicant bank shall be liable to pay overdue interest at the rate of 10% per annum.',
  'No deductions shall be made from the invoice amount at the time of payment, except for discrepancy charges, if applicable upon written buyer and supplier mutual confirmation.',
];


PoDetailsData poDetailsFor(PoListRow po) {
  final isPabl = po.factory == 'PABL';
  final companyName =
      isPabl ? 'Progress Apparels (BD) Ltd.' : 'GoodEarth Apparel Limited';
  final address = isPabl ? _pablAddress : _goodEarthAddress;
  final piLines = piLinesDummy(allOk: true);

  return PoDetailsData(
    po: po,
    companyName: companyName,
    companyLogoAsset: 'assets/images/GoodEarth.png',
    companyAddress: address,
    phone: '09601121600',
    email: 'info@pds.mfg.com',
    invoiceToName: companyName,
    invoiceToAddress: address,
    shippingName: companyName,
    shippingAddress: address,
    contactPerson: 'Mr. Rakib Hossain',
    deliveryLocation: 'Texora Unit-1, Warehouse',
    paymentTerms: _poPaymentTerms,
    qrData:
        '${Uri.base.origin}${Uri.base.path}#/supplier/po-list/details?id=${Uri.encodeQueryComponent(po.poNumber)}',
    lines: [
      for (var i = 0; i < piLines.length; i++)
        PoBreakdownLine(
          sl: i + 1,
          usn: piLines[i].usnNumber,
          poNo: piLines[i].poNo,
          bookingQty: piLines[i].bookingQty,
          approvedUnitPrice: piLines[i].approvedUnitPrice,
          requiredDate: piLines[i].requiredDate,
          piQty: piLines[i].piQty,
          piUnitPrice: piLines[i].approvedUnitPrice,
          currency: 'USD',
        ),
    ],
  );
}
