import 'order_book_json_helpers.dart';

/// The lightweight shape for the order-book list page — mirrors
/// backend2/dto/orderbook.go's OrderBookSummaryDTO. Use this for the
/// order-book list grid/table; load a full [OrderBook] only when opening a
/// single row for edit.
class OrderBookSummary {
  final int id;

  /// Optimistic-concurrency version as loaded; send it back with an edit or
  /// delete so a change someone else saved meanwhile is detected.
  final int version;
  final int buyerId;
  final String buyerName;
  final String brand;
  final String styleNum;
  final String factory;
  final int planedLine;
  final double fob;
  final double smv;
  final double cm;
  final String department;

  // status: one of the order-book codes in lib/model/status/statusmap.dart
  // (orderCreatedStatus, newOrderDraftStatus, ...).
  final String status;

  // size/colour: a style can be booked in multiple sizes and colours, so
  // both are lists — mirrors dto.OrderBookSummaryDTO's jsonb array columns
  // in backend2/dto/orderbook.go.
  final List<String> size;
  final List<String> colour;

  /// Booked with "Add size later", size breakdown still pending — see
  /// OrderBook.sizeLater.
  final bool sizeLater;

  /// Style thumbnail URL (empty when the order has no image).
  /// Taken from the first entry of the backend's styleImageThumbnails
  /// (falls back to the first of styleImages).
  final String styleImage;

  /// Filled from a PO sheet by AI
  final bool aiExtracted;
  final String aiExtractedByName;
  final DateTime? aiExtractedAt;

  const OrderBookSummary({
    required this.id,
    this.version = 1,
    this.buyerId = 0,
    this.buyerName = '',
    this.brand = '',
    this.styleNum = '',
    this.factory = '',
    this.planedLine = 0,
    this.fob = 0,
    this.smv = 0,
    this.cm = 0,
    this.department = '',
    this.status = '',
    this.size = const [],
    this.colour = const [],
    this.sizeLater = false,
    this.styleImage = '',
    this.aiExtracted = false,
    this.aiExtractedByName = '',
    this.aiExtractedAt,
  });

  factory OrderBookSummary.fromJson(Map<String, dynamic> json) {
    // The backend sends the images as LISTS (styleImageThumbnails and
    // styleImages), so read them as lists and keep the first item.
    final thumbs = orderBookStringListFrom(json['styleImageThumbnails']);
    final images = orderBookStringListFrom(json['styleImages']);

    return OrderBookSummary(
      id: orderBookIntFrom(json['id']),
      version: orderBookIntFrom(json['version']) < 1
          ? 1
          : orderBookIntFrom(json['version']),
      buyerId: orderBookIntFrom(json['buyerId']),
      buyerName: json['buyerName'] as String? ?? '',
      brand: json['brand'] as String? ?? '',
      styleNum: json['styleNum'] as String? ?? '',
      factory: json['factory'] as String? ?? '',
      planedLine: orderBookIntFrom(json['planedLine']),
      fob: orderBookDoubleFrom(json['fob']),
      smv: orderBookDoubleFrom(json['smv']),
      cm: orderBookDoubleFrom(json['cm']),
      department: json['department'] as String? ?? '',
      status: json['status'] as String? ?? '',
      size: orderBookStringListFrom(json['size']),
      colour: orderBookStringListFrom(json['colour']),
      sizeLater: json['sizeLater'] as bool? ?? false,
      styleImage: thumbs.isNotEmpty
          ? thumbs.first
          : (images.isNotEmpty ? images.first : ''),
      aiExtracted: json['aiExtracted'] as bool? ?? false,
      aiExtractedByName: json['aiExtractedByName'] as String? ?? '',
      aiExtractedAt: DateTime.tryParse(
        json['aiExtractedAt'] as String? ?? '',
      )?.toLocal(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'buyerId': buyerId,
        'buyerName': buyerName,
        'brand': brand,
        'styleNum': styleNum,
        'factory': factory,
        'planedLine': planedLine,
        'fob': fob,
        'smv': smv,
        'cm': cm,
        'department': department,
        'status': status,
        'size': size,
        'colour': colour,
        'sizeLater': sizeLater,
        'styleImage': styleImage,
        'aiExtracted': aiExtracted,
        'aiExtractedByName': aiExtractedByName,
        if (aiExtractedAt != null)
          'aiExtractedAt': aiExtractedAt!.toUtc().toIso8601String(),
      };
}