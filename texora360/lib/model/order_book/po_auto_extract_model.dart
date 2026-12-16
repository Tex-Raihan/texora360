import '../po_order_book/po_change_request_model.dart';
import '../po_order_book/po_order_book_model.dart';

/// What POST /orderbook/auto-extract (backend2/controllers/
/// po_extract_controller.go) read out of a PO sheet — mirrors
/// backend2/internal/poextract's Result. Nothing is stored server-side; the
/// New Order page only pre-fills its form from this.
class PoAutoExtractResult {
  /// The buyer as written in the file (empty when it names none).
  final String buyerName;

  /// Whether the file belongs to the buyer sent with the request: one of
  /// [buyerMatch]/[buyerMismatch]/[buyerNotFound], or empty when no buyer
  /// was sent.
  final String buyerMatchStatus;
  final List<String> sizes;
  final List<String> colours;
  final List<PoAutoExtractPurchaseOrder> purchaseOrders;

  /// Extracted PO numbers the selected buyer already holds on a live PO —
  /// the same duplicate check a save runs, done right after the file is
  /// read (sent only when the request carried a buyerId). Keyed by PO number.
  final Map<String, DuplicatePoInfo> duplicates;

  static const buyerMatch = 'match';
  static const buyerMismatch = 'mismatch';
  static const buyerNotFound = 'not_found';

  const PoAutoExtractResult({
    this.buyerName = '',
    this.buyerMatchStatus = '',
    this.sizes = const [],
    this.colours = const [],
    this.purchaseOrders = const [],
    this.duplicates = const {},
  });

  factory PoAutoExtractResult.fromJson(
    Map<String, dynamic> json,
  ) => PoAutoExtractResult(
    buyerName: json['buyerName'] as String? ?? '',
    buyerMatchStatus: json['buyerMatch'] as String? ?? '',
    sizes: _stringList(json['sizes']),
    colours: _stringList(json['colours']),
    purchaseOrders: (json['purchaseOrders'] as List? ?? const [])
        .map(
          (e) => PoAutoExtractPurchaseOrder.fromJson(e as Map<String, dynamic>),
        )
        .toList(),
    duplicates: {
      for (final d in json['duplicates'] as List? ?? const [])
        if (d is Map<String, dynamic> && d['existing'] is Map<String, dynamic>)
          '${d['poNumber'] ?? ''}': DuplicatePoInfo.fromJson(
            d['existing'] as Map<String, dynamic>,
          ),
    },
  );

  bool get isEmpty =>
      sizes.isEmpty && colours.isEmpty && purchaseOrders.isEmpty;

  static List<String> _stringList(dynamic value) =>
      (value as List? ?? const []).map((e) => '$e').toList();
}

/// One PO found in the sheet. [shipDate]/[pcd] are YYYY-MM-DD or empty —
/// [pcd] is always the ship date minus one month, computed server-side.
class PoAutoExtractPurchaseOrder {
  final String poNumber;
  final String destination;
  final String shipDate;
  final String pcd;
  final List<PoAutoExtractLine> lines;

  /// The PO file this was read from, kept on the saved PO (name + hosted
  /// URL) so a wrong order can be traced back to its source document.
  /// Filled by the page after uploading the file, not by the server.
  final String sourceFileName;
  final String sourceFileUrl;

  const PoAutoExtractPurchaseOrder({
    this.poNumber = '',
    this.destination = '',
    this.shipDate = '',
    this.pcd = '',
    this.lines = const [],
    this.sourceFileName = '',
    this.sourceFileUrl = '',
  });

  /// This PO tagged with the file it was read from.
  PoAutoExtractPurchaseOrder withSource(String fileName, String url) =>
      PoAutoExtractPurchaseOrder(
        poNumber: poNumber,
        destination: destination,
        shipDate: shipDate,
        pcd: pcd,
        lines: lines,
        sourceFileName: fileName,
        sourceFileUrl: url,
      );

  /// The PO fields the extraction actually filled (sent as aiFields, so an
  /// audit can tell an AI misread from a typo).
  Set<String> get aiFields => {
    if (poNumber.isNotEmpty) 'poNumber',
    if (destination.isNotEmpty) 'destination',
    if (shipDate.isNotEmpty) 'shipDate',
    if (pcd.isNotEmpty) 'pcd',
    if (lines.isNotEmpty) 'matrix',
  };

  factory PoAutoExtractPurchaseOrder.fromJson(Map<String, dynamic> json) =>
      PoAutoExtractPurchaseOrder(
        poNumber: json['poNumber'] as String? ?? '',
        destination: json['destination'] as String? ?? '',
        shipDate: json['shipDate'] as String? ?? '',
        pcd: json['pcd'] as String? ?? '',
        lines: (json['lines'] as List? ?? const [])
            .map((e) => PoAutoExtractLine.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  /// This PO as a new (unsaved) [PoOrderBook] for AddPoSection's
  /// initialPurchaseOrders. Each colour row's Order Qty is the sum of its
  /// size quantities. With [sizeLater] the size split is dropped and each
  /// colour becomes one size-less entry, matching how AddPoSection books
  /// "Add size later" orders.
  ///
  /// A colour row is a colour plus its [PoAutoExtractLine.item], so two
  /// items in the same colour stay two rows with their own quantities.
  PoOrderBook toPoOrderBook({required bool sizeLater}) {
    String rowKey(PoAutoExtractLine line) => '${line.colour}\u0000${line.item}';
    final orderQtyByRow = <String, int>{};
    final firstLineOfRow = <String, PoAutoExtractLine>{};
    for (final line in lines) {
      final key = rowKey(line);
      orderQtyByRow[key] = (orderQtyByRow[key] ?? 0) + line.qty;
      firstLineOfRow.putIfAbsent(key, () => line);
    }
    return PoOrderBook(
      poNumber: poNumber,
      destination: destination,
      shipDate: shipDate,
      pcd: pcd,
      sourceFileName: sourceFileName,
      sourceFileUrl: sourceFileUrl,
      aiFields: aiFields,
      matrix: sizeLater
          ? [
              for (final entry in orderQtyByRow.entries)
                PoOrderBookMatrixEntry(
                  colour: firstLineOfRow[entry.key]!.colour,
                  item: firstLineOfRow[entry.key]!.item,
                  qty: entry.value,
                  orderQty: entry.value,
                ),
            ]
          : [
              for (final line in lines)
                PoOrderBookMatrixEntry(
                  colour: line.colour,
                  item: line.item,
                  size: line.size,
                  qty: line.qty,
                  orderQty: orderQtyByRow[rowKey(line)]!,
                ),
            ],
    );
  }
}

/// One colour/size quantity; [size] is empty when the sheet only gave a
/// colour-wise total. [item] is the item code (or serial no.) of the sheet
/// row it came from, so two items in the same colour stay apart.
class PoAutoExtractLine {
  final String colour;
  final String item;
  final String size;
  final int qty;

  const PoAutoExtractLine({
    this.colour = '',
    this.item = '',
    this.size = '',
    this.qty = 0,
  });

  factory PoAutoExtractLine.fromJson(Map<String, dynamic> json) =>
      PoAutoExtractLine(
        colour: json['colour'] as String? ?? '',
        item: json['item'] as String? ?? '',
        size: json['size'] as String? ?? '',
        qty: (json['qty'] as num?)?.toInt() ?? 0,
      );
}
