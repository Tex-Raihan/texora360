import '../model/cost_sheet/cost_sheet_model.dart';

/// One swatch tile in the Trim Card grid — a cost sheet line.
class TrimCardItem {
  final String usn;
  final String fabricName;

  /// The tile's labels, e.g. "Fabric USN: " / "Fabric Name: ".
  final String usnLabel;
  final String nameLabel;

  const TrimCardItem({
    required this.usn,
    required this.fabricName,
    this.usnLabel = 'Fabric USN: ',
    this.nameLabel = 'Fabric Name: ',
  });
}

/// The Trim Card page's summary bar: buyer/order counts plus the order's
/// style numbers, shown beside the QR code.
class TrimCardSummary {
  final String buyer;
  final String orderId;
  final int fabricCount;
  final int trimFabricCount;
  final int sewingTrimsCount;
  final int finishingTrimsCount;
  final int packingTrimsCount;
  final List<String> styles;
  final String qrCodeUrl;

  const TrimCardSummary({
    required this.buyer,
    required this.orderId,
    required this.fabricCount,
    required this.trimFabricCount,
    required this.sewingTrimsCount,
    required this.finishingTrimsCount,
    required this.packingTrimsCount,
    required this.styles,
    this.qrCodeUrl = '',
  });
}

const List<(String, String, String)> _trimCardSections = [
  (CostSheetCategory.fabric, 'Fabric', 'Fabric Name'),
  (CostSheetCategory.trim, 'Trim', 'Item Type'),
  (CostSheetCategory.packing, 'Packing', 'Item Type'),
  (CostSheetCategory.mis, 'Subcontracting', 'Item Type'),
  (CostSheetCategory.other, 'Other', 'Item Type'),
];

/// One cost sheet's Trim Card: the summary bar and a tile per line.
class TrimCardData {
  final TrimCardSummary summary;
  final List<TrimCardItem> items;

  const TrimCardData({required this.summary, required this.items});

  /// [qrCodeUrl] is what the QR code encodes — see [trimCardQrUrl].
  factory TrimCardData.fromOrderCostSheet(
    OrderCostSheet data, {
    required String qrCodeUrl,
  }) {
    final lines = [
      for (final line in data.costSheet?.items ?? const <CostSheetLine>[])
        if (!line.inRevisionLog) line,
    ];
    int countOf(String category) =>
        lines.where((l) => l.category == category).length;
    final trimCount = countOf(CostSheetCategory.trim);
    final packingCount = countOf(CostSheetCategory.packing);
    final orderNo = data.costSheet?.orderNo.trim() ?? '';
    final styleNum = data.orderBook.styleNum.trim();
    return TrimCardData(
      summary: TrimCardSummary(
        buyer: data.orderBook.buyerName.trim(),
        orderId: orderNo.isNotEmpty
            ? orderNo
            : data.costSheet?.id.toString() ?? '',
        fabricCount: countOf(CostSheetCategory.fabric),
        trimFabricCount: trimCount,
        // Stitching Trims are the sewing trims; Finishing & Packing Trims
        // are both the finishing and the packing trims (as on T&A).
        sewingTrimsCount: trimCount,
        finishingTrimsCount: packingCount,
        packingTrimsCount: packingCount,
        styles: [if (styleNum.isNotEmpty) styleNum],
        qrCodeUrl: qrCodeUrl,
      ),
      items: [
        for (final (category, section, nameLabel) in _trimCardSections)
          for (final line in lines)
            if (line.category == category)
              TrimCardItem(
                usn: line.usn.trim(),
                fabricName: line.itemName.trim().isNotEmpty
                    ? line.itemName.trim()
                    : line.itemType.trim(),
                usnLabel: '$section USN: ',
                nameLabel: '$nameLabel: ',
              ),
      ],
    );
  }
}

String trimCardQrUrl(int orderBookId, {Uri? base}) {
  final app = base ?? Uri.base;
  return '${app.origin}${app.path}#/dev/cost-sheet/details'
      '?orderBookId=$orderBookId';
}
