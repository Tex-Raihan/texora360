
library;

/// The Open Tasks tab codes, in the order the dashboard shows the tabs.
const cadTaskTabCodes = ['fabric', 'stitching', 'packing'];


class CadOpenTaskRow {
  /// The line and its sheet. A row opens the line's review page, so the
  /// three IDs travel with it.
  final int itemId;
  final int costSheetId;
  final int orderBookId;

  /// The tab the row came from ("fabric", "stitching", "packing") and the
  /// item category behind it.
  final String tab;
  final String category;
  final String usn;

  // Display columns.
  final String csNumber;
  final String buyer;
  final String style;
  final String styleImage;
  final String material;
  final String materialSub;
  final String costed;
  final String costedSub;
  final String merchant;
  final String assigned;
  final String dueDay;
  final String status;

  // The figures behind the display columns, for a client that formats them
  // itself.
  final double consumption;
  final String unit;
  final double wastage;
  final String factory;

  final String shipmentDate;
  final int? dueDays;
  final bool overdue;


  final String statusCode;
  final String costSheetStatus;

  /// Queries on the line that are still unanswered.
  final int openQueries;

  const CadOpenTaskRow({
    required this.csNumber,
    required this.buyer,
    required this.style,
    required this.material,
    this.materialSub = '',
    required this.costed,
    this.costedSub = '',
    required this.merchant,
    required this.assigned,
    required this.dueDay,
    required this.status,
    this.itemId = 0,
    this.costSheetId = 0,
    this.orderBookId = 0,
    this.tab = '',
    this.category = '',
    this.usn = '',
    this.styleImage = '',
    this.consumption = 0,
    this.unit = '',
    this.wastage = 0,
    this.factory = '',
    this.shipmentDate = '',
    this.dueDays,
    this.overdue = false,
    this.statusCode = '',
    this.costSheetStatus = '',
    this.openQueries = 0,
  });

  factory CadOpenTaskRow.fromJson(Map<String, dynamic> json) => CadOpenTaskRow(
    itemId: _intValue(json['itemId']),
    costSheetId: _intValue(json['costSheetId']),
    orderBookId: _intValue(json['orderBookId']),
    tab: _stringValue(json['tab']),
    category: _stringValue(json['category']),
    usn: _stringValue(json['usn']),
    csNumber: _stringValue(json['csNumber']),
    buyer: _stringValue(json['buyer']),
    style: _stringValue(json['style']),
    styleImage: _stringValue(json['styleImage']),
    material: _stringValue(json['material']),
    materialSub: _stringValue(json['materialSub']),
    costed: _stringValue(json['costed']),
    costedSub: _stringValue(json['costedSub']),
    consumption: _doubleValue(json['consumption']),
    unit: _stringValue(json['unit']),
    wastage: _doubleValue(json['wastage']),
    factory: _stringValue(json['factory']),
    merchant: _stringValue(json['merchant']),
    assigned: _stringValue(json['assigned']),
    shipmentDate: _stringValue(json['shipmentDate']),
    dueDays: _nullableIntValue(json['dueDays']),
    dueDay: _stringValue(json['dueDay']),
    overdue: _boolValue(json['overdue']),
    status: _stringValue(json['status']),
    statusCode: _stringValue(json['statusCode']),
    costSheetStatus: _stringValue(json['costSheetStatus']),
    openQueries: _intValue(json['openQueries']),
  );
}


class CadOpenTasksPage {
  /// The tab the items belong to ("fabric", "stitching" or "packing").
  final String tab;

  /// The badge count of each tab, keyed by its code.
  final Map<String, int> counts;

  final List<CadOpenTaskRow> items;
  final int page;
  final int pageSize;
  final int totalCount;

  /// The Buyer and Factory dropdowns' options, from the same scope as the rows.
  final List<String> buyers;
  final List<String> factories;

  const CadOpenTasksPage({
    this.buyers = const [],
    this.factories = const [],
    required this.tab,
    required this.counts,
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalCount,
  });

  factory CadOpenTasksPage.fromJson(Map<String, dynamic> json) {
    final rawTab = _stringValue(json['tab']).toLowerCase();
    final rawItems = json['items'];
    return CadOpenTasksPage(
      tab: cadTaskTabCodes.contains(rawTab) ? rawTab : 'fabric',
      counts: _countsValue(json['counts']),
      items: rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(CadOpenTaskRow.fromJson)
                .toList()
          : const [],
      page: _intValue(json['page'], 1),
      pageSize: _intValue(json['pageSize'], 10),
      totalCount: _intValue(json['totalCount']),
      buyers: _stringList(json['buyers']),
      factories: _stringList(json['factories']),
    );
  }

  static List<String> _stringList(Object? raw) => raw is List
      ? [
          for (final e in raw)
            if (e.toString().trim().isNotEmpty) e.toString().trim(),
        ]
      : const [];

  /// The badge count of one tab code, 0 when the response left it out.
  int countFor(String tab) => counts[tab] ?? 0;
}

String _stringValue(Object? value) => value?.toString() ?? '';

int _intValue(Object? value, [int fallback = 0]) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

int? _nullableIntValue(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}

double _doubleValue(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

bool _boolValue(Object? value) => value == true || value?.toString() == 'true';

Map<String, int> _countsValue(Object? value) {
  final counts = <String, int>{};
  if (value is Map) {
    for (final entry in value.entries) {
      final key = entry.key?.toString() ?? '';
      if (key.isEmpty) continue;
      counts[key] = _intValue(entry.value);
    }
  }
  return counts;
}
