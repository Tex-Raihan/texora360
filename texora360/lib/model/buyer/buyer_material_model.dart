import 'buyer_json_helpers.dart';
import 'buyer_record_meta_model.dart';

/// The buyer's approval/nomination of a catalog material — the row a Cost
/// Sheet's material picker actually reads. materialId/nominatedSupplierId
/// point at the shared Material/Supplier tables. Mirrors
/// backend2/models/buyer.go's BuyerMaterial.
class BuyerMaterial {
  final BuyerRecordMeta meta;
  final int buyerId;
  final int materialId;
  final int? nominatedSupplierId;
  final double defaultPrice;
  final String currency;
  final String notes;
  final bool isActive;

  /// Free-text identity, used until the Materials List grid has real
  /// catalog pickers (see backend2/models/buyer.go's BuyerMaterial doc
  /// comment). materialName/supplierName duplicate what materialId/
  /// nominatedSupplierId would normally resolve to.
  final String materialName;
  final String department;
  final String itemCategory;
  final String subCategory;
  final String supplierName;

  /// Buyer-specific cert/test requirements for this material, when they
  /// differ from the material's own defaults.
  final List<String> certificateOverrides;
  final List<String> testRequirementOverrides;

  const BuyerMaterial({
    this.meta = const BuyerRecordMeta(),
    this.buyerId = 0,
    this.materialId = 0,
    this.nominatedSupplierId,
    this.defaultPrice = 0,
    this.currency = '',
    this.notes = '',
    this.isActive = true,
    this.materialName = '',
    this.department = '',
    this.itemCategory = '',
    this.subCategory = '',
    this.supplierName = '',
    this.certificateOverrides = const [],
    this.testRequirementOverrides = const [],
  });

  int get id => meta.id;

  factory BuyerMaterial.blank({int buyerId = 0}) =>
      BuyerMaterial(buyerId: buyerId);

  factory BuyerMaterial.fromJson(Map<String, dynamic> json) {
    return BuyerMaterial(
      meta: BuyerRecordMeta.fromJson(json),
      buyerId: buyerIntFrom(json['buyerId']),
      materialId: buyerIntFrom(json['materialId']),
      nominatedSupplierId: json['nominatedSupplierId'] == null
          ? null
          : buyerIntFrom(json['nominatedSupplierId']),
      defaultPrice: buyerDoubleFrom(json['defaultPrice']),
      currency: json['currency'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
      isActive: json['isActive'] as bool? ?? true,
      materialName: json['materialName'] as String? ?? '',
      department: json['department'] as String? ?? '',
      itemCategory: json['itemCategory'] as String? ?? '',
      subCategory: json['subCategory'] as String? ?? '',
      supplierName: json['supplierName'] as String? ?? '',
      certificateOverrides: buyerStringListFrom(json['certificateOverrides']),
      testRequirementOverrides: buyerStringListFrom(
        json['testRequirementOverrides'],
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'materialId': materialId,
    if (nominatedSupplierId != null) 'nominatedSupplierId': nominatedSupplierId,
    'defaultPrice': defaultPrice,
    'currency': currency,
    'notes': notes,
    'isActive': isActive,
    'materialName': materialName,
    'department': department,
    'itemCategory': itemCategory,
    'subCategory': subCategory,
    'supplierName': supplierName,
    'certificateOverrides': certificateOverrides,
    'testRequirementOverrides': testRequirementOverrides,
  };

  BuyerMaterial copyWith({
    BuyerRecordMeta? meta,
    int? buyerId,
    int? materialId,
    int? nominatedSupplierId,
    double? defaultPrice,
    String? currency,
    String? notes,
    bool? isActive,
    String? materialName,
    String? department,
    String? itemCategory,
    String? subCategory,
    String? supplierName,
    List<String>? certificateOverrides,
    List<String>? testRequirementOverrides,
  }) {
    return BuyerMaterial(
      meta: meta ?? this.meta,
      buyerId: buyerId ?? this.buyerId,
      materialId: materialId ?? this.materialId,
      nominatedSupplierId: nominatedSupplierId ?? this.nominatedSupplierId,
      defaultPrice: defaultPrice ?? this.defaultPrice,
      currency: currency ?? this.currency,
      notes: notes ?? this.notes,
      isActive: isActive ?? this.isActive,
      materialName: materialName ?? this.materialName,
      department: department ?? this.department,
      itemCategory: itemCategory ?? this.itemCategory,
      subCategory: subCategory ?? this.subCategory,
      supplierName: supplierName ?? this.supplierName,
      certificateOverrides: certificateOverrides ?? this.certificateOverrides,
      testRequirementOverrides:
          testRequirementOverrides ?? this.testRequirementOverrides,
    );
  }
}
