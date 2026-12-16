/// Placeholder awarded-list data shared by the list page and the details
/// page, so the details page can look up one bid by its id.
/// TODO: replace with the awarded-list / awarded-details API.

const awardedFactories = ['Factory 1', 'Factory 2', 'Factory 3'];

/// 1234.5 -> "1,234.50" (decimals: 4 -> "1,234.5000")
String formatMoney(double value, [int decimals = 6]) {
  final parts = value.abs().toStringAsFixed(decimals).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => ',',
  );
  return '$whole.${parts[1]}';
}

class AwardedSupplier {
  final int rank;
  final bool isApproved; // OAS: true = blue check, false = red cross
  final String supplier;
  final double bidPrice;
  final double negotiatedPrice;
  final double? approvedPrice;
  final double? approvedValue;
  final double? pnl;
  final double? pnlPercent;
  final String offerDate;
  final double rating;
  final int comments;

  const AwardedSupplier({
    required this.rank,
    required this.isApproved,
    required this.supplier,
    required this.bidPrice,
    required this.negotiatedPrice,
    this.approvedPrice,
    this.approvedValue,
    this.pnl,
    this.pnlPercent,
    required this.offerDate,
    required this.rating,
    required this.comments,
  });
}

class AwardedBid {
  // ── List-page fields ──
  final String bidId;
  final String type;
  final String sourceType;
  final String itemName;

  /// Either a supplier name or a count of approved suppliers.
  final String approvedSupplier;
  final double totalCsValue;
  final double totalBidValue;
  final double totalSavedValue;
  final String approveBy;
  final String factory;

  // ── Details-page fields ──
  final String itemCategory;
  final String description;
  final String requiredQty;
  final double approvedPrice;
  final int csNumberCovered;
  final String status;
  final List<AwardedSupplier> suppliers;

  const AwardedBid({
    required this.bidId,
    required this.type,
    required this.sourceType,
    required this.itemName,
    required this.approvedSupplier,
    required this.totalCsValue,
    required this.totalBidValue,
    required this.totalSavedValue,
    required this.approveBy,
    required this.factory,
    required this.itemCategory,
    required this.description,
    required this.requiredQty,
    required this.approvedPrice,
    required this.csNumberCovered,
    required this.status,
    required this.suppliers,
  });

  /// Only a nominated bid's source type is a link; "Non-nomination" is text.
  bool get isNominated => sourceType.startsWith('Nomination');

  /// "Non-nomination" -> "Non-Nominated", "Nomination (M)" -> "Nominated".
  String get sourceLabel => isNominated ? 'Nominated' : 'Non-Nominated';

  double get pnlPercent =>
      totalCsValue == 0 ? 0 : totalSavedValue / totalCsValue * 100;
}

/// Looks one bid up by its id (the `?no=` value).
///
/// The list page now shows real bids (BE-xxxx), but the details page still
/// runs on this placeholder data, so an id that isn't a placeholder one opens
/// the first placeholder bid instead of "not found".
/// TODO: remove the fallback when the details page loads the real bid.
AwardedBid? findAwardedBid(String id) {
  for (final bid in awardedBids) {
    if (bid.bidId == id) return bid;
  }
  return awardedBids.isEmpty ? null : awardedBids.first;
}

// First 20 rows copied from the design:
// [sourceType, itemName, approvedSupplier, csValue, bidValue, savedValue]
const _seed = <List<Object>>[
  ['Non-nomination', 'Non-Woven Interlining', 'Fabrics Inc.', 57547.54, 52547.54, 5000.0],
  ['Nomination (M)', 'Woven Fabric', '4', 76234.0, 68234.0, 8000.0],
  ['Non-nomination', 'Silk Blend', 'Etasia Interlinings Ltd.', 45000.0, 40000.0, 5000.0],
  ['Nomination (M)', 'Cotton Twill', '2', 90000.0, 85000.0, 5000.0],
  ['Non-nomination', 'Polyester Fabric', '5', 55600.0, 50600.0, 5000.0],
  ['Nomination (M)', 'Linen Blend', '4', 30000.0, 28000.0, 2000.0],
  ['Non-nomination', 'Rayon Fabric', '2', 63478.0, 60478.0, 3000.0],
  ['Nomination (M)', 'Canvas Material', 'Tropical Fabrics Inc.', 80500.0, 75500.0, 5000.0],
  ['Non-nomination', 'Denim Fabric', '4', 120000.0, 115000.0, 5000.0],
  ['Nomination (M)', 'Satin Material', '4', 50000.0, 45000.0, 5000.0],
  ['Non-nomination', 'Taffeta Fabric', 'Etasia Interlinings Ltd.', 58700.0, 53700.0, 5000.0],
  ['Nomination (M)', 'Velvet Fabric', 'Interlinings Ltd.', 49300.0, 45300.0, 4000.0],
  ['Non-nomination', 'Tweed Fabric', 'Tropical Fabrics Inc.', 67800.0, 63800.0, 4000.0],
  ['Nomination (M)', 'Brocade Fabric', '7', 94900.0, 90000.0, 4900.0],
  ['Non-nomination', 'Georgette Fabric', '2', 65000.0, 60000.0, 5000.0],
  ['Nomination (M)', 'Silk Fabric', '3', 75000.0, 70000.0, 5000.0],
  ['Non-nomination', 'Cotton Fabric', '4', 50000.0, 45000.0, 5000.0],
  ['Nomination (M)', 'Linen Fabric', '5', 85000.0, 80000.0, 5000.0],
  ['Non-nomination', 'Wool Fabric', '3', 90000.0, 85000.0, 5000.0],
  ['Nomination (M)', 'Polyester Fabric', '2', 55000.0, 50000.0, 5000.0],
];

