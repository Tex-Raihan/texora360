import '../order_book/order_book_json_helpers.dart';
import '../order_book/order_book_model.dart';
import '../po_order_book/po_order_book_summary_model.dart';
import '../status/statusmap.dart';
import 'cost_sheet_flow.dart';

/// Item.Category values (backend2/models/item.go) — one per Cost Details
/// section.
abstract final class CostSheetCategory {
  static const fabric = 'fabric';
  static const trim = 'trim'; // Stitching Trims
  static const packing = 'packing'; // Finishing & Packing Trims
  static const mis = 'mis'; // Value Addition
  static const other = 'other'; // Other Charge

  /// Revision Log — the "Add Revision Log" popup's two tabs. "Change
  /// Existing Item" saves as [revisionOld] (extra['changesUsn'] is the usn
  /// it changes), "Add New Item" as [revisionNew] (extra['revisionCategory']
  /// is the section the user picked). [revision] is the single category
  /// those two replaced; rows saved before the split still carry it.
  static const revision = 'revision';
  static const revisionOld = 'revision_old';
  static const revisionNew = 'revision_new';

  /// Every category a Revision Log row can carry.
  static const revisionAll = {revision, revisionOld, revisionNew};
}

/// What a Revision Log "Change Existing Item" row changes, as
/// [CostSheetLine.revisionType] holds it (backend2 models.RevisionType*).
abstract final class CostSheetRevisionType {
  static const price = 'price';
  static const consumption = 'consumption';
  static const wastage = 'wastage';
  static const content = 'content';
}

class OrderCostSheet {
  final OrderBook orderBook;

  /// The POs the sheet is costed on (approved, or booked with the order
  /// before costing) — what [orderQty] adds up.
  final List<PoOrderBookSummary> purchaseOrders;
  final CostSheetDetail? costSheet;

  /// Every PO on the order but superseded, cancelled and rejected ones: the
  /// total the Order Book and the Cost Sheet list show. More than
  /// [orderQty] while a PO is waiting for approval.
  final int totalPoQty;

  const OrderCostSheet({
    required this.orderBook,
    this.purchaseOrders = const [],
    this.costSheet,
    this.totalPoQty = 0,
  });

  factory OrderCostSheet.fromJson(Map<String, dynamic> json) => OrderCostSheet(
    orderBook: OrderBook.fromJson(json['orderBook'] as Map<String, dynamic>),
    purchaseOrders: ((json['purchaseOrders'] as List?) ?? const [])
        .map((e) => PoOrderBookSummary.fromJson(e as Map<String, dynamic>))
        .toList(),
    costSheet: json['costSheet'] == null
        ? null
        : CostSheetDetail.fromJson(json['costSheet'] as Map<String, dynamic>),
    totalPoQty: (json['totalPoQty'] as num?)?.toInt() ?? 0,
  );

  /// Used when one part of the page changes under the others — notably a
  /// Revision Log row moving the order's FOB, which PATCHes the order book
  /// and swaps [orderBook] for the row the server returns (with the new
  /// value appended to OrderBook.fobHistory).
  OrderCostSheet copyWith({
    OrderBook? orderBook,
    List<PoOrderBookSummary>? purchaseOrders,
    CostSheetDetail? costSheet,
  }) => OrderCostSheet(
    orderBook: orderBook ?? this.orderBook,
    purchaseOrders: purchaseOrders ?? this.purchaseOrders,
    costSheet: costSheet ?? this.costSheet,
    totalPoQty: totalPoQty,
  );

  int get orderQty => purchaseOrders.fold<int>(0, (total, po) {
    final seen = <String>{};
    var poTotal = 0;
    for (final entry in po.matrix) {
      // Once per colour row — two rows of one colour with different items
      // (PoOrderBookMatrixEntry.item) are two rows.
      if (seen.add(entry.rowKey)) poTotal += entry.orderQty;
    }
    return total + poTotal;
  });

  String _firstNonEmpty(String Function(PoOrderBookSummary po) pick) =>
      purchaseOrders
          .map(pick)
          .firstWhere((v) => v.isNotEmpty, orElse: () => '');

  String get pcd => _firstNonEmpty((po) => po.pcd);
  String get shipDate => _firstNonEmpty((po) => po.shipDate);
  String get salesContractNumber =>
      _firstNonEmpty((po) => po.salesContractNumber);
  String get salesContractUrl => _firstNonEmpty((po) => po.salesContract);
}

/// The cost sheet fields the Cost Details page reads (the full backend
/// shape is dto.CostSheetDetailDTO).
class CostSheetDetail {
  final int id;

