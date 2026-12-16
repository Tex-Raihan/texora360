import 'po_order_book_json_helpers.dart';
import 'po_order_book_record_meta_model.dart';
import 'po_workflow_model.dart';

export 'po_workflow_model.dart';

/// One colour/size/qty row of [PoOrderBook.matrix] — mirrors
/// backend2/models/po_orderbook.go's PoOrderBookMatrixEntry. [orderQty] is
/// that colour row's own total Order Qty (entered once per colour row on
/// the frontend, not derived by summing [qty] across its sizes), carried
/// on every size entry belonging to the same colour row.
///
/// [item] tells apart two colour rows of the same colour on one PO — the PO
/// sheet's item code when Auto Extract read two items both in e.g. "PINK".
/// Empty for rows entered by hand, which are identified by colour alone.
/// Group entries into colour rows by [rowKey].
class PoOrderBookMatrixEntry {
  final String colour;
  final String item;
  final String size;
  final int qty;
  final int orderQty;

  const PoOrderBookMatrixEntry({
    this.colour = '',
    this.item = '',
    this.size = '',
    this.qty = 0,
    this.orderQty = 0,
  });

  /// The colour row this entry belongs to: colour plus [item].
  String get rowKey => '$colour\u0000$item';

  factory PoOrderBookMatrixEntry.fromJson(Map<String, dynamic> json) =>
      PoOrderBookMatrixEntry(
        colour: json['colour'] as String? ?? '',
        item: json['item'] as String? ?? '',
        size: json['size'] as String? ?? '',
        qty: poOrderBookIntFrom(json['qty']),
        orderQty: poOrderBookIntFrom(json['orderQty']),
      );

  Map<String, dynamic> toJson() => {
        'colour': colour,
        if (item.isNotEmpty) 'item': item,
        'size': size,
        'qty': qty,
        'orderQty': orderQty,
      };

  PoOrderBookMatrixEntry copyWith({
    String? colour,
    String? item,
    String? size,
    int? qty,
    int? orderQty,
  }) {
    return PoOrderBookMatrixEntry(
      colour: colour ?? this.colour,
      item: item ?? this.item,
      size: size ?? this.size,
      qty: qty ?? this.qty,
      orderQty: orderQty ?? this.orderQty,
    );
  }
}

/// One PO row attached to an [OrderBook] (via [orderBookId], the "order
/// no") — mirrors backend2/models/po_orderbook.go's PoOrderBook struct,
/// served at /api/v0.1/po-orderbook (backend2/controllers/registry.go).
///
/// [buyerName] is always server-derived from the buyers table for
/// [buyerId] (see PoOrderBook.BeforeCreate/BeforeUpdate in
/// po_orderbook.go) — a value set on this field before a create/update
/// request is sent is ignored by the server, so treat it as
/// read-only/display-only here too.
class PoOrderBook {
  final PoOrderBookRecordMeta meta;

  final int orderBookId;
  final int buyerId;
  final String buyerName;

  final String poNumber;
  final String destination;
  final String pcd;
  final String shipDate;

  // poSheet/salesContract: hosted URLs from POST /upload
  // (backend2/fileuploader/fileuploader.go's generic UploadFileToFirebase)
  // — any allowed file type (pdf, doc/docx, xlsx/xlsm, images, txt), not
  // restricted to images. The frontend uploads first, then saves the
  // returned URL onto these fields, same convention as Buyer.Documents.
  final String poSheet;
  final String salesContractNumber;
  final String salesContract;

  // matrix: the colour x size x qty booking grid for this PO — mirrors
  // PoOrderBook.Matrix's jsonb array column in backend2/models/
  // po_orderbook.go.
  final List<PoOrderBookMatrixEntry> matrix;

  /// This PO's own price per piece. PO value = PO qty × PO FOB (the server
  /// stores it in [workflow].poValue; [poValue] works it out locally).
  final double poFob;

  /// The AI Extract source file: its original name and hosted URL, kept on
  /// the PO for good. [aiFields] lists the fields filled in by extraction
  /// rather than typed in.
  final String sourceFileName;
  final String sourceFileUrl;
  final Set<String> aiFields;

  /// Status, decision stamps and computed figures — read-only, never sent.
  final PoWorkflow workflow;

  const PoOrderBook({
    this.meta = const PoOrderBookRecordMeta(),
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
  });

  /// PO qty from [matrix]: each colour row's order qty counted once (it is
  /// repeated on every size entry of the row) — same as the server.
  int get poQty {
    final seen = <String>{};
    var total = 0;
    for (final e in matrix) {
      if (seen.add(e.rowKey)) total += e.orderQty;
    }
    return total;
  }

  /// PO value = PO qty × PO FOB, to the cent.
  double get poValue => (poQty * poFob * 100).roundToDouble() / 100;

  String get status => workflow.effectiveStatus;

  int get id => meta.id;
  bool get isNew => meta.isNew;

  /// A blank row for the "Add PO" form — id 0, orderBookId/buyerId unset.
  factory PoOrderBook.blank() => const PoOrderBook();

