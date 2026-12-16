/// A booking's PI stage. [submitted]: a PI is in, not yet approved or
/// returned.
enum PiStatus { pendingPi, submitted, returned, approved }

class PiSubmissionRow {
  final String? piNumber;
  final String bookingId;
  final String buyer;
  final String category;
  final String itemName;
  final String factory;
  final num bookingQty;

  /// The booking quantity's unit (e.g. MTR, PCs).
  final String unit;
  final DateTime bookingDate;
  final DateTime? requiredDate;

  /// Days left until [requiredDate]; null without one.
  final int? dueDays;
  final PiStatus status;

  const PiSubmissionRow({
    this.piNumber,
    required this.bookingId,
    required this.buyer,
    required this.category,
    required this.itemName,
    required this.factory,
    required this.bookingQty,
    this.unit = 'PCs',
    required this.bookingDate,
    required this.requiredDate,
    required this.dueDays,
    required this.status,
  });

  /// One row of GET /supplier-portal/pi-submissions/list.
  factory PiSubmissionRow.fromJson(Map<String, dynamic> json) {
    final pi = (json['piNumber'] as String? ?? '').trim();
    return PiSubmissionRow(
      piNumber: pi.isEmpty ? null : pi,
      bookingId: json['bookingId'] as String? ?? '',
      buyer: json['buyer'] as String? ?? '',
      category: json['category'] as String? ?? '',
      itemName: json['itemName'] as String? ?? '',
      factory: json['factory'] as String? ?? '',
      bookingQty: (json['quantity'] as num?) ?? 0,
      unit: json['unit'] as String? ?? '',
      bookingDate:
          DateTime.tryParse(json['bookingDate'] as String? ?? '')?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      requiredDate: DateTime.tryParse(json['requiredDate'] as String? ?? ''),
      dueDays: (json['dueDays'] as num?)?.toInt(),
      status: switch (json['piStatus']) {
        'Approved' => PiStatus.approved,
        'Returned' => PiStatus.returned,
        'Submitted' => PiStatus.submitted,
        _ => PiStatus.pendingPi,
      },
    );
  }
}

PiSubmissionRow _r(
  String? pi,
  int id,
  String buyer,
  String category,
  String item,
  String factory,
  int qty,
  DateTime booked,
  DateTime required,
  int due,
  PiStatus status,
) => PiSubmissionRow(
  piNumber: pi,
  bookingId: 'BKN-$id',
  buyer: buyer,
  category: category,
  itemName: item,
  factory: factory,
  bookingQty: qty,
  bookingDate: booked,
  requiredDate: required,
  dueDays: due,
  status: status,
);

/// Dummy data (frontend only) matching the Figma table.
final List<PiSubmissionRow> piSubmissionDummyRows = [
  _r(null, 2464317, 'American Eagle', 'Fabric', 'Non-Woven Interlining', 'GEAL', 5780, DateTime(2026, 11, 11, 18, 9), DateTime(2026, 11, 17), 3, PiStatus.pendingPi),
  _r('PI-EIL-0318', 2464318, "Levi's", 'Denim', 'Cotton Twill', 'LEVI', 3500, DateTime(2026, 11, 12, 9, 30), DateTime(2026, 11, 18), 6, PiStatus.returned),
  _r('PI-EIL-0319', 2464319, 'H&M', 'Wool', 'Blended Fabric', 'HM123', 10200, DateTime(2026, 11, 13, 14, 15), DateTime(2026, 11, 20), 7, PiStatus.approved),
  _r(null, 2464320, 'Zara', 'Silk', 'Satin Fabric', 'ZARA', 2800, DateTime(2026, 11, 14, 10, 0), DateTime(2026, 11, 21), 8, PiStatus.pendingPi),
  _r('PI-EIL-0320', 2464321, 'Nike', 'Polyester', 'Mesh Fabric', 'NIKE', 5000, DateTime(2026, 11, 15, 16, 45), DateTime(2026, 11, 22), 7, PiStatus.returned),
  _r(null, 2464322, 'Adidas', 'Spandex', 'Stretch Fabric', 'ADID', 6300, DateTime(2026, 11, 16, 13, 30), DateTime(2026, 11, 23), 7, PiStatus.pendingPi),
  _r('PI-EIL-0321', 2464323, 'Puma', 'Cotton', 'Jersey Fabric', 'PUMA', 4800, DateTime(2026, 11, 17, 11, 15), DateTime(2026, 11, 24), 7, PiStatus.approved),
  _r(null, 2464324, 'Under Armour', 'Nylon', 'Ripstop Fabric', 'UA', 7400, DateTime(2026, 11, 18, 15, 0), DateTime(2026, 11, 25), 7, PiStatus.pendingPi),
  _r('PI-EIL-0322', 2464325, 'Gap', 'Linen', 'Lightweight Fabric', 'GAP', 2900, DateTime(2026, 11, 19, 17, 20), DateTime(2026, 11, 26), 7, PiStatus.approved),
  _r(null, 2464326, 'Forever 21', 'Rayon', 'Crepe Fabric', 'F21', 1500, DateTime(2026, 11, 20, 9, 0), DateTime(2026, 11, 27), 7, PiStatus.pendingPi),
  _r('PI-EIL-0323', 2464327, 'Uniqlo', 'Acrylic', 'Knitted Fabric', 'UNIQ', 3600, DateTime(2026, 11, 21, 10, 30), DateTime(2026, 11, 28), 7, PiStatus.returned),
  _r(null, 2464328, 'Mango', 'Tencel', 'Lyocell Fabric', 'MNG', 5900, DateTime(2026, 11, 22, 13, 0), DateTime(2026, 11, 29), 7, PiStatus.pendingPi),
  _r('PI-EIL-0324', 2464329, 'ASOS', 'Modal', 'Sustainable Fabric', 'ASOS', 4000, DateTime(2026, 11, 23, 14, 45), DateTime(2026, 11, 30), 7, PiStatus.approved),
  _r(null, 2464330, 'Boohoo', 'Polyester', 'Chiffon Fabric', 'BOOH', 3200, DateTime(2026, 11, 24, 15, 30), DateTime(2026, 12, 1), 7, PiStatus.pendingPi),
  _r(null, 2464331, 'Bershka', 'Cotton', 'Twill Fabric', 'BSK', 6800, DateTime(2026, 11, 25, 9, 15), DateTime(2026, 12, 2), 7, PiStatus.pendingPi),
  _r('PI-EIL-0325', 2464332, 'Stradivarius', 'Denim', 'Washed Fabric', 'STRD', 5300, DateTime(2026, 11, 26, 10, 0), DateTime(2026, 12, 3), 7, PiStatus.approved),
  _r(null, 2464333, 'New Look', 'Nylon', 'Technical Fabric', 'NLK', 4700, DateTime(2026, 11, 27, 13, 30), DateTime(2026, 12, 4), 7, PiStatus.pendingPi),
  _r('PI-EIL-0326', 2464334, 'Pull&Bear', 'Wool', 'Tweed Fabric', 'PB', 2600, DateTime(2026, 11, 28, 15, 45), DateTime(2026, 12, 5), 7, PiStatus.returned),
  _r('PI-EIL-0327', 2464335, 'American Apparel', 'Cotton', 'Pique Fabric', 'AA', 3300, DateTime(2026, 11, 29, 10, 15), DateTime(2026, 12, 6), 7, PiStatus.approved),
  _r('PI-EIL-0328', 2464336, 'Tommy Hilfiger', 'Silk', 'Organza Fabric', 'TH', 5400, DateTime(2026, 11, 30, 14, 30), DateTime(2026, 12, 7), 7, PiStatus.approved),
];