  /// Optimistic-concurrency version as loaded. Send it back with a save so
  /// the server can tell a stale write from a current one.
  final int version;
  final String orderNo;
  final String status;
  final String season;
  final String payTeam;

  /// The buyer brand label the style ships under.
  final String label;

  /// Pieces per pack, 1–4; 0 until chosen.
  final int pack;
  final int qty;
  final int plannedLines;
  final DateTime? createdAt;
  final String createdByName;

  /// Who last saved the sheet — for a submitted sheet, the submitter
  /// (the backend refuses edits once it's no longer a draft).
  final String updatedByName;
  final String submitdate;
  final String approvedDate;
  final String qrCodeUrl;
  final Map<String, dynamic> financials;
  final List<OperationalBreakdownLine> itemSets;
  final List<CostSheetLine> items;
  final List<FileApprovalLine> fileApprovals;
  final String ceoSendbackCmnt;

  /// The CEO's comment when approving, if one was written.
  final String ceoApproveCmnt;

  const CostSheetDetail({
    required this.id,
    this.version = 1,
    this.orderNo = '',
    this.status = costSheetCreatedStatus,
    this.season = '',
    this.payTeam = '',
    this.label = '',
    this.pack = 0,
    this.qty = 0,
    this.plannedLines = 0,
    this.createdAt,
    this.createdByName = '',
    this.updatedByName = '',
    this.submitdate = '',
    this.approvedDate = '',
    this.qrCodeUrl = '',
    this.financials = const {},
    this.itemSets = const [],
    this.items = const [],
    this.fileApprovals = const [],
    this.ceoSendbackCmnt = '',
    this.ceoApproveCmnt = '',
  });

  /// Whether the sheet is still an untouched merchant draft, never yet
  /// submitted.
  bool get isDraft =>
      status == costSheetCreatedStatus || status == costSheetDraftStatus;

  /// The stage the sheet is sitting with for review, or null when it is
  /// with the merchant or approved.
  CostSheetApprovalStage? get reviewStage =>
      costSheetStageAwaitingReview(status);

  /// The stage that sent the sheet back, or null when it is not sent back.
  CostSheetApprovalStage? get sentBackStage =>
      costSheetStageSentBackFrom(status);

  /// Whether the sheet is with an approver — any stage, first submission or
  /// resubmit.
  bool get isSubmitted => reviewStage != null;

  /// Whether some stage sent the sheet back to the merchant.
  bool get isSentBack => sentBackStage != null;

  /// Whether the flow has run to the end.
  bool get isApproved =>
      status == costSheetCeoApprovedStatus || status == costSheetApprovedStatus;

  /// The status "Submit" should move this sheet to: straight back to
  /// whichever stage sent it back, or a first submission to the opening
  /// stage. This is what stops a sheet Audit or CEO returned from going
  /// round the whole chain again.
  String get submitStatus =>
      sentBackStage?.resend ?? costSheetApprovalStages.first.review.first;

  /// The status "Save as draft" should keep the sheet on: a sent-back sheet
  /// stays on its send-back status while it is corrected, so the stage it
  /// owes a resubmit to is never lost; anything else saves as a draft.
  String get draftStatus => isSentBack ? status : costSheetCreatedStatus;

  /// Whether rows can still be added, edited or deleted: while the sheet is
  /// a draft, and again whenever a stage sends it back. This is what gates
  /// every add/edit/delete affordance on the Cost Details page.
  bool get isEditable => isDraft || isSentBack;

  double financial(String key) => orderBookDoubleFrom(financials[key]);