  factory PoOrderBook.fromJson(Map<String, dynamic> json) {
    return PoOrderBook(
      meta: PoOrderBookRecordMeta.fromJson(json),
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
              .map((e) =>
                  PoOrderBookMatrixEntry.fromJson(e as Map<String, dynamic>))
              .toList(),
      poFob: poOrderBookDoubleFrom(json['poFob']),
      sourceFileName: json['sourceFileName'] as String? ?? '',
      sourceFileUrl: json['sourceFileUrl'] as String? ?? '',
      aiFields: poAiFieldsFrom(json['aiFields']),
      workflow: PoWorkflow.fromJson(json),
    );
  }

  /// Note: buyerName is intentionally included for round-tripping a
  /// fetched row back through a form, but the server ignores it on
  /// create/update — see this class's doc comment above.
  Map<String, dynamic> toJson() => {
        ...meta.toJson(),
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
        'poFob': poFob,
        'sourceFileName': sourceFileName,
        'sourceFileUrl': sourceFileUrl,
        'aiFields': aiFields.toList(),
      };

  /// Body for PATCH /po-orderbook/:id — only the fields
  /// dto.PoOrderBookSummaryDTO exposes (backend2/dto/po_orderbook.go).
  /// [toJson]'s ...meta.toJson() spread (id/version/created_at/
  /// changeReason/createdByName/.../visibility/...) isn't in that DTO at
  /// all: id/version/created_at/updated_at/deleted_at are rejected by
  /// dbmodel.PatchColumns for *every* caller (its protectedFields set —
  /// see backend2/internal/platform/dbmodel/fieldindex.go), and the rest
  /// are rejected for "patch less"-tier callers by CheckAllowedFields,
  /// since GenericService.Patch restricts that tier's body to exactly
  /// AllowedJSONFields[DTO]() (backend2/internal/platform/dbmodel/
  /// fields.go).
  Map<String, dynamic> toPatchJson() => {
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
        'poFob': poFob,
        'sourceFileName': sourceFileName,
        'sourceFileUrl': sourceFileUrl,
        'aiFields': aiFields.toList(),
      };

  /// PATCH body for an Approved PO: only what it may still change directly
  /// (ship date, PCD, destination, attachments). Qty, PO FOB and PO number
  /// go through an edit request instead.
  Map<String, dynamic> toLogisticsPatchJson() => {
        'destination': destination,
        'pcd': pcd,
        'shipDate': shipDate,
        'poSheet': poSheet,
        'salesContractNumber': salesContractNumber,
        'salesContract': salesContract,
      };

  PoOrderBook copyWith({
    PoOrderBookRecordMeta? meta,
    int? orderBookId,
    int? buyerId,
    String? buyerName,
    String? poNumber,
    String? destination,
    String? pcd,
    String? shipDate,
    String? poSheet,
    String? salesContractNumber,
    String? salesContract,
    List<PoOrderBookMatrixEntry>? matrix,
    double? poFob,
    String? sourceFileName,
    String? sourceFileUrl,
    Set<String>? aiFields,
    PoWorkflow? workflow,
  }) {
    return PoOrderBook(
      meta: meta ?? this.meta,
      orderBookId: orderBookId ?? this.orderBookId,
      buyerId: buyerId ?? this.buyerId,
      buyerName: buyerName ?? this.buyerName,
      poNumber: poNumber ?? this.poNumber,
      destination: destination ?? this.destination,
      pcd: pcd ?? this.pcd,
      shipDate: shipDate ?? this.shipDate,
      poSheet: poSheet ?? this.poSheet,
      salesContractNumber: salesContractNumber ?? this.salesContractNumber,
      salesContract: salesContract ?? this.salesContract,
      matrix: matrix ?? this.matrix,
      poFob: poFob ?? this.poFob,
      sourceFileName: sourceFileName ?? this.sourceFileName,
      sourceFileUrl: sourceFileUrl ?? this.sourceFileUrl,
      aiFields: aiFields ?? this.aiFields,
      workflow: workflow ?? this.workflow,
    );
  }
}

/// One failed field from backend2's validator — mirrors
/// backend2/models/validation.go's FieldValidationError, sent back as a
/// JSON array under "errors" on a 422 response. Same shape as
/// lib/model/order_book/order_book_model.dart's OrderBookFieldError, kept
/// as its own copy here per this codebase's per-model-folder convention.
class PoOrderBookFieldError {
  final String field;
  final String tag;
  final String message;

  const PoOrderBookFieldError({
    required this.field,
    required this.tag,
    required this.message,
  });

  factory PoOrderBookFieldError.fromJson(Map<String, dynamic> json) =>
      PoOrderBookFieldError(
        field: json['field'] as String? ?? '',
        tag: json['tag'] as String? ?? '',
        message: json['message'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'field': field,
        'tag': tag,
        'message': message,
      };

  @override
  String toString() => message.isNotEmpty ? message : '$field: $tag';
}
