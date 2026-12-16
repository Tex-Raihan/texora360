import '../buyer/buyer.dart';

/// The Supplier Documents section's ten fixed upload slots, in the order the
/// Add Supplier page lays them out. [jsonKey] is the field name on
/// backend2's SupplierDocuments.
enum SupplierDocumentSlot {
  tradeLicense('tradeLicenseUrl', 'Trade License'),
  tinCertificate('tinCertificateUrl', 'TIN Certificate'),
  binVatCertificate(
    'binVatCertificateUrl',
    'BIN/VAT Registration Certificate.',
  ),
  ircCertificate('ircCertificateUrl', 'IRC Certificate'),
  generalBondLicense(
    'generalBondLicenseUrl',
    'General Bond License (if applicable)',
  ),
  itemCatalog('itemCatalogUrl', 'Item List & catalog'),
  bankCertificate('bankCertificateUrl', 'Bank Certificate'),
  agreement('agreementUrl', 'Agreement'),
  factoryAudit('factoryAuditUrl', 'Factory Audit'),
  businessProfile('businessProfileUrl', 'Upload Supplier business profile');

  final String jsonKey;
  final String label;

  const SupplierDocumentSlot(this.jsonKey, this.label);

  /// Only the Trade License is required.
  bool get isRequired => this == SupplierDocumentSlot.tradeLicense;
}

/// Hosted URL per upload slot (absent until something is uploaded) — mirrors
/// backend2/models/supplier.go's SupplierDocuments.
class SupplierDocuments {
  final Map<SupplierDocumentSlot, String> urls;

  const SupplierDocuments([this.urls = const {}]);

  factory SupplierDocuments.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SupplierDocuments();
    return SupplierDocuments({
      for (final slot in SupplierDocumentSlot.values)
        if ((json[slot.jsonKey] as String? ?? '').isNotEmpty)
          slot: json[slot.jsonKey] as String,
    });
  }

  Map<String, dynamic> toJson() => {
    for (final slot in SupplierDocumentSlot.values) slot.jsonKey: urlFor(slot),
  };

  String urlFor(SupplierDocumentSlot slot) => urls[slot] ?? '';
}

/// Payment Information block — mirrors backend2's SupplierPayment.
class SupplierPayment {
  final String paymentTerms;
  final int creditDays;
  final double creditLimit;
  final String currency;

  const SupplierPayment({
    this.paymentTerms = '',
    this.creditDays = 0,
    this.creditLimit = 0,
    this.currency = '',
  });

  factory SupplierPayment.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SupplierPayment();
    return SupplierPayment(
      paymentTerms: json['paymentTerms'] as String? ?? '',
      creditDays: buyerIntFrom(json['creditDays']),
      creditLimit: buyerDoubleFrom(json['creditLimit']),
      currency: json['currency'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'paymentTerms': paymentTerms,
    'creditDays': creditDays,
    'creditLimit': creditLimit,
    'currency': currency,
  };
}

/// Bank Information block (one account) — mirrors backend2's SupplierBank.
class SupplierBank {
  final String bankName;
  final String branchName;
  final String accountHolderName;
  final String accountNumber;
  final String swiftCode;
  final String bankCountry;
  final String currency;

  const SupplierBank({
    this.bankName = '',
    this.branchName = '',
    this.accountHolderName = '',
    this.accountNumber = '',
    this.swiftCode = '',
    this.bankCountry = '',
    this.currency = '',
  });

  factory SupplierBank.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SupplierBank();
    return SupplierBank(
      bankName: json['bankName'] as String? ?? '',
      branchName: json['branchName'] as String? ?? '',
      accountHolderName: json['accountHolderName'] as String? ?? '',
      accountNumber: json['accountNumber'] as String? ?? '',
      swiftCode: json['swiftCode'] as String? ?? '',
      bankCountry: json['bankCountry'] as String? ?? '',
      currency: json['currency'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'bankName': bankName,
    'branchName': branchName,
    'accountHolderName': accountHolderName,
    'accountNumber': accountNumber,
    'swiftCode': swiftCode,
    'bankCountry': bankCountry,
    'currency': currency,
  };
}

/// Business Configuration grid rows — mirrors SupplierBusinessConfig.
class SupplierBusinessConfig {
  final BuyerRecordMeta meta;
  final int supplierId;
  final String itemCategory;
  final String itemSubCategory;