  factory CostSheetDetail.fromJson(Map<String, dynamic> json) {
    final createdBy = json['createdByName'] as String? ?? '';
    return CostSheetDetail(
      id: orderBookIntFrom(json['id']),
      version: orderBookIntFrom(json['version']) == 0
          ? 1
          : orderBookIntFrom(json['version']),
      orderNo: json['orderNo'] as String? ?? '',
      status: json['status'] as String? ?? costSheetCreatedStatus,
      season: json['season'] as String? ?? '',
      payTeam: json['payTeam'] as String? ?? '',
      label: json['label'] as String? ?? '',
      pack: orderBookIntFrom(json['pack']),
      qty: orderBookIntFrom(json['qty']),
      plannedLines: orderBookIntFrom(json['plannedline']),
      createdAt: orderBookParseDateTime(json['created_at']),
      createdByName: createdBy.isNotEmpty
          ? createdBy
          : json['ouName'] as String? ?? '',
      updatedByName: json['updatedByName'] as String? ?? '',
      submitdate: json['submitdate'] as String? ?? '',
      approvedDate: json['approvedDate'] as String? ?? '',
      qrCodeUrl: json['qrCodeUrl'] as String? ?? '',
      financials: (json['financials'] as Map<String, dynamic>?) ?? const {},
      itemSets: ((json['itemSets'] as List?) ?? const [])
          .map(
            (e) => OperationalBreakdownLine.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      items: ((json['items'] as List?) ?? const [])
          .map((e) => CostSheetLine.fromJson(e as Map<String, dynamic>))
          .toList(),
      fileApprovals: ((json['fileApprovals'] as List?) ?? const [])
          .map((e) => FileApprovalLine.fromJson(e as Map<String, dynamic>))
          .toList(),
      ceoSendbackCmnt:
          (json['ceoSendbackCmnt'] ??
                  json['ceo_senback_cmnt'] ??
                  json['ceoSenbackCmnt'] ??
                  json['ceoSendBackComment'])
              ?.toString() ??
          '',
      ceoApproveCmnt: json['ceoApproveCmnt']?.toString() ?? '',
    );
  }
}

/// One supplier's approved price on a USN line (a line can be split).
class ApprovedAward {
  final int eventId;
  final String quotationNo;
  final String supplierName;
  final double qty;
  final double price;
  final double value;

  const ApprovedAward({
    required this.eventId,
    required this.quotationNo,
    required this.supplierName,
    required this.qty,
    required this.price,
    required this.value,
  });

  factory ApprovedAward.fromJson(Map<String, dynamic> json) => ApprovedAward(
    eventId: (json['eventId'] as num?)?.toInt() ?? 0,
    quotationNo: '${json['quotationNo'] ?? ''}',
    supplierName: '${json['supplierName'] ?? ''}',
    qty: orderBookDoubleFrom(json['qty']),
    price: orderBookDoubleFrom(json['approvedPrice']),
    value: orderBookDoubleFrom(json['value']),
  );
}

/// One File & Approvals row on the T&A page — mirrors backend2's
/// models.FileApproval. The server creates them with the cost sheet and
/// issues each usn (`FA<cost sheet id>-XXXXXXXX`).
class FileApprovalLine {
  final int id;
  final String usn;
  final String itemName;
  final int sortOrder;
  final String status;

  const FileApprovalLine({
    this.id = 0,
    this.usn = '',
    required this.itemName,
    this.sortOrder = 0,
    this.status = '',
  });

  factory FileApprovalLine.fromJson(Map<String, dynamic> json) =>
      FileApprovalLine(
        id: orderBookIntFrom(json['id']),
        usn: json['usn'] as String? ?? '',
        itemName: json['itemName'] as String? ?? '',
        sortOrder: orderBookIntFrom(json['sortOrder']),
        status: json['status'] as String? ?? '',
      );
}

class OperationalBreakdownLine {
  final int id; // 0 until saved

  /// The row's version as loaded; sent back on save (see CostSheetDetail).
  final int version;
  final String usn; // server-generated on first save: O<cost sheet id>-XXXXXXXX
  final String department;
  final String productType;
  final String itemName;
  final double smv;
  final double mcPerLine;
  final double helperPerLine;
  final double efficiencyPct;

  /// Saved Avg. Production/Line (item_sets.target), exactly as stored.
  final double target;

  /// Saved Required Days and EPM (item_sets.req_days / epm), as stored.
  final double reqDays;
  final double epm;
  final double totalCm;
  final double revenuePerMc;
  final bool revision;

  /// A Revision Log breakdown row's own standing
  /// ([CostSheetRevisionStatus]); blank on an ordinary row. Nothing a
  /// revision says counts towards the sheet's figures until it is
  /// approved.
  final String revisionStatus;
  final Map<String, dynamic> extra;

  /// When the row was first saved (item_sets.created_at); null until then.
  /// Shown as "Created Date" in the row's detail popup.
  final DateTime? createdAt;

  const OperationalBreakdownLine({
    this.id = 0,
    this.version = 1,
    this.usn = '',
    this.department = '',
    this.productType = '',
    required this.itemName,
    this.smv = 0,
    this.mcPerLine = 0,
    this.helperPerLine = 0,
    this.efficiencyPct = 0,
    this.target = 0,
    this.reqDays = 0,
    this.epm = 0,
    this.totalCm = 0,
    this.revenuePerMc = 0,
    this.revision = false,
    this.revisionStatus = '',
    this.extra = const {},
    this.createdAt,
  });

  String extraText(String key) => extra[key]?.toString() ?? '';

