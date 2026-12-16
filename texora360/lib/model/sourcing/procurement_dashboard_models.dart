// The Procurement Dashboard's server-calculated figures from backend2
// (controllers/procurement_dashboard_controller.go,
// internal/procurementdashboard): GET /procurement/dashboard. JSON keys
// match backend2 exactly: the stat cards, the category timeline, the
// upcoming releases, the consolidation opportunities and the date filter's
// options.

String _str(Object? v) => v is String ? v : (v == null ? '' : '$v');
int _int(Object? v) => v is num ? v.toInt() : 0;
double _num(Object? v) => v is num ? v.toDouble() : 0;

/// Go's zero time (`0001-01-01T00:00:00Z`) means "not set", so it comes
/// back as null rather than as a date in year 1.
DateTime? _date(Object? v) {
  if (v is! String || v.isEmpty) return null;
  final parsed = DateTime.tryParse(v);
  return parsed == null || parsed.year <= 1 ? null : parsed;
}

/// The six cards above the tabs, every figure counted server-side so the
/// page never adds up pages of rows itself.
class ProcurementDashboardStats {
  /// USNs not put in a group yet: the USN Pool tab's count.
  final int totalOpenUsn;

  /// Open item groups (grouped, not yet on a bid): the Item Groups tab's.
  final int dueForBidding;

  /// USNs Sourcing has added to those open groups.
  final int accumulating;

  /// Live bidding events.
  final int activeBids;

  /// Live, unpaused bidding events ending within 24 hours.
  final int biddingDueSoon;

  /// One per supplier per live bidding event it offered on.
  final int quotesReceived;

  /// Pool and open-group USNs whose PCD date has passed; the timeline
  /// cards count their own.
  final int critical;

  const ProcurementDashboardStats({
    required this.totalOpenUsn,
    required this.dueForBidding,
    required this.accumulating,
    required this.activeBids,
    required this.biddingDueSoon,
    required this.quotesReceived,
    required this.critical,
  });

  static const empty = ProcurementDashboardStats(
    totalOpenUsn: 0,
    dueForBidding: 0,
    accumulating: 0,
    activeBids: 0,
    biddingDueSoon: 0,
    quotesReceived: 0,
    critical: 0,
  );

  factory ProcurementDashboardStats.fromJson(Map<String, dynamic> json) =>
      ProcurementDashboardStats(
        totalOpenUsn: _int(json['totalOpenUsn']),
        dueForBidding: _int(json['dueForBidding']),
        accumulating: _int(json['accumulating']),
        activeBids: _int(json['activeBids']),
        biddingDueSoon: _int(json['biddingDueSoon']),
        quotesReceived: _int(json['quotesReceived']),
        critical: _int(json['critical']),
      );
}

/// One card of the Procurement Timeline: a material category with its
/// USNs not yet out to bid. The backend always sends all five, in display order, a
/// category with no USNs included as zeros.
class ProcurementCategoryTimeline {
  /// The item category key — fabric / trim / packing / mis / other.
  final String category;

  /// The backend's display name: Fabric, Stitching Trims, Packing Trims,
  /// Accessories, Others.
  final String label;

  /// USNs not put in a group yet (the USN Pool's).
  final int totalUsn;

  /// USNs in an open group: grouped, but not yet launched, scheduled or
  /// saved as a draft bid. Not part of [totalUsn].
  final int due;

  /// USNs of [totalUsn] and [due] whose PCD date has passed.
  final int critical;

  /// How many of [critical] are in [due].
  final int criticalDue;

  const ProcurementCategoryTimeline({
    required this.category,
    required this.label,
    required this.totalUsn,
    required this.due,
    required this.critical,
    this.criticalDue = 0,
  });

  factory ProcurementCategoryTimeline.fromJson(Map<String, dynamic> json) =>
      ProcurementCategoryTimeline(
        category: _str(json['category']),
        label: _str(json['label']),
        totalUsn: _int(json['totalUsn']),
        due: _int(json['due']),
        critical: _int(json['critical']),
        criticalDue: _int(json['criticalDue']),
      );
}

/// One row of Upcoming Bidding Releases: a scheduled bidding event, the
/// soonest first, with the lines it will take out to bid.
class ProcurementUpcomingRelease {
  final int eventId;
  final String eventCode;

  /// When the event goes live — the event's start. Null when it has none
  /// yet (backend2 sends Go's zero time for that).
  final DateTime? releaseAt;

  /// The one category of the event's lines, or "Mixed".
  final String category;

  final int groupCount;
  final int usnCount;
  final double totalValue;
  final String currency;

  /// Always "Scheduled" today; the page colours whatever it is sent.
  final String status;

  const ProcurementUpcomingRelease({
    required this.eventId,
    required this.eventCode,
    required this.releaseAt,
    required this.category,
    required this.groupCount,
    required this.usnCount,
    required this.totalValue,
    required this.currency,
    required this.status,
  });