  /// One type within the sub-category (Rib, Woven …); empty means any type.
  final String itemType;
  final String itemName;
  final int monthlyCapacityQty;

  /// Unit of [monthlyCapacityQty] (cost sheet unit of measure); '' if none.
  final String unit;

  const SupplierBusinessConfig({
    this.meta = const BuyerRecordMeta(),
    this.supplierId = 0,
    this.itemCategory = '',
    this.itemSubCategory = '',
    this.itemType = '',
    this.itemName = '',
    this.monthlyCapacityQty = 0,
    this.unit = '',
  });

  factory SupplierBusinessConfig.fromJson(Map<String, dynamic> json) {
    return SupplierBusinessConfig(
      meta: BuyerRecordMeta.fromJson(json),
      supplierId: buyerIntFrom(json['supplierId']),
      itemCategory: json['itemCategory'] as String? ?? '',
      itemSubCategory: json['itemSubCategory'] as String? ?? '',
      itemType: json['itemType'] as String? ?? '',
      itemName: json['itemName'] as String? ?? '',
      monthlyCapacityQty: buyerIntFrom(json['monthlyCapacityQty']),
      unit: json['unit'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'supplierId': supplierId,
    'itemCategory': itemCategory,
    'itemSubCategory': itemSubCategory,
    'itemType': itemType,
    'itemName': itemName,
    'monthlyCapacityQty': monthlyCapacityQty,
    'unit': unit,
  };
}

/// Certification grid rows — mirrors SupplierCertification. [expiryDate] is
/// an ISO date-only string (yyyy-MM-dd) or ''.
class SupplierCertification {
  final BuyerRecordMeta meta;
  final int supplierId;
  final String certificateName;
  final String expiryDate;
  final String certificateFileUrl;

  const SupplierCertification({
    this.meta = const BuyerRecordMeta(),
    this.supplierId = 0,
    this.certificateName = '',
    this.expiryDate = '',
    this.certificateFileUrl = '',
  });

  factory SupplierCertification.fromJson(Map<String, dynamic> json) {
    return SupplierCertification(
      meta: BuyerRecordMeta.fromJson(json),
      supplierId: buyerIntFrom(json['supplierId']),
      certificateName: json['certificateName'] as String? ?? '',
      expiryDate: json['expiryDate'] as String? ?? '',
      certificateFileUrl: json['certificateFileUrl'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'supplierId': supplierId,
    'certificateName': certificateName,
    'expiryDate': expiryDate,
    'certificateFileUrl': certificateFileUrl,
  };
}

/// Nomination Configuration grid rows — mirrors SupplierNomination.
class SupplierNomination {
  final BuyerRecordMeta meta;
  final int supplierId;
  final String productCategory;
  final String productSubCategory;
  final String buyerName;
  final String brand;
  final String nominationLetterUrl;
  final String nominationValidityDate;

  const SupplierNomination({
    this.meta = const BuyerRecordMeta(),
    this.supplierId = 0,
    this.productCategory = '',
    this.productSubCategory = '',
    this.buyerName = '',
    this.brand = '',
    this.nominationLetterUrl = '',
    this.nominationValidityDate = '',
  });

  factory SupplierNomination.fromJson(Map<String, dynamic> json) {
    return SupplierNomination(
      meta: BuyerRecordMeta.fromJson(json),
      supplierId: buyerIntFrom(json['supplierId']),
      productCategory: json['productCategory'] as String? ?? '',
      productSubCategory: json['productSubCategory'] as String? ?? '',
      buyerName: json['buyerName'] as String? ?? '',
      brand: json['brand'] as String? ?? '',
      nominationLetterUrl: json['nominationLetterUrl'] as String? ?? '',
      nominationValidityDate: json['nominationValidityDate'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'supplierId': supplierId,
    'productCategory': productCategory,
    'productSubCategory': productSubCategory,
    'buyerName': buyerName,
    'brand': brand,
    'nominationLetterUrl': nominationLetterUrl,
    'nominationValidityDate': nominationValidityDate,
  };
}

/// The lightweight row for the Suppliers List page — mirrors backend2/dto/
/// supplier.go's SupplierSummaryDTO.
class SupplierSummary {
  final int id;
  final int version;
  final String supplierName;
  final String email;
  final String phoneNumber;
  final int employeeCount;
  final String country;
  final String factoryType;
  final String supplierType;
  final List<String> itemCategories;
  final List<String> itemSubCategories;

  /// One of the supplier workflow statuses in statusmap.dart.
  final String status;

  const SupplierSummary({
    required this.id,
    this.version = 1,
    this.supplierName = '',
    this.email = '',
    this.phoneNumber = '',
    this.employeeCount = 0,
    this.country = '',
    this.factoryType = '',
    this.supplierType = '',
    this.itemCategories = const [],
    this.itemSubCategories = const [],
    this.status = '',
  });

  factory SupplierSummary.fromJson(Map<String, dynamic> json) =>
      SupplierSummary(
        id: buyerIntFrom(json['id']),
        version: buyerIntFrom(json['version'], 1),
        supplierName: json['supplierName'] as String? ?? '',
        email: json['email'] as String? ?? '',
        phoneNumber: json['phoneNumber'] as String? ?? '',
        employeeCount: buyerIntFrom(json['employeeCount']),
        country: json['country'] as String? ?? '',
        factoryType: json['factoryType'] as String? ?? '',
        supplierType: json['supplierType'] as String? ?? '',
        itemCategories: List<String>.from(json['itemCategories'] ?? const []),
        itemSubCategories: List<String>.from(
          json['itemSubCategories'] ?? const [],
        ),
        status: json['status'] as String? ?? '',
      );

  bool get isExternal => supplierType == 'external';
}

/// The Supplier master record behind the Add Supplier page — same shape as
/// backend2/models/supplier.go's Supplier: General Information as plain
/// fields, Payment/Bank/Documents as single embedded blocks, and the three
/// repeating grids (Business Configuration, Certification, Nomination).
class Supplier {
  final BuyerRecordMeta meta;

  // General Information.
  final String supplierName;
  final String email;
  final String phoneCountryCode;
  final String phoneNumber;
  final String website;
  final int employeeCount;
  final String country;
  final String city;
  final String factoryType;
  final int yearEstablished;
  final String address;

  /// One of the supplier workflow statuses in statusmap.dart.
  final String status;

  /// 'internal' (staff-added) or 'external' (signed up through the supplier
  /// portal). Read-only: backend2 keeps it, and the review fields below,
  /// server-side, so they are never sent back.
  final String supplierType;

  /// The reviewer's reason from the last rejection ('' otherwise).
  final String rejectionReason;

  /// When the supplier was last submitted for review, and when a reviewer
  /// last approved/rejected it (null until then). Read-only, like
  /// [rejectionReason]: backend2 keeps them on a staff edit.
  final DateTime? submittedAt;
  final DateTime? reviewedAt;

  /// The approval trail: who (name + role) checked the supplier and sent it
  /// for approval, and who approved it. Read-only — set by backend2's
  /// send-for-approval / final-approve endpoints.
  final String checkedByName;
  final String checkedByRole;
  final DateTime? checkedAt;
  final String approvedByName;
  final String approvedByRole;
  final DateTime? approvedAt;

  /// An external supplier's Source review: who accepted/rejected it, when,
  /// and the reviewer's comment. Read-only, like the approval trail.
  final String sourceReviewedByName;
  final String sourceReviewedByRole;
  final DateTime? sourceReviewedAt;
  final String sourceComment;

  /// The supplier's supplier-portal login: every external supplier's own,
  /// and an internal supplier's once it is invited (when the CEO approves it,
  /// or "Send portal invite" on Supplier Details). [portalInvitedAt] is when
  /// an internal supplier was last emailed its invite. Read-only.
  final int? portalUserId;
  final DateTime? portalInvitedAt;

  final SupplierPayment payment;
  final SupplierBank bank;
  final SupplierDocuments documents;

  final List<SupplierBusinessConfig> businessConfigs;
  final List<SupplierCertification> certifications;
  final List<SupplierNomination> nominations;

  const Supplier({
    this.meta = const BuyerRecordMeta(),
    this.supplierName = '',
    this.email = '',
    this.phoneCountryCode = '',
    this.phoneNumber = '',
    this.website = '',
    this.employeeCount = 0,
    this.country = '',
    this.city = '',
    this.factoryType = '',
    this.yearEstablished = 0,
    this.address = '',
    this.status = '',
    this.supplierType = '',
    this.rejectionReason = '',
    this.submittedAt,
    this.reviewedAt,
    this.checkedByName = '',
    this.checkedByRole = '',
    this.checkedAt,
    this.approvedByName = '',
    this.approvedByRole = '',
    this.approvedAt,
    this.sourceReviewedByName = '',
    this.sourceReviewedByRole = '',
    this.sourceReviewedAt,
    this.sourceComment = '',
    this.portalUserId,
    this.portalInvitedAt,
    this.payment = const SupplierPayment(),
    this.bank = const SupplierBank(),
    this.documents = const SupplierDocuments(),
    this.businessConfigs = const [],
    this.certifications = const [],
    this.nominations = const [],
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  /// Signed up through the supplier portal (vs. added by staff); such a
  /// supplier is reviewed by Source before Audit and CEO.
  bool get isExternal => supplierType == 'external';

  factory Supplier.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) parse) {
      final raw = json[key] as List?;
      if (raw == null) return <T>[];
      return raw.map((e) => parse(e as Map<String, dynamic>)).toList();
    }

    return Supplier(
      meta: BuyerRecordMeta.fromJson(json),
      supplierName: json['supplierName'] as String? ?? '',
      email: json['email'] as String? ?? '',
      phoneCountryCode: json['phoneCountryCode'] as String? ?? '',
      phoneNumber: json['phoneNumber'] as String? ?? '',
      website: json['website'] as String? ?? '',
      employeeCount: buyerIntFrom(json['employeeCount']),
      country: json['country'] as String? ?? '',
      city: json['city'] as String? ?? '',
      factoryType: json['factoryType'] as String? ?? '',
      yearEstablished: buyerIntFrom(json['yearEstablished']),
      address: json['address'] as String? ?? '',
      status: json['status'] as String? ?? '',
      supplierType: json['supplierType'] as String? ?? '',
      rejectionReason: json['rejectionReason'] as String? ?? '',
      submittedAt: buyerParseDateTime(json['submittedAt']),
      reviewedAt: buyerParseDateTime(json['reviewedAt']),
      checkedByName: json['checkedByName'] as String? ?? '',
      checkedByRole: json['checkedByRole'] as String? ?? '',
      checkedAt: buyerParseDateTime(json['checkedAt']),
      approvedByName: json['approvedByName'] as String? ?? '',
      approvedByRole: json['approvedByRole'] as String? ?? '',
      approvedAt: buyerParseDateTime(json['approvedAt']),
      sourceReviewedByName: json['sourceReviewedByName'] as String? ?? '',
      sourceReviewedByRole: json['sourceReviewedByRole'] as String? ?? '',
      sourceReviewedAt: buyerParseDateTime(json['sourceReviewedAt']),
      sourceComment: json['sourceComment'] as String? ?? '',
      portalUserId: json['portalUserId'] is num
          ? (json['portalUserId'] as num).toInt()
          : null,
      portalInvitedAt: buyerParseDateTime(json['portalInvitedAt']),
      payment: SupplierPayment.fromJson(
        json['payment'] as Map<String, dynamic>?,
      ),
      bank: SupplierBank.fromJson(json['bank'] as Map<String, dynamic>?),
      documents: SupplierDocuments.fromJson(
        json['documents'] as Map<String, dynamic>?,
      ),
      businessConfigs: list('businessConfigs', SupplierBusinessConfig.fromJson),
      certifications: list('certifications', SupplierCertification.fromJson),
      nominations: list('nominations', SupplierNomination.fromJson),
    );
  }

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'supplierName': supplierName,
    'email': email,
    'phoneCountryCode': phoneCountryCode,
    'phoneNumber': phoneNumber,
    'website': website,
    'employeeCount': employeeCount,
    'country': country,
    'city': city,
    'factoryType': factoryType,
    'yearEstablished': yearEstablished,
    'address': address,
    'status': status,
    'payment': payment.toJson(),
    'bank': bank.toJson(),
    'documents': documents.toJson(),
    'businessConfigs': businessConfigs.map((e) => e.toJson()).toList(),
    'certifications': certifications.map((e) => e.toJson()).toList(),
    'nominations': nominations.map((e) => e.toJson()).toList(),
  };
}