  factory OperationalBreakdownLine.fromJson(Map<String, dynamic> json) =>
      OperationalBreakdownLine(
        id: orderBookIntFrom(json['id']),
        version: orderBookIntFrom(json['version']) == 0
            ? 1
            : orderBookIntFrom(json['version']),
        usn: json['usn'] as String? ?? '',
        department: json['department'] as String? ?? '',
        productType: json['productType'] as String? ?? '',
        itemName: json['itemName'] as String? ?? '',
        smv: orderBookDoubleFrom(json['setSMV']),
        mcPerLine: orderBookDoubleFrom(json['setMC']),
        helperPerLine: orderBookDoubleFrom(json['helperPerLine']),
        efficiencyPct: orderBookDoubleFrom(json['targetPercent']),
        target: orderBookDoubleFrom(json['target']),
        reqDays: orderBookDoubleFrom(json['reqDays']),
        epm: orderBookDoubleFrom(json['epm']),
        totalCm: orderBookDoubleFrom(json['totalCm']),
        revenuePerMc: orderBookDoubleFrom(json['revenuePerMc']),
        revision: json['revision'] == true,
        revisionStatus: json['revisionStatus'] as String? ?? '',
        extra: json['extra'] is Map<String, dynamic>
            ? json['extra'] as Map<String, dynamic>
            : const {},
        createdAt: DateTime.tryParse('${json['created_at'] ?? ''}')?.toLocal(),
      );
}

class CostSheetLine {
  final int id; // 0 until saved

  /// The row's version as loaded; sent back on save (see CostSheetDetail).
  final int version;
  final String usn; // server-generated on first save
  final String category;
  final String itemName;
  final String itemType;
  final String description;
  final String source;
  final String gsm;
  final String um;

  /// Consumption per garment (yy).
  final double consumption;
  final double wastagePct;
  final double price;
  final String status;
  final String sourcingStatus;

  /// Title of the oldest query CAD raised on the line that is still
  /// unanswered; empty when none. The row then reads as queried.
  final String openCadQuery;
  final double yarnCount;
  final double loopLength;
  final double gauge;
  final double shrinkageLength;
  final double shrinkageWidth;
  final String finishType;
  final String developSupplier;

  /// Execution figures the item popup shows beside the costed ones —
  /// recorded by the PI / LC / receipt / stock flows (backend2 models.Item),
  /// 0 until then. The PI price / qty / value and the approved price are the
  /// item's existing totalPi* and approvedPrice columns.
  final double approvedConsumption;
  final double actualConsumption;
  final double budgetPrice;
  final double budgetValue;
  final double supplementaryQty;
  final double receivedQty;
  final double utilisedQty;
  final double lcAcceptanceQty;
  final double stockQty;
  final double lcValue;
  final double acceptanceValue;
  final double approvedPrice;
  final double piPrice;
  final double piQty;
  final double piValue;
  final DateTime? createdAt;
  final DateTime? consumptionAt;
  final DateTime? priceApprovedAt;
  final DateTime? bookingReleasedAt;

  /// The hosted WebP URL of this line's Art Work image — uploaded through
  /// POST /upload/item-image (backend2/fileuploader/item_image.go) from the
  /// Add/Edit Fabric popup's "Upload Art Work" column, and stored on
  /// Item.itemImage. Empty when the line has no artwork.
  final String itemImage;

  final Map<String, dynamic> extra;
  final bool revision;
  final bool materialsList;

  /// Revision Log columns (backend2 models.Item): what a "Change
  /// Existing Item" row changes — one of [CostSheetRevisionType] — the
  /// number typed into "New Value", and the price and requirement the
  /// changed line had when the revision was raised. [revisionStatus] is
  /// the revision's own standing (pending / approved / rejected), set by
  /// the server; every field is blank or zero on a non-revision line.
  final String revisionType;
  final double revisionNewValue;
  final double revisionPrevPrice;
  final double revisionPrevQty;
  final String revisionStatus;

  const CostSheetLine({
    this.id = 0,
    this.version = 1,
    this.usn = '',
    required this.category,
    required this.itemName,
    this.itemType = '',
    this.description = '',
    this.source = '',
    this.gsm = '',
    this.um = '',
    this.consumption = 0,
    this.wastagePct = 0,
    this.price = 0,
    this.status = '',
    this.sourcingStatus = '',
    this.openCadQuery = '',
    this.yarnCount = 0,
    this.loopLength = 0,
    this.gauge = 0,
    this.shrinkageLength = 0,
    this.shrinkageWidth = 0,
    this.finishType = '',
    this.developSupplier = '',
    this.approvedConsumption = 0,
    this.actualConsumption = 0,
    this.budgetPrice = 0,
    this.budgetValue = 0,
    this.supplementaryQty = 0,
    this.receivedQty = 0,
    this.utilisedQty = 0,
    this.lcAcceptanceQty = 0,
    this.stockQty = 0,
    this.lcValue = 0,
    this.acceptanceValue = 0,
    this.approvedPrice = 0,
    this.piPrice = 0,
    this.piQty = 0,
    this.piValue = 0,
    this.createdAt,
    this.consumptionAt,
    this.priceApprovedAt,
    this.bookingReleasedAt,
    this.itemImage = '',
    this.extra = const {},
    this.revision = false,
    this.materialsList = false,
    this.revisionType = '',
    this.revisionNewValue = 0,
    this.revisionPrevPrice = 0,
    this.revisionPrevQty = 0,
    this.revisionStatus = '',
  });

