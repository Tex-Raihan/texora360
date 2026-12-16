/// Backend response for GET /trims-and-others/:id or /order-book/:id.
class TrimsAndOthersDetails {
  final int costSheetId;
  final int orderBookId;
  final String csNumber;
  final String buyer;
  final String style;
  final String factory;
  final String merchant;
  final String shipmentDate;
  final String status;
  final bool canEdit;
  final Map<String, int> counts;
  final TrimsAndOthersSummary summary;
  final List<TrimsAndOthersDetailLine> items;

  const TrimsAndOthersDetails({
    required this.costSheetId,
    required this.orderBookId,
    required this.csNumber,
    required this.buyer,
    required this.style,
    required this.factory,
    required this.merchant,
    required this.shipmentDate,
    required this.status,
    required this.canEdit,
    required this.counts,
    required this.summary,
    required this.items,
  });

  factory TrimsAndOthersDetails.fromJson(Map<String, dynamic> json) {
    final rawCounts = json['counts'];
    final counts = <String, int>{};
    if (rawCounts is Map) {
      for (final entry in rawCounts.entries) {
        counts[entry.key.toString()] = _detailInt(entry.value);
      }
    }
    final rawItems = json['items'];
    return TrimsAndOthersDetails(
      costSheetId: _detailInt(json['costSheetId']),
      orderBookId: _detailInt(json['orderBookId']),
      csNumber: _detailString(json['csNumber']),
      buyer: _detailString(json['buyer']),
      style: _detailString(json['style']),
      factory: _detailString(json['factory']),
      merchant: _detailString(json['merchant']),
      shipmentDate: _detailString(json['shipmentDate']),
      status: _detailString(json['status']),
      canEdit: json['canEdit'] == true,
      counts: Map.unmodifiable(counts),
      summary: TrimsAndOthersSummary.fromJson(
        json['summary'] is Map<String, dynamic>
            ? json['summary'] as Map<String, dynamic>
            : const {},
      ),
      items: rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(TrimsAndOthersDetailLine.fromJson)
                .toList()
          : const [],
    );
  }
}

/// Overall review progress for the sheet.
class TrimsAndOthersSummary {
  final int total;
  final int submitted;
  final int pending;
  final int approved;
  final int notApproved;
  final int openQueries;
  final int unreadResponses;
  final bool allSubmitted;

  const TrimsAndOthersSummary({
    required this.total,
    required this.submitted,
    required this.pending,
    required this.approved,
    required this.notApproved,
    required this.openQueries,
    required this.unreadResponses,
    required this.allSubmitted,
  });

  factory TrimsAndOthersSummary.fromJson(Map<String, dynamic> json) =>
      TrimsAndOthersSummary(
        total: _detailInt(json['total']),
        submitted: _detailInt(json['submitted']),
        pending: _detailInt(json['pending']),
        approved: _detailInt(json['approved']),
        notApproved: _detailInt(json['notApproved']),
        openQueries: _detailInt(json['openQueries']),
        unreadResponses: _detailInt(json['unreadResponses']),
        allSubmitted: json['allSubmitted'] == true,
      );
}

/// One trim, value-addition, or other-charge line on the details page.
class TrimsAndOthersDetailLine {
  final int id;
  final String usn;
  final String category;
  final String categoryLabel;
  final String itemName;
  final String itemType;
  final String description;
  final String uom;
  final double budgetedConsumption;
  final double approvedConsumption;
  final double requiredQty;
  final double costedWaste;
  final double cctWaste;
  final double vsCosted;
  final bool approved;
  final bool submitted;
  final String? submittedAt;
  final String submittedByName;
  final int queryCount;
  final int openQueryCount;
  final bool hasResponse;
  final bool hasUnreadResponse;
  final String responsePreview;
  final TrimsAndOthersItemSpec spec;

  /// The query dialog's Title dropdown: the fields of this line's own Add
  /// popup (a stitching trim's Construction, Height, UOM…).
  final List<String> queryTitles;

  const TrimsAndOthersDetailLine({
    this.queryTitles = const [],
    required this.id,
    required this.usn,
    required this.category,
    required this.categoryLabel,
    required this.itemName,
    required this.itemType,
    required this.description,
    required this.uom,
    required this.budgetedConsumption,
    required this.approvedConsumption,
    required this.requiredQty,
    required this.costedWaste,
    required this.cctWaste,
    required this.vsCosted,
    required this.approved,
    required this.submitted,
    required this.submittedAt,
    required this.submittedByName,
    required this.queryCount,
    required this.openQueryCount,
    required this.hasResponse,
    required this.hasUnreadResponse,
    required this.responsePreview,
    required this.spec,
  });

