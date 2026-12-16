import 'order_book_json_helpers.dart';
import 'order_book_record_meta_model.dart';

/// One order-book row — mirrors backend2/models/orderbook.go's OrderBook
/// struct, served at /api/v0.1/orderbook (backend2/controllers/registry.go).
///
/// [buyerName] is always server-derived from the buyers table for
/// [buyerId] (see OrderBook.BeforeCreate/BeforeUpdate in orderbook.go) — a
/// value set on this field before a create/update request is sent is
/// ignored by the server, so treat it as read-only/display-only here too.
class OrderBook {
  final OrderBookRecordMeta meta;

  final int buyerId;
  final String buyerName;
  final String brand;
  /// The buyer's brand row the order is booked under (buyer_brands.id). The
  /// server checks it against the buyer and keeps [brand] in step with it.
  final int? brandId;
  final String styleNum;
  final String factory;
  final int planedLine;

  /// The order's current FOB — always the last entry of [fobHistory].
  final double fob;

  /// Currency codes the FOB and CM were entered in.
  final String fobCurrency;
  final String cmCurrency;

  /// Every FOB this order has been booked at, oldest first: FOB is
  /// append-only server-side, so a save that changes it adds the new value
  /// and keeps all the previous ones (OrderBook.appendFob in
  /// backend2/models/orderbook.go).
  ///
  /// Server-maintained and read-only — it's deliberately left out of
  /// [toJson], since a request body naming `fobHistory` is rejected. Send
  /// a new [fob] and the server appends it.
  ///
  /// [previousFobs] is the trail behind the latest value, newest first —
  /// what the FOB card shows next to (or on hover over) the current one.
  final List<double> fobHistory;

  final double smv;
  final double cm;
  final String department;
  /// Picked from the buyer's Size List rows for [department] — see
  /// BuyerSummary.sizeList.
  final String productCategory;

  // status: one of the order-book codes in lib/model/status/statusmap.dart
  // (orderCreatedStatus, newOrderDraftStatus, ...) — set on save based on
  // whether the user clicked "Save as Draft" or "Add Now".
  final String status;

  // size/colour: a style can be booked in multiple sizes and colours, so
  // both are lists — mirrors OrderBook.Size/Colour's jsonb array columns
  // in backend2/models/orderbook.go.
  final List<String> size;
  final List<String> colour;

  /// Booked with "Add size later": PO + colour-wise Order Qty only, size
  /// breakdown still to come (so [size] is empty). Shows as an "Order
  /// Breakdown" task on the Merchandising Dashboard until the order is saved
  /// with sizes and this false — see OrderBook.SizeLater in
  /// backend2/models/orderbook.go.
  final bool sizeLater;
  final bool aiExtracted;
  final int aiExtractedById;
  final String aiExtractedByName;
  final DateTime? aiExtractedAt;

  // styleImages/styleImageThumbnails: hosted WebP URLs from
  // POST /upload/orderbook-style-image (backend2/fileuploader/
  // orderbook_style_image.go) — capped at 2 entries, one thumbnail per
  // image at the same index. The server rejects more than 2 or a mismatched
  // count (OrderBook.Validate, backend2/models/orderbook.go), so keep both
  // lists the same length and at most 2 long when building a request.
  final List<String> styleImages;
  final List<String> styleImageThumbnails;