  /// This line as it would read at revision [status] — what an approver's
  /// preview costs a pending revision as, before it is decided.
  CostSheetLine withRevisionStatus(String status) => CostSheetLine(
    id: id,
    version: version,
    usn: usn,
    category: category,
    itemName: itemName,
    itemType: itemType,
    description: description,
    source: source,
    gsm: gsm,
    um: um,
    consumption: consumption,
    wastagePct: wastagePct,
    price: price,
    status: status,
    sourcingStatus: sourcingStatus,
    openCadQuery: openCadQuery,
    yarnCount: yarnCount,
    loopLength: loopLength,
    gauge: gauge,
    shrinkageLength: shrinkageLength,
    shrinkageWidth: shrinkageWidth,
    finishType: finishType,
    developSupplier: developSupplier,
    approvedConsumption: approvedConsumption,
    actualConsumption: actualConsumption,
    budgetPrice: budgetPrice,
    budgetValue: budgetValue,
    supplementaryQty: supplementaryQty,
    receivedQty: receivedQty,
    utilisedQty: utilisedQty,
    lcAcceptanceQty: lcAcceptanceQty,
    stockQty: stockQty,
    lcValue: lcValue,
    acceptanceValue: acceptanceValue,
    approvedPrice: approvedPrice,
    piPrice: piPrice,
    piQty: piQty,
    piValue: piValue,
    createdAt: createdAt,
    consumptionAt: consumptionAt,
    priceApprovedAt: priceApprovedAt,
    bookingReleasedAt: bookingReleasedAt,
    itemImage: itemImage,
    extra: extra,
    revision: revision,
    materialsList: materialsList,
    revisionType: revisionType,
    revisionNewValue: revisionNewValue,
    revisionPrevPrice: revisionPrevPrice,
    revisionPrevQty: revisionPrevQty,
    revisionStatus: status,
  );

  /// Whether this line belongs in the Revision Log table.
  bool get inRevisionLog =>
      revision || CostSheetCategory.revisionAll.contains(category);

  /// Whether this is an "Add New Item" revision — a line the log adds,
  /// rather than a change to one that already exists.
  bool get isNewItemRevision =>
      category != CostSheetCategory.revisionOld &&
      (revision || category == CostSheetCategory.revisionNew);

  /// The section an "Add New Item" revision was raised for, as a
  /// [CostSheetCategory]; empty on every other line. The picked section
  /// lives in extra under `revisionCategory`, since the line's own
  /// category is [CostSheetCategory.revisionNew]; rows saved before that
  /// split carry it as their category instead, which is the fallback.
  String get revisionSectionCategory {
    if (!isNewItemRevision) return '';
    final picked = extraText('revisionCategory');
    if (picked.isNotEmpty) return picked;
    return CostSheetCategory.revisionAll.contains(category) ? '' : category;
  }

  /// Whether this is an accepted "Add New Item" revision: Audit has
  /// settled it, so the item is now a real line of
  /// [revisionSectionCategory]'s section — listed there (marked as having
  /// come in after costing) and counted in that section's value rather
  /// than on top of the five sections. It stays in the Revision Log too,
  /// as the record of when and why it was added.
  bool get isApprovedNewItem =>
      isNewItemRevision &&
      revisionStatus == CostSheetRevisionStatus.approved &&
      revisionSectionCategory.isNotEmpty;

  /// Whether this is a CEO-approved change to a line that was already in
  /// the cost sheet. The changed line keeps the original line's USN in
  /// `changesUsn`, which lets the item table place this revision directly
  /// below that original line while retaining it in the Revision Log.
  bool get isApprovedExistingItem =>
      category == CostSheetCategory.revisionOld &&
      revisionStatus == CostSheetRevisionStatus.approved &&
      extraText('changesUsn').trim().isNotEmpty;

  /// Any approved item revision that is also displayed in an item section.
  bool get isApprovedItemRevision =>
      isApprovedNewItem || isApprovedExistingItem;