  factory TrimsAndOthersDetailLine.fromJson(Map<String, dynamic> json) =>
      TrimsAndOthersDetailLine(
        id: _detailInt(json['id']),
        usn: _detailString(json['usn']),
        category: _detailString(json['category']),
        categoryLabel: _detailString(json['categoryLabel']),
        itemName: _detailString(json['itemName']),
        itemType: _detailString(json['itemType']),
        description: _detailString(json['description']),
        uom: _detailString(json['uom']),
        budgetedConsumption: _detailDouble(json['budgetedConsumption']),
        approvedConsumption: _detailDouble(json['approvedConsumption']),
        requiredQty: _detailDouble(json['requiredQty']),
        costedWaste: _detailDouble(json['costedWaste']),
        cctWaste: _detailDouble(json['cctWaste']),
        vsCosted: _detailDouble(json['vsCosted']),
        approved: json['approved'] == true,
        submitted: json['submitted'] == true,
        submittedAt: json['submittedAt']?.toString(),
        submittedByName: _detailString(json['submittedByName']),
        queryCount: _detailInt(json['queryCount']),
        openQueryCount: _detailInt(json['openQueryCount']),
        hasResponse: json['hasResponse'] == true,
        hasUnreadResponse: json['hasUnreadResponse'] == true,
        responsePreview: _detailString(json['responsePreview']),
        queryTitles: json['queryTitles'] is List
            ? (json['queryTitles'] as List)
                  .map((e) => e.toString().trim())
                  .where((e) => e.isNotEmpty)
                  .toList()
            : const [],
        spec: TrimsAndOthersItemSpec.fromJson(
          json['spec'] is Map<String, dynamic>
              ? json['spec'] as Map<String, dynamic>
              : const {},
        ),
      );
}

/// One conversation entry returned by GET /trims-and-others/items/:id/queries.
class TrimsReviewQuery {
  final int id;
  final String title;
  final String description;
  final String askedAt;
  final String answer;
  final String? answeredAt;
  final String attachmentName;
  final int attachmentSize;
  final bool hasUnread;
  final bool confirmed;
  final int askedById;
  final String askedByName;
  final int answeredById;
  final String answeredByName;
  final String attachmentUrl;

  const TrimsReviewQuery({
    required this.id,
    required this.title,
    required this.description,
    required this.askedAt,
    required this.answer,
    required this.answeredAt,
    required this.attachmentName,
    required this.attachmentSize,
    required this.hasUnread,
    required this.confirmed,
    this.askedById = 0,
    this.askedByName = '',
    this.answeredById = 0,
    this.answeredByName = '',
    this.attachmentUrl = '',
  });

  factory TrimsReviewQuery.fromJson(Map<String, dynamic> json) =>
      TrimsReviewQuery(
        id: _detailInt(json['id']),
        title: _detailString(json['title']),
        description: _detailString(json['description']),
        askedAt: _detailString(json['askedAt']),
        answer: _detailString(json['answer']),
        answeredAt: json['answeredAt']?.toString(),
        attachmentName: _detailString(json['attachmentName']),
        attachmentSize: _detailInt(json['attachmentSize']),
        hasUnread: json['hasUnread'] == true,
        confirmed: json['confirmed'] == true,
        askedById: _detailInt(json['askedById']),
        askedByName: _detailString(json['askedByName']),
        answeredById: _detailInt(json['answeredById']),
        answeredByName: _detailString(json['answeredByName']),
        attachmentUrl: _detailString(json['attachmentUrl']),
      );
}

/// A backend timestamp as the query dialog shows it: "11/01/2026 , 12:22 PM"
/// in local time. Text that isn't a timestamp is returned unchanged.
String formatTrimsQueryTime(String? raw) {
  final value = raw?.trim() ?? '';
  final t = DateTime.tryParse(value)?.toLocal();
  if (t == null) return value;
  String two(int v) => v.toString().padLeft(2, '0');
  final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '${two(t.month)}/${two(t.day)}/${t.year} , '
      '$hour:${two(t.minute)} ${t.hour >= 12 ? 'PM' : 'AM'}';
}

/// One row of the query dialog's item information card.
class TrimsInfoField {
  final String label;
  final String value;

  const TrimsInfoField(this.label, this.value);
}

/// Costing information included in the query dialog's item card.
class TrimsAndOthersItemSpec {
  final String gsm;
  final String um;
  final double totalReq;
  final String finishType;
  final double shrinkageLength;
  final double shrinkageWidth;
  final double yarnCount;
  final String deliveryDate;
  final Object? extra;

  const TrimsAndOthersItemSpec({
    required this.gsm,
    required this.um,
    required this.totalReq,
    required this.finishType,
    required this.shrinkageLength,
    required this.shrinkageWidth,
    required this.yarnCount,
    required this.deliveryDate,
    required this.extra,
  });

  factory TrimsAndOthersItemSpec.fromJson(Map<String, dynamic> json) =>
      TrimsAndOthersItemSpec(
        gsm: _detailString(json['gsm']),
        um: _detailString(json['um']),
        totalReq: _detailDouble(json['totalReq']),
        finishType: _detailString(json['finishType']),
        shrinkageLength: _detailDouble(json['shrinkageLength']),
        shrinkageWidth: _detailDouble(json['shrinkageWidth']),
        yarnCount: _detailDouble(json['yarnCount']),
        deliveryDate: _detailString(json['deliveryDate']),
        extra: json['extra'],
      );
}

