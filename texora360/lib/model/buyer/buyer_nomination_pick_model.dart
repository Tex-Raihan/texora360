/// One answer of GET /buyers/:id/nomination-picks (#1853): what the buyer's
/// Nominated items say for a cost sheet line of [section] and [category].
/// Single: one nominated supplier ([supplierId], [supplierName]); multiple
/// (#1853f): several ([suppliers]), of which the merchandiser picks one.
class BuyerNominationPick {
  final String section;
  final String category;

  /// 'single', 'multiple', or '' when no nomination covers the line.
  final String type;
  final int nominationId;
  final int supplierId;
  final String supplierName;

  /// Every supplier nominated for the line (the one, when single).
  final List<BuyerNominationCandidate> suppliers;

  const BuyerNominationPick({
    this.section = '',
    this.category = '',
    this.type = '',
    this.nominationId = 0,
    this.supplierId = 0,
    this.supplierName = '',
    this.suppliers = const [],
  });

  /// Whether a single supplier was picked.
  bool get picked => supplierId != 0;

  /// Whether several suppliers are nominated for the line.
  bool get isMultiple => type == 'multiple' && suppliers.length > 1;

  /// Whether any nomination covers the line.
  bool get nominated => picked || isMultiple;

  factory BuyerNominationPick.fromJson(Map<String, dynamic> json) =>
      BuyerNominationPick(
        section: json['section'] as String? ?? '',
        category: json['category'] as String? ?? '',
        type: json['type'] as String? ?? '',
        nominationId: (json['nominationId'] as num?)?.toInt() ?? 0,
        supplierId: (json['supplierId'] as num?)?.toInt() ?? 0,
        supplierName: json['supplierName'] as String? ?? '',
        suppliers: [
          for (final s in json['suppliers'] as List? ?? const [])
            BuyerNominationCandidate.fromJson(s as Map<String, dynamic>),
        ],
      );
}

/// One supplier a line's nominations name.
class BuyerNominationCandidate {
  final int nominationId;
  final int supplierId;
  final String supplierName;

  const BuyerNominationCandidate({
    this.nominationId = 0,
    this.supplierId = 0,
    this.supplierName = '',
  });

  factory BuyerNominationCandidate.fromJson(Map<String, dynamic> json) =>
      BuyerNominationCandidate(
        nominationId: (json['nominationId'] as num?)?.toInt() ?? 0,
        supplierId: (json['supplierId'] as num?)?.toInt() ?? 0,
        supplierName: json['supplierName'] as String? ?? '',
      );
}