  /// Whether this line's figures count towards the sheet's — and the
  /// order's FOB. A revision changes nothing until Audit accepts it: it
  /// sits in the Revision Log at [CostSheetRevisionStatus.raised], shown
  /// but costed nowhere, and only an approved one moves a figure. Every
  /// line outside the Revision Log counts, as it always did.
  ///
  /// A saved revision with no status at all is one stored before the
  /// Revision Log had statuses: it was costed in when it was saved (the
  /// order's FOB already carries it), so it goes on counting. An unsaved
  /// row has no status either, and counts for nothing until the server
  /// gives it one.
  bool get countsInCosting =>
      !inRevisionLog ||
      revisionStatus == CostSheetRevisionStatus.approved ||
      (revisionStatus.isEmpty && id != 0);

  double? get fixedQuantity =>
      inRevisionLog ? orderBookDoubleFrom(extra['quantity']) : null;

  String extraText(String key) => extra[key]?.toString() ?? '';

  /// The status shown in the cost-sheet item table and popup. A live status
  /// owned by another item process wins; otherwise the independent sourcing
  /// status follows the bid and quotation loop.
  String get currentStatus {
    if (openCadQuery.trim().isNotEmpty) return unsQueryStatus;
    final own = status.trim();
    if (own.isNotEmpty && own.toLowerCase() != 'pending') return own;
    return sourcingStatus.trim().isNotEmpty ? sourcingStatus.trim() : own;
  }

  factory CostSheetLine.fromJson(Map<String, dynamic> json) => CostSheetLine(
    id: orderBookIntFrom(json['id']),
    version: orderBookIntFrom(json['version']) == 0
        ? 1
        : orderBookIntFrom(json['version']),
    usn: json['usn'] as String? ?? '',
    category: json['category'] as String? ?? '',
    itemName: json['itemName'] as String? ?? '',
    itemType: json['itemType'] as String? ?? '',
    description: json['description'] as String? ?? '',
    source: json['source'] as String? ?? '',
    gsm: json['gsm'] as String? ?? '',
    um: json['um'] as String? ?? '',
    consumption: orderBookDoubleFrom(json['yy']),
    wastagePct: orderBookDoubleFrom(json['wastage']),
    price: orderBookDoubleFrom(json['price']),
    status: json['status'] as String? ?? '',
    sourcingStatus: json['sourcingStatus'] as String? ?? '',
    openCadQuery: json['openCadQuery'] as String? ?? '',
    yarnCount: orderBookDoubleFrom(json['yarnCount']),
    loopLength: orderBookDoubleFrom(json['loopLength']),
    gauge: orderBookDoubleFrom(json['gauge']),
    shrinkageLength: orderBookDoubleFrom(json['shrinkageLength']),
    shrinkageWidth: orderBookDoubleFrom(json['shrinkageWidth']),
    finishType: json['finishType'] as String? ?? '',
    developSupplier: json['developSupplier'] as String? ?? '',
    approvedConsumption: orderBookDoubleFrom(json['approvedConsumption']),
    actualConsumption: orderBookDoubleFrom(json['actualConsumption']),
    budgetPrice: orderBookDoubleFrom(json['budgetPrice']),
    budgetValue: orderBookDoubleFrom(json['budgetValue']),
    supplementaryQty: orderBookDoubleFrom(json['supplementaryQty']),
    receivedQty: orderBookDoubleFrom(json['receivedQty']),
    utilisedQty: orderBookDoubleFrom(json['utilisedQty']),
    lcAcceptanceQty: orderBookDoubleFrom(json['lcAcceptanceQty']),
    stockQty: orderBookDoubleFrom(json['stockQty']),
    lcValue: orderBookDoubleFrom(json['lcValue']),
    acceptanceValue: orderBookDoubleFrom(json['acceptanceValue']),
    approvedPrice: orderBookDoubleFrom(json['approvedPrice']),
    piPrice: orderBookDoubleFrom(json['totalPiPrice']),
    piQty: orderBookDoubleFrom(json['totalPiQty']),
    piValue: orderBookDoubleFrom(json['totalPiValue']),
    createdAt: orderBookParseDateTime(json['createdAt'] ?? json['created_at']),
    consumptionAt: orderBookParseDateTime(
      json['consumptionAt'] ??
          json['consumptionDate'] ??
          json['consumption_at'] ??
          json['consumption_date'],
    ),
    // The Awarded Bid timeline's CEO quotation approval time. This is not a
    // cost-sheet or revision approval date.
    priceApprovedAt: orderBookParseDateTime(
      json['bidPricingCeoApprovedAt'] ??
          json['bidPriceApprovedAt'] ??
          json['priceApprovedAt'] ??
          json['bid_pricing_ceo_approved_at'] ??
          json['bid_price_approved_at'] ??
          json['price_approved_at'],
    ),
    bookingReleasedAt: orderBookParseDateTime(
      json['bookingReleasedAt'] ??
          json['bookingReleasedDate'] ??
          json['booking_released_at'] ??
          json['booking_released_date'],
    ),
    itemImage: json['itemImage'] as String? ?? '',
    extra: json['extra'] is Map<String, dynamic>
        ? json['extra'] as Map<String, dynamic>
        : const {},
    revision: json['revision'] == true,
    materialsList: json['materialsList'] == true,
    revisionType: json['revisionType'] as String? ?? '',
    revisionNewValue: orderBookDoubleFrom(json['revisionNewValue']),
    revisionPrevPrice: orderBookDoubleFrom(json['revisionPrevPrice']),
    revisionPrevQty: orderBookDoubleFrom(json['revisionPrevQty']),
    revisionStatus: json['revisionStatus'] as String? ?? '',
  );
}

/// One active revision returned with a cost-sheet list row. [status] carries
/// one of the 30 typed [RevisionLogStatus] values and [usn] identifies a
/// material revision. Order-level FOB/SMV revisions legitimately have no USN.
class CostSheetListRevisionStatus {
  final String status;
  final String usn;

