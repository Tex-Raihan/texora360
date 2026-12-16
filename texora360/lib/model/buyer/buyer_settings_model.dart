import 'buyer_json_helpers.dart';

/// Payment Term + Quality Configuration + Commercial Configuration +
/// Business Commission % + Vendor Information — five single-record blocks
/// on the buyer form, merged into one JSON object because the backend
/// stores/reads/writes them as one unit (see backend2/models/buyer.go's
/// BuyerSettings doc comment).
class BuyerSettings {
  // Payment Term
  final String paymentSystem;
  final String creditTerms;
  final String currency;
  final String seasonality;
  // Quality Configuration
  final String inspectionLevel;
  final String inspectionAuthority;

  // Commercial Configuration
  /// The buyer form.s Commercial & Finance value — stored as given,
  /// mirrors BuyerSettings.CommercialFinance in backend2/models/buyer.go.
  final double commercialFinance;
  final String insuranceCheckedBy;
  final double insuranceLimit;
  final String commercialCurrency;
  final String effectiveDate; // ISO date (yyyy-MM-dd), backend tag: isodate
  final String expiryDate; // ISO date (yyyy-MM-dd)
  final int creditDays;
  final String approvalDocumentUrl;
  final String paymentTermsOption;

  // Business Commission %
  final double commissionPercent;
  final String buyingHouse;
  final String exportHouse;
  final String buyingSourcing;
  final double fobValue;
  final double testingAmount;
  final String testingCurrency;
  final double inspectionAmount;
  final String inspectionCurrency;
  final double bankChargePercent;

  // Vendor Information
  final String vendorCode;
  final String vendorExpiryDate; // ISO date (yyyy-MM-dd)
  final double vendorAnnualCost;

  const BuyerSettings({
    this.paymentSystem = '',
    this.creditTerms = '',
    this.currency = '',
    this.inspectionLevel = '',
    this.inspectionAuthority = '',
    this.seasonality = '',
    this.commercialFinance = 0,
    this.insuranceCheckedBy = '',
    this.insuranceLimit = 0,
    this.commercialCurrency = '',
    this.effectiveDate = '',
    this.expiryDate = '',
    this.creditDays = 0,
    this.approvalDocumentUrl = '',
    this.paymentTermsOption = '',
    this.commissionPercent = 0,
    this.buyingHouse = '',
    this.exportHouse = '',
    this.buyingSourcing = '',
    this.fobValue = 0,
    this.testingAmount = 0,
    this.testingCurrency = '',
    this.inspectionAmount = 0,
    this.inspectionCurrency = '',
    this.bankChargePercent = 0,
    this.vendorCode = '',
    this.vendorExpiryDate = '',
    this.vendorAnnualCost = 0,
  });