// [itemCategory, description, requiredQty, approvedPrice]
const _detailSeed = <List<Object>>[
  ['Stitching Trim', 'Yarn Count -150D / 288F Anti-pill both sides brushed 220 GSM', '80,856.80 PCs', 0.03],
  ['Fabric', '100% Cotton Twill, 180 GSM, pre-washed finish', '12,000.00 MTR', 1.25],
  ['Interlining', 'Non-woven fusible interlining, 60 GSM, soft hand', '45,500.00 MTR', 0.45],
  ['Packaging', 'Poly bag with self-adhesive strip, 30 x 40 cm', '120,000.00 PCs', 0.02],
  ['Label', 'Woven main label, satin finish, heat-cut edges', '95,250.00 PCs', 0.08],
];

const _supplierNames = [
  'Etasia Interlinings Ltd.',
  'Fabrico Textiles Co.',
  'EcoWeave Fabrics',
  'Textile Innovations Inc.',
  'Sustainable Yarn Co.',
  'Premium Fabrics Ltd.',
  'Innovative Threads Inc.',
  'Classic Textiles Co.',
  'Advanced Fabric Solutions',
  'Textile Excellence Group',
];

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Different suppliers / prices per bid, so every details page looks distinct.
List<AwardedSupplier> _suppliersFor(int i) {
  final count = 5 + i % 6; // 5..10 suppliers
  return List.generate(count, (k) {
    final bid = 0.02 + ((i + k * 3) % 9) * 0.0025;
    final negotiated = bid * 0.9;
    final approved = k == 0 || (k == 4 && i.isOdd);
    final approvedValue = 2500.0 - k * 250;
    final day = (1 + (i * 3 + k * 5) % 28).toString().padLeft(2, '0');
    final month = _months[(i + k) % 12];
    return AwardedSupplier(
      rank: k + 1,
      isApproved: approved,
      supplier: _supplierNames[(i + k) % _supplierNames.length],
      bidPrice: bid,
      negotiatedPrice: negotiated,
      approvedPrice: approved ? negotiated : null,
      approvedValue: approved ? approvedValue : null,
      pnl: approved ? -approvedValue : null,
      pnlPercent: approved ? -(20.0 - k * 3) : null,
      offerDate: '$day $month ${2026 + (i + k) % 2}',
      rating: 4.0 + ((i + k * 7) % 10) / 10,
      comments: k == 3 ? 0 : 5 + (i + k) % 8,
    );
  });
}

/// The 20 design rows, repeated with new ids up to 100 so the 5 pages in the
/// design exist.
final List<AwardedBid> awardedBids = List.generate(100, (i) {
  final n = (i + 1).toString().padLeft(3, '0');
  final s = _seed[i % _seed.length];
  final d = _detailSeed[i % _detailSeed.length];
  return AwardedBid(
    bidId: 'BID-$n',
    type: 'GR-$n',
    sourceType: s[0] as String,
    itemName: s[1] as String,
    approvedSupplier: s[2] as String,
    totalCsValue: s[3] as double,
    totalBidValue: s[4] as double,
    totalSavedValue: s[5] as double,
    approveBy: 'CEO',
    factory: awardedFactories[i % awardedFactories.length],
    itemCategory: d[0] as String,
    description: d[1] as String,
    requiredQty: d[2] as String,
    approvedPrice: d[3] as double,
    csNumberCovered: 5 + i % 8,
    status: 'Approved',
    suppliers: _suppliersFor(i),
  );
});