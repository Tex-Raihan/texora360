import '../po_order_book/po_order_book_model.dart';
import '../po_order_book/po_order_book_summary_model.dart';
import '../status/statusmap.dart';

int _int(Object? value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

String _string(Object? value) => value?.toString() ?? '';

double _double(Object? value) =>
    value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;

List<Map<String, dynamic>> _objects(Object? value) =>
    value is List ? value.whereType<Map<String, dynamic>>().toList() : const [];

/// The fields needed from GET /fabric-reviews/:id on the details screen.
class FabricReviewDetails {
  final int itemId;
  final int costSheetId;
  final int orderBookId;
  final String usn;
  final String csNumber;
  final bool canEdit;

  /// The item information card's rows, in order.
  final List<FabricReviewDetailsField> fields;

  /// The Task history card's steps and the index of the last one done in a
  /// row (-1 when none is).
  final List<FabricReviewHistoryStep> history;
  final int completedThrough;

  final FabricFinalConsumption finalConsumption;

  /// The Title dropdown of the "Queries with merchant" form.
  final List<String> queryTitles;

  const FabricReviewDetails({
    required this.itemId,
    required this.orderBookId,
    required this.usn,
    this.costSheetId = 0,
    this.csNumber = '',
    this.canEdit = false,
    this.fields = const [],
    this.history = const [],
    this.completedThrough = -1,
    this.finalConsumption = const FabricFinalConsumption(),
    this.queryTitles = const [],
  });

  factory FabricReviewDetails.fromJson(Map<String, dynamic> json) {
    return FabricReviewDetails(
      itemId: _int(json['itemId']),
      costSheetId: _int(json['costSheetId']),
      orderBookId: _int(json['orderBookId']),
      usn: _string(json['usn']),
      csNumber: _string(json['csNumber']),
      canEdit: json['canEdit'] == true,
      fields: _objects(
        json['fields'],
      ).map(FabricReviewDetailsField.fromJson).toList(),
      history: _objects(
        json['history'],
      ).map(FabricReviewHistoryStep.fromJson).toList(),
      completedThrough: json['completedThrough'] == null
          ? -1
          : _int(json['completedThrough']),
      finalConsumption: FabricFinalConsumption.fromJson(
        json['finalConsumption'] is Map<String, dynamic>
            ? json['finalConsumption'] as Map<String, dynamic>
            : const {},
      ),
      queryTitles: json['queryTitles'] is List
          ? (json['queryTitles'] as List)
                .map((e) => e.toString())
                .where((e) => e.trim().isNotEmpty)
                .toList()
          : const [],
    );
  }
}

/// Values returned for and submitted from the Fabric Review Final Consumption card.
class FabricFinalConsumption {
  final double approvedConsumption;
  final String unit;
  final double wastage;
  final double shrinkageLength;
  final double shrinkageWidth;
  final String comments;
  final List<String> units;

  const FabricFinalConsumption({
    this.approvedConsumption = 0,
    this.unit = 'YRD',
    this.wastage = 0,
    this.shrinkageLength = 0,
    this.shrinkageWidth = 0,
    this.comments = '',
    this.units = const ['YRD', 'MTR', 'KG'],
  });

  factory FabricFinalConsumption.fromJson(Map<String, dynamic> json) =>
      FabricFinalConsumption(
        approvedConsumption: _double(json['approvedConsumption']),
        unit: _string(json['unit']),
        wastage: _double(json['wastage']),
        shrinkageLength: _double(json['shrinkageLength']),
        shrinkageWidth: _double(json['shrinkageWidth']),
        comments: _string(json['comments']),
        units: json['units'] is List
            ? (json['units'] as List).map((value) => value.toString()).toList()
            : const ['YRD', 'MTR', 'KG'],
      );
}

/// One backend-provided row in the Fabric Review item information card.
class FabricReviewDetailsField {
  final String key;
  final String label;
  final String value;
  final List<String> chips;
  final String side;

  const FabricReviewDetailsField({
    required this.key,
    required this.label,
    required this.value,
    required this.chips,
    required this.side,
  });

  factory FabricReviewDetailsField.fromJson(Map<String, dynamic> json) {
    final rawChips = json['chips'];
    return FabricReviewDetailsField(
      key: json['key']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      value: json['value']?.toString() ?? '',
      chips: rawChips is List
          ? rawChips
                .map((chip) => chip?.toString().trim() ?? '')
                .where((chip) => chip.isNotEmpty)
                .toList()
          : const [],
      side: json['side']?.toString() ?? '',
    );
  }
}

/// One step of the Task history card.
class FabricReviewHistoryStep {
  final String key;
  final String label;
  final String name;
  final DateTime? at;
  final bool done;

  const FabricReviewHistoryStep({
    required this.key,
    required this.label,
    required this.name,
    required this.at,
    required this.done,
  });

  factory FabricReviewHistoryStep.fromJson(Map<String, dynamic> json) =>
      FabricReviewHistoryStep(
        key: _string(json['key']),
        label: _string(json['label']),
        name: _string(json['name']),
        at: DateTime.tryParse(_string(json['at']))?.toLocal(),
        done: json['done'] == true,
      );
}

/// One query of the "Queries with merchant" card, with the merchandiser's
/// answer on it (GET /fabric-reviews/:id/queries, /item-queries/:id/...).
class FabricReviewQuery {
  final int id;
  final String title;
  final String description;
  final int askedById;
  final String askedByName;
  final DateTime? askedAt;
  final String answer;
  final int answeredById;
  final String answeredByName;
  final DateTime? answeredAt;
  final String attachmentUrl;
  final String attachmentName;
  final bool answered;

  /// Answered, and the asker hasn't opened the answer yet.
  final bool hasUnread;
  final bool confirmed;

  const FabricReviewQuery({
    required this.id,
    required this.title,
    required this.description,
    required this.askedById,
    required this.askedByName,
    required this.askedAt,
    required this.answer,
    required this.answeredById,
    required this.answeredByName,
    required this.answeredAt,
    required this.attachmentUrl,
    required this.attachmentName,
    required this.answered,
    required this.hasUnread,
    required this.confirmed,
  });

  factory FabricReviewQuery.fromJson(Map<String, dynamic> json) =>
      FabricReviewQuery(
        id: _int(json['id']),
        title: _string(json['title']),
        description: _string(json['description']),
        askedById: _int(json['askedById']),
        askedByName: _string(json['askedByName']),
        askedAt: DateTime.tryParse(_string(json['askedAt']))?.toLocal(),
        answer: _string(json['answer']),
        answeredById: _int(json['answeredById']),
        answeredByName: _string(json['answeredByName']),
        answeredAt: DateTime.tryParse(_string(json['answeredAt']))?.toLocal(),
        attachmentUrl: _string(json['attachmentUrl']),
        attachmentName: _string(json['attachmentName']),
        answered: json['answered'] == true,
        hasUnread: json['hasUnread'] == true,
        confirmed: json['confirmed'] == true,
      );
}

/// One colour row for the Fabric Review Details Order Breakdown table.
class FabricReviewOrderBreakdownRow {
  final String colour;
  final Map<String, int> quantitiesBySize;
  final int orderQuantity;

  const FabricReviewOrderBreakdownRow({
    required this.colour,
    required this.quantitiesBySize,
    required this.orderQuantity,
  });

  int get total => orderQuantity;

  /// Combines the current POs for an order without losing row identity,
  /// size-later quantities, or the PO's explicit Order Qty values.
  static List<FabricReviewOrderBreakdownRow> fromPurchaseOrders(
    List<PoOrderBookSummary> purchaseOrders,
  ) {
    final sizes = <String>{};
    final rows = <String, _BreakdownAccumulator>{};

    for (final po in purchaseOrders) {
      if ({
        PoStatus.rejected,
        PoStatus.superseded,
        PoStatus.cancelled,
      }.contains(PoStatus.normalize(po.status))) {
        continue;
      }

      final poRows = <String, List<PoOrderBookMatrixEntry>>{};
      for (final entry in po.matrix) {
        final colour = entry.colour.trim();
        final item = entry.item.trim();
        final key = '$colour\u0000$item';
        poRows.putIfAbsent(key, () => []).add(entry);
      }

      for (final entryList in poRows.entries) {
        final entries = entryList.value;
        final first = entries.first;
        final colour = first.colour.trim();
        final item = first.item.trim();
        final targetKey = '${colour}\u0000$item';
        final accumulator = rows.putIfAbsent(
          targetKey,
          () => _BreakdownAccumulator(colour: colour),
        );

        final firstOrderQty = first.orderQty;
        var fallbackOrderQty = 0;
        for (final entry in entries) {
          final rawSize = entry.size.trim();
          final size = rawSize.isEmpty ? 'All' : rawSize;
          sizes.add(size);
          final qty = rawSize.isEmpty
              ? (entry.orderQty != 0 ? entry.orderQty : entry.qty)
              : entry.qty;
          accumulator.quantitiesBySize[size] =
              (accumulator.quantitiesBySize[size] ?? 0) + qty;
          fallbackOrderQty += rawSize.isEmpty ? qty : entry.qty;
        }

        // orderQty is repeated on every size entry. Count it once per PO
        // colour/item row; old rows without it fall back to matrix quantities.
        final orderQty = firstOrderQty != 0 ? firstOrderQty : fallbackOrderQty;
        accumulator.orderQuantity += orderQty;
      }
    }

    return [
      for (final accumulator in rows.values)
        FabricReviewOrderBreakdownRow(
          colour: accumulator.colour.isEmpty
              ? 'Unspecified'
              : accumulator.colour,
          quantitiesBySize: {
            for (final size in sizes)
              size: accumulator.quantitiesBySize[size] ?? 0,
          },
          orderQuantity: accumulator.orderQuantity,
        ),
    ];
  }
}

class _BreakdownAccumulator {
  final String colour;
  final Map<String, int> quantitiesBySize = {};
  int orderQuantity = 0;

  _BreakdownAccumulator({required this.colour});
}
