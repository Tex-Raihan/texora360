import '../buyer/buyer_json_helpers.dart';
import 'supplier_model.dart';

/// One buyer's Nominated items row naming the supplier (#1853d), as GET
/// /suppliers/:id/buyer-nominations lists it: the same row the buyer's
/// profile shows.
class SupplierBuyerNomination {
  final int nominationId;
  final int buyerId;
  final String buyerCode;
  final String buyerName;

  /// Item / process: a category, a material group or ALL.
  final String itemCategory;

  /// One of the buyer's brands; empty for all of them.
  final String brand;
  final double costPerUnit;
  final String currency;

  /// yyyy-MM-dd, empty when open-ended.
  final String validityDate;
  final String evidenceUrl;
  final String verificationStatus;
  final bool expired;

  /// 'single' (the buyer nominates only this supplier for the item and
  /// brand), 'multiple', or '' when the row nominates no one.
  final String nominationType;

  /// How many suppliers the buyer nominates for the item and brand.
  final int supplierCount;

  const SupplierBuyerNomination({
    this.nominationId = 0,
    this.buyerId = 0,
    this.buyerCode = '',
    this.buyerName = '',
    this.itemCategory = '',
    this.brand = '',
    this.costPerUnit = 0,
    this.currency = '',
    this.validityDate = '',
    this.evidenceUrl = '',
    this.verificationStatus = '',
    this.expired = false,
    this.nominationType = '',
    this.supplierCount = 0,
  });

  factory SupplierBuyerNomination.fromJson(Map<String, dynamic> json) =>
      SupplierBuyerNomination(
        nominationId: buyerIntFrom(json['nominationId']),
        buyerId: buyerIntFrom(json['buyerId']),
        buyerCode: json['buyerCode'] as String? ?? '',
        buyerName: json['buyerName'] as String? ?? '',
        itemCategory: json['itemCategory'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        costPerUnit: buyerDoubleFrom(json['costPerUnit']),
        currency: json['currency'] as String? ?? '',
        validityDate: json['validityDate'] as String? ?? '',
        evidenceUrl: json['evidenceUrl'] as String? ?? '',
        verificationStatus: json['verificationStatus'] as String? ?? '',
        expired: json['expired'] as bool? ?? false,
        nominationType: json['nominationType'] as String? ?? '',
        supplierCount: buyerIntFrom(json['supplierCount']),
      );
}

/// A supplier's nominations: the buyers' rows naming it, and the ones it
/// declared itself (free text, not linked to a buyer yet).
class SupplierBuyerNominations {
  final List<SupplierBuyerNomination> nominations;
  final List<SupplierNomination> declared;

  const SupplierBuyerNominations({
    this.nominations = const [],
    this.declared = const [],
  });

  factory SupplierBuyerNominations.fromJson(Map<String, dynamic> json) =>
      SupplierBuyerNominations(
        nominations: [
          for (final e in json['nominations'] as List? ?? const [])
            SupplierBuyerNomination.fromJson(e as Map<String, dynamic>),
        ],
        declared: [
          for (final e in json['declared'] as List? ?? const [])
            SupplierNomination.fromJson(e as Map<String, dynamic>),
        ],
      );
}

/// One row the supplier page saves with PUT
/// /suppliers/:id/buyer-nominations.
class SupplierBuyerNominationInput {
  /// The stored row kept; 0 adds one.
  final int nominationId;
  final int buyerId;
  final String itemCategory;
  final String brand;
  final double costPerUnit;
  final String currency;
  final String validityDate;
  final String evidenceUrl;

  /// The supplier-declared nomination this row links to the buyer; 0 for
  /// none.
  final int declaredId;

  const SupplierBuyerNominationInput({
    this.nominationId = 0,
    required this.buyerId,
    required this.itemCategory,
    this.brand = '',
    this.costPerUnit = 0,
    this.currency = '',
    this.validityDate = '',
    this.evidenceUrl = '',
    this.declaredId = 0,
  });

  Map<String, dynamic> toJson() => {
    if (nominationId != 0) 'nominationId': nominationId,
    'buyerId': buyerId,
    'itemCategory': itemCategory,
    'brand': brand,
    'costPerUnit': costPerUnit,
    'currency': currency,
    'validityDate': validityDate,
    'evidenceUrl': evidenceUrl,
    if (declaredId != 0) 'declaredId': declaredId,
  };
}
