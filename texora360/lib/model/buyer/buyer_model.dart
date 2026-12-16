import 'buyer_audit_compliance_model.dart';
import 'buyer_bank_info_model.dart';
import 'buyer_brand_model.dart';
import 'buyer_business_info_model.dart';
import 'buyer_documents_model.dart';
import 'buyer_json_helpers.dart';
import 'buyer_material_model.dart';
import 'buyer_record_meta_model.dart';
import 'buyer_sample_detail_model.dart';
import 'buyer_settings_model.dart';
import 'buyer_shipping_destination_model.dart';
import 'buyer_size_list_model.dart';

/// The Buyer master record. Every child grid hangs off this buyer's id,
/// same shape as backend2/models/buyer.go's Buyer struct — see that file's
/// doc comment for why each part is a single embedded block (Documents,
/// Settings) vs. a repeating grid (Brands, BankInfo, ...).
class Buyer {
  final BuyerRecordMeta meta;

  // Identity / searchable fields.
  final String buyerName;
  final String contactPersonName;
  final String email;
  final String phoneNumber;
  final String website;
  final String buyerGroup;
  final String country;
  final String region;
  final String hqAddress;
  final String brand;
  final String buyerPictureUrl;

  /// label: free-text tag on the buyer — a plain top-level column on
  /// backend2's buyers table. The Commercial & Finance value lives on
  /// [settings] instead (BuyerSettings.commercialFinance).
  final String label;

  // status: buyerDraftStatus or buyerAddStatus — every status code in the
  // app lives in lib/model/status/statusmap.dart.
  final String status;

  /// e.g. ["BSCI", "SEDEX", "GRS"] — the chip-select on the buyer form.
  final List<String> requiredCertificates;

  final BuyerDocuments documents;
  final BuyerSettings settings;

  // Repeating grids.
  final List<BuyerBrand> brands;
  final List<BuyerBusinessInfo> businessInfo;
  final List<BuyerBankInfo> bankInfo;
  final List<BuyerShippingDestination> shippingDestinations;
  final List<BuyerSampleDetail> sampleDetails;
  final List<BuyerAuditCompliance> auditCompliance;
  final List<BuyerSizeList> sizeList;
  final List<BuyerMaterial> materials;

