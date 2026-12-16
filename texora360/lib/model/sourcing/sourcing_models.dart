// Sourcing's USN Pool and Item's Groups from backend2
// (controllers/item_group_controller.go, internal/sourcing): lines (USNs)
// of CEO-approved cost sheets, and the groups they are gathered into. JSON
// keys match backend2 exactly. Pages come back as SapPage, backend2's
// shared {items, page, pageSize, totalCount} shape.

import '../../data/supplier_business_options.dart';
import '../sap/sap_models.dart';
import '../status/statusmap.dart';

// The sourcing statuses (item group, bidding event, USN verification) live
// in statusMap with every other status; exported here as well so the
// sourcing pages that import this file keep reaching them by name.
export '../status/statusmap.dart'
    show
        itemGroupStatusOpen,
        itemGroupStatusBidding,
        biddingStatusDraft,
        biddingStatusScheduled,
        biddingStatusLive,
        biddingStatusClosed,
        biddingStatusCancelled,
        unsVerifyStatusVerified,
        unsVerifyStatusMerchantVerified;

String _str(Object? v) => v is String ? v : (v == null ? '' : '$v');
double _num(Object? v) => v is num ? v.toDouble() : 0;
int _int(Object? v) => v is num ? v.toInt() : 0;

/// [UnsLine.groupRule] values (backend2 internal/sourcing/rule.go).
const groupRuleNonNominated = 'non_nominated';
const groupRuleNominated = 'nominated';
const groupRuleSingleNominated = 'single_nominated';

/// [UnsLine.nominationKind] values (backend2 internal/sourcing/nomination.go):
/// a nominated line is verified when the buyer profile nominates its
/// supplier for its item too, else non-verified.
const nominationKindNonNominated = 'non_nominated';
const nominationKindVerified = 'verified';
const nominationKindNonVerified = 'non_verified';

/// [UnsLine.nominationType] values: the buyer profile nominates one
/// supplier for the item (S) or several (M).
const nominationTypeSingle = 'single';
const nominationTypeMultiple = 'multiple';

/// Names a group: its id and its code, e.g. BG-FAB-014.
class ItemGroupRef {
  final int id;
  final String code;

  const ItemGroupRef({required this.id, required this.code});

  static ItemGroupRef? fromJson(Object? json) => json is Map<String, dynamic>
      ? ItemGroupRef(id: _int(json['id']), code: _str(json['code']))
      : null;
}

/// One cost sheet line: a USN in the pool, or an item inside a group.
class UnsLine {
  final int itemId;
  final int costSheetId;

  /// The cost sheet's order: the cost sheet page opens by it (the USN
  /// Pool's CS Number link). 0 when the sheet has none.
  final int orderBookId;
  final String csNumber;
  final String buyer;
  final String factory;
  final String category;
  final String usn;
  final String itemName;
  final String description;
  final double qty;
  final String unit;
  final double price;
  final double totalValue;
  final String pcdDate;

  /// Days left until the cost sheet's PCD date; null without one.
  final int? dueDays;

  /// Days since the cost sheet was approved (0 on the day it was); null
  /// without an approved date. Item's Groups' "Due Since" column.
  final int? dueSince;

  /// The line's Source is Nominated; [supplier] is its nominated supplier
  /// (empty when not nominated).
  final bool nominated;
  final String supplier;

  /// How the line groups: [groupRuleNonNominated], [groupRuleNominated] or
  /// [groupRuleSingleNominated]. A single nominated line (no other USN of
  /// the same item and supplier) is never grouped: [groupable] is false.
  final String groupRule;
  final bool groupable;

  /// For a single nominated pool line: how many other USNs of the same
  /// category (any item name, source or supplier) are in the pool or an
  /// open group. When there are some the line may still go with a group of
  /// that item — the pool's "Next" ([canGoWithGroup]). 0 otherwise.
  final int matchCount;

  /// The open group the line fits (pool rows only).
  final ItemGroupRef? suggestedGroup;

  /// How much of the line's sourcing spec is filled in, 0-100 (backend2
  /// internal/sourcing/status.go).
  final int statusPercent;

  /// Where the line stands with the merchandiser: '' (nothing sent yet, so
  /// a nominated line offers "Verify Request"), [unsVerifyStatusVerified]
  /// (sent, waiting — the line stays in the pool, tagged "Non-Verified")
  /// or [unsVerifyStatusMerchantVerified] (answered).
  final String verifyStatus;

  /// The verification request has been sent, answered or not, so the line
  /// no longer offers "Verify Request" — it follows the pool's own flow,
  /// still tagged "Non-Verified" until [verified].
  final bool verifyRequested;

  /// The merchandiser has answered this line's verification request, so it
  /// drops the "Non-Verified" tag.
  final bool verified;

  /// Whether the buyer profile backs a nominated line:
  /// [nominationKindVerified], [nominationKindNonVerified] or
  /// [nominationKindNonNominated]. Only a non-verified line goes through
  /// "Verify Request".
  final String nominationKind;

  /// A verified line's (S)/(M): [nominationTypeSingle] or
  /// [nominationTypeMultiple]; empty otherwise.
  final String nominationType;

  /// The suppliers the buyer profile nominates for a verified line.
  final List<int> nominatedSupplierIds;

  const UnsLine({
    required this.itemId,
    this.costSheetId = 0,
    this.orderBookId = 0,
    this.csNumber = '',
    this.buyer = '',
    this.factory = '',
    this.category = '',
    this.usn = '',
    this.itemName = '',
    this.description = '',
    this.qty = 0,
    this.unit = '',
    this.price = 0,
    this.totalValue = 0,
    this.pcdDate = '',
    this.dueDays,
    this.dueSince,
    this.nominated = false,
    this.supplier = '',
    this.groupRule = groupRuleNonNominated,
    this.groupable = true,
    this.matchCount = 0,
    this.suggestedGroup,
    this.statusPercent = 0,
    this.verifyStatus = '',
    this.verifyRequested = false,
    this.verified = false,
    this.nominationKind = nominationKindNonNominated,
    this.nominationType = '',
    this.nominatedSupplierIds = const [],
  });

  factory UnsLine.fromJson(Map<String, dynamic> json) => UnsLine(
    itemId: _int(json['itemId']),
    costSheetId: _int(json['costSheetId']),
    orderBookId: _int(json['orderBookId']),
    csNumber: _str(json['csNumber']),
    buyer: _str(json['buyer']),
    factory: _str(json['factory']),
    category: _str(json['category']),
    usn: _str(json['usn']),
    itemName: _str(json['itemName']),
    description: _str(json['description']),
    qty: _num(json['qty']),
    unit: _str(json['unit']),
    price: _num(json['price']),
    totalValue: _num(json['totalValue']),
    pcdDate: _str(json['pcdDate']),
    dueDays: json['dueDays'] is num ? (json['dueDays'] as num).toInt() : null,
    dueSince: json['dueSince'] is num
        ? (json['dueSince'] as num).toInt()
        : null,
    nominated: json['nominated'] == true,
    supplier: _str(json['supplier']),
    groupRule: json['groupRule'] is String
        ? json['groupRule'] as String
        : groupRuleNonNominated,
    groupable: json['groupable'] != false,
    matchCount: _int(json['matchCount']),
    suggestedGroup: ItemGroupRef.fromJson(json['suggestedGroup']),
    statusPercent: _int(json['statusPercent']).clamp(0, 100),
    verifyStatus: _str(json['verifyStatus']),
    // An older backend sends neither field; "verified" alone still tells
    // us a request went out and was answered.
    verifyRequested:
        json['verifyRequested'] == true ||
        json['verified'] == true ||
        _str(json['verifyStatus']).isNotEmpty,
    verified:
        json['verified'] == true ||
        _str(json['verifyStatus']) == unsVerifyStatusMerchantVerified,
    // An older backend doesn't send it: a nominated line is then taken as
    // non-verified, as the pool treated every nominated line before.
    nominationKind: json['nominationKind'] is String
        ? json['nominationKind'] as String
        : (json['nominated'] == true
              ? nominationKindNonVerified
              : nominationKindNonNominated),
    nominationType: _str(json['nominationType']),
    nominatedSupplierIds: [
      for (final id in (json['nominatedSupplierIds'] as List?) ?? const [])
        if (id is num) id.toInt(),
    ],
  );

