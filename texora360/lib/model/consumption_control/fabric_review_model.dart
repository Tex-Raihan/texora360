/// One Fabric Review row returned by GET /fabric-reviews.
class FabricReviewItem {
  final int itemId;
  final int costSheetId;
  final int orderBookId;
  final String csNumber;
  final String buyer;
  final String style;
  final String material;
  final String costed;
  final double consumption;
  final String unit;
  final double wastage;
  final String factory;
  final String merchant;
  final String assigned;
  final String shipmentDate;
  final int? dueDays;
  final String dueDay;
  final bool overdue;
  final String status;

  final String costSheetStatus;

  const FabricReviewItem({
    required this.itemId,
    required this.costSheetId,
    required this.orderBookId,
    required this.csNumber,
    required this.buyer,
    required this.style,
    required this.material,
    required this.costed,
    required this.consumption,
    required this.unit,
    required this.wastage,
    required this.factory,
    required this.merchant,
    required this.assigned,
    required this.shipmentDate,
    required this.dueDays,
    required this.dueDay,
    required this.overdue,
    required this.status,
    this.costSheetStatus = '',
  });

  factory FabricReviewItem.fromJson(Map<String, dynamic> json) {
    String stringValue(String key) => json[key]?.toString() ?? '';
    num? numberValue(String key) =>
        json[key] is num ? json[key] as num : num.tryParse('${json[key] ?? ''}');
    int intValue(String key) => numberValue(key)?.toInt() ?? 0;
    double doubleValue(String key) => numberValue(key)?.toDouble() ?? 0;

    return FabricReviewItem(
      itemId: intValue('itemId'),
      costSheetId: intValue('costSheetId'),
      orderBookId: intValue('orderBookId'),
      csNumber: stringValue('csNumber'),
      buyer: stringValue('buyer'),
      style: stringValue('style'),
      material: stringValue('material'),
      costed: stringValue('costed'),
      consumption: doubleValue('consumption'),
      unit: stringValue('unit'),
      wastage: doubleValue('wastage'),
      factory: stringValue('factory'),
      merchant: stringValue('merchant'),
      assigned: stringValue('assigned'),
      shipmentDate: stringValue('shipmentDate'),
      dueDays: numberValue('dueDays')?.toInt(),
      dueDay: stringValue('dueDay'),
      overdue: json['overdue'] == true,
      status: stringValue('status'),
      costSheetStatus: stringValue('costSheetStatus'),
    );
  }
}

/// A paginated response from GET /fabric-reviews.
class FabricReviewPage {
  final List<FabricReviewItem> items;
  final int page;
  final int pageSize;
  final int totalCount;

  const FabricReviewPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalCount,
  });

  factory FabricReviewPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return FabricReviewPage(
      items: rawItems is List
          ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(FabricReviewItem.fromJson)
              .toList()
          : const [],
      page: _intValue(json['page'], fallback: 1),
      pageSize: _intValue(json['pageSize'], fallback: 15),
      totalCount: _intValue(json['totalCount']),
    );
  }
}

int _intValue(Object? value, {int fallback = 0}) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}