  const Buyer({
    this.meta = const BuyerRecordMeta(),
    this.buyerName = '',
    this.contactPersonName = '',
    this.email = '',
    this.phoneNumber = '',
    this.website = '',
    this.buyerGroup = '',
    this.country = '',
    this.region = '',
    this.hqAddress = '',
    this.brand = '',
    this.buyerPictureUrl = '',
    this.label = '',
    this.status = '',
    this.requiredCertificates = const [],
    this.documents = const BuyerDocuments(),
    this.settings = const BuyerSettings(),
    this.brands = const [],
    this.businessInfo = const [],
    this.bankInfo = const [],
    this.shippingDestinations = const [],
    this.sampleDetails = const [],
    this.auditCompliance = const [],
    this.sizeList = const [],
    this.materials = const [],
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  /// A blank buyer for the "Add Buyer" form — id 0, every grid empty.
  factory Buyer.blank() => const Buyer();

  /// [value] when it is a JSON object, otherwise null. The backend now sends
  /// `documents` as a list of document rows rather than the old map of six
  /// URLs, so a non-map value falls back to the empty defaults.
  static Map<String, dynamic>? _mapOrNull(Object? value) =>
      value is Map<String, dynamic> ? value : null;

  factory Buyer.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) {
      final raw = json[key] as List?;
      if (raw == null) return <T>[];
      return raw.map((e) => parse(e as Map<String, dynamic>)).toList();
    }

    return Buyer(
      meta: BuyerRecordMeta.fromJson(json),
      buyerName: json['buyerName'] as String? ?? '',
      contactPersonName: json['contactPersonName'] as String? ?? '',
      email: json['email'] as String? ?? '',
      phoneNumber: json['phoneNumber'] as String? ?? '',
      website: json['website'] as String? ?? '',
      buyerGroup: json['buyerGroup'] as String? ?? '',
      country: json['country'] as String? ?? '',
      region: json['region'] as String? ?? '',
      hqAddress: json['hqAddress'] as String? ?? '',
      brand: json['brand'] as String? ?? '',
      buyerPictureUrl: json['buyerPictureUrl'] as String? ?? '',
      label: json['label'] as String? ?? '',
      status: json['status'] as String? ?? '',
      requiredCertificates: buyerStringListFrom(json['requiredCertificates']),
      documents: BuyerDocuments.fromJson(_mapOrNull(json['documents'])),
      settings: BuyerSettings.fromJson(_mapOrNull(json['settings'])),
      brands: list('brands', BuyerBrand.fromJson),
      businessInfo: list('businessInfo', BuyerBusinessInfo.fromJson),
      bankInfo: list('bankInfo', BuyerBankInfo.fromJson),
      shippingDestinations: list(
        'shippingDestinations',
        BuyerShippingDestination.fromJson,
      ),
      sampleDetails: list('sampleDetails', BuyerSampleDetail.fromJson),
      auditCompliance: list('auditCompliance', BuyerAuditCompliance.fromJson),
      sizeList: list('sizeList', BuyerSizeList.fromJson),
      materials: list('materials', BuyerMaterial.fromJson),
    );
  }

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerName': buyerName,
    'contactPersonName': contactPersonName,
    'email': email,
    'phoneNumber': phoneNumber,
    'website': website,
    'buyerGroup': buyerGroup,
    'country': country,
    'region': region,
    'hqAddress': hqAddress,
    'brand': brand,
    'buyerPictureUrl': buyerPictureUrl,
    'label': label,
    'status': status,
    'requiredCertificates': requiredCertificates,
    'documents': documents.toJson(),
    'settings': settings.toJson(),
    'brands': brands.map((e) => e.toJson()).toList(),
    'businessInfo': businessInfo.map((e) => e.toJson()).toList(),
    'bankInfo': bankInfo.map((e) => e.toJson()).toList(),
    'shippingDestinations': shippingDestinations
        .map((e) => e.toJson())
        .toList(),
    'sampleDetails': sampleDetails.map((e) => e.toJson()).toList(),
    'auditCompliance': auditCompliance.map((e) => e.toJson()).toList(),
    'sizeList': sizeList.map((e) => e.toJson()).toList(),
    'materials': materials.map((e) => e.toJson()).toList(),
  };

  Buyer copyWith({
    BuyerRecordMeta? meta,
    String? buyerName,
    String? contactPersonName,
    String? email,
    String? phoneNumber,
    String? website,
    String? buyerGroup,
    String? country,
    String? region,
    String? hqAddress,
    String? brand,
    String? buyerPictureUrl,
    String? label,
    String? status,
    List<String>? requiredCertificates,
    BuyerDocuments? documents,
    BuyerSettings? settings,
    List<BuyerBrand>? brands,
    List<BuyerBusinessInfo>? businessInfo,
    List<BuyerBankInfo>? bankInfo,
    List<BuyerShippingDestination>? shippingDestinations,
    List<BuyerSampleDetail>? sampleDetails,
    List<BuyerAuditCompliance>? auditCompliance,
    List<BuyerSizeList>? sizeList,
    List<BuyerMaterial>? materials,
  }) {
    return Buyer(
      meta: meta ?? this.meta,
      buyerName: buyerName ?? this.buyerName,
      contactPersonName: contactPersonName ?? this.contactPersonName,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      website: website ?? this.website,
      buyerGroup: buyerGroup ?? this.buyerGroup,
      country: country ?? this.country,
      region: region ?? this.region,
      hqAddress: hqAddress ?? this.hqAddress,
      brand: brand ?? this.brand,
      buyerPictureUrl: buyerPictureUrl ?? this.buyerPictureUrl,
      label: label ?? this.label,
      status: status ?? this.status,
      requiredCertificates: requiredCertificates ?? this.requiredCertificates,
      documents: documents ?? this.documents,
      settings: settings ?? this.settings,
      brands: brands ?? this.brands,
      businessInfo: businessInfo ?? this.businessInfo,
      bankInfo: bankInfo ?? this.bankInfo,
      shippingDestinations: shippingDestinations ?? this.shippingDestinations,
      sampleDetails: sampleDetails ?? this.sampleDetails,
      auditCompliance: auditCompliance ?? this.auditCompliance,
      sizeList: sizeList ?? this.sizeList,
      materials: materials ?? this.materials,
    );
  }
}

/// One failed field from backend2's validator — mirrors
/// backend2/models/validation.go's FieldValidationError ({"field", "tag",
/// "message"}), e.g. {"field": "buyerName", "tag": "required", "message":
/// "buyerName is required"}. Sent back as a JSON array under "errors" on a
/// 422 response (see backend2/models/validation.go's
/// ValidationErrors.Errors) — not a map.
class BuyerFieldError {
  final String field;
  final String tag;
  final String message;

  const BuyerFieldError({
    required this.field,
    required this.tag,
    required this.message,
  });

  factory BuyerFieldError.fromJson(Map<String, dynamic> json) =>
      BuyerFieldError(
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
