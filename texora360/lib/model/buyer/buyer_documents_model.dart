/// Which of the six fixed Document Management upload slots a document
/// refers to. Lets upload UI loop `for (final slot in BuyerDocumentSlot.values)`
/// instead of hardcoding six near-identical widgets.
enum BuyerDocumentSlot {
  agreement,
  buyerManual,
  testingManual,
  packagingManual,
  complianceManual,
  qualityManual;

  String get label => switch (this) {
    BuyerDocumentSlot.agreement => 'Buyer Agreement',
    BuyerDocumentSlot.buyerManual => 'Buyer Manual',
    BuyerDocumentSlot.testingManual => 'Testing Manual',
    BuyerDocumentSlot.packagingManual => 'Packaging Manual',
    BuyerDocumentSlot.complianceManual => 'Compliance Manual',
    BuyerDocumentSlot.qualityManual => 'Quality Manual',
  };
}

/// The six fixed manual/agreement upload slots under Document Management.
/// Each field holds the uploaded file's URL (empty until something is
/// uploaded) — same convention as backend2/models/buyer.go's BuyerDocuments.
class BuyerDocuments {
  final String agreementUrl;
  final String buyerManualUrl;
  final String testingManualUrl;
  final String packagingManualUrl;
  final String complianceManualUrl;
  final String qualityManualUrl;

  const BuyerDocuments({
    this.agreementUrl = '',
    this.buyerManualUrl = '',
    this.testingManualUrl = '',
    this.packagingManualUrl = '',
    this.complianceManualUrl = '',
    this.qualityManualUrl = '',
  });

  factory BuyerDocuments.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const BuyerDocuments();
    return BuyerDocuments(
      agreementUrl: json['agreementUrl'] as String? ?? '',
      buyerManualUrl: json['buyerManualUrl'] as String? ?? '',
      testingManualUrl: json['testingManualUrl'] as String? ?? '',
      packagingManualUrl: json['packagingManualUrl'] as String? ?? '',
      complianceManualUrl: json['complianceManualUrl'] as String? ?? '',
      qualityManualUrl: json['qualityManualUrl'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'agreementUrl': agreementUrl,
    'buyerManualUrl': buyerManualUrl,
    'testingManualUrl': testingManualUrl,
    'packagingManualUrl': packagingManualUrl,
    'complianceManualUrl': complianceManualUrl,
    'qualityManualUrl': qualityManualUrl,
  };

  /// The URL currently stored in [slot], or '' if nothing's been uploaded.
  String urlFor(BuyerDocumentSlot slot) => switch (slot) {
    BuyerDocumentSlot.agreement => agreementUrl,
    BuyerDocumentSlot.buyerManual => buyerManualUrl,
    BuyerDocumentSlot.testingManual => testingManualUrl,
    BuyerDocumentSlot.packagingManual => packagingManualUrl,
    BuyerDocumentSlot.complianceManual => complianceManualUrl,
    BuyerDocumentSlot.qualityManual => qualityManualUrl,
  };

  /// Returns a copy with [slot] pointed at [url] — call this with the URL an
  /// upload widget gets back once a file finishes uploading.
  BuyerDocuments withUrl(BuyerDocumentSlot slot, String url) => switch (slot) {
    BuyerDocumentSlot.agreement => copyWith(agreementUrl: url),
    BuyerDocumentSlot.buyerManual => copyWith(buyerManualUrl: url),
    BuyerDocumentSlot.testingManual => copyWith(testingManualUrl: url),
    BuyerDocumentSlot.packagingManual => copyWith(packagingManualUrl: url),
    BuyerDocumentSlot.complianceManual => copyWith(complianceManualUrl: url),
    BuyerDocumentSlot.qualityManual => copyWith(qualityManualUrl: url),
  };

  BuyerDocuments copyWith({
    String? agreementUrl,
    String? buyerManualUrl,
    String? testingManualUrl,
    String? packagingManualUrl,
    String? complianceManualUrl,
    String? qualityManualUrl,
  }) {
    return BuyerDocuments(
      agreementUrl: agreementUrl ?? this.agreementUrl,
      buyerManualUrl: buyerManualUrl ?? this.buyerManualUrl,
      testingManualUrl: testingManualUrl ?? this.testingManualUrl,
      packagingManualUrl: packagingManualUrl ?? this.packagingManualUrl,
      complianceManualUrl: complianceManualUrl ?? this.complianceManualUrl,
      qualityManualUrl: qualityManualUrl ?? this.qualityManualUrl,
    );
  }
}
