class SupplierInsights {
  final double averageApprovedPrice;
  final List<SupplierPriceTrendSeries> priceTrend;
  final SupplierEngagement engagement;
  final List<SupplierActiveEngagement> activeEngagements;
  final List<SupplierOrderHistory> orderHistory;

  const SupplierInsights({
    this.averageApprovedPrice = 0,
    this.priceTrend = const [],
    this.engagement = const SupplierEngagement(),
    this.activeEngagements = const [],
    this.orderHistory = const [],
  });

  factory SupplierInsights.fromJson(
    Map<String, dynamic> json,
  ) => SupplierInsights(
    averageApprovedPrice: _double(json['averageApprovedPrice']),
    priceTrend: _list(json['priceTrend'], SupplierPriceTrendSeries.fromJson),
    engagement: SupplierEngagement.fromJson(
      json['engagement'] as Map<String, dynamic>? ?? const {},
    ),
    activeEngagements: _list(
      json['activeEngagements'],
      SupplierActiveEngagement.fromJson,
    ),
    orderHistory: _list(json['orderHistory'], SupplierOrderHistory.fromJson),
  );
}

class SupplierPriceTrendSeries {
  final String itemName;
  final List<SupplierPriceTrendPoint> points;

  const SupplierPriceTrendSeries({this.itemName = '', this.points = const []});

  factory SupplierPriceTrendSeries.fromJson(Map<String, dynamic> json) =>
      SupplierPriceTrendSeries(
        itemName: json['itemName'] as String? ?? '',
        points: _list(json['points'], SupplierPriceTrendPoint.fromJson),
      );
}

class SupplierPriceTrendPoint {
  final String month;
  final double value;

  const SupplierPriceTrendPoint({this.month = '', this.value = 0});

  factory SupplierPriceTrendPoint.fromJson(Map<String, dynamic> json) =>
      SupplierPriceTrendPoint(
        month: json['month'] as String? ?? '',
        value: _double(json['value']),
      );
}

class SupplierEngagement {
  final int eventsAttended;
  final int quotationsSubmitted;
  final int leadsWon;
  final int liveBids;

  const SupplierEngagement({
    this.eventsAttended = 0,
    this.quotationsSubmitted = 0,
    this.leadsWon = 0,
    this.liveBids = 0,
  });

  factory SupplierEngagement.fromJson(Map<String, dynamic> json) =>
      SupplierEngagement(
        eventsAttended: _int(json['eventsAttended']),
        quotationsSubmitted: _int(json['quotationsSubmitted']),
        leadsWon: _int(json['leadsWon']),
        liveBids: _int(json['liveBids']),
      );
}

class SupplierActiveEngagement {
  final String id;
  final String type;
  final String itemName;
  final String stage;
  final DateTime? date;
  final String status;

  const SupplierActiveEngagement({
    this.id = '',
    this.type = '',
    this.itemName = '',
    this.stage = '',
    this.date,
    this.status = '',
  });

  factory SupplierActiveEngagement.fromJson(Map<String, dynamic> json) =>
      SupplierActiveEngagement(
        id: json['id'] as String? ?? '',
        type: json['type'] as String? ?? '',
        itemName: json['itemName'] as String? ?? '',
        stage: json['stage'] as String? ?? '',
        date: DateTime.tryParse(json['date'] as String? ?? '')?.toLocal(),
        status: json['status'] as String? ?? '',
      );
}

class SupplierOrderHistory {
  final String quotationId;
  final String bidId;
  final String buyer;
  final String category;
  final String itemName;
  final String usn;
  final String factory;
  final double unitPrice;
  final String currency;
  final double totalQty;
  final String unit;
  final double totalValue;
  final DateTime? approvedAt;
  final String statusLabel;

  const SupplierOrderHistory({
    this.quotationId = '',
    this.bidId = '',
    this.buyer = '',
    this.category = '',
    this.itemName = '',
    this.usn = '',
    this.factory = '',
    this.unitPrice = 0,
    this.currency = '',
    this.totalQty = 0,
    this.unit = '',
    this.totalValue = 0,
    this.approvedAt,
    this.statusLabel = '',
  });

  factory SupplierOrderHistory.fromJson(Map<String, dynamic> json) =>
      SupplierOrderHistory(
        quotationId: json['quotationId'] as String? ?? '',
        bidId: json['bidId'] as String? ?? '',
        buyer: json['buyer'] as String? ?? '',
        category: json['category'] as String? ?? '',
        itemName: json['itemName'] as String? ?? '',
        usn: json['usn'] as String? ?? '',
        factory: json['factory'] as String? ?? '',
        unitPrice: _double(json['unitPrice']),
        currency: json['currency'] as String? ?? '',
        totalQty: _double(json['totalQty']),
        unit: json['unit'] as String? ?? '',
        totalValue: _double(json['totalValue']),
        approvedAt: DateTime.tryParse(
          json['approvedAt'] as String? ?? '',
        )?.toLocal(),
        statusLabel: json['statusLabel'] as String? ?? '',
      );
}

double _double(dynamic value) => switch (value) {
  num n => n.toDouble(),
  String s => double.tryParse(s) ?? 0,
  _ => 0,
};

int _int(dynamic value) => switch (value) {
  num n => n.toInt(),
  String s => int.tryParse(s) ?? 0,
  _ => 0,
};

List<T> _list<T>(dynamic value, T Function(Map<String, dynamic>) parse) =>
    value is List
    ? value
          .whereType<Map>()
          .map((e) => parse(Map<String, dynamic>.from(e)))
          .toList()
    : <T>[];