/// The four "Trims And Others" sections on the details page.
///
/// This is the page's real category model, not mock data: the filter tabs,
/// the API-to-row mapping and the query dialog all use it.
enum TrimsCategory {
  stitchingTrim('Stitching Trim', 'Stitching Trims'),
  packingTrims('Packing Trims', 'Packing Trims'),
  valueAddition('Value Addition', 'Value Addition'),
  otherCharge('Other Charge', 'Other Charge');

  final String label;
  final String tabLabel;

  const TrimsCategory(this.label, this.tabLabel);
}

/// One query / response thread shown in the trims query dialog.
class TrimsQueryItem {
  final int? backendId;
  final String title;
  final String askedAt;
  final String description;
  final bool hasUnread;
  final bool isConfirmed;
  final String? answerTitle;
  final String? answerDescription;
  final String? answeredAt;
  final String? attachmentName;
  final String? attachmentSize;

  /// Who raised the query (0 when unknown, as in the mock data): decides
  /// who may answer it and who may confirm the answer.
  final int askedById;
  final String askedByName;
  final String answeredByName;
  final String? attachmentUrl;

  const TrimsQueryItem({
    this.backendId,
    required this.title,
    required this.askedAt,
    required this.description,
    this.hasUnread = false,
    this.isConfirmed = false,
    this.answerTitle,
    this.answerDescription,
    this.answeredAt,
    this.attachmentName,
    this.attachmentSize,
    this.askedById = 0,
    this.askedByName = '',
    this.answeredByName = '',
    this.attachmentUrl,
  });

  bool get isAnswered => answerDescription != null || attachmentName != null;

  /// A query as GET /trims-and-others/items/:id/queries returns it, with its
  /// times in local "MM/DD/YYYY , h:mm AM" form.
  factory TrimsQueryItem.fromApi(TrimsReviewQuery query) {
    final answered = query.answeredAt != null;
    return TrimsQueryItem(
      backendId: query.id,
      title: query.title,
      askedAt: formatTrimsQueryTime(query.askedAt),
      description: query.description,
      hasUnread: query.hasUnread,
      isConfirmed: query.confirmed,
      answerTitle: answered ? query.title : null,
      answerDescription: answered
          ? (query.answer.isEmpty ? '-' : query.answer)
          : null,
      answeredAt: answered ? formatTrimsQueryTime(query.answeredAt) : null,
      attachmentName: query.attachmentName.isEmpty
          ? null
          : query.attachmentName,
      attachmentSize: query.attachmentSize <= 0
          ? null
          : '${(query.attachmentSize / (1024 * 1024)).toStringAsFixed(1)} MB',
      askedById: query.askedById,
      askedByName: query.askedByName,
      answeredByName: query.answeredByName,
      attachmentUrl: query.attachmentUrl.isEmpty ? null : query.attachmentUrl,
    );
  }
}

/// One row of the Trims And Others details table.
///
/// Built from [TrimsAndOthersDetailLine] for real API data by the details
/// page; the mock data file only fills it with sample values.
class TrimsAndOthersDetailItem {
  final String id;
  final String usn;
  final String csNumber;
  final TrimsCategory category;
  final String itemName;
  final double budgetedConsumption;
  final double requiredQty;
  final bool isSubmitted;
  final String uom;
  final double costedWaste;
  double cctWaste;
  bool isApproved;
  final bool hasResponse;
  final bool hasUnreadResponse;
  final String? responsePreview;
  final List<TrimsQueryItem> queries;

  /// The query dialog's Title options and item card, from the backend
  /// line; empty for mock rows (the dialog then shows its samples).
  final List<String> queryTitles;
  final List<TrimsInfoField> infoFields;

  TrimsAndOthersDetailItem({
    this.queryTitles = const [],
    this.infoFields = const [],
    required this.id,
    required this.usn,
    this.csNumber = 'G26-585',
    required this.category,
    required this.itemName,
    required this.budgetedConsumption,
    required this.requiredQty,
    required this.uom,
    required this.costedWaste,
    required this.cctWaste,
    this.isApproved = true,
    this.isSubmitted = false,
    this.hasResponse = false,
    this.hasUnreadResponse = false,
    this.responsePreview,
    this.queries = const [],
  });

  double get vsCosted => costedWaste - cctWaste;

  /// This row with [queries] in place of its own, everything else kept.
  TrimsAndOthersDetailItem withQueries(List<TrimsQueryItem> queries) =>
      TrimsAndOthersDetailItem(
        queryTitles: queryTitles,
        infoFields: infoFields,
        id: id,
        usn: usn,
        csNumber: csNumber,
        category: category,
        itemName: itemName,
        budgetedConsumption: budgetedConsumption,
        requiredQty: requiredQty,
        uom: uom,
        costedWaste: costedWaste,
        cctWaste: cctWaste,
        isApproved: isApproved,
        isSubmitted: isSubmitted,
        hasResponse: hasResponse,
        hasUnreadResponse: hasUnreadResponse,
        responsePreview: responsePreview,
        queries: queries,
      );
}

String _detailString(Object? value) => value?.toString() ?? '';

int _detailInt(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

double _detailDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}
