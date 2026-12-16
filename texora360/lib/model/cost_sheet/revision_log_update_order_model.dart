/// The Cost Details page's "Add Revision Log" popup, third tab: "Update
/// Order Information" — mirrors backend2's models.RevisionLogUpdateOrder
/// (table `revision_log_update_orders`).
///
/// The popup's other two tabs change an item and store as CostSheetLines.
/// This one changes the order itself, which has no line behind it, so it
/// has a table and a model of its own, and a usn tagged
/// `OI<order number>-XXXXXXXX` (Order Information).
library;

import '../order_book/order_book_json_helpers.dart';
import '../status/statusmap.dart';

/// What kind of order-level change a row is, as
/// [RevisionLogUpdateOrderLine.changeType] holds it (backend2
/// models.RevisionOrder*). It is the popup's own select, and decides which
/// of the row's figures carry the change.
abstract final class RevisionOrderChangeType {
  static const fobUpcharge = 'fob_upcharge';
  static const fobDeduction = 'fob_deduction';
  static const smvIncrease = 'smv_increase';
  static const smvDecrease = 'smv_decrease';

  /// Every type, in the order the popup's picker offers them.
  static const all = [fobUpcharge, fobDeduction, smvIncrease, smvDecrease];

  /// What the picker shows for each.
  static const labels = {
    fobUpcharge: 'FOB Upcharge',
    fobDeduction: 'FOB Deduction',
    smvIncrease: 'SMV Increase',
    smvDecrease: 'SMV Decrease',
  };

  static String label(String changeType) => labels[changeType] ?? changeType;

  /// The code behind a label the picker shows, or '' for anything else.
  static String fromLabel(String label) {
    for (final entry in labels.entries) {
      if (entry.value == label) return entry.key;
    }
    return '';
  }

  /// Whether [changeType] moves the order's FOB; the other two move its
  /// SMV.
  static bool isFob(String changeType) =>
      changeType == fobUpcharge || changeType == fobDeduction;

  /// Whether [changeType] may only be entered above what the order carries
  /// today: an upcharge or an increase.
  static bool goesUp(String changeType) =>
      changeType == fobUpcharge || changeType == smvIncrease;

  /// What the row's "Item Name" reads — the type itself on an FOB row,
  /// "SMV Change" on an SMV one, which is named the same whichever way it
  /// goes. Mirrors backend2's models.RevisionOrderItemName.
  static String itemName(String changeType) => switch (changeType) {
    fobUpcharge => 'FOB Upcharge',
    fobDeduction => 'FOB Deduction',
    smvIncrease || smvDecrease => 'SMV Change',
    _ => '',
  };
}

/// What a change moves (backend2 models.RevisionOrderMeasure*). The two
/// behave differently enough that each has its own columns.
abstract final class RevisionOrderMeasure {
  static const fob = 'fob';
  static const smv = 'smv';
}

/// One order-level Revision Log row.
///
/// Which figures carry the change follows [changeType]:
///
///  * [RevisionOrderChangeType.fobUpcharge] / `fobDeduction` move money.
///    [currentFob] is the order's FOB when the row was raised and
///    [latestFob] the one asked for, so [value] = [totalQty] × [latestFob]
///    is the new order value and [deltaValue] =
///    ([latestFob] − [currentFob]) × [totalQty] is what the approver is
///    being asked to accept. The SMV figures stay 0, and the evidence
///    ([image]) is the buyer's email.
///  * `smvIncrease` / `smvDecrease` move no money at all: an SMV change
///    changes production pcs per day, and through that CM efficiency (MC
///    Earning/Day, Required Days), not COGS or CM value. [currentSmv] and
///    [latestSmv] carry it, the FOB figures, [value] and [deltaValue] all
///    stay 0, and the evidence is the IE sheet.
///
/// [usn], [itemName], [value] and [deltaValue] are the server's to set —
/// [toJson] leaves them out. [recalculated] works out the same figures
/// locally, so a row being filled in shows what the server will store.
class RevisionLogUpdateOrderLine {
  /// 0 until saved.
  final int id;

  /// The row's version as loaded; sent back on save, for the same
  /// optimistic-concurrency check every other row uses.
  final int version;

  /// The sheet whose Revision Log raised the row, and the order the change
  /// is against.
  final int costSheetId;
  final int orderBookId;

  /// Server-generated on first save: `OI<order number>-XXXXXXXX`.
  final String usn;

  /// The Revision Log number of the Save that raised the row (1 = R01),
  /// shared by every row of that Save. Set on create, never changed.
  final int revNo;

  /// One of [RevisionOrderChangeType].
  final String changeType;

  /// Derived from [changeType] by the server, never sent.
  final String itemName;

  /// The hosted WebP URL of the evidence behind the change — the buyer's
  /// email for an FOB change, the IE sheet for an SMV one. Required by the
  /// server.
  final String image;

