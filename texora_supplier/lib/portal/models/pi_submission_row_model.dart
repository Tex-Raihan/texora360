/// A confirmed booking's PI stage.
enum PiStatus { pendingPi, draft, submitted, returned, approved }

class PiSubmissionRow {
  /// The booking's id, and its PI's (null without one).
  final int id;
  final int? piId;
  final String? piNumber;

  /// The booking's number, BKN-….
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
    required this.id,
    this.piId,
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
      id: (json['id'] as num).toInt(),
      piId: (json['piId'] as num?)?.toInt(),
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
        'Submitted' => PiStatus.submitted,
        'Draft' => PiStatus.draft,
        'Returned' => PiStatus.returned,
        'Approved' => PiStatus.approved,
        _ => PiStatus.pendingPi,
      },
    );
  }
}