  /// The category as the cost sheet names its sections (#1452): "Fabric",
  /// "Stitching Trims", "Finishing & Packing Trims", "Value Addition",
  /// "Other Charge". Any other code is title-cased: "revision_new" ->
  /// "Revision New".
  String get categoryLabel {
    final label = supplierItemCategoryLabel(category);
    if (label != category) return label;
    return category
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  /// "12,00 MTR": the quantity with its unit.
  String get qtyLabel {
    final n = qty.toStringAsFixed(4);
    return unit.isEmpty ? n : '$n $unit';
  }

  String get dueDaysLabel => dueDays == null ? '-' : '$dueDays';

  String get dueSinceLabel => dueSince == null ? '-' : '$dueSince';

  bool get isSingleNominated => groupRule == groupRuleSingleNominated;

  /// The buyer profile backs the nomination: no "Verify Request".
  bool get isNominationVerified => nominationKind == nominationKindVerified;

  /// Nominated on the cost sheet only: it goes through "Verify Request".
  bool get isNominationNonVerified =>
      nominationKind == nominationKindNonVerified;

  /// A single nominated line that other USNs of its item match: it may go
  /// with a group of that item ("Next").
  bool get canGoWithGroup => isSingleNominated && matchCount > 0;

  /// The Suggested Group cell: the group's code; for a single nominated
  /// line, that it stays out of groups (with its supplier); else [none].
  String suggestedGroupLabel({String none = '-'}) {
    if (suggestedGroup != null) return suggestedGroup!.code;
    if (isSingleNominated) {
      return supplier.isEmpty
          ? 'Nominated (single)'
          : 'Nominated (single): $supplier';
    }
    return none;
  }
}

// [UnsLine.verifyStatus] / [UnsVerifyTask.verifyStatus] values:
// [unsVerifyStatusVerified] and [unsVerifyStatusMerchantVerified], in
// statusmap.dart.

/// A USN sent to the merchandiser to verify (backend2
/// GET /uns-verifications): the pool line, plus who asked and when. It is
/// the merchandiser's open task; the line stays in the USN Pool too,
/// tagged "Non-Verified" until they answer.
class UnsVerifyTask {
  final UnsLine line;
  final String verifyStatus;
  final DateTime? requestedAt;
  final String requestedBy;

  const UnsVerifyTask({
    required this.line,
    this.verifyStatus = unsVerifyStatusVerified,
    this.requestedAt,
    this.requestedBy = '',
    this.style = '',
    this.verificationType = '',
    this.queryCount = 0,
  });

  final String style;

  /// What the merchandiser is asked for: the queried fields still
  /// unanswered, "UNS Query" or "Nomination Verify".
  final String verificationType;

  /// Queries raised on the line, answered or not.
  final int queryCount;

  /// The API flattens the line's own fields alongside the stamp.
  factory UnsVerifyTask.fromJson(Map<String, dynamic> json) => UnsVerifyTask(
    line: UnsLine.fromJson(json),
    verifyStatus: _str(json['verifyStatus']),
    requestedAt: DateTime.tryParse(_str(json['requestedAt'])),
    requestedBy: _str(json['requestedBy']),
    style: _str(json['style']),
    verificationType: _str(json['verificationType']),
    queryCount: _int(json['queryCount']),
  );

  /// "Verified" — the status the merchandiser's task list shows.
  String get statusLabel => verifyStatus.isEmpty
      ? '-'
      : verifyStatus[0].toUpperCase() + verifyStatus.substring(1);

  /// Whole days since the request was sent; null without a timestamp.
  int? get daysWaiting => requestedAt == null
      ? null
      : DateTime.now().difference(requestedAt!).inDays;
}

// [ItemGroup.status] values — [itemGroupStatusOpen] while USNs are added
// and removed, [itemGroupStatusBidding] (locked) once its lines are in a
// bidding event — are in statusmap.dart.

/// One item group with its lines.
class ItemGroup {
  final int id;
  final String code;
  final String category;
  final String itemName;
  final String subtitle;

  /// A nominated group holds nominated lines of one [supplierName].
  final bool nominated;
  final String supplierName;

  /// The group's [UnsLine.nominationKind]: a verified group holds one
  /// buyer's lines nominated to the same suppliers, a non-verified group
  /// one buyer's nominated lines of the item.
  final String kind;

  /// The buyer a nominated group belongs to; empty for a non-nominated one.
  final String buyerName;
  final String status;
  final List<UnsLine> items;
  final double grossValue;

  const ItemGroup({
    required this.id,
    required this.code,
    this.category = '',
    this.itemName = '',
    this.subtitle = '',
    this.nominated = false,
    this.supplierName = '',
    this.kind = nominationKindNonNominated,
    this.buyerName = '',
    this.status = itemGroupStatusOpen,
    this.items = const [],
    this.grossValue = 0,
  });

