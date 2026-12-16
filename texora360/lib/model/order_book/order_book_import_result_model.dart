import 'order_book_json_helpers.dart';

/// What POST /orderbook/import (backend2/controllers/
/// orderbook_import_controller.go) did with an uploaded Order Book Excel
/// template — mirrors OrderBookImportResult there.
class OrderBookImportResult {
  /// Non-blank data rows read from the sheet.
  final int totalRows;
  final int ordersCreated;
  final int posCreated;

  /// Rows whose order + PO was already stored before this upload.
  final int skippedExisting;

  /// Rows repeating an earlier row of the same sheet (same order + PO, or
  /// a row with no PO for an order the sheet already booked).
  final int skippedDuplicate;

  /// Rows that couldn't be imported, each with its sheet row number.
  final List<OrderBookImportFailure> failed;

  /// Rows that were skipped, each saying which order / PO already exists
  /// (in the database, or earlier in the same sheet).
  final List<OrderBookImportFailure> skipped;

  /// Buyers the sheet named that didn't exist yet — added name-only as
  /// draft buyers, for the user to complete from the Buyer page.
  final List<String> buyersCreated;

  /// Factories the sheet named that didn't exist yet — added with the
  /// sheet's name as both full and short name.
  final List<String> factoriesCreated;

  const OrderBookImportResult({
    this.totalRows = 0,
    this.ordersCreated = 0,
    this.posCreated = 0,
    this.skippedExisting = 0,
    this.skippedDuplicate = 0,
    this.failed = const [],
    this.skipped = const [],
    this.buyersCreated = const [],
    this.factoriesCreated = const [],
  });

  factory OrderBookImportResult.fromJson(
    Map<String, dynamic> json,
  ) => OrderBookImportResult(
    totalRows: orderBookIntFrom(json['totalRows']),
    ordersCreated: orderBookIntFrom(json['ordersCreated']),
    posCreated: orderBookIntFrom(json['posCreated']),
    skippedExisting: orderBookIntFrom(json['skippedExisting']),
    skippedDuplicate: orderBookIntFrom(json['skippedDuplicate']),
    skipped: (json['skipped'] as List? ?? const [])
        .map((e) => OrderBookImportFailure.fromJson(e as Map<String, dynamic>))
        .toList(),
    failed: (json['failed'] as List? ?? const [])
        .map((e) => OrderBookImportFailure.fromJson(e as Map<String, dynamic>))
        .toList(),
    buyersCreated: orderBookStringListFrom(json['buyersCreated']),
    factoriesCreated: orderBookStringListFrom(json['factoriesCreated']),
  );
}

/// One sheet row that wasn't imported, and why.
class OrderBookImportFailure {
  final int row;
  final String reason;

  const OrderBookImportFailure({required this.row, required this.reason});

  factory OrderBookImportFailure.fromJson(Map<String, dynamic> json) =>
      OrderBookImportFailure(
        row: orderBookIntFrom(json['row']),
        reason: json['reason'] as String? ?? '',
      );
}