  /// Both typed in the popup. [source] is how the evidence is identified
  /// ("Email", "As per Garments", an address).
  final String source;
  final String reason;

  /// The order quantity the change applies to.
  final double totalQty;

  final double currentFob;
  final double latestFob;
  final double currentSmv;
  final double latestSmv;

  /// Worked out by the server and stored, so an approved row keeps the
  /// figures it was approved on. Both 0 on an SMV row.
  final double value;
  final double deltaValue;

  /// Where the row has got to in its own two-stage flow — a
  /// [RevisionOrderStatus] code. Nothing it says counts towards the order
  /// until it is approved.
  final String status;

  /// Why an approver sent the row back, so the merchant sees what to fix.
  /// Cleared on each resubmission.
  final String comment;

  /// The latest pass through each step, as the server recorded it.
  final DateTime? submittedAt;
  final String submittedByName;
  final DateTime? auditAt;
  final String auditByName;
  final DateTime? ceoAt;
  final String ceoByName;
  final DateTime? approvedAt;

  /// When the row was first saved; null until then.
  final DateTime? createdAt;

  const RevisionLogUpdateOrderLine({
    this.id = 0,
    this.version = 1,
    this.costSheetId = 0,
    this.orderBookId = 0,
    this.usn = '',
    this.revNo = 0,
    required this.changeType,
    this.itemName = '',
    this.image = '',
    this.source = '',
    this.reason = '',
    this.totalQty = 0,
    this.currentFob = 0,
    this.latestFob = 0,
    this.currentSmv = 0,
    this.latestSmv = 0,
    this.value = 0,
    this.deltaValue = 0,
    this.status = '',
    this.comment = '',
    this.submittedAt,
    this.submittedByName = '',
    this.auditAt,
    this.auditByName = '',
    this.ceoAt,
    this.ceoByName = '',
    this.approvedAt,
    this.createdAt,
  });

  /// Whether this row moves the order's FOB rather than its SMV.
  bool get isFob => RevisionOrderChangeType.isFob(changeType);

  /// [RevisionOrderMeasure.fob] or [RevisionOrderMeasure.smv].
  String get measure =>
      isFob ? RevisionOrderMeasure.fob : RevisionOrderMeasure.smv;

  /// "FOB" or "SMV", as the row's own columns are headed.
  String get measureLabel => isFob ? 'FOB' : 'SMV';

  /// What the order carries today, and what is being asked for, whichever
  /// measure this row moves.
  double get current => isFob ? currentFob : currentSmv;
  double get latest => isFob ? latestFob : latestSmv;

  /// Whether the change may only be entered above [current]: an upcharge
  /// or an increase.
  bool get goesUp => RevisionOrderChangeType.goesUp(changeType);

  /// Whether [latest] runs the way [changeType] says it must. The server
  /// rejects a row that doesn't, so the popup can say so before saving.
  /// A row with nothing entered yet is not wrong, only unfinished.
  bool get isWrongWay {
    if (latest == 0) return false;
    return goesUp ? latest <= current : latest >= current;
  }

  /// What the Revision Log's Status column shows.
  String get statusLabel => RevisionOrderStatus.label(status);

  /// Which approver the row is sitting with — 'audit', 'ceo', or '' when
  /// it is with the merchant or finished.
  String get stage => RevisionOrderStatus.stageOf(status);

  /// Through both checks: the only point the change counts towards the
  /// order.
  bool get isApproved => status == RevisionOrderStatus.approved;

  /// Whether the row may still be removed. Submitting is one-way — a row
  /// that has been sent for checking stays on the record, whatever is
  /// decided.
  bool get isDeletable => RevisionOrderStatus.isDeletable(status);

  /// Whether the merchant may still change the row's figures: before it
  /// is submitted, and again whenever an approver sends it back.
  bool get isEditable => RevisionOrderStatus.isEditable(status);

  /// Where the merchant's "Submit" takes this row, or '' when there is
  /// nothing for them to submit.
  String get submitTarget => RevisionOrderStatus.submitTarget(status);

  /// This row with everything the server derives filled in the same way it
  /// would be — the item name, and, on an FOB row, the new order value and
  /// the change against the current one. The figures belonging to the
  /// other measure are zeroed, so an SMV row can never carry a stale FOB
  /// one, or the reverse. Mirrors backend2's RevisionLogUpdateOrder.
  /// Recalculate.
  RevisionLogUpdateOrderLine recalculated() {
    final name = RevisionOrderChangeType.itemName(changeType);
    if (isFob) {
      return copyWith(
        itemName: name,
        currentSmv: 0,
        latestSmv: 0,
        value: totalQty * latestFob,
        deltaValue: (latestFob - currentFob) * totalQty,
      );
    }
    // An SMV change moves no money: price, value and delta stay empty.
    return copyWith(
      itemName: name,
      currentFob: 0,
      latestFob: 0,
      value: 0,
      deltaValue: 0,
    );
  }