  factory ItemGroup.fromJson(Map<String, dynamic> json) => ItemGroup(
    id: _int(json['id']),
    code: _str(json['code']),
    category: _str(json['category']),
    itemName: _str(json['itemName']),
    subtitle: _str(json['subtitle']),
    nominated: json['nominated'] == true,
    supplierName: _str(json['supplierName']),
    kind: json['kind'] is String && (json['kind'] as String).isNotEmpty
        ? json['kind'] as String
        : (json['nominated'] == true
              ? nominationKindNonVerified
              : nominationKindNonNominated),
    buyerName: _str(json['buyerName']),
    status: json['status'] is String
        ? json['status'] as String
        : itemGroupStatusOpen,
    items: (json['items'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(UnsLine.fromJson)
        .toList(),
    grossValue: _num(json['grossValue']),
  );
}

/// How a pool line matches a group (backend2 sourcing.Match*), best first.
const groupMatchExact = 'exact';
const groupMatchSameItem = 'same_item';
const groupMatchSameCategory = 'same_category';
const groupMatchOtherCategory = 'other_category';

/// A pool line in a group's "Add Item" list (GET
/// /item-groups/:id/suggestions?scope=all): the line, how well it matches
/// the group, and what differs from it.
/// - [matchPercent]: 100 exact, 90 the same item from another source or
///   supplier, 20-80 another item of the category, 0-20 another category.
/// - [differences]: what Sourcing confirms before adding it by force.
/// - [unitMismatch]: counted in another unit than the group ([groupUnit]),
///   so it can't be added.
class GroupCandidate {
  final UnsLine line;
  final int matchPercent;
  final String matchLevel;
  final List<String> differences;
  final bool unitMismatch;
  final String groupUnit;

  const GroupCandidate({
    required this.line,
    this.matchPercent = 0,
    this.matchLevel = groupMatchOtherCategory,
    this.differences = const [],
    this.unitMismatch = false,
    this.groupUnit = '',
  });

  factory GroupCandidate.fromJson(Map<String, dynamic> json) => GroupCandidate(
    line: UnsLine.fromJson(json),
    matchPercent: _int(json['matchPercent']),
    matchLevel: _str(json['matchLevel']),
    differences: _strings(json['differences']),
    unitMismatch: json['unitMismatch'] == true,
    groupUnit: _str(json['groupUnit']),
  );

  /// Has the group's key: joins without question.
  bool get exact => matchLevel == groupMatchExact;

  /// "Exact", "Same item", "Similar" or "Other category".
  String get matchLabel => switch (matchLevel) {
    groupMatchExact => 'Exact',
    groupMatchSameItem => 'Same item',
    groupMatchSameCategory => 'Similar',
    _ => 'Other category',
  };
}

/// What adding a USN to a group answered.
class GroupedUns {
  final ItemGroupRef group;
  final UnsLine item;

  /// True when this add created the group.
  final bool created;

  const GroupedUns({
    required this.group,
    required this.item,
    required this.created,
  });

  factory GroupedUns.fromJson(Map<String, dynamic> json) => GroupedUns(
    group:
        ItemGroupRef.fromJson(json['group']) ??
        const ItemGroupRef(id: 0, code: ''),
    item: UnsLine.fromJson(
      json['item'] as Map<String, dynamic>? ?? const {'itemId': 0},
    ),
    created: json['created'] == true,
  );
}

/// One open group a single nominated line may go with (the pool's "Next").
class MatchingGroup {
  final int id;
  final String code;
  final String itemName;
  final bool nominated;
  final String supplierName;

  /// How many USNs the group holds.
  final int itemCount;

  const MatchingGroup({
    required this.id,
    required this.code,
    this.itemName = '',
    this.nominated = false,
    this.supplierName = '',
    this.itemCount = 0,
  });

  factory MatchingGroup.fromJson(Map<String, dynamic> json) => MatchingGroup(
    id: _int(json['id']),
    code: _str(json['code']),
    itemName: _str(json['itemName']),
    nominated: json['nominated'] == true,
    supplierName: _str(json['supplierName']),
    itemCount: _int(json['itemCount']),
  );

  /// "Non-nominated" or "Nominated: YKK".
  String get sourceLabel => !nominated
      ? 'Non-nominated'
      : (supplierName.isEmpty ? 'Nominated' : 'Nominated: $supplierName');
}

/// GET /uns-pool/:id/matching-groups, the pool's "Next": the open groups
/// the line may go with (for a non-verified line its buyer and item's
/// group), whether it may start its group instead, and whether it may be
/// bid alone ([individualBid], a non-verified line's Group Suggestion).
class MatchingGroups {
  final List<MatchingGroup> groups;
  final bool canStartGroup;
  final bool individualBid;

  const MatchingGroups({
    this.groups = const [],
    this.canStartGroup = false,
    this.individualBid = false,
  });

  factory MatchingGroups.fromJson(Map<String, dynamic> json) => MatchingGroups(
    groups: (json['groups'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MatchingGroup.fromJson)
        .toList(),
    canStartGroup: json['canStartGroup'] == true,
    individualBid: json['individualBid'] == true,
  );
}

// ── Launch Bidding (backend2 controllers/bidding_event_controller.go) ────

// [BiddingEvent.status] values (biddingStatusDraft … biddingStatusCancelled)
// are in statusmap.dart. A draft has no dates; a scheduled event goes live
// at [BiddingEvent.startAt] and a live one closes at [BiddingEvent.endAt].

/// [BiddingEvent.source] values: where the lines were picked.
const biddingSourceUnsPool = 'uns_pool';
const biddingSourceItemGroups = 'item_groups';

/// What saving Launch Bidding asks for.
const biddingActionDraft = 'draft';
const biddingActionSchedule = 'schedule';
const biddingActionLaunch = 'launch';

DateTime? _date(Object? v) =>
    v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toLocal() : null;

/// A line in a bidding event, with the group it went out with (none for a
/// line launched straight from the pool).
class BiddingLine {
  final UnsLine line;
  final int? itemGroupId;
  final String groupCode;

  const BiddingLine({
    required this.line,
    this.itemGroupId,
    this.groupCode = '',
  });

  factory BiddingLine.fromJson(Map<String, dynamic> json) => BiddingLine(
    line: UnsLine.fromJson(json),
    itemGroupId: json['itemGroupId'] is num
        ? (json['itemGroupId'] as num).toInt()
        : null,
    groupCode: _str(json['groupCode']),
  );
}

/// One bidding event: its settings, and (on the detail) its lines.
class BiddingEvent {
  final int id;
  final String code;
  final String source;
  final String status;
  final double targetPrice;
  final String currency;
  final int biddingDays;
  final DateTime? startAt;
  final DateTime? endAt;
  final DateTime? launchedAt;
  final DateTime? createdAt;
  final int version;
  final List<BiddingLine> items;
  final int lineCount;
  final int groupCount;
  final double totalValue;
  final double totalQty;

  /// How many supplier offers the event has (Bids Received).
  final int offerCount;

  /// Set while the bid is paused ("Bid Off"), null on a running one. A
  /// paused event does not close at its deadline, and resuming moves the
  /// deadline out by however long it was paused.
  final DateTime? pausedAt;

  /// How many suppliers are invited (system, manual and offer invites).
  final int inviteCount;

  /// Who created the bid — the Active Bids List's "Launch By".
  final String createdByName;

  /// What the bid is for: its one group's code or its one USN, or how many
  /// of them ("3 Groups" / "5 USNs") — the bid lists' Type column.
  final String groupLabel;

  /// "Nominated", "Non-Nominated" or "Mixed" for the bid's lines — the
  /// same values a [BidQuotationRow] carries in its `source`.
  final String sourceType;

  /// The lines' common item name, or "N items" when they differ.
  final String item;

  /// The note the CEO wrote when re-bidding this bid (the Re-Bid popup's
  /// "Add a note"), shown on the Quotation Overview; empty when there is none.
  final String ceoComment;

  const BiddingEvent({
    required this.id,
    this.code = '',
    this.source = biddingSourceUnsPool,
    this.status = biddingStatusDraft,
    this.targetPrice = 0,
    this.currency = 'USD',
    this.biddingDays = 1,
    this.startAt,
    this.endAt,
    this.launchedAt,
    this.createdAt,
    this.version = 1,
    this.items = const [],
    this.lineCount = 0,
    this.groupCount = 0,
    this.totalValue = 0,
    this.totalQty = 0,
    this.offerCount = 0,
    this.pausedAt,
    this.inviteCount = 0,
    this.createdByName = '',
    this.groupLabel = '',
    this.sourceType = '',
    this.item = '',
    this.ceoComment = '',
  });

  factory BiddingEvent.fromJson(Map<String, dynamic> json) => BiddingEvent(
    id: _int(json['id']),
    code: _str(json['code']),
    source: _str(json['source']),
    status: _str(json['status']),
    targetPrice: _num(json['targetPrice']),
    currency: _str(json['currency']),
    biddingDays: _int(json['biddingDays']),
    startAt: _date(json['startAt']),
    endAt: _date(json['endAt']),
    launchedAt: _date(json['launchedAt']),
    createdAt: _date(json['createdAt']) ?? _date(json['created_at']),
    version: _int(json['version']),
    items: (json['items'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(BiddingLine.fromJson)
        .toList(),
    lineCount: _int(json['lineCount']),
    groupCount: _int(json['groupCount']),
    totalValue: _num(json['totalValue']),
    totalQty: _num(json['totalQty']),
    offerCount: _int(json['offerCount']),
    pausedAt: _date(json['pausedAt']),
    inviteCount: _int(json['inviteCount']),
    createdByName: _str(json['createdByName']),
    groupLabel: _str(json['groupLabel']),
    sourceType: _str(json['sourceType']),
    item: _str(json['item']),
    ceoComment: _str(json['ceoComment']),
  );

  /// The bid is live but switched "Bid Off": offers are frozen and so is
  /// the countdown.
  bool get paused => pausedAt != null;

  /// A draft, or a scheduled event that has not started: its settings and
  /// lines may still change.
  bool get editable =>
      status == biddingStatusDraft || status == biddingStatusScheduled;

  /// Supplier offers may still be added, edited or removed: a draft,
  /// scheduled or live event.
  bool get takesOffers => editable || status == biddingStatusLive;

  /// "Waiting for launch bidding", "Scheduled", "Live", ...
  String get statusLabel => biddingStatusLabel(status);
}

/// The Bidding Status pill's text for [status].
String biddingStatusLabel(String status) => switch (status) {
  biddingStatusDraft => 'Draft',
  biddingStatusScheduled => 'Scheduled',
  biddingStatusLive => 'Live',
  biddingStatusClosed => 'Closed',
  biddingStatusCancelled => 'Cancelled',
  _ => 'Waiting for launch bidding',
};

// ── Supplier offers (backend2 controllers/bidding_offer_controller.go) ──

/// A supplier's offer in a bidding event, priced and ranked by backend2:
/// [totalValue] is [unitPrice] × [qty], [budgetValue] the CS value of the
/// same lines, [pnl] is CS value minus offer value (positive is a saving),
/// and [rank]
/// its place among offers for the same USN, cheapest first. [itemId] is
/// the USN it is for; null means all of the event's USNs.
class BiddingOffer {
  final int id;
  final int? itemId;
  final String usn;
  final String itemName;
  final int supplierId;
  final String supplierName;
  final DateTime? offerDate;
  final double offerPrice;
  final double negotiatedPrice;
  final String capacity;
  final DateTime? deliveryDate;
  final String materialFileUrl;
  final String dataSheetUrl;
  final String quotationProofUrl;
  final String comment;
  final String createdByName;
  final double qty;
  final String unit;
  final double unitPrice;
  final double totalValue;
  final double budgetValue;
  final double pnl;
  final int rank;

  const BiddingOffer({
    required this.id,
    this.itemId,
    this.usn = '',
    this.itemName = '',
    this.supplierId = 0,
    this.supplierName = '',
    this.offerDate,
    this.offerPrice = 0,
    this.negotiatedPrice = 0,
    this.capacity = '',
    this.deliveryDate,
    this.materialFileUrl = '',
    this.dataSheetUrl = '',
    this.quotationProofUrl = '',
    this.comment = '',
    this.createdByName = '',
    this.qty = 0,
    this.unit = '',
    this.unitPrice = 0,
    this.totalValue = 0,
    this.budgetValue = 0,
    this.pnl = 0,
    this.rank = 0,
  });

  factory BiddingOffer.fromJson(Map<String, dynamic> json) => BiddingOffer(
    id: _int(json['id']),
    itemId: json['itemId'] is num ? (json['itemId'] as num).toInt() : null,
    usn: _str(json['usn']),
    itemName: _str(json['itemName']),
    supplierId: _int(json['supplierId']),
    supplierName: _str(json['supplierName']),
    offerDate: _date(json['offerDate']),
    offerPrice: _num(json['offerPrice']),
    negotiatedPrice: _num(json['negotiatedPrice']),
    capacity: _str(json['capacity']),
    deliveryDate: _date(json['deliveryDate']),
    materialFileUrl: _str(json['materialFileUrl']),
    dataSheetUrl: _str(json['dataSheetUrl']),
    quotationProofUrl: _str(json['quotationProofUrl']),
    comment: _str(json['comment']),
    createdByName: _str(json['createdByName']),
    qty: _num(json['qty']),
    unit: _str(json['unit']),
    unitPrice: _num(json['unitPrice']),
    totalValue: _num(json['totalValue']),
    budgetValue: _num(json['budgetValue']),
    pnl: _num(json['pnl']),
    rank: _int(json['rank']),
  );

  /// This offer as an editable [BiddingOfferInput].
  BiddingOfferInput toInput() => BiddingOfferInput(
    itemId: itemId,
    supplierId: supplierId,
    offerDate: offerDate,
    offerPrice: offerPrice,
    negotiatedPrice: negotiatedPrice,
    capacity: capacity,
    deliveryDate: deliveryDate,
    materialFileUrl: materialFileUrl,
    dataSheetUrl: dataSheetUrl,
    quotationProofUrl: quotationProofUrl,
    comment: comment,
  );
}

/// One row of the Add Supplier popup, as backend2 takes it.
class BiddingOfferInput {
  final int? itemId;
  final int supplierId;
  final DateTime? offerDate;
  final double offerPrice;
  final double negotiatedPrice;
  final String capacity;
  final DateTime? deliveryDate;
  final String materialFileUrl;
  final String dataSheetUrl;
  final String quotationProofUrl;
  final String comment;

  const BiddingOfferInput({
    this.itemId,
    required this.supplierId,
    this.offerDate,
    required this.offerPrice,
    this.negotiatedPrice = 0,
    this.capacity = '',
    this.deliveryDate,
    this.materialFileUrl = '',
    this.dataSheetUrl = '',
    this.quotationProofUrl = '',
    this.comment = '',
  });

  Map<String, dynamic> toJson() => {
    'itemId': ?itemId,
    'supplierId': supplierId,
    if (offerDate != null) 'offerDate': offerDate!.toUtc().toIso8601String(),
    'offerPrice': offerPrice,
    'negotiatedPrice': negotiatedPrice,
    'capacity': capacity,
    if (deliveryDate != null)
      'deliveryDate': deliveryDate!.toUtc().toIso8601String(),
    'materialFileUrl': materialFileUrl,
    'dataSheetUrl': dataSheetUrl,
    'quotationProofUrl': quotationProofUrl,
    'comment': comment,
  };
}

/// One row of the USN Pool's Status popup: a field of the line's sourcing
/// spec with the item's value (backend2 internal/sourcing/status.go).
class UnsStatusField {
  final String key;
  final String label;

  /// The item's value; empty when nothing is recorded for the field.
  final String value;
  final bool filled;

  /// Which column of the popup the field sits in: 'left' (the item's own
  /// spec) or 'right' (how it is sourced and delivered).
  final String side;

  const UnsStatusField({
    required this.key,
    required this.label,
    this.value = '',
    this.filled = false,
    this.side = 'left',
  });

  factory UnsStatusField.fromJson(Map<String, dynamic> json) => UnsStatusField(
    key: _str(json['key']),
    label: _str(json['label']),
    value: _str(json['value']),
    filled: json['filled'] == true,
    side: json['side'] == 'right' ? 'right' : 'left',
  );

  bool get isLeft => side == 'left';
}

/// A pool line's Status popup: the fields of its category and how many of
/// them are filled in.
class UnsStatusDetail {
  final int itemId;
  final String csNumber;
  final String usn;
  final String itemName;
  final int percent;
  final List<UnsStatusField> fields;

  const UnsStatusDetail({
    required this.itemId,
    this.csNumber = '',
    this.usn = '',
    this.itemName = '',
    this.percent = 0,
    this.fields = const [],
  });

  factory UnsStatusDetail.fromJson(Map<String, dynamic> json) =>
      UnsStatusDetail(
        itemId: _int(json['itemId']),
        csNumber: _str(json['csNumber']),
        usn: _str(json['usn']),
        itemName: _str(json['itemName']),
        percent: _int(json['percent']).clamp(0, 100),
        fields: [
          for (final f in (json['fields'] as List? ?? const []))
            if (f is Map<String, dynamic>) UnsStatusField.fromJson(f),
        ],
      );

  List<UnsStatusField> get leftFields => [
    for (final f in fields)
      if (f.isLeft) f,
  ];

  List<UnsStatusField> get rightFields => [
    for (final f in fields)
      if (!f.isLeft) f,
  ];
}

// ── Active Bidding details (backend2 GET /bidding-events/:id/details,
//    controllers/bidding_details_controller.go, internal/sourcing/details.go).
//    Figures come back raw — no formatting, money in [BidSummary.currency].

/// A number that may legitimately be absent ("no bid"), kept null rather
/// than flattened to 0.
double? _numOrNull(Object? v) => v is num ? v.toDouble() : null;

List<double?> _numRow(Object? v) => [
  for (final cell in (v as List? ?? const [])) _numOrNull(cell),
];

List<List<double?>> _numGrid(Object? v) => [
  for (final row in (v as List? ?? const [])) _numRow(row),
];

/// The details page's stat cards and information panel.
class BidSummary {
  final double totalBudgetedValue;

  /// [totalBudgetedValue] ÷ [totalRequiredQty].
  final double avgBudgetedPrice;
  final double totalRequiredQty;
  final int lineCount;
  final int groupCount;

  /// The lines' common value; empty when they differ (a multi bid).
  final String itemName;
  final String category;
  final String unit;

  /// 'Nominated' / 'Non-Nominated' when every line is one or the other,
  /// 'Mixed' otherwise.
  final String source;
  final double targetPrice;
  final String currency;
  final int biddingDays;
  final String status;
  final DateTime? startAt;
  final DateTime? deadline;

  /// When the materials are due (7 days before the earliest PCD date); null
  /// when no PCD date is known. Not [deadline].
  final DateTime? deliveryDate;
  final bool paused;
  final DateTime? pausedAt;

  /// Seconds left to [deadline], frozen while [paused] and 0 for a draft,
  /// closed or cancelled event.
  final int remainingSeconds;
  final int invitedSupplierCount;

  /// How many suppliers have an offer on the event's lines.
  final int bidsReceived;
  final int offerCount;

  /// The rank-1 supplier's bid price; 0 with no bids.
  final double bestBidPrice;

  const BidSummary({
    this.totalBudgetedValue = 0,
    this.avgBudgetedPrice = 0,
    this.totalRequiredQty = 0,
    this.lineCount = 0,
    this.groupCount = 0,
    this.itemName = '',
    this.category = '',
    this.unit = '',
    this.source = '',
    this.targetPrice = 0,
    this.currency = 'USD',
    this.biddingDays = 0,
    this.status = biddingStatusLive,
    this.startAt,
    this.deadline,
    this.deliveryDate,
    this.paused = false,
    this.pausedAt,
    this.remainingSeconds = 0,
    this.invitedSupplierCount = 0,
    this.bidsReceived = 0,
    this.offerCount = 0,
    this.bestBidPrice = 0,
  });

  factory BidSummary.fromJson(Map<String, dynamic> json) => BidSummary(
    totalBudgetedValue: _num(json['totalBudgetedValue']),
    avgBudgetedPrice: _num(json['avgBudgetedPrice']),
    totalRequiredQty: _num(json['totalRequiredQty']),
    lineCount: _int(json['lineCount']),
    groupCount: _int(json['groupCount']),
    itemName: _str(json['itemName']),
    category: _str(json['category']),
    unit: _str(json['unit']),
    source: _str(json['source']),
    targetPrice: _num(json['targetPrice']),
    currency: _str(json['currency']),
    biddingDays: _int(json['biddingDays']),
    status: _str(json['status']),
    startAt: _date(json['startAt']),
    deadline: _date(json['deadline']),
    deliveryDate: _date(json['deliveryDate']),
    paused: json['paused'] == true,
    pausedAt: _date(json['pausedAt']),
    remainingSeconds: _int(json['remainingSeconds']),
    invitedSupplierCount: _int(json['invitedSupplierCount']),
    bidsReceived: _int(json['bidsReceived']),
    offerCount: _int(json['offerCount']),
    bestBidPrice: _num(json['bestBidPrice']),
  );

  /// The canonical cost-sheet category label (for example, "trim" becomes
  /// "Stitching Trims"), with title case as a fallback for unknown values.
  String get categoryLabel {
    final label = supplierItemCategoryLabel(category);
    if (label != category) return label;
    return category
        .split(RegExp(r'[_\s]+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  /// The bid has not started yet, so the page shows its start instead of
  /// a countdown.
  bool get scheduled => status == biddingStatusScheduled;

  /// This summary with the countdown and pause state replaced, so the
  /// page can freeze or restart its ticker without a refetch.
  BidSummary copyWith({
    bool? paused,
    DateTime? pausedAt,
    bool clearPausedAt = false,
    DateTime? deadline,
    int? remainingSeconds,
  }) => BidSummary(
    totalBudgetedValue: totalBudgetedValue,
    avgBudgetedPrice: avgBudgetedPrice,
    totalRequiredQty: totalRequiredQty,
    lineCount: lineCount,
    groupCount: groupCount,
    itemName: itemName,
    category: category,
    unit: unit,
    source: source,
    targetPrice: targetPrice,
    currency: currency,
    biddingDays: biddingDays,
    status: status,
    startAt: startAt,
    deadline: deadline ?? this.deadline,
    deliveryDate: deliveryDate,
    paused: paused ?? this.paused,
    pausedAt: clearPausedAt ? null : (pausedAt ?? this.pausedAt),
    remainingSeconds: remainingSeconds ?? this.remainingSeconds,
    invitedSupplierCount: invitedSupplierCount,
    bidsReceived: bidsReceived,
    offerCount: offerCount,
    bestBidPrice: bestBidPrice,
  );
}

/// One supplier's bid on the whole event, ranked cheapest first.
class SupplierBid {
  final int rank;
  final int supplierId;
  final String supplierName;

  /// [totalBidValue] ÷ [coveredQty] — the supplier's average unit price
  /// over the lines they cover.
  final double bidPrice;
  final double totalBidValue;

  /// The CS value of the same lines.
  final double budgetValue;

  /// [totalBidValue] − [budgetValue]; **negative is a saving**.
  final double budgetDifference;
  final int coveredLineCount;
  final double coveredQty;
  final List<int> offerIds;

  /// The supplier's invite on this event — the key of their comment
  /// thread (activity entity type `biddinginvite`); 0 without one.
  final int inviteId;
  final int commentCount;
  final int unreadComments;

  /// Who keyed in the supplier's first offer, and when; [updatedByName] /
  /// [updatedAt] the latest edit to one of its offers (empty / null while
  /// none was edited).
  final String addedByName;
  final String addedByRole;
  final DateTime? addedAt;
  final String updatedByName;
  final String updatedByRole;
  final DateTime? updatedAt;

  const SupplierBid({
    this.rank = 0,
    this.supplierId = 0,
    this.supplierName = '',
    this.bidPrice = 0,
    this.totalBidValue = 0,
    this.budgetValue = 0,
    this.budgetDifference = 0,
    this.coveredLineCount = 0,
    this.coveredQty = 0,
    this.offerIds = const [],
    this.inviteId = 0,
    this.commentCount = 0,
    this.unreadComments = 0,
    this.addedByName = '',
    this.addedByRole = '',
    this.addedAt,
    this.updatedByName = '',
    this.updatedByRole = '',
    this.updatedAt,
  });

  factory SupplierBid.fromJson(Map<String, dynamic> json) => SupplierBid(
    rank: _int(json['rank']),
    supplierId: _int(json['supplierId']),
    supplierName: _str(json['supplierName']),
    bidPrice: _num(json['bidPrice']),
    totalBidValue: _num(json['totalBidValue']),
    budgetValue: _num(json['budgetValue']),
    budgetDifference: _num(json['budgetDifference']),
    coveredLineCount: _int(json['coveredLineCount']),
    coveredQty: _num(json['coveredQty']),
    offerIds: [
      for (final id in (json['offerIds'] as List? ?? const []))
        if (id is num) id.toInt(),
    ],
    inviteId: _int(json['inviteId']),
    commentCount: _int(json['commentCount']),
    unreadComments: _int(json['unreadComments']),
    addedByName: _str(json['addedByName']),
    addedByRole: _str(json['addedByRole']),
    addedAt: _date(json['addedAt']),
    updatedByName: _str(json['updatedByName']),
    updatedByRole: _str(json['updatedByRole']),
    updatedAt: _date(json['updatedAt']),
  );

  bool get hasUnreadComments => unreadComments > 0;
}

/// [BiddingInvite.source] values: why the supplier is on the event.
const biddingInviteSourceSystem = 'system';
const biddingInviteSourceManual = 'manual';
const biddingInviteSourceOffer = 'offer';

/// One invited supplier on a bidding event.
class BiddingInvite {
  final int id;
  final int biddingEventId;
  final int supplierId;
  final String supplierName;

  /// [biddingInviteSourceSystem] (matched when the event launched),
  /// [biddingInviteSourceManual] (staff added them) or
  /// [biddingInviteSourceOffer] (their offer was recorded without an
  /// invite).
  final String source;
  final bool hasBid;
  final DateTime? acceptedAt;
  final DateTime? optedOutAt;
  final String optOutReason;
  final int commentCount;
  final int unreadComments;
  final DateTime? createdAt;

  const BiddingInvite({
    this.id = 0,
    this.biddingEventId = 0,
    this.supplierId = 0,
    this.supplierName = '',
    this.source = biddingInviteSourceSystem,
    this.hasBid = false,
    this.acceptedAt,
    this.optedOutAt,
    this.optOutReason = '',
    this.commentCount = 0,
    this.unreadComments = 0,
    this.createdAt,
  });

  factory BiddingInvite.fromJson(Map<String, dynamic> json) => BiddingInvite(
    id: _int(json['id']),
    biddingEventId: _int(json['biddingEventId']),
    supplierId: _int(json['supplierId']),
    supplierName: _str(json['supplierName']),
    source: _str(json['source']),
    hasBid: json['hasBid'] == true,
    acceptedAt: _date(json['acceptedAt']),
    optedOutAt: _date(json['optedOutAt']),
    optOutReason: _str(json['optOutReason']),
    commentCount: _int(json['commentCount']),
    unreadComments: _int(json['unreadComments']),
    createdAt: _date(json['created_at']) ?? _date(json['createdAt']),
  );

  /// Staff put this supplier on the bid rather than the category match
  /// adding them — the "Manual Added" insight.
  bool get manual =>
      source == biddingInviteSourceManual || source == biddingInviteSourceOffer;

  /// The supplier's offer was recorded without an invite, i.e. the buyer
  /// keyed it in through Add Supplier rather than the supplier bidding on
  /// the portal — the ranking table's "Offline" quote type.
  bool get keyedIn => source == biddingInviteSourceOffer;

  /// The response Source needs when deciding who to invite for another round.
  String get responseStatus {
    if (hasBid) return 'Bid received';
    if (optedOutAt != null) return 'Opted out / declined';
    if (acceptedAt != null) return 'Accepted – no bid';
    return 'No response';
  }
}

/// One column of the multi bid price matrix, in ranking order.
class BidMatrixSupplier {
  final int supplierId;
  final String supplierName;

  const BidMatrixSupplier({this.supplierId = 0, this.supplierName = ''});

  factory BidMatrixSupplier.fromJson(Map<String, dynamic> json) =>
      BidMatrixSupplier(
        supplierId: _int(json['supplierId']),
        supplierName: _str(json['supplierName']),
      );
}

/// One matrix row per USN.
class BidMatrixItem {
  final int itemId;
  final String usn;
  final String itemName;
  final int? itemGroupId;
  final String groupCode;
  final double qty;
  final String unit;
  final double budgetPrice;
  final double budgetValue;

  const BidMatrixItem({
    this.itemId = 0,
    this.usn = '',
    this.itemName = '',
    this.itemGroupId,
    this.groupCode = '',
    this.qty = 0,
    this.unit = '',
    this.budgetPrice = 0,
    this.budgetValue = 0,
  });

  factory BidMatrixItem.fromJson(Map<String, dynamic> json) => BidMatrixItem(
    itemId: _int(json['itemId']),
    usn: _str(json['usn']),
    itemName: _str(json['itemName']),
    itemGroupId: json['itemGroupId'] is num
        ? (json['itemGroupId'] as num).toInt()
        : null,
    groupCode: _str(json['groupCode']),
    qty: _num(json['qty']),
    unit: _str(json['unit']),
    budgetPrice: _num(json['budgetPrice']),
    budgetValue: _num(json['budgetValue']),
  );
}

/// One matrix row per item group. Lines launched straight from the pool
/// have no group row, so a USN bid uses items and a group bid uses groups.
class BidMatrixGroup {
  final int itemGroupId;
  final String groupCode;

  /// The group's common item name; empty when its lines differ.
  final String itemName;
  final int lineCount;
  final double qty;
  final double budgetValue;

  const BidMatrixGroup({
    this.itemGroupId = 0,
    this.groupCode = '',
    this.itemName = '',
    this.lineCount = 0,
    this.qty = 0,
    this.budgetValue = 0,
  });

  factory BidMatrixGroup.fromJson(Map<String, dynamic> json) => BidMatrixGroup(
    itemGroupId: _int(json['itemGroupId']),
    groupCode: _str(json['groupCode']),
    itemName: _str(json['itemName']),
    lineCount: _int(json['lineCount']),
    qty: _num(json['qty']),
    budgetValue: _num(json['budgetValue']),
  );
}

/// The multi bid table: [itemPrices] `[i][s]` is supplier [suppliers]
/// `[s]`'s price for [items] `[i]`, null when they did not bid on it;
/// [groupPrices] is the same per item group.
class BidMatrix {
  final List<BidMatrixSupplier> suppliers;
  final List<BidMatrixItem> items;
  final List<List<double?>> itemPrices;
  final List<BidMatrixGroup> groups;
  final List<List<double?>> groupPrices;

  const BidMatrix({
    this.suppliers = const [],
    this.items = const [],
    this.itemPrices = const [],
    this.groups = const [],
    this.groupPrices = const [],
  });

  factory BidMatrix.fromJson(Map<String, dynamic> json) => BidMatrix(
    suppliers: [
      for (final s in (json['suppliers'] as List? ?? const []))
        if (s is Map<String, dynamic>) BidMatrixSupplier.fromJson(s),
    ],
    items: [
      for (final i in (json['items'] as List? ?? const []))
        if (i is Map<String, dynamic>) BidMatrixItem.fromJson(i),
    ],
    itemPrices: _numGrid(json['itemPrices']),
    groups: [
      for (final g in (json['groups'] as List? ?? const []))
        if (g is Map<String, dynamic>) BidMatrixGroup.fromJson(g),
    ],
    groupPrices: _numGrid(json['groupPrices']),
  );

  /// A group bid shows one row per group, a USN bid one row per line.
  bool get byGroup => groups.isNotEmpty;

  int get rowCount => byGroup ? groups.length : items.length;

  /// Supplier [column]'s price for row [row]; null when they did not bid.
  double? priceAt(int row, int column) {
    final grid = byGroup ? groupPrices : itemPrices;
    if (row < 0 || row >= grid.length) return null;
    final cells = grid[row];
    return column < 0 || column >= cells.length ? null : cells[column];
  }
}

/// A timestamp the API sent, or null for none (Go's zero time included).
DateTime? _moment(Object? v) {
  final at = _date(v);
  return at == null || at.year <= 1 ? null : at;
}

/// One moment a supplier's bid price changed: their first bid, or a rebid
/// at a different price.
class BidTrendPoint {
  final DateTime at;
  final double price;

  const BidTrendPoint({required this.at, required this.price});
}

/// One supplier's price over the event:
/// - [values]: their bid price at the end of each trend day, null before
///   their first bid;
/// - [points]: one per price change, at the exact time it was made, oldest
///   first. Re-saving the same price adds none.
class BidTrendSeries {
  final int supplierId;
  final String supplierName;
  final List<double?> values;
  final List<BidTrendPoint> points;

  const BidTrendSeries({
    this.supplierId = 0,
    this.supplierName = '',
    this.values = const [],
    this.points = const [],
  });

  factory BidTrendSeries.fromJson(Map<String, dynamic> json) => BidTrendSeries(
    supplierId: _int(json['supplierId']),
    supplierName: _str(json['supplierName']),
    values: _numRow(json['values']),
    points: [
      for (final p in (json['points'] as List? ?? const []))
        if (p is Map<String, dynamic>)
          if (_moment(p['at']) case final at?)
            BidTrendPoint(at: at, price: _num(p['price'])),
    ],
  );

  /// The supplier's most recent known price, null before their first bid.
  double? get latest {
    if (points.isNotEmpty) return points.last.price;
    for (final value in values.reversed) {
      if (value != null) return value;
    }
    return null;
  }

  /// The exact time of this supplier's latest bid/rebid. Older responses
  /// that only contain daily [values] cannot provide a time.
  DateTime? get latestAt {
    if (points.isEmpty) return null;
    var latest = points.first.at;
    for (final point in points.skip(1)) {
      if (point.at.isAfter(latest)) latest = point.at;
    }
    return latest;
  }
}

/// The price trend chart.
/// - [labels]: one (YYYY-MM-DD) per day from the event's start to today or
///   its deadline, whichever comes first; each series' `values` follow them.
/// - [start] and [end]: those two moments, the span the series' `points`
///   are plotted over. A supplier's last price holds until [end].
class BidTrend {
  final List<String> labels;
  final List<BidTrendSeries> series;
  final DateTime? start;
  final DateTime? end;

  const BidTrend({
    this.labels = const [],
    this.series = const [],
    this.start,
    this.end,
  });

  factory BidTrend.fromJson(Map<String, dynamic> json) => BidTrend(
    labels: [for (final l in (json['labels'] as List? ?? const [])) _str(l)],
    series: [
      for (final s in (json['series'] as List? ?? const []))
        if (s is Map<String, dynamic>) BidTrendSeries.fromJson(s),
    ],
    start: _moment(json['start']),
    end: _moment(json['end']),
  );

  /// Whether the series carry per-rebid points (an older API sends only the
  /// per-day values).
  bool get hasPoints => series.any((s) => s.points.isNotEmpty);

  /// The mean of every supplier's latest known price — the Summary
  /// Insights panel's "Average Bid (Latest)". Null until someone has bid.
  double? get averageLatest {
    var sum = 0.0;
    var count = 0;
    for (final s in series) {
      final latest = s.latest;
      if (latest != null) {
        sum += latest;
        count++;
      }
    }
    return count == 0 ? null : sum / count;
  }

  /// When any supplier last moved their price — the "Last Updated" insight,
  /// to the minute when the points are there, else just the day. Null when
  /// nobody has bid.
  DateTime? get lastUpdated {
    if (hasPoints) {
      DateTime? latest;
      for (final s in series) {
        for (final p in s.points) {
          if (latest == null || p.at.isAfter(latest)) latest = p.at;
        }
      }
      return latest;
    }
    for (var day = labels.length - 1; day >= 0; day--) {
      for (final s in series) {
        if (day < s.values.length && s.values[day] != null) {
          return DateTime.tryParse(labels[day]);
        }
      }
    }
    return null;
  }
}

/// Everything the Active Bidding details page shows, in one response.
class BiddingDetails {
  final BiddingEvent event;
  final BidSummary summary;
  final List<SupplierBid> suppliers;
  final List<BiddingInvite> invites;
  final BidMatrix matrix;
  final BidTrend trend;

  /// The bid's on/off log, oldest first (the page's (i) button).
  final List<BidLogEntry> log;

  const BiddingDetails({
    this.event = const BiddingEvent(id: 0),
    this.summary = const BidSummary(),
    this.suppliers = const [],
    this.invites = const [],
    this.matrix = const BidMatrix(),
    this.trend = const BidTrend(),
    this.log = const [],
  });

  factory BiddingDetails.fromJson(Map<String, dynamic> json) => BiddingDetails(
    event: BiddingEvent.fromJson(
      json['event'] as Map<String, dynamic>? ?? const {},
    ),
    summary: BidSummary.fromJson(
      json['summary'] as Map<String, dynamic>? ?? const {},
    ),
    suppliers: [
      for (final s in (json['suppliers'] as List? ?? const []))
        if (s is Map<String, dynamic>) SupplierBid.fromJson(s),
    ],
    invites: [
      for (final i in (json['invites'] as List? ?? const []))
        if (i is Map<String, dynamic>) BiddingInvite.fromJson(i),
    ],
    matrix: BidMatrix.fromJson(
      json['matrix'] as Map<String, dynamic>? ?? const {},
    ),
    trend: BidTrend.fromJson(
      json['trend'] as Map<String, dynamic>? ?? const {},
    ),
    log: [
      for (final l in (json['log'] as List? ?? const []))
        if (l is Map<String, dynamic>) ?BidLogEntry.fromJson(l),
    ],
  );

  /// The invite a supplier is on, which keys their comment thread.
  BiddingInvite? inviteOf(int supplierId) {
    for (final invite in invites) {
      if (invite.supplierId == supplierId) return invite;
    }
    return null;
  }

  /// How many suppliers staff keyed in by hand — "Manual Added".
  int get manualInviteCount {
    var count = 0;
    for (final invite in invites) {
      if (invite.manual) count++;
    }
    return count;
  }

  /// All invited suppliers, including manual picks and Add Supplier offers.
  /// Adding a supplier must not subtract them from the displayed total.
  int get totalInviteCount {
    final loadedCount = invites
        .map((invite) => invite.supplierId)
        .toSet()
        .length;
    return summary.invitedSupplierCount > loadedCount
        ? summary.invitedSupplierCount
        : loadedCount;
  }

  /// The real item names carried by the event lines. [BidSummary.itemName]
  /// is intentionally empty when a bid contains different item names, which
  /// made the details card show a dash for valid multi-line bids.
  String get itemNameLabel {
    final names = <String>[];
    final normalized = <String>{};

    void add(String value) {
      final name = value.trim();
      if (name.isEmpty || !normalized.add(name.toLowerCase())) return;
      names.add(name);
    }

    for (final item in event.items) {
      add(item.line.itemName);
    }
    if (names.isEmpty) {
      for (final item in matrix.items) {
        add(item.itemName);
      }
    }
    if (names.isEmpty) add(summary.itemName);
    if (names.isEmpty) add(event.item);
    return names.join(', ');
  }

  /// This supplier's offer was keyed in by staff rather than bid on the
  /// portal, so the table shows "Offline" instead of "Live Bid".
  bool isOffline(int supplierId) {
    // An existing system/manual invite keeps its source when staff add an
    // offer. Prefer the offer's author over the original invitation source.
    for (final supplier in suppliers) {
      if (supplier.supplierId != supplierId) continue;
      final role = supplier.addedByRole.trim().toLowerCase();
      if (role.isNotEmpty) return role != 'supplier';
      break;
    }
    return inviteOf(supplierId)?.keyedIn ?? false;
  }

  /// This response with [summary] replaced — lets the page apply a pause
  /// or resume without waiting for a refetch.
  BiddingDetails withSummary(BidSummary next) => BiddingDetails(
    event: event,
    summary: next,
    suppliers: suppliers,
    invites: invites,
    matrix: matrix,
    trend: trend,
    log: log,
  );
}

/// What a [BidLogEntry] records (backend2 models.BidLog*).
const bidLogStarted = 'started';
const bidLogPaused = 'paused';
const bidLogResumed = 'resumed';
const bidLogClosed = 'closed';
const bidLogCancelled = 'cancelled';

/// One step in a bid's on/off log: it started, was turned off (Bid Off) or
/// on (Bid On), closed or was cancelled — at [at], by [byName] ([byRole]);
/// "System" for a scheduled start or a deadline reached, empty when not
/// known (a bid from before the log was kept).
class BidLogEntry {
  final String action;
  final DateTime at;
  final String byName;
  final String byRole;

  const BidLogEntry({
    required this.action,
    required this.at,
    this.byName = '',
    this.byRole = '',
  });

  /// Null when the entry has no time.
  static BidLogEntry? fromJson(Map<String, dynamic> json) {
    final at = _date(json['at']);
    if (at == null) return null;
    return BidLogEntry(
      action: _str(json['action']),
      at: at,
      byName: _str(json['byName']),
      byRole: _str(json['byRole']),
    );
  }

  /// "Bid Start", "Bid Off", "Bid On", "Bid End" or "Bid Cancelled".
  String get label => switch (action) {
    bidLogStarted => 'Bid Start',
    bidLogPaused => 'Bid Off',
    bidLogResumed => 'Bid On',
    bidLogClosed => 'Bid End',
    bidLogCancelled => 'Bid Cancelled',
    _ => action,
  };
}

// ── Launch Bidding: System Suggest Suppliers ─────────────────────────────
// (backend2 GET /bidding-events/:id/supplier-suggestions)

List<String> _strings(Object? v) => [
  for (final e in (v as List? ?? const []))
    if (e is String) e,
];

/// A supplier the system suggests for a bidding event's items.
class SuggestedSupplier {
  final int supplierId;
  final String supplierName;
  final String country;

  /// Null while suppliers are not rated: the popup hides the star then.
  final double? rating;

  /// The supplier's Business Configuration item categories (the grey chips).
  final List<String> categories;
  final List<String> itemNames;

  /// Repeat rows only: `bid`, `quotation`, or both.
  final List<String> repeatFrom;

  /// A Business Configuration row matches one of the event's items.
  final bool matchesItems;

  /// Already invited to this event.
  final bool invited;

  /// A nominated line's buyer nominates the supplier for it (#1853e).
  final bool nominated;

  /// Repeat rows only: the latest past price and when it was given.
  final double? lastOfferPrice;
  final DateTime? lastOfferAt;

  const SuggestedSupplier({
    required this.supplierId,
    this.supplierName = '',
    this.country = '',
    this.rating,
    this.categories = const [],
    this.itemNames = const [],
    this.repeatFrom = const [],
    this.matchesItems = false,
    this.invited = false,
    this.nominated = false,
    this.lastOfferPrice,
    this.lastOfferAt,
  });

  factory SuggestedSupplier.fromJson(Map<String, dynamic> json) =>
      SuggestedSupplier(
        supplierId: _int(json['supplierId']),
        supplierName: _str(json['supplierName']),
        country: _str(json['country']),
        rating: json['rating'] is num
            ? (json['rating'] as num).toDouble()
            : null,
        categories: _strings(json['categories']),
        itemNames: _strings(json['itemNames']),
        repeatFrom: _strings(json['repeatFrom']),
        matchesItems: json['matchesItems'] == true,
        invited: json['invited'] == true,
        nominated: json['nominated'] == true,
        lastOfferPrice: json['lastOfferPrice'] is num
            ? (json['lastOfferPrice'] as num).toDouble()
            : null,
        lastOfferAt: _date(json['lastOfferAt']),
      );
}

/// The popup's lists: [nominated] (the suppliers the lines' buyers nominate
/// for them, listed first), [repeat] (suppliers used for the same items
/// before) and one page of [all] active suppliers.
/// [SupplierSuggestions.mode] values (backend2
/// internal/sourcing/invite_mode.go): who the bid goes out to.
/// Verified USNs go only to the buyer profile's suppliers
/// ([inviteModeNominatedOnly]); non-verified ones to the suppliers Sourcing
/// ticks ([inviteModePick]); the rest to every supplier of their category
/// ([inviteModeMatching]).
const inviteModeMatching = 'matching';
const inviteModeNominatedOnly = 'nominated_only';
const inviteModePick = 'pick';

class SupplierSuggestions {
  /// [inviteModeMatching], [inviteModeNominatedOnly] or [inviteModePick].
  final String mode;
  final List<SuggestedSupplier> nominated;
  final List<SuggestedSupplier> repeat;
  final SapPage<SuggestedSupplier> all;

  const SupplierSuggestions({
    this.mode = inviteModeMatching,
    this.nominated = const [],
    required this.repeat,
    required this.all,
  });

  factory SupplierSuggestions.fromJson(Map<String, dynamic> json) =>
      SupplierSuggestions(
        mode: json['mode'] is String && (json['mode'] as String).isNotEmpty
            ? json['mode'] as String
            : inviteModeMatching,
        nominated: [
          for (final e in (json['nominated'] as List? ?? const []))
            if (e is Map<String, dynamic>) SuggestedSupplier.fromJson(e),
        ],
        repeat: [
          for (final e in (json['repeat'] as List? ?? const []))
            if (e is Map<String, dynamic>) SuggestedSupplier.fromJson(e),
        ],
        all: SapPage.fromJson(
          (json['all'] as Map<String, dynamic>?) ?? const {},
          SuggestedSupplier.fromJson,
        ),
      );
}

// ── Complete Bid List / Approved Quotation List ──────────────────────────
// (backend2 GET /bid-quotations/complete and /bid-quotations/approved,
// docs/bid-quotations.md)

/// A filter dropdown choice: [value] is what the list's query takes, [label]
/// what the user reads.
class BidQuotationOption {
  final String value;
  final String label;

  const BidQuotationOption({required this.value, required this.label});

  factory BidQuotationOption.fromJson(Map<String, dynamic> json) =>
      BidQuotationOption(
        value: _str(json['value']),
        label: _str(json['label']),
      );
}

/// The values the filter dropdowns offer: every value in the list, whatever
/// filters are set.
class BidQuotationFilters {
  final List<BidQuotationOption> categories;
  final List<String> buyers;
  final List<String> styles;

  const BidQuotationFilters({
    this.categories = const [],
    this.buyers = const [],
    this.styles = const [],
  });

  factory BidQuotationFilters.fromJson(Map<String, dynamic> json) =>
      BidQuotationFilters(
        categories: [
          for (final c in (json['categories'] as List? ?? const []))
            if (c is Map<String, dynamic>) BidQuotationOption.fromJson(c),
        ],
        buyers: _strings(json['buyers']),
        styles: _strings(json['styles']),
      );
}

/// One row of either list: a closed bidding event and its quotation.
class BidQuotationRow {
  final int eventId;
  final String eventCode;

  /// Null until the quotation is first saved.
  final int? quotationId;

  /// The quotation's number, or the event's code before there is one.
  final String quotationNo;

  /// "N items" / "Mixed" when the lines differ.
  final String item;
  final String category;

  /// Comma-separated when there are several.
  final String buyer;
  final String style;
  final String source;
  final int lineCount;
  final DateTime? bidCompleteDate;

  /// How many suppliers bid.
  final int eventAttend;

  /// What the bid is for: its one group's code or its one USN, or how many
  /// of them ("3 Groups" / "5 USNs") — the bid lists' Type column.
  final String groupLabel;

  /// Who launched the bid, and how many suppliers it invited. They live on
  /// the bidding event; the list sends them so it needs no read per row.
  final String launchedByName;
  final int inviteCount;

  /// The raw status (`6320_bq_audit_review` ...) and the text to show.
  final String status;
  final String statusLabel;
  final String currency;

  /// Approved Quotation List columns (empty on the Complete Bid List).
  final DateTime? approvedDate;
  final double csPrice;

  /// The lines' budget value in total, and who gave the final (CEO)
  /// approval.
  final double csValue;
  final String approvedByName;
  final double approvedPrice;
  final double approvedValue;
  final List<String> approvedSuppliers;

  const BidQuotationRow({
    required this.eventId,
    this.eventCode = '',
    this.quotationId,
    this.quotationNo = '',
    this.item = '',
    this.category = '',
    this.buyer = '',
    this.style = '',
    this.source = '',
    this.lineCount = 0,
    this.bidCompleteDate,
    this.eventAttend = 0,
    this.groupLabel = '',
    this.launchedByName = '',
    this.inviteCount = 0,
    this.status = '',
    this.statusLabel = '',
    this.currency = '',
    this.approvedDate,
    this.csPrice = 0,
    this.csValue = 0,
    this.approvedByName = '',
    this.approvedPrice = 0,
    this.approvedValue = 0,
    this.approvedSuppliers = const [],
  });

  factory BidQuotationRow.fromJson(Map<String, dynamic> json) =>
      BidQuotationRow(
        eventId: _int(json['eventId']),
        eventCode: _str(json['eventCode']),
        quotationId: json['quotationId'] is num
            ? (json['quotationId'] as num).toInt()
            : null,
        quotationNo: _str(json['quotationNo']),
        item: _str(json['item']),
        category: _str(json['category']),
        buyer: _str(json['buyer']),
        style: _str(json['style']),
        source: _str(json['source']),
        lineCount: _int(json['lineCount']),
        bidCompleteDate: _date(json['bidCompleteDate']),
        eventAttend: _int(json['eventAttend']),
        groupLabel: _str(json['groupLabel']),
        launchedByName: _str(json['launchedByName']),
        inviteCount: _int(json['inviteCount']),
        status: _str(json['status']),
        statusLabel: _str(json['statusLabel']),
        currency: _str(json['currency']),
        approvedDate: _date(json['approvedDate']),
        csPrice: _num(json['csPrice']),
        csValue: _num(json['csValue']),
        approvedByName: _str(json['approvedByName']),
        approvedPrice: _num(json['approvedPrice']),
        approvedValue: _num(json['approvedValue']),
        approvedSuppliers: _strings(json['approvedSuppliers']),
      );
}

/// One page of a quotation list, with the filter dropdowns' values.
class BidQuotationList {
  final List<BidQuotationRow> items;
  final int page;
  final int pageSize;
  final int totalCount;
  final BidQuotationFilters filters;

  const BidQuotationList({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalCount,
    this.filters = const BidQuotationFilters(),
  });

  int get pageCount =>
      totalCount == 0 ? 1 : ((totalCount + pageSize - 1) ~/ pageSize);

  factory BidQuotationList.fromJson(Map<String, dynamic> json) =>
      BidQuotationList(
        items: [
          for (final r in (json['items'] as List? ?? const []))
            if (r is Map<String, dynamic>) BidQuotationRow.fromJson(r),
        ],
        page: _int(json['page']),
        pageSize: _int(json['pageSize']),
        totalCount: _int(json['totalCount']),
        filters: BidQuotationFilters.fromJson(
          (json['filters'] as Map<String, dynamic>?) ?? const {},
        ),
      );
}

/// One row of the Awarded List (backend2 GET /awarded-bids): a bid whose
/// quotation the CEO approved.
class AwardedBidRow {
  final int eventId;
  final String bidId;
  final String type;
  final String sourceType;
  final String itemName;

  /// The awarded supplier's name, or how many suppliers when several.
  final String approvedSupplier;

  /// How many suppliers bid on it.
  final int supplierCount;
  final double totalCsValue;
  final double totalBidValue;
  final double totalSavedValue;
  final String approvedBy;
  final String currency;

  const AwardedBidRow({
    required this.eventId,
    required this.bidId,
    required this.type,
    required this.sourceType,
    required this.itemName,
    required this.approvedSupplier,
    required this.supplierCount,
    required this.totalCsValue,
    required this.totalBidValue,
    required this.totalSavedValue,
    required this.approvedBy,
    required this.currency,
  });

  /// Only a nominated bid's source type is a link.
  bool get isNominated => sourceType == 'Nominated';

  factory AwardedBidRow.fromJson(Map<String, dynamic> json) {
    final totalCsValue = _num(json['totalCsValue']);
    final totalBidValue = _num(json['totalBidValue']);
    return AwardedBidRow(
      eventId: _int(json['eventId']),
      bidId: _str(json['bidId']),
      type: _str(json['type']),
      sourceType: _str(json['sourceType']),
      itemName: _str(json['itemName']),
      approvedSupplier: _str(json['approvedSupplier']),
      supplierCount: _int(json['supplierCount']),
      totalCsValue: totalCsValue,
      totalBidValue: totalBidValue,
      // Do not trust the legacy API value: it was |CS - bid| and therefore
      // reported an over-budget award as a saving. Positive means saved;
      // negative means over budget.
      totalSavedValue: totalCsValue - totalBidValue,
      approvedBy: _str(json['approvedBy']),
      currency: _str(json['currency']),
    );
  }
}

/// One supplier on the Awarded Details page (backend2 GET /awarded-bids/:id).
class AwardedDetailSupplier {
  final int rank;
  final int supplierId;
  final String supplier;

  /// The supplier got some of the bid (the OAS mark).
  final bool isApproved;
  final double bidPrice;
  final double negotiatedPrice;

  /// Null for a supplier that was not awarded.
  final double? approvedPrice;
  final double? approvedValue;

  /// Approved value less the budget for the awarded quantity; negative is a
  /// saving.
  final double? pnl;
  final double? pnlPercent;
  final DateTime? offerDate;
  final DateTime? deliveryDate;
  final String collectedBy;
  final String comment;
  final bool hasComments;

  const AwardedDetailSupplier({
    required this.rank,
    required this.supplierId,
    required this.supplier,
    required this.isApproved,
    required this.bidPrice,
    required this.negotiatedPrice,
    this.approvedPrice,
    this.approvedValue,
    this.pnl,
    this.pnlPercent,
    this.offerDate,
    this.deliveryDate,
    required this.collectedBy,
    required this.comment,
    required this.hasComments,
  });

  factory AwardedDetailSupplier.fromJson(Map<String, dynamic> json) =>
      AwardedDetailSupplier(
        rank: _int(json['rank']),
        supplierId: _int(json['supplierId']),
        supplier: _str(json['supplier']),
        isApproved: json['isApproved'] == true,
        bidPrice: _num(json['bidPrice']),
        negotiatedPrice: _num(json['negotiatedPrice']),
        approvedPrice: _numOrNull(json['approvedPrice']),
        approvedValue: _numOrNull(json['approvedValue']),
        pnl: _numOrNull(json['pnl']),
        pnlPercent: _numOrNull(json['pnlPercent']),
        offerDate: _date(json['offerDate']),
        deliveryDate: _date(json['deliveryDate']),
        collectedBy: _str(json['collectedBy']),
        comment: _str(json['comment']),
        hasComments: json['hasComments'] == true,
      );
}

/// The Awarded Details page: one CEO-approved bid (GET /awarded-bids/:id).
class AwardedBidDetail {
  final int eventId;
  final String bidId;
  final String currency;
  final String itemName;
  final String itemCategory;
  final String description;
  final String source;
  final double requiredQty;
  final String unit;
  final double approvedPrice;
  final int csNumberCovered;
  final List<String> csNumbers;
  final String statusLabel;

  /// The stat cards. [pnl] is the budget less what was approved (positive is
  /// saved).
  final double budgetedValue;
  final double approvedValue;
  final double pnl;
  final double pnlPercent;
  final List<AwardedDetailSupplier> suppliers;

  /// The approval timeline's dates; any may be null.
  final String costingApprovedBy;
  final String bidStartedBy;
  final String bidEndedBy;
  final String priceApprovedBy;
  final DateTime? costingApprovedAt;
  final DateTime? bidStartAt;
  final DateTime? bidEndAt;
  final DateTime? priceApprovedAt;

  const AwardedBidDetail({
    required this.eventId,
    required this.bidId,
    required this.currency,
    required this.itemName,
    required this.itemCategory,
    required this.description,
    required this.source,
    required this.requiredQty,
    required this.unit,
    required this.approvedPrice,
    required this.csNumberCovered,
    required this.csNumbers,
    required this.statusLabel,
    required this.budgetedValue,
    required this.approvedValue,
    required this.pnl,
    required this.pnlPercent,
    required this.suppliers,
    this.costingApprovedBy = '',
    this.bidStartedBy = '',
    this.bidEndedBy = '',
    this.priceApprovedBy = '',
    this.costingApprovedAt,
    this.bidStartAt,
    this.bidEndAt,
    this.priceApprovedAt,
  });

  factory AwardedBidDetail.fromJson(Map<String, dynamic> json) {
    final timeline = (json['timeline'] as Map<String, dynamic>?) ?? const {};
    return AwardedBidDetail(
      eventId: _int(json['eventId']),
      bidId: _str(json['bidId']),
      currency: _str(json['currency']),
      itemName: _str(json['itemName']),
      itemCategory: _str(json['itemCategory']),
      description: _str(json['description']),
      source: _str(json['source']),
      requiredQty: _num(json['requiredQty']),
      unit: _str(json['unit']),
      approvedPrice: _num(json['approvedPrice']),
      csNumberCovered: _int(json['csNumberCovered']),
      csNumbers: _strings(json['csNumbers']),
      statusLabel: _str(json['statusLabel']),
      budgetedValue: _num(json['budgetedValue']),
      approvedValue: _num(json['approvedValue']),
      pnl: _num(json['pnl']),
      pnlPercent: _num(json['pnlPercent']),
      suppliers: [
        for (final s in (json['suppliers'] as List? ?? const []))
          if (s is Map<String, dynamic>) AwardedDetailSupplier.fromJson(s),
      ],
      costingApprovedBy: _str(timeline['costingApprovedBy']),
      bidStartedBy: _str(timeline['bidStartedBy']),
      bidEndedBy: _str(timeline['bidEndedBy']),
      priceApprovedBy: _str(
        timeline['priceApprovedBy'] ?? json['approvedByName'],
      ),
      costingApprovedAt: _date(timeline['costingApprovedAt']),
      bidStartAt: _date(timeline['bidStartAt']),
      bidEndAt: _date(timeline['bidEndAt']),
      priceApprovedAt: _date(timeline['priceApprovedAt']),
    );
  }
}

/// One page of the Awarded List.
class AwardedBidList {
  final List<AwardedBidRow> items;
  final int page;
  final int pageSize;
  final int totalCount;

  const AwardedBidList({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalCount,
  });

  int get pageCount =>
      totalCount == 0 ? 1 : ((totalCount + pageSize - 1) ~/ pageSize);

  factory AwardedBidList.fromJson(Map<String, dynamic> json) => AwardedBidList(
    items: [
      for (final r in (json['items'] as List? ?? const []))
        if (r is Map<String, dynamic>) AwardedBidRow.fromJson(r),
    ],
    page: _int(json['page']),
    pageSize: _int(json['pageSize']),
    totalCount: _int(json['totalCount']),
  );
}