  factory ProcurementUpcomingRelease.fromJson(Map<String, dynamic> json) =>
      ProcurementUpcomingRelease(
        eventId: _int(json['eventId']),
        eventCode: _str(json['eventCode']),
        releaseAt: _date(json['releaseAt']),
        category: _str(json['category']),
        groupCount: _int(json['groupCount']),
        usnCount: _int(json['usnCount']),
        totalValue: _num(json['totalValue']),
        currency: _str(json['currency']),
        status: _str(json['status']),
      );
}

/// One row of Consolidation Opportunities: USNs in the pool that the
/// grouping rules would put in one group — same category and item name,
/// and the same nominated supplier when they are nominated.
class ProcurementConsolidationOpportunity {
  final String category;
  final String itemName;

  /// What the row shows: the item name, plus the supplier when the lines
  /// are nominated.
  final String description;

  final String supplier;
  final int usnCount;
  final double totalQty;
  final String unit;

  /// How closely the lines match; 100 under today's rules, which only
  /// group exact matches.
  final int matchPercent;

  /// Of [usnCount]: the USNs still in the pool, and those already in an
  /// open group of the item.
  final int poolCount;
  final int groupedCount;

  /// The item's open group (the non-nominated one if any, else the
  /// fullest) when one exists, null otherwise; [groupCount] is how many
  /// open groups the item has.
  final int? groupId;
  final String groupCode;
  final int groupCount;

  const ProcurementConsolidationOpportunity({
    required this.category,
    required this.itemName,
    required this.description,
    required this.supplier,
    required this.usnCount,
    required this.totalQty,
    required this.unit,
    required this.matchPercent,
    this.poolCount = 0,
    this.groupedCount = 0,
    this.groupId,
    this.groupCode = '',
    this.groupCount = 0,
  });

  factory ProcurementConsolidationOpportunity.fromJson(
    Map<String, dynamic> json,
  ) => ProcurementConsolidationOpportunity(
    category: _str(json['category']),
    itemName: _str(json['itemName']),
    description: _str(json['description']),
    supplier: _str(json['supplier']),
    usnCount: _int(json['usnCount']),
    totalQty: _num(json['totalQty']),
    unit: _str(json['unit']),
    matchPercent: _int(json['matchPercent']),
    poolCount: _int(json['poolCount']),
    groupedCount: _int(json['groupedCount']),
    groupId: _int(json['groupId']) > 0 ? _int(json['groupId']) : null,
    groupCode: _str(json['groupCode']),
    groupCount: _int(json['groupCount']),
  );
}

/// The days the dashboard's data holds, for its Excel-style date filter to
/// list (Year > Month > Day): the PCD dates of its lines and the start, end
/// and approval dates of its bids. They follow the Factory filter, not the
/// date filter itself. [hasBlanks]: some line has no PCD date.
class ProcurementDateOptions {
  /// Calendar days, oldest first, at local midnight.
  final List<DateTime> dates;
  final bool hasBlanks;

  const ProcurementDateOptions({required this.dates, required this.hasBlanks});

  static const empty = ProcurementDateOptions(dates: [], hasBlanks: false);

  factory ProcurementDateOptions.fromJson(Map<String, dynamic> json) {
    final raw = json['dates'];
    final dates = <DateTime>[
      if (raw is List)
        for (final d in raw)
          if (d is String && DateTime.tryParse(d) != null)
            () {
              final p = DateTime.parse(d);
              return DateTime(p.year, p.month, p.day);
            }(),
    ]..sort();
    return ProcurementDateOptions(
      dates: dates,
      hasBlanks: json['hasBlanks'] == true,
    );
  }
}

/// One snapshot of GET /procurement/dashboard: every figure of the cards,
/// the timeline and the two tables comes from the same read, so they
/// can't disagree.
class ProcurementDashboard {
  final ProcurementDashboardStats stats;
  final List<ProcurementCategoryTimeline> timeline;
  final List<ProcurementUpcomingRelease> upcomingReleases;
  final List<ProcurementConsolidationOpportunity> consolidationOpportunities;
  final ProcurementDateOptions dateOptions;

  const ProcurementDashboard({
    required this.stats,
    required this.timeline,
    required this.upcomingReleases,
    required this.consolidationOpportunities,
    this.dateOptions = ProcurementDateOptions.empty,
  });

  static List<T> _list<T>(
    Object? raw,
    T Function(Map<String, dynamic> json) of,
  ) => raw is List
      ? [
          for (final e in raw)
            if (e is Map<String, dynamic>) of(e),
        ]
      : const [];

  factory ProcurementDashboard.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'];
    return ProcurementDashboard(
      stats: stats is Map<String, dynamic>
          ? ProcurementDashboardStats.fromJson(stats)
          : ProcurementDashboardStats.empty,
      timeline: _list(json['timeline'], ProcurementCategoryTimeline.fromJson),
      upcomingReleases: _list(
        json['upcomingReleases'],
        ProcurementUpcomingRelease.fromJson,
      ),
      consolidationOpportunities: _list(
        json['consolidationOpportunities'],
        ProcurementConsolidationOpportunity.fromJson,
      ),
      dateOptions: json['dateOptions'] is Map<String, dynamic>
          ? ProcurementDateOptions.fromJson(
              json['dateOptions'] as Map<String, dynamic>,
            )
          : ProcurementDateOptions.empty,
    );
  }
}