  factory RevisionLogUpdateOrderLine.fromJson(Map<String, dynamic> json) {
    final version = orderBookIntFrom(json['version']);
    return RevisionLogUpdateOrderLine(
      id: orderBookIntFrom(json['id']),
      version: version == 0 ? 1 : version,
      costSheetId: orderBookIntFrom(json['costSheetId']),
      orderBookId: orderBookIntFrom(json['orderBookId']),
      usn: json['usn'] as String? ?? '',
      revNo: orderBookIntFrom(json['revNo']),
      changeType: json['changeType'] as String? ?? '',
      itemName: json['itemName'] as String? ?? '',
      image: json['image'] as String? ?? '',
      source: json['source'] as String? ?? '',
      reason: json['reason'] as String? ?? '',
      totalQty: orderBookDoubleFrom(json['totalQty']),
      currentFob: orderBookDoubleFrom(json['currentFob']),
      latestFob: orderBookDoubleFrom(json['latestFob']),
      currentSmv: orderBookDoubleFrom(json['currentSmv']),
      latestSmv: orderBookDoubleFrom(json['latestSmv']),
      value: orderBookDoubleFrom(json['value']),
      deltaValue: orderBookDoubleFrom(json['deltaValue']),
      status: json['status'] as String? ?? '',
      comment: json['comment'] as String? ?? '',
      submittedAt: orderBookParseDateTime(json['submittedAt'])?.toLocal(),
      submittedByName: json['submittedByName'] as String? ?? '',
      auditAt: orderBookParseDateTime(json['auditAt'])?.toLocal(),
      auditByName: json['auditByName'] as String? ?? '',
      ceoAt: orderBookParseDateTime(json['ceoAt'])?.toLocal(),
      ceoByName: json['ceoByName'] as String? ?? '',
      approvedAt: orderBookParseDateTime(json['approvedAt'])?.toLocal(),
      createdAt: orderBookParseDateTime(json['created_at'])?.toLocal(),
    );
  }

  /// What is sent on save. The usn, item name, value and Δ value are the
  /// server's (read-only there) and are left out; the id and version only
  /// go on a row that already exists.
  Map<String, dynamic> toJson() => {
    if (id != 0) 'id': id,
    if (id != 0) 'version': version,
    'costSheetId': costSheetId,
    if (orderBookId != 0) 'orderBookId': orderBookId,
    'changeType': changeType,
    if (revNo != 0) 'revNo': revNo,
    'image': image,
    'source': source,
    'reason': reason,
    'totalQty': totalQty,
    // Only the measure this row moves; the other pair is always 0.
    if (isFob) 'currentFob': currentFob,
    if (isFob) 'latestFob': latestFob,
    if (!isFob) 'currentSmv': currentSmv,
    if (!isFob) 'latestSmv': latestSmv,
    // The status is not sent here: it moves through the row's own status
    // route, so a row can never talk itself through its own approval.
  };

  RevisionLogUpdateOrderLine copyWith({
    int? id,
    int? version,
    int? costSheetId,
    int? orderBookId,
    String? usn,
    int? revNo,
    String? changeType,
    String? itemName,
    String? image,
    String? source,
    String? reason,
    double? totalQty,
    double? currentFob,
    double? latestFob,
    double? currentSmv,
    double? latestSmv,
    double? value,
    double? deltaValue,
    String? status,
    String? comment,
    DateTime? submittedAt,
    String? submittedByName,
    DateTime? auditAt,
    String? auditByName,
    DateTime? ceoAt,
    String? ceoByName,
    DateTime? approvedAt,
    DateTime? createdAt,
  }) => RevisionLogUpdateOrderLine(
    id: id ?? this.id,
    version: version ?? this.version,
    costSheetId: costSheetId ?? this.costSheetId,
    orderBookId: orderBookId ?? this.orderBookId,
    usn: usn ?? this.usn,
    revNo: revNo ?? this.revNo,
    changeType: changeType ?? this.changeType,
    itemName: itemName ?? this.itemName,
    image: image ?? this.image,
    source: source ?? this.source,
    reason: reason ?? this.reason,
    totalQty: totalQty ?? this.totalQty,
    currentFob: currentFob ?? this.currentFob,
    latestFob: latestFob ?? this.latestFob,
    currentSmv: currentSmv ?? this.currentSmv,
    latestSmv: latestSmv ?? this.latestSmv,
    value: value ?? this.value,
    deltaValue: deltaValue ?? this.deltaValue,
    status: status ?? this.status,
    comment: comment ?? this.comment,
    submittedAt: submittedAt ?? this.submittedAt,
    submittedByName: submittedByName ?? this.submittedByName,
    auditAt: auditAt ?? this.auditAt,
    auditByName: auditByName ?? this.auditByName,
    ceoAt: ceoAt ?? this.ceoAt,
    ceoByName: ceoByName ?? this.ceoByName,
    approvedAt: approvedAt ?? this.approvedAt,
    createdAt: createdAt ?? this.createdAt,
  );
}