  const OrderBook({
    this.meta = const OrderBookRecordMeta(),
    this.buyerId = 0,
    this.buyerName = '',
    this.brand = '',
    this.brandId,
    this.styleNum = '',
    this.factory = '',
    this.planedLine = 0,
    this.fob = 0,
    this.fobCurrency = 'USD',
    this.cmCurrency = 'USD',
    this.fobHistory = const [],
    this.smv = 0,
    this.cm = 0,
    this.department = '',
    this.productCategory = '',
    this.status = '',
    this.size = const [],
    this.colour = const [],
    this.sizeLater = false,
    this.aiExtracted = false,
    this.aiExtractedById = 0,
    this.aiExtractedByName = '',
    this.aiExtractedAt,
    this.styleImages = const [],
    this.styleImageThumbnails = const [],
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  /// The latest FOB — the last entry of [fobHistory], falling back to
  /// [fob] for a row saved before the history column existed.
  double get latestFob => fobHistory.isEmpty ? fob : fobHistory.last;

  /// The FOBs this order was booked at before [latestFob], newest first.
  /// Empty when the FOB has never changed.
  List<double> get previousFobs => fobHistory.length < 2
      ? const []
      : fobHistory.reversed.skip(1).toList();

  static String _currencyFrom(dynamic v) =>
      (v is String && v.isNotEmpty) ? v : 'USD';

  /// A blank row for the "Add Order" form — id 0, buyerId unset.
  factory OrderBook.blank() => const OrderBook();

  factory OrderBook.fromJson(Map<String, dynamic> json) {
    return OrderBook(
      meta: OrderBookRecordMeta.fromJson(json),
      buyerId: orderBookIntFrom(json['buyerId']),
      buyerName: json['buyerName'] as String? ?? '',
      brand: json['brand'] as String? ?? '',
      brandId: json['brandId'] == null
          ? null
          : orderBookIntFrom(json['brandId']),
      styleNum: json['styleNum'] as String? ?? '',
      factory: json['factory'] as String? ?? '',
      planedLine: orderBookIntFrom(json['planedLine']),
      fob: orderBookDoubleFrom(json['fob']),
      fobCurrency: _currencyFrom(json['fobCurrency']),
      cmCurrency: _currencyFrom(json['cmCurrency']),
      fobHistory: orderBookDoubleListFrom(json['fobHistory']),
      smv: orderBookDoubleFrom(json['smv']),
      cm: orderBookDoubleFrom(json['cm']),
      department: json['department'] as String? ?? '',
      productCategory: json['productCategory'] as String? ?? '',
      status: json['status'] as String? ?? '',
      size: orderBookStringListFrom(json['size']),
      colour: orderBookStringListFrom(json['colour']),
      sizeLater: json['sizeLater'] as bool? ?? false,
      aiExtracted: json['aiExtracted'] as bool? ?? false,
      aiExtractedById: orderBookIntFrom(json['aiExtractedById']),
      aiExtractedByName: json['aiExtractedByName'] as String? ?? '',
      aiExtractedAt: DateTime.tryParse(
        json['aiExtractedAt'] as String? ?? '',
      )?.toLocal(),
      styleImages: orderBookStringListFrom(json['styleImages']),
      styleImageThumbnails:
          orderBookStringListFrom(json['styleImageThumbnails']),
    );
  }

  /// Note: buyerName is intentionally included for round-tripping a
  /// fetched row back through a form, but the server ignores it on
  /// create/update — see this class's doc comment above. fobHistory is
  /// left out entirely: it's read-only server-side (OrderBook.
  /// ReadOnlyFields), so a PATCH body naming it is rejected outright —
  /// sending `fob` is what appends to the history.
  Map<String, dynamic> toJson() => {
        ...meta.toJson(),
        'buyerId': buyerId,
        'buyerName': buyerName,
        'brand': brand,
        'brandId': brandId,
        'styleNum': styleNum,
        'factory': factory,
        'planedLine': planedLine,
        'fob': fob,
        'fobCurrency': fobCurrency,
        'cmCurrency': cmCurrency,
        'smv': smv,
        'cm': cm,
        'department': department,
        'productCategory': productCategory,
        'status': status,
        'size': size,
        'colour': colour,
        'sizeLater': sizeLater,
        'aiExtracted': aiExtracted,
        if (aiExtracted && aiExtractedAt != null)
          'aiExtractedAt': aiExtractedAt!.toUtc().toIso8601String(),
        'styleImages': styleImages,
        'styleImageThumbnails': styleImageThumbnails,
      };

  OrderBook copyWith({
    OrderBookRecordMeta? meta,
    int? buyerId,
    String? buyerName,
    String? brand,
    int? brandId,
    String? styleNum,
    String? factory,
    int? planedLine,
    double? fob,
    String? fobCurrency,
    String? cmCurrency,
    List<double>? fobHistory,
    double? smv,
    double? cm,
    String? department,
    String? productCategory,
    String? status,
    List<String>? size,
    List<String>? colour,
    bool? sizeLater,
    bool? aiExtracted,
    int? aiExtractedById,
    String? aiExtractedByName,
    DateTime? aiExtractedAt,
    List<String>? styleImages,
    List<String>? styleImageThumbnails,
  }) {
    return OrderBook(
      meta: meta ?? this.meta,
      buyerId: buyerId ?? this.buyerId,
      buyerName: buyerName ?? this.buyerName,
      brand: brand ?? this.brand,
      brandId: brandId ?? this.brandId,
      styleNum: styleNum ?? this.styleNum,
      factory: factory ?? this.factory,
      planedLine: planedLine ?? this.planedLine,
      fob: fob ?? this.fob,
      fobCurrency: fobCurrency ?? this.fobCurrency,
      cmCurrency: cmCurrency ?? this.cmCurrency,
      fobHistory: fobHistory ?? this.fobHistory,
      smv: smv ?? this.smv,
      cm: cm ?? this.cm,
      department: department ?? this.department,
      productCategory: productCategory ?? this.productCategory,
      status: status ?? this.status,
      size: size ?? this.size,
      colour: colour ?? this.colour,
      sizeLater: sizeLater ?? this.sizeLater,
      aiExtracted: aiExtracted ?? this.aiExtracted,
      aiExtractedById: aiExtractedById ?? this.aiExtractedById,
      aiExtractedByName: aiExtractedByName ?? this.aiExtractedByName,
      aiExtractedAt: aiExtractedAt ?? this.aiExtractedAt,
      styleImages: styleImages ?? this.styleImages,
      styleImageThumbnails: styleImageThumbnails ?? this.styleImageThumbnails,
    );
  }
}

/// One failed field from backend2's validator — mirrors
/// backend2/models/validation.go's FieldValidationError, sent back as a
/// JSON array under "errors" on a 422 response. Same shape as
/// lib/model/buyer/buyer_model.dart's BuyerFieldError, kept as its own copy
/// here per this codebase's per-model-folder convention.
class OrderBookFieldError {
  final String field;
  final String tag;
  final String message;

  const OrderBookFieldError({
    required this.field,
    required this.tag,
    required this.message,
  });

  factory OrderBookFieldError.fromJson(Map<String, dynamic> json) =>
      OrderBookFieldError(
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
