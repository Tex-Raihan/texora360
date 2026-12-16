/// One row of the "Active Bidding" list: a bid the supplier has joined.
String _currency(Object? value) {
  final currency = value?.toString().trim().toUpperCase() ?? '';
  return currency.isEmpty ? 'USD' : currency;
}

class ActiveBid {
  final int eventId;
  final String bidId;
  final String buyer;
  final String category;
  final String itemName;
  final int quantity;
  final String unit;
  final String currency;

  /// Where this supplier stands: 1 = the best price.
  final int myRank;

  /// The last price this supplier bid.
  final double myLastBidPrice;

  /// The best (lowest) price any supplier has bid so far.
  final double lowestPrice;

  /// How many suppliers have responded to this bid.
  final int responseSuppliers;

  /// The moment the Duration countdown runs down to.
  final DateTime deadline;
  final bool paused;
  final int? remainingSeconds;
  final DateTime? pausedAt;

  const ActiveBid({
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
    this.currency = 'USD',
    required this.myRank,
    required this.myLastBidPrice,
    required this.lowestPrice,
    required this.responseSuppliers,
    required this.deadline,
  });

  factory ActiveBid.fromJson(Map<String, dynamic> json) => ActiveBid(
    paused: json['paused'] == true,
    remainingSeconds: (json['remainingSeconds'] as num?)?.toInt(),
    pausedAt: DateTime.tryParse(json['pausedAt'] as String? ?? ''),
    eventId: (json['id'] as num?)?.toInt() ?? 0,
    bidId: json['bidId'] as String? ?? '',
    buyer: json['buyer'] as String? ?? '-',
    category: json['category'] as String? ?? '-',
    itemName: json['itemName'] as String? ?? '-',
    quantity: (json['quantity'] as num?)?.round() ?? 0,
    unit: json['unit'] as String? ?? '',
    currency: _currency(json['currency']),
    myRank: (json['myRank'] as num?)?.toInt() ?? 0,
    myLastBidPrice: (json['myLastBidPrice'] as num?)?.toDouble() ?? 0,
    lowestPrice: (json['lowestPrice'] as num?)?.toDouble() ?? 0,
    responseSuppliers: (json['responseSuppliers'] as num?)?.toInt() ?? 0,
    deadline:
        DateTime.tryParse(json['deadline'] as String? ?? '')?.toLocal() ??
        DateTime.now(),
  );

  ActiveBid copyWith({
    int? myRank,
    double? myLastBidPrice,
    double? lowestPrice,
    int? responseSuppliers,
  }) => ActiveBid(
    eventId: eventId,
    paused: paused,
    remainingSeconds: remainingSeconds,
    pausedAt: pausedAt,
    bidId: bidId,
    buyer: buyer,
    category: category,
    itemName: itemName,
    quantity: quantity,
    unit: unit,
    currency: currency,
    myRank: myRank ?? this.myRank,
    myLastBidPrice: myLastBidPrice ?? this.myLastBidPrice,
    lowestPrice: lowestPrice ?? this.lowestPrice,
    responseSuppliers: responseSuppliers ?? this.responseSuppliers,
    deadline: deadline,
  );
}