  factory BuyerSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const BuyerSettings();
    return BuyerSettings(
      paymentSystem: json['paymentSystem'] as String? ?? '',
      creditTerms: json['creditTerms'] as String? ?? '',
      currency: json['currency'] as String? ?? '',
      inspectionLevel: json['inspectionLevel'] as String? ?? '',
      inspectionAuthority: json['inspectionAuthority'] as String? ?? '',
      seasonality: json['seasonality'] as String? ?? '',
      commercialFinance: buyerDoubleFrom(json['commercialFinance']),
      insuranceCheckedBy: json['insuranceCheckedBy'] as String? ?? '',
      insuranceLimit: buyerDoubleFrom(json['insuranceLimit']),
      commercialCurrency: json['commercialCurrency'] as String? ?? '',
      effectiveDate: json['effectiveDate'] as String? ?? '',
      expiryDate: json['expiryDate'] as String? ?? '',
      creditDays: buyerIntFrom(json['creditDays']),
      approvalDocumentUrl: json['approvalDocumentUrl'] as String? ?? '',
      paymentTermsOption: json['paymentTermsOption'] as String? ?? '',
      commissionPercent: buyerDoubleFrom(json['commissionPercent']),
      buyingHouse: json['buyingHouse'] as String? ?? '',
      exportHouse: json['exportHouse'] as String? ?? '',
      buyingSourcing: json['buyingSourcing'] as String? ?? '',
      fobValue: buyerDoubleFrom(json['fobValue']),
      testingAmount: buyerDoubleFrom(json['testingAmount']),
      testingCurrency: json['testingCurrency'] as String? ?? '',
      inspectionAmount: buyerDoubleFrom(json['inspectionAmount']),
      inspectionCurrency: json['inspectionCurrency'] as String? ?? '',
      bankChargePercent: buyerDoubleFrom(json['bankChargePercent']),
      vendorCode: json['vendorCode'] as String? ?? '',
      vendorExpiryDate: json['vendorExpiryDate'] as String? ?? '',
      vendorAnnualCost: buyerDoubleFrom(json['vendorAnnualCost']),
    );
  }

  Map<String, dynamic> toJson() => {
    'paymentSystem': paymentSystem,
    'creditTerms': creditTerms,
    'currency': currency,
    'inspectionLevel': inspectionLevel,
    'inspectionAuthority': inspectionAuthority,
    'seasonality': seasonality,
    'commercialFinance': commercialFinance,
    'insuranceCheckedBy': insuranceCheckedBy,
    'insuranceLimit': insuranceLimit,
    'commercialCurrency': commercialCurrency,
    'effectiveDate': effectiveDate,
    'expiryDate': expiryDate,
    'creditDays': creditDays,
    'approvalDocumentUrl': approvalDocumentUrl,
    'paymentTermsOption': paymentTermsOption,
    'commissionPercent': commissionPercent,
    'fobValue': fobValue,
    'testingAmount': testingAmount,
    'testingCurrency': testingCurrency,
    'inspectionAmount': inspectionAmount,
    'inspectionCurrency': inspectionCurrency,
    'bankChargePercent': bankChargePercent,
    'buyingHouse': buyingHouse,
    'exportHouse': exportHouse,
    'buyingSourcing': buyingSourcing,
    'vendorCode': vendorCode,
    'vendorExpiryDate': vendorExpiryDate,
    'vendorAnnualCost': vendorAnnualCost,
  };

  BuyerSettings copyWith({
    String? paymentSystem,
    String? creditTerms,
    String? currency,
    String? inspectionLevel,
    String? inspectionAuthority,
    String? seasonality,
    double? commercialFinance,
    String? insuranceCheckedBy,
    double? insuranceLimit,
    String? commercialCurrency,
    String? effectiveDate,
    String? expiryDate,
    int? creditDays,
    String? approvalDocumentUrl,
    String? paymentTermsOption,
    double? commissionPercent,
    String? buyingHouse,
    String? exportHouse,
    String? buyingSourcing,
    double? fobValue,
    double? testingAmount,
    String? testingCurrency,
    double? inspectionAmount,
    String? inspectionCurrency,
    double? bankChargePercent,
    String? vendorCode,
    String? vendorExpiryDate,
    double? vendorAnnualCost,
  }) {
    return BuyerSettings(
      paymentSystem: paymentSystem ?? this.paymentSystem,
      creditTerms: creditTerms ?? this.creditTerms,
      currency: currency ?? this.currency,
      inspectionLevel: inspectionLevel ?? this.inspectionLevel,
      inspectionAuthority: inspectionAuthority ?? this.inspectionAuthority,
      seasonality: seasonality ?? this.seasonality,
      commercialFinance: commercialFinance ?? this.commercialFinance,
      insuranceCheckedBy: insuranceCheckedBy ?? this.insuranceCheckedBy,
      insuranceLimit: insuranceLimit ?? this.insuranceLimit,
      commercialCurrency: commercialCurrency ?? this.commercialCurrency,
      effectiveDate: effectiveDate ?? this.effectiveDate,
      expiryDate: expiryDate ?? this.expiryDate,
      creditDays: creditDays ?? this.creditDays,
      approvalDocumentUrl: approvalDocumentUrl ?? this.approvalDocumentUrl,
      paymentTermsOption: paymentTermsOption ?? this.paymentTermsOption,
      commissionPercent: commissionPercent ?? this.commissionPercent,
      buyingHouse: buyingHouse ?? this.buyingHouse,
      exportHouse: exportHouse ?? this.exportHouse,
      buyingSourcing: buyingSourcing ?? this.buyingSourcing,
      fobValue: fobValue ?? this.fobValue,
      testingAmount: testingAmount ?? this.testingAmount,
      testingCurrency: testingCurrency ?? this.testingCurrency,
      inspectionAmount: inspectionAmount ?? this.inspectionAmount,
      inspectionCurrency: inspectionCurrency ?? this.inspectionCurrency,
      bankChargePercent: bankChargePercent ?? this.bankChargePercent,
      vendorCode: vendorCode ?? this.vendorCode,
      vendorExpiryDate: vendorExpiryDate ?? this.vendorExpiryDate,
      vendorAnnualCost: vendorAnnualCost ?? this.vendorAnnualCost,
    );
  }
}