  /// The revision row's own status code, exactly as the Cost Details
  /// page's Revision Log shows it (e.g. 501_cs_revision_audit). When set
  /// it is what the list's Status column shows; [status] still drives the
  /// pill's colour and which approver's list the sheet is on.
  final String code;

  const CostSheetListRevisionStatus({
    required this.status,
    this.usn = '',
    this.code = '',
  });

  factory CostSheetListRevisionStatus.fromJson(Map<String, dynamic> json) =>
      CostSheetListRevisionStatus(
        status: json['status'] as String? ?? '',
        usn: json['usn'] as String? ?? '',
      );

  String get label =>
      code.isNotEmpty ? code : RevisionLogStatus.listLabel(status, usn: usn);
}

/// One row of GET /cost-sheets/list (backend2/dto/cost_sheet_list.go).
class CostSheetListItem {
  final int id;
  final String orderNo;
  final int? orderBookId;

  /// The buyer master row (null on sheets from before buyer ids whose
  /// free-text [buyer] matched no buyer).
  final int? buyerId;
  final String buyer;
  final String brand;
  final String department;
  final String factory;
  final double smv;
  final double epm;

  final String style;
  final String styleImage;
  final int qty;
  final double cm;
  final double fob;
  final String fobCurrency;
  final String cmCurrency;
  final double mcEarningPerDay;
  final DateTime? createdAt;
  final String shipment;
  final String submitdate;

  /// When the sheet arrived at the CEO (RFC3339, '' when not waiting with
  /// the CEO): the CEO list's Due Since counts the days from it.
  final String ceoSubmittedAt;

  /// When the longest-waiting Revision Log row reached the CEO (RFC3339, ''
  /// when none): Due Since for an approved sheet listed only for a revision.
  final String revisionCeoSince;
  final String approvedDate;
  final String status;

  /// Typed active revision statuses for the list's Status column. Older API
  /// responses omit this field; the Audit/CEO count fallback remains below.
  final List<CostSheetListRevisionStatus> revisionStatuses;

  /// Which of the details page's four Phase-wise Costing phases (1–4) have
  /// data — the backend decides (models.CostSheet.PhasesWithData).
  final List<int> phases;

  /// How many of this sheet's Revision Log rows are waiting on Audit
  /// ([CostSheetRevisionStatus.submitted]). A sheet is approved by the
  /// time it can carry revisions, so its status alone would keep it off
  /// every approval list — this is what puts it on Audit's.
  final int revisionsWithAudit;

  /// How many of this sheet's "Update Order Information" rows have
  /// reached the CEO's check ([RevisionOrderStatus.withCeo]). Those are
  /// checked twice, so an approved sheet can be back on the CEO's list as
  /// well as Audit's.
  final int revisionsWithCeo;

