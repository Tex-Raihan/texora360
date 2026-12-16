import 'po_order_book_json_helpers.dart';
import 'po_order_book_model.dart';
import 'po_order_book_record_meta_model.dart';

/// The lightweight shape for the PO list page — mirrors
/// backend2/dto/po_orderbook.go's PoOrderBookSummaryDTO. Use this for the
/// PO list grid/table; load a full [PoOrderBook] only when opening a
/// single row for edit.
class PoOrderBookSummary {
  final int id;

  /// Optimistic-concurrency version as loaded; send it back with an edit or
  /// delete so a change someone else saved meanwhile is detected.
  final int version;
  final int orderBookId;
  final int buyerId;
  final String buyerName;
  final String poNumber;
  final String destination;
  final String pcd;
  final String shipDate;
  final String poSheet;
  final String salesContractNumber;
  final String salesContract;
  final List<PoOrderBookMatrixEntry> matrix;
    final DateTime? createdAt;
  final String createdByName;
  final String createdByRole;

  /// This PO's own price per piece (see [PoOrderBook.poFob]).
  final double poFob;
  final String sourceFileName;
  final String sourceFileUrl;
  final Set<String> aiFields;

  /// Status, decision stamps and computed figures (read-only).
  final PoWorkflow workflow;

  const PoOrderBookSummary({
    required this.id,
    this.version = 1,
    this.orderBookId = 0,
    this.buyerId = 0,
    this.buyerName = '',
    this.poNumber = '',
    this.destination = '',
    this.pcd = '',
    this.shipDate = '',
    this.poSheet = '',
    this.salesContractNumber = '',
    this.salesContract = '',
    this.matrix = const [],
    this.poFob = 0,
    this.sourceFileName = '',
    this.sourceFileUrl = '',
    this.aiFields = const {},
    this.workflow = const PoWorkflow(),
    this.createdAt,
    this.createdByName = '',
    this.createdByRole = '',
  });

  String get status => workflow.effectiveStatus;

  /// PO qty as the server computed it, else worked out from [matrix].
  int get poQty {
    if (workflow.poQty > 0) return workflow.poQty;
    final seen = <String>{};
    var total = 0;
    for (final e in matrix) {
      if (seen.add(e.rowKey)) total += e.orderQty;
    }
    return total;
  }

  double get poValue => workflow.poValue > 0
      ? workflow.poValue
      : (poQty * poFob * 100).roundToDouble() / 100;

  /// This row as a full [PoOrderBook] (the form widgets take that shape).
  PoOrderBook toPoOrderBook() => PoOrderBook(
        meta: PoOrderBookRecordMeta(
          id: id,
          version: version,
          createdAt: createdAt,
          createdByName: createdByName,
          createdByRole: createdByRole,
        ),
        orderBookId: orderBookId,
        buyerId: buyerId,
        buyerName: buyerName,
        poNumber: poNumber,
        destination: destination,
        pcd: pcd,
        shipDate: shipDate,
        poSheet: poSheet,
        salesContractNumber: salesContractNumber,
        salesContract: salesContract,
        matrix: matrix,
        poFob: poFob,
        sourceFileName: sourceFileName,
        sourceFileUrl: sourceFileUrl,
        aiFields: aiFields,
        workflow: workflow,
      );

  factory PoOrderBookSummary.fromJson(Map<String, dynamic> json) =>
      PoOrderBookSummary(
        id: poOrderBookIntFrom(json['id']),
        version: poOrderBookIntFrom(json['version']) < 1 ? 1 : poOrderBookIntFrom(json['version']),
        orderBookId: poOrderBookIntFrom(json['orderBookId']),
        buyerId: poOrderBookIntFrom(json['buyerId']),
        buyerName: json['buyerName'] as String? ?? '',
        poNumber: json['poNumber'] as String? ?? '',
        destination: json['destination'] as String? ?? '',
        pcd: json['pcd'] as String? ?? '',
        shipDate: json['shipDate'] as String? ?? '',
        poSheet: json['poSheet'] as String? ?? '',
        salesContractNumber: json['salesContractNumber'] as String? ?? '',
        salesContract: json['salesContract'] as String? ?? '',
        matrix: json['matrix'] == null
            ? const []
            : (json['matrix'] as List)
                .map((e) => PoOrderBookMatrixEntry.fromJson(
                    e as Map<String, dynamic>))
                .toList(),
        poFob: poOrderBookDoubleFrom(json['poFob']),
        sourceFileName: json['sourceFileName'] as String? ?? '',
        sourceFileUrl: json['sourceFileUrl'] as String? ?? '',
        aiFields: poAiFieldsFrom(json['aiFields']),
        workflow: PoWorkflow.fromJson(json),
        createdAt: poOrderBookParseDateTime(json['created_at']),
        createdByName: json['createdByName'] as String? ?? '',
        createdByRole: json['createdByRole'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'orderBookId': orderBookId,
        'buyerId': buyerId,
        'buyerName': buyerName,
        'poNumber': poNumber,
        'destination': destination,
        'pcd': pcd,
        'shipDate': shipDate,
        'poSheet': poSheet,
        'salesContractNumber': salesContractNumber,
        'salesContract': salesContract,
        'matrix': matrix.map((e) => e.toJson()).toList(),
      };
}
