part of 'client.dart';

/// Client model matching the buyer API JSON contract.
class ClientCurrency {
  final ClientRecordMeta meta;
  final int buyerId;
  final String currency;
  final int? factoryId;
  final String factory;
  final String reportingCurrency;
  final double fxRate;
  final String rateDate;
  final String rateSource;

  const ClientCurrency({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.currency = '',
    this.factoryId,
    this.factory = '',
    this.reportingCurrency = '',
    this.fxRate = 0,
    this.rateDate = '',
    this.rateSource = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientCurrency fromJson(Map<String, dynamic> json) => ClientCurrency(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    currency: json['currency'] as String? ?? '',
    factoryId: (json['factoryId'] as num?)?.toInt(),
    factory: json['factory'] as String? ?? '',
    reportingCurrency: json['reportingCurrency'] as String? ?? '',
    fxRate: (json['fxRate'] as num?)?.toDouble() ?? 0,
    rateDate: json['rateDate'] as String? ?? '',
    rateSource: json['rateSource'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'currency': currency,
    'factoryId': factoryId,
    'factory': factory,
    'reportingCurrency': reportingCurrency,
    'fxRate': fxRate,
    'rateDate': rateDate,
    'rateSource': rateSource,
  };

  ClientCurrency copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? currency,
    Object? factoryId = clientUnset,
    String? factory,
    String? reportingCurrency,
    double? fxRate,
    String? rateDate,
    String? rateSource,
  }) => ClientCurrency(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    currency: currency ?? this.currency,
    factoryId: identical(factoryId, clientUnset)
        ? this.factoryId
        : factoryId as int?,
    factory: factory ?? this.factory,
    reportingCurrency: reportingCurrency ?? this.reportingCurrency,
    fxRate: fxRate ?? this.fxRate,
    rateDate: rateDate ?? this.rateDate,
    rateSource: rateSource ?? this.rateSource,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientPaymentTerm {
  final ClientRecordMeta meta;
  final int buyerId;
  final int? factoryId;
  final String factory;
  final String paymentTerms;
  final String countDaysFrom;
  final String incoterm;
  final String incotermVersion;
  final String namedPlace;
  final String shippingMode;
  final String evidenceUrl;
  final String otherConditions;

  const ClientPaymentTerm({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.factoryId,
    this.factory = '',
    this.paymentTerms = '',
    this.countDaysFrom = '',
    this.incoterm = '',
    this.incotermVersion = '',
    this.namedPlace = '',
    this.shippingMode = '',
    this.evidenceUrl = '',
    this.otherConditions = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientPaymentTerm fromJson(Map<String, dynamic> json) => ClientPaymentTerm(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    factoryId: (json['factoryId'] as num?)?.toInt(),
    factory: json['factory'] as String? ?? '',
    paymentTerms: json['paymentTerms'] as String? ?? '',
    countDaysFrom: json['countDaysFrom'] as String? ?? '',
    incoterm: json['incoterm'] as String? ?? '',
    incotermVersion: json['incotermVersion'] as String? ?? '',
    namedPlace: json['namedPlace'] as String? ?? '',
    shippingMode: json['shippingMode'] as String? ?? '',
    evidenceUrl: json['evidenceUrl'] as String? ?? '',
    otherConditions: json['otherConditions'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'factoryId': factoryId,
    'factory': factory,
    'paymentTerms': paymentTerms,
    'countDaysFrom': countDaysFrom,
    'incoterm': incoterm,
    'incotermVersion': incotermVersion,
    'namedPlace': namedPlace,
    'shippingMode': shippingMode,
    'evidenceUrl': evidenceUrl,
    'otherConditions': otherConditions,
  };

  ClientPaymentTerm copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    Object? factoryId = clientUnset,
    String? factory,
    String? paymentTerms,
    String? countDaysFrom,
    String? incoterm,
    String? incotermVersion,
    String? namedPlace,
    String? shippingMode,
    String? evidenceUrl,
    String? otherConditions,
  }) => ClientPaymentTerm(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    factoryId: identical(factoryId, clientUnset)
        ? this.factoryId
        : factoryId as int?,
    factory: factory ?? this.factory,
    paymentTerms: paymentTerms ?? this.paymentTerms,
    countDaysFrom: countDaysFrom ?? this.countDaysFrom,
    incoterm: incoterm ?? this.incoterm,
    incotermVersion: incotermVersion ?? this.incotermVersion,
    namedPlace: namedPlace ?? this.namedPlace,
    shippingMode: shippingMode ?? this.shippingMode,
    evidenceUrl: evidenceUrl ?? this.evidenceUrl,
    otherConditions: otherConditions ?? this.otherConditions,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientOtherCharge {
  final ClientRecordMeta meta;
  final int buyerId;
  final String chargeType;
  final double rate;
  final String currency;
  final String chargeBasis;
  final String brand;
  final String validFrom;
  final String validUntil;
  final int? factoryId;
  final String factory;
  final String agreementUrl;

  const ClientOtherCharge({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.chargeType = '',
    this.rate = 0,
    this.currency = '',
    this.chargeBasis = '',
    this.brand = '',
    this.validFrom = '',
    this.validUntil = '',
    this.factoryId,
    this.factory = '',
    this.agreementUrl = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientOtherCharge fromJson(Map<String, dynamic> json) => ClientOtherCharge(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    chargeType: json['chargeType'] as String? ?? '',
    rate: (json['rate'] as num?)?.toDouble() ?? 0,
    currency: json['currency'] as String? ?? '',
    chargeBasis: json['chargeBasis'] as String? ?? '',
    brand: json['brand'] as String? ?? '',
    validFrom: json['validFrom'] as String? ?? '',
    validUntil: json['validUntil'] as String? ?? '',
    factoryId: (json['factoryId'] as num?)?.toInt(),
    factory: json['factory'] as String? ?? '',
    agreementUrl: json['agreementUrl'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'chargeType': chargeType,
    'rate': rate,
    'currency': currency,
    'chargeBasis': chargeBasis,
    'brand': brand,
    'validFrom': validFrom,
    'validUntil': validUntil,
    'factoryId': factoryId,
    'factory': factory,
    'agreementUrl': agreementUrl,
  };

  ClientOtherCharge copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? chargeType,
    double? rate,
    String? currency,
    String? chargeBasis,
    String? brand,
    String? validFrom,
    String? validUntil,
    Object? factoryId = clientUnset,
    String? factory,
    String? agreementUrl,
  }) => ClientOtherCharge(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    chargeType: chargeType ?? this.chargeType,
    rate: rate ?? this.rate,
    currency: currency ?? this.currency,
    chargeBasis: chargeBasis ?? this.chargeBasis,
    brand: brand ?? this.brand,
    validFrom: validFrom ?? this.validFrom,
    validUntil: validUntil ?? this.validUntil,
    factoryId: identical(factoryId, clientUnset)
        ? this.factoryId
        : factoryId as int?,
    factory: factory ?? this.factory,
    agreementUrl: agreementUrl ?? this.agreementUrl,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientCommercialExpense {
  final ClientRecordMeta meta;
  final int buyerId;
  final String expenseCategory;
  final double actualTotal;
  final int eligibleOrderPcs;
  final double actualCostPerPc;

  const ClientCommercialExpense({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.expenseCategory = '',
    this.actualTotal = 0,
    this.eligibleOrderPcs = 0,
    this.actualCostPerPc = 0,
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientCommercialExpense fromJson(Map<String, dynamic> json) =>
      ClientCommercialExpense(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        expenseCategory: json['expenseCategory'] as String? ?? '',
        actualTotal: (json['actualTotal'] as num?)?.toDouble() ?? 0,
        eligibleOrderPcs: (json['eligibleOrderPcs'] as num?)?.toInt() ?? 0,
        actualCostPerPc: (json['actualCostPerPc'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'expenseCategory': expenseCategory,
    'actualTotal': actualTotal,
    'eligibleOrderPcs': eligibleOrderPcs,
    'actualCostPerPc': actualCostPerPc,
  };

  ClientCommercialExpense copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? expenseCategory,
    double? actualTotal,
    int? eligibleOrderPcs,
    double? actualCostPerPc,
  }) => ClientCommercialExpense(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    expenseCategory: expenseCategory ?? this.expenseCategory,
    actualTotal: actualTotal ?? this.actualTotal,
    eligibleOrderPcs: eligibleOrderPcs ?? this.eligibleOrderPcs,
    actualCostPerPc: actualCostPerPc ?? this.actualCostPerPc,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientEarlyPaymentDiscount {
  final ClientRecordMeta meta;
  final int buyerId;
  final bool available;
  final int receiptDays;
  final String referenceEvent;
  final double discountPercent;
  final String chargeBasis;
  final String validityConditions;
  final String agreementUrl;

  const ClientEarlyPaymentDiscount({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.available = false,
    this.receiptDays = 0,
    this.referenceEvent = '',
    this.discountPercent = 0,
    this.chargeBasis = '',
    this.validityConditions = '',
    this.agreementUrl = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientEarlyPaymentDiscount fromJson(Map<String, dynamic> json) =>
      ClientEarlyPaymentDiscount(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        available: json['available'] as bool? ?? false,
        receiptDays: (json['receiptDays'] as num?)?.toInt() ?? 0,
        referenceEvent: json['referenceEvent'] as String? ?? '',
        discountPercent: (json['discountPercent'] as num?)?.toDouble() ?? 0,
        chargeBasis: json['chargeBasis'] as String? ?? '',
        validityConditions: json['validityConditions'] as String? ?? '',
        agreementUrl: json['agreementUrl'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'available': available,
    'receiptDays': receiptDays,
    'referenceEvent': referenceEvent,
    'discountPercent': discountPercent,
    'chargeBasis': chargeBasis,
    'validityConditions': validityConditions,
    'agreementUrl': agreementUrl,
  };

  ClientEarlyPaymentDiscount copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    bool? available,
    int? receiptDays,
    String? referenceEvent,
    double? discountPercent,
    String? chargeBasis,
    String? validityConditions,
    String? agreementUrl,
  }) => ClientEarlyPaymentDiscount(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    available: available ?? this.available,
    receiptDays: receiptDays ?? this.receiptDays,
    referenceEvent: referenceEvent ?? this.referenceEvent,
    discountPercent: discountPercent ?? this.discountPercent,
    chargeBasis: chargeBasis ?? this.chargeBasis,
    validityConditions: validityConditions ?? this.validityConditions,
    agreementUrl: agreementUrl ?? this.agreementUrl,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientDefaultFunding {
  final ClientRecordMeta meta;
  final int buyerId;
  final int? factoryId;
  final String factory;
  final String bankFacility;
  final double defaultRate;
  final int dayBasis;
  final String fundingSource;
  final double costPerPc;
  final String rateDate;
  final String evidenceUrl;

  const ClientDefaultFunding({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.factoryId,
    this.factory = '',
    this.bankFacility = '',
    this.defaultRate = 0,
    this.dayBasis = 0,
    this.fundingSource = '',
    this.costPerPc = 0,
    this.rateDate = '',
    this.evidenceUrl = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientDefaultFunding fromJson(Map<String, dynamic> json) =>
      ClientDefaultFunding(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        factoryId: (json['factoryId'] as num?)?.toInt(),
        factory: json['factory'] as String? ?? '',
        bankFacility: json['bankFacility'] as String? ?? '',
        defaultRate: (json['defaultRate'] as num?)?.toDouble() ?? 0,
        dayBasis: (json['dayBasis'] as num?)?.toInt() ?? 0,
        fundingSource: json['fundingSource'] as String? ?? '',
        costPerPc: (json['costPerPc'] as num?)?.toDouble() ?? 0,
        rateDate: json['rateDate'] as String? ?? '',
        evidenceUrl: json['evidenceUrl'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'factoryId': factoryId,
    'factory': factory,
    'bankFacility': bankFacility,
    'defaultRate': defaultRate,
    'dayBasis': dayBasis,
    'fundingSource': fundingSource,
    'costPerPc': costPerPc,
    'rateDate': rateDate,
    'evidenceUrl': evidenceUrl,
  };

  ClientDefaultFunding copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    Object? factoryId = clientUnset,
    String? factory,
    String? bankFacility,
    double? defaultRate,
    int? dayBasis,
    String? fundingSource,
    double? costPerPc,
    String? rateDate,
    String? evidenceUrl,
  }) => ClientDefaultFunding(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    factoryId: identical(factoryId, clientUnset)
        ? this.factoryId
        : factoryId as int?,
    factory: factory ?? this.factory,
    bankFacility: bankFacility ?? this.bankFacility,
    defaultRate: defaultRate ?? this.defaultRate,
    dayBasis: dayBasis ?? this.dayBasis,
    fundingSource: fundingSource ?? this.fundingSource,
    costPerPc: costPerPc ?? this.costPerPc,
    rateDate: rateDate ?? this.rateDate,
    evidenceUrl: evidenceUrl ?? this.evidenceUrl,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientFacility {
  final ClientRecordMeta meta;
  final int buyerId;
  final String arrangementRef;
  final String institution;
  final int? factoryId;
  final String factory;
  final double limitAmount;
  final String currency;
  final double advancePercent;
  final bool preferred;
  final String agreementUrl;

  const ClientFacility({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.arrangementRef = '',
    this.institution = '',
    this.factoryId,
    this.factory = '',
    this.limitAmount = 0,
    this.currency = '',
    this.advancePercent = 0,
    this.preferred = false,
    this.agreementUrl = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientFacility fromJson(Map<String, dynamic> json) => ClientFacility(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    arrangementRef: json['arrangementRef'] as String? ?? '',
    institution: json['institution'] as String? ?? '',
    factoryId: (json['factoryId'] as num?)?.toInt(),
    factory: json['factory'] as String? ?? '',
    limitAmount: (json['limitAmount'] as num?)?.toDouble() ?? 0,
    currency: json['currency'] as String? ?? '',
    advancePercent: (json['advancePercent'] as num?)?.toDouble() ?? 0,
    preferred: json['preferred'] as bool? ?? false,
    agreementUrl: json['agreementUrl'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'arrangementRef': arrangementRef,
    'institution': institution,
    'factoryId': factoryId,
    'factory': factory,
    'limitAmount': limitAmount,
    'currency': currency,
    'advancePercent': advancePercent,
    'preferred': preferred,
    'agreementUrl': agreementUrl,
  };

  ClientFacility copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? arrangementRef,
    String? institution,
    Object? factoryId = clientUnset,
    String? factory,
    double? limitAmount,
    String? currency,
    double? advancePercent,
    bool? preferred,
    String? agreementUrl,
  }) => ClientFacility(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    arrangementRef: arrangementRef ?? this.arrangementRef,
    institution: institution ?? this.institution,
    factoryId: identical(factoryId, clientUnset)
        ? this.factoryId
        : factoryId as int?,
    factory: factory ?? this.factory,
    limitAmount: limitAmount ?? this.limitAmount,
    currency: currency ?? this.currency,
    advancePercent: advancePercent ?? this.advancePercent,
    preferred: preferred ?? this.preferred,
    agreementUrl: agreementUrl ?? this.agreementUrl,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientFacilityCost {
  final ClientRecordMeta meta;
  final int buyerId;
  final String arrangementRef;
  final double interestRate;
  final double feeAmount;
  final String currency;
  final String feeBasis;
  final String advanceTiming;
  final String validFrom;
  final String validUntil;
  final String conditions;

  const ClientFacilityCost({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.arrangementRef = '',
    this.interestRate = 0,
    this.feeAmount = 0,
    this.currency = '',
    this.feeBasis = '',
    this.advanceTiming = '',
    this.validFrom = '',
    this.validUntil = '',
    this.conditions = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientFacilityCost fromJson(Map<String, dynamic> json) => ClientFacilityCost(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    arrangementRef: json['arrangementRef'] as String? ?? '',
    interestRate: (json['interestRate'] as num?)?.toDouble() ?? 0,
    feeAmount: (json['feeAmount'] as num?)?.toDouble() ?? 0,
    currency: json['currency'] as String? ?? '',
    feeBasis: json['feeBasis'] as String? ?? '',
    advanceTiming: json['advanceTiming'] as String? ?? '',
    validFrom: json['validFrom'] as String? ?? '',
    validUntil: json['validUntil'] as String? ?? '',
    conditions: json['conditions'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'arrangementRef': arrangementRef,
    'interestRate': interestRate,
    'feeAmount': feeAmount,
    'currency': currency,
    'feeBasis': feeBasis,
    'advanceTiming': advanceTiming,
    'validFrom': validFrom,
    'validUntil': validUntil,
    'conditions': conditions,
  };

  ClientFacilityCost copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? arrangementRef,
    double? interestRate,
    double? feeAmount,
    String? currency,
    String? feeBasis,
    String? advanceTiming,
    String? validFrom,
    String? validUntil,
    String? conditions,
  }) => ClientFacilityCost(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    arrangementRef: arrangementRef ?? this.arrangementRef,
    interestRate: interestRate ?? this.interestRate,
    feeAmount: feeAmount ?? this.feeAmount,
    currency: currency ?? this.currency,
    feeBasis: feeBasis ?? this.feeBasis,
    advanceTiming: advanceTiming ?? this.advanceTiming,
    validFrom: validFrom ?? this.validFrom,
    validUntil: validUntil ?? this.validUntil,
    conditions: conditions ?? this.conditions,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientCreditRating {
  final ClientRecordMeta meta;
  final int buyerId;
  final String rating;
  final String sourceAgency;
  final String reportDate;
  final String reviewDate;
  final int? factoryId;
  final String factory;
  final String reportUrl;
  final String verifiedBy;

  const ClientCreditRating({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.rating = '',
    this.sourceAgency = '',
    this.reportDate = '',
    this.reviewDate = '',
    this.factoryId,
    this.factory = '',
    this.reportUrl = '',
    this.verifiedBy = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientCreditRating fromJson(Map<String, dynamic> json) => ClientCreditRating(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    rating: json['rating'] as String? ?? '',
    sourceAgency: json['sourceAgency'] as String? ?? '',
    reportDate: json['reportDate'] as String? ?? '',
    reviewDate: json['reviewDate'] as String? ?? '',
    factoryId: (json['factoryId'] as num?)?.toInt(),
    factory: json['factory'] as String? ?? '',
    reportUrl: json['reportUrl'] as String? ?? '',
    verifiedBy: json['verifiedBy'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'rating': rating,
    'sourceAgency': sourceAgency,
    'reportDate': reportDate,
    'reviewDate': reviewDate,
    'factoryId': factoryId,
    'factory': factory,
    'reportUrl': reportUrl,
    'verifiedBy': verifiedBy,
  };

  ClientCreditRating copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? rating,
    String? sourceAgency,
    String? reportDate,
    String? reviewDate,
    Object? factoryId = clientUnset,
    String? factory,
    String? reportUrl,
    String? verifiedBy,
  }) => ClientCreditRating(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    rating: rating ?? this.rating,
    sourceAgency: sourceAgency ?? this.sourceAgency,
    reportDate: reportDate ?? this.reportDate,
    reviewDate: reviewDate ?? this.reviewDate,
    factoryId: identical(factoryId, clientUnset)
        ? this.factoryId
        : factoryId as int?,
    factory: factory ?? this.factory,
    reportUrl: reportUrl ?? this.reportUrl,
    verifiedBy: verifiedBy ?? this.verifiedBy,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientExposure {
  final ClientRecordMeta meta;
  final int buyerId;
  final int? factoryId;
  final String factory;
  final double exposureCap;
  final String currency;
  final double currentExposure;
  final double headroom;
  final String approvalReference;
  final String reviewDate;

  const ClientExposure({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.factoryId,
    this.factory = '',
    this.exposureCap = 0,
    this.currency = '',
    this.currentExposure = 0,
    this.headroom = 0,
    this.approvalReference = '',
    this.reviewDate = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientExposure fromJson(Map<String, dynamic> json) => ClientExposure(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    factoryId: (json['factoryId'] as num?)?.toInt(),
    factory: json['factory'] as String? ?? '',
    exposureCap: (json['exposureCap'] as num?)?.toDouble() ?? 0,
    currency: json['currency'] as String? ?? '',
    currentExposure: (json['currentExposure'] as num?)?.toDouble() ?? 0,
    headroom: (json['headroom'] as num?)?.toDouble() ?? 0,
    approvalReference: json['approvalReference'] as String? ?? '',
    reviewDate: json['reviewDate'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'factoryId': factoryId,
    'factory': factory,
    'exposureCap': exposureCap,
    'currency': currency,
    'currentExposure': currentExposure,
    'headroom': headroom,
    'approvalReference': approvalReference,
    'reviewDate': reviewDate,
  };

  ClientExposure copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    Object? factoryId = clientUnset,
    String? factory,
    double? exposureCap,
    String? currency,
    double? currentExposure,
    double? headroom,
    String? approvalReference,
    String? reviewDate,
  }) => ClientExposure(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    factoryId: identical(factoryId, clientUnset)
        ? this.factoryId
        : factoryId as int?,
    factory: factory ?? this.factory,
    exposureCap: exposureCap ?? this.exposureCap,
    currency: currency ?? this.currency,
    currentExposure: currentExposure ?? this.currentExposure,
    headroom: headroom ?? this.headroom,
    approvalReference: approvalReference ?? this.approvalReference,
    reviewDate: reviewDate ?? this.reviewDate,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientInsurancePolicy {
  final ClientRecordMeta meta;
  final int buyerId;
  final String policyRef;
  final String insurer;
  final String insuredFactory;
  final String limitType;
  final double buyerLimit;
  final String currency;
  final double coverPercent;
  final String policyUrl;

  const ClientInsurancePolicy({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.policyRef = '',
    this.insurer = '',
    this.insuredFactory = '',
    this.limitType = '',
    this.buyerLimit = 0,
    this.currency = '',
    this.coverPercent = 0,
    this.policyUrl = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientInsurancePolicy fromJson(Map<String, dynamic> json) =>
      ClientInsurancePolicy(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        policyRef: json['policyRef'] as String? ?? '',
        insurer: json['insurer'] as String? ?? '',
        insuredFactory: json['insuredFactory'] as String? ?? '',
        limitType: json['limitType'] as String? ?? '',
        buyerLimit: (json['buyerLimit'] as num?)?.toDouble() ?? 0,
        currency: json['currency'] as String? ?? '',
        coverPercent: (json['coverPercent'] as num?)?.toDouble() ?? 0,
        policyUrl: json['policyUrl'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'policyRef': policyRef,
    'insurer': insurer,
    'insuredFactory': insuredFactory,
    'limitType': limitType,
    'buyerLimit': buyerLimit,
    'currency': currency,
    'coverPercent': coverPercent,
    'policyUrl': policyUrl,
  };

  ClientInsurancePolicy copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? policyRef,
    String? insurer,
    String? insuredFactory,
    String? limitType,
    double? buyerLimit,
    String? currency,
    double? coverPercent,
    String? policyUrl,
  }) => ClientInsurancePolicy(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    policyRef: policyRef ?? this.policyRef,
    insurer: insurer ?? this.insurer,
    insuredFactory: insuredFactory ?? this.insuredFactory,
    limitType: limitType ?? this.limitType,
    buyerLimit: buyerLimit ?? this.buyerLimit,
    currency: currency ?? this.currency,
    coverPercent: coverPercent ?? this.coverPercent,
    policyUrl: policyUrl ?? this.policyUrl,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientInsuranceCover {
  final ClientRecordMeta meta;
  final int buyerId;
  final String policyRef;
  final String startDate;
  final String expiryDate;
  final String deductible;
  final String eligibility;
  final String reportingClaimDue;
  final double usedCover;
  final double availableCover;

  const ClientInsuranceCover({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.policyRef = '',
    this.startDate = '',
    this.expiryDate = '',
    this.deductible = '',
    this.eligibility = '',
    this.reportingClaimDue = '',
    this.usedCover = 0,
    this.availableCover = 0,
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientInsuranceCover fromJson(Map<String, dynamic> json) =>
      ClientInsuranceCover(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        policyRef: json['policyRef'] as String? ?? '',
        startDate: json['startDate'] as String? ?? '',
        expiryDate: json['expiryDate'] as String? ?? '',
        deductible: json['deductible'] as String? ?? '',
        eligibility: json['eligibility'] as String? ?? '',
        reportingClaimDue: json['reportingClaimDue'] as String? ?? '',
        usedCover: (json['usedCover'] as num?)?.toDouble() ?? 0,
        availableCover: (json['availableCover'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'policyRef': policyRef,
    'startDate': startDate,
    'expiryDate': expiryDate,
    'deductible': deductible,
    'eligibility': eligibility,
    'reportingClaimDue': reportingClaimDue,
    'usedCover': usedCover,
    'availableCover': availableCover,
  };

  ClientInsuranceCover copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? policyRef,
    String? startDate,
    String? expiryDate,
    String? deductible,
    String? eligibility,
    String? reportingClaimDue,
    double? usedCover,
    double? availableCover,
  }) => ClientInsuranceCover(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    policyRef: policyRef ?? this.policyRef,
    startDate: startDate ?? this.startDate,
    expiryDate: expiryDate ?? this.expiryDate,
    deductible: deductible ?? this.deductible,
    eligibility: eligibility ?? this.eligibility,
    reportingClaimDue: reportingClaimDue ?? this.reportingClaimDue,
    usedCover: usedCover ?? this.usedCover,
    availableCover: availableCover ?? this.availableCover,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientInsuranceCharge {
  final ClientRecordMeta meta;
  final int buyerId;
  final String chargeType;
  final double rate;
  final String currency;
  final String chargeBasis;
  final String borneBy;
  final double factorySharePercent;
  final String allocationRule;

  const ClientInsuranceCharge({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.chargeType = '',
    this.rate = 0,
    this.currency = '',
    this.chargeBasis = '',
    this.borneBy = '',
    this.factorySharePercent = 0,
    this.allocationRule = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientInsuranceCharge fromJson(Map<String, dynamic> json) =>
      ClientInsuranceCharge(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        chargeType: json['chargeType'] as String? ?? '',
        rate: (json['rate'] as num?)?.toDouble() ?? 0,
        currency: json['currency'] as String? ?? '',
        chargeBasis: json['chargeBasis'] as String? ?? '',
        borneBy: json['borneBy'] as String? ?? '',
        factorySharePercent:
            (json['factorySharePercent'] as num?)?.toDouble() ?? 0,
        allocationRule: json['allocationRule'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'chargeType': chargeType,
    'rate': rate,
    'currency': currency,
    'chargeBasis': chargeBasis,
    'borneBy': borneBy,
    'factorySharePercent': factorySharePercent,
    'allocationRule': allocationRule,
  };

  ClientInsuranceCharge copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? chargeType,
    double? rate,
    String? currency,
    String? chargeBasis,
    String? borneBy,
    double? factorySharePercent,
    String? allocationRule,
  }) => ClientInsuranceCharge(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    chargeType: chargeType ?? this.chargeType,
    rate: rate ?? this.rate,
    currency: currency ?? this.currency,
    chargeBasis: chargeBasis ?? this.chargeBasis,
    borneBy: borneBy ?? this.borneBy,
    factorySharePercent: factorySharePercent ?? this.factorySharePercent,
    allocationRule: allocationRule ?? this.allocationRule,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientBankInfo {
  final ClientRecordMeta meta;
  final int buyerId;
  final String bankName;
  final String branchName;
  final String accountHolderName;
  final String accountNumber;
  final String swiftCode;
  final String currency;

  const ClientBankInfo({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.bankName = '',
    this.branchName = '',
    this.accountHolderName = '',
    this.accountNumber = '',
    this.swiftCode = '',
    this.currency = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientBankInfo fromJson(Map<String, dynamic> json) => ClientBankInfo(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    bankName: json['bankName'] as String? ?? '',
    branchName: json['branchName'] as String? ?? '',
    accountHolderName: json['accountHolderName'] as String? ?? '',
    accountNumber: json['accountNumber'] as String? ?? '',
    swiftCode: json['swiftCode'] as String? ?? '',
    currency: json['currency'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'bankName': bankName,
    'branchName': branchName,
    'accountHolderName': accountHolderName,
    'accountNumber': accountNumber,
    'swiftCode': swiftCode,
    'currency': currency,
  };

  ClientBankInfo copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? bankName,
    String? branchName,
    String? accountHolderName,
    String? accountNumber,
    String? swiftCode,
    String? currency,
  }) => ClientBankInfo(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    bankName: bankName ?? this.bankName,
    branchName: branchName ?? this.branchName,
    accountHolderName: accountHolderName ?? this.accountHolderName,
    accountNumber: accountNumber ?? this.accountNumber,
    swiftCode: swiftCode ?? this.swiftCode,
    currency: currency ?? this.currency,
  );
}
