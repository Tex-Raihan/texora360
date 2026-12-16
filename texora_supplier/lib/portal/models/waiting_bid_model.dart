/// One row of the "Waiting for Bidding" list.
class WaitingBid {
  final int eventId;
  final String bidId;

  /// Buyer name, or '-' when the buyer is hidden from the supplier.
  final String buyer;
  final String category;
  final String itemName;
  final num quantity;
  final String unit;
  final DateTime startAt;
  final DateTime endAt;

  /// The moment the Duration countdown runs down to.
  final DateTime deadline;
  final bool paused;
  final int? remainingSeconds;
  final DateTime? pausedAt;
  final int invitedSuppliers;

  /// Whether this supplier has confirmed participation in this bid.
  final bool accepted;

  const WaitingBid({
    this.eventId = 0,
    this.paused = false,
    this.remainingSeconds,
    this.pausedAt,
    required this.bidId,
    required this.buyer,
    required this.category,
    required this.itemName,
    required this.quantity,
    required this.unit,
    required this.startAt,
    required this.endAt,
    required this.deadline,
    required this.invitedSuppliers,
    this.accepted = false,
  });

  factory WaitingBid.fromJson(Map<String, dynamic> json) {
    DateTime date(String key) =>
        DateTime.tryParse(json[key] as String? ?? '')?.toLocal() ??
        DateTime.now();

    return WaitingBid(
      paused: json['paused'] == true,
      remainingSeconds: (json['remainingSeconds'] as num?)?.toInt(),
      pausedAt: DateTime.tryParse(json['pausedAt'] as String? ?? ''),
      eventId: (json['id'] as num?)?.toInt() ?? 0,
      bidId: json['bidId'] as String? ?? '',
      buyer: json['buyer'] as String? ?? '-',
      category: json['category'] as String? ?? '-',
      itemName: json['itemName'] as String? ?? '-',
      quantity: (json['quantity'] as num?) ?? 0,
      unit: json['unit'] as String? ?? '',
      startAt: date('startAt'),
      endAt: date('endAt'),
      deadline: date('deadline'),
      invitedSuppliers: (json['invitedSuppliers'] as num?)?.toInt() ?? 0,
      accepted: json['acceptedAt'] != null,
    );
  }
}