  const CostSheetListItem({
    required this.id,
    this.orderNo = '',
    this.orderBookId,
    this.buyerId,
    this.buyer = '',
    this.brand = '',
    this.department = '',
    this.factory = '',
    this.smv = 0,
    this.epm = 0,
    this.style = '',
    this.styleImage = '',
    this.qty = 0,
    this.cm = 0,
    this.fob = 0,
    this.fobCurrency = 'USD',
    this.cmCurrency = 'USD',
    this.mcEarningPerDay = 0,
    this.createdAt,
    this.shipment = '',
    this.submitdate = '',
    this.ceoSubmittedAt = '',
    this.revisionCeoSince = '',
    this.approvedDate = '',
    this.status = '',
    this.revisionStatuses = const [],
    this.phases = const [],
    this.revisionsWithAudit = 0,
    this.revisionsWithCeo = 0,
  });

  static String _listCurrency(dynamic v) =>
      (v is String && v.isNotEmpty) ? v : 'USD';

  factory CostSheetListItem.fromJson(Map<String, dynamic> json) =>
      CostSheetListItem(
        id: orderBookIntFrom(json['id']),
        orderNo: json['orderNo'] as String? ?? '',
        orderBookId: (json['orderBookId'] as num?)?.toInt(),
        buyerId: (json['buyerId'] as num?)?.toInt(),
        buyer: json['buyer'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        department: json['department'] as String? ?? '',
        factory: json['factory'] as String? ?? '',
        smv: (json['smv'] as num?)?.toDouble() ?? 0,
        epm: (json['epm'] as num?)?.toDouble() ?? 0,
        style: json['style'] as String? ?? '',
        styleImage: json['styleImage'] as String? ?? '',
        qty: orderBookIntFrom(json['qty']),
        cm: orderBookDoubleFrom(json['cm']),
        fob: orderBookDoubleFrom(json['fob']),
        fobCurrency: _listCurrency(json['fobCurrency']),
        cmCurrency: _listCurrency(json['cmCurrency']),
        mcEarningPerDay: orderBookDoubleFrom(json['mcEarningPerDay']),
        createdAt: orderBookParseDateTime(json['createdAt']),
        shipment: json['shipment'] as String? ?? '',
        submitdate: json['submitdate'] as String? ?? '',
        ceoSubmittedAt: json['ceoSubmittedAt'] as String? ?? '',
        revisionCeoSince: json['revisionCeoSince'] as String? ?? '',
        approvedDate: json['approvedDate'] as String? ?? '',
        status: json['status'] as String? ?? '',
        revisionStatuses: [
          for (final revision in json['revisionStatuses'] as List? ?? const [])
            if (revision is Map<String, dynamic>)
              CostSheetListRevisionStatus.fromJson(revision),
        ],
        phases: [
          for (final phase in json['phases'] as List? ?? const [])
            (phase as num).toInt(),
        ],
        revisionsWithAudit: orderBookIntFrom(json['revisionsWithAudit']),
        revisionsWithCeo: orderBookIntFrom(json['revisionsWithCeo']),
      );
}

class OrderCostSheetRows {
  final CostSheetDetail costSheet;
  final List<OperationalBreakdownLine> itemSets;
  final List<CostSheetLine> items;

  const OrderCostSheetRows({
    required this.costSheet,
    this.itemSets = const [],
    this.items = const [],
  });

  factory OrderCostSheetRows.fromJson(Map<String, dynamic> json) =>
      OrderCostSheetRows(
        costSheet: CostSheetDetail.fromJson(
          json['costSheet'] as Map<String, dynamic>,
        ),
        itemSets: ((json['itemSets'] as List?) ?? const [])
            .map(
              (e) =>
                  OperationalBreakdownLine.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
        items: ((json['items'] as List?) ?? const [])
            .map((e) => CostSheetLine.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// One row of GET /cost-sheets/order-numbers (backend2/dto/
/// cost_sheet_order_number.go): an order-book row's OAN, which is also its
/// cost sheet number.
///
/// The number belongs to the order — `G<yy>-<order book id>` — so the
/// Order Book can show it from the moment an order is booked, and the cost
/// sheet row is stamped with that same number whenever it's first saved.
/// [costSheetId] is 0 until then.
class CostSheetOrderNumber {
  final int orderBookId;
  final int costSheetId;
  final String orderNo;

  /// The sheet's status ('' until saved). A PO of the order can be
  /// submitted for approval only once this is approved.
  final String costSheetStatus;

  const CostSheetOrderNumber({
    required this.orderBookId,
    this.costSheetId = 0,
    this.orderNo = '',
    this.costSheetStatus = '',
  });

  factory CostSheetOrderNumber.fromJson(Map<String, dynamic> json) =>
      CostSheetOrderNumber(
        orderBookId: orderBookIntFrom(json['orderBookId']),
        costSheetId: orderBookIntFrom(json['costSheetId']),
        orderNo: json['orderNo'] as String? ?? '',
        costSheetStatus: json['costSheetStatus'] as String? ?? '',
      );
}
