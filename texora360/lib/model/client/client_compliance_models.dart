part of 'client.dart';

/// Client model matching the buyer API JSON contract.
class ClientCertificateRequirement {
  final ClientRecordMeta meta;
  final int buyerId;
  final String requirement;
  final String requiredCondition;
  final String brand;
  final String specialRules;
  final String evidenceUrl;

  const ClientCertificateRequirement({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.requirement = '',
    this.requiredCondition = '',
    this.brand = '',
    this.specialRules = '',
    this.evidenceUrl = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientCertificateRequirement fromJson(Map<String, dynamic> json) =>
      ClientCertificateRequirement(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        requirement: json['requirement'] as String? ?? '',
        requiredCondition: json['requiredCondition'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        specialRules: json['specialRules'] as String? ?? '',
        evidenceUrl: json['evidenceUrl'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'requirement': requirement,
    'requiredCondition': requiredCondition,
    'brand': brand,
    'specialRules': specialRules,
    'evidenceUrl': evidenceUrl,
  };

  ClientCertificateRequirement copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? requirement,
    String? requiredCondition,
    String? brand,
    String? specialRules,
    String? evidenceUrl,
  }) => ClientCertificateRequirement(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    requirement: requirement ?? this.requirement,
    requiredCondition: requiredCondition ?? this.requiredCondition,
    brand: brand ?? this.brand,
    specialRules: specialRules ?? this.specialRules,
    evidenceUrl: evidenceUrl ?? this.evidenceUrl,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientApprovedFactory {
  final ClientRecordMeta meta;
  final int buyerId;
  final int? factoryId;
  final String factory;
  final String brand;
  final String approvedScope;
  final String approvalDate;
  final String expiryReview;
  final String restrictions;
  final String evidenceUrl;

  const ClientApprovedFactory({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.factoryId,
    this.factory = '',
    this.brand = '',
    this.approvedScope = '',
    this.approvalDate = '',
    this.expiryReview = '',
    this.restrictions = '',
    this.evidenceUrl = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientApprovedFactory fromJson(Map<String, dynamic> json) =>
      ClientApprovedFactory(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        factoryId: (json['factoryId'] as num?)?.toInt(),
        factory: json['factory'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        approvedScope: json['approvedScope'] as String? ?? '',
        approvalDate: json['approvalDate'] as String? ?? '',
        expiryReview: json['expiryReview'] as String? ?? '',
        restrictions: json['restrictions'] as String? ?? '',
        evidenceUrl: json['evidenceUrl'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'factoryId': factoryId,
    'factory': factory,
    'brand': brand,
    'approvedScope': approvedScope,
    'approvalDate': approvalDate,
    'expiryReview': expiryReview,
    'restrictions': restrictions,
    'evidenceUrl': evidenceUrl,
  };

  ClientApprovedFactory copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    Object? factoryId = clientUnset,
    String? factory,
    String? brand,
    String? approvedScope,
    String? approvalDate,
    String? expiryReview,
    String? restrictions,
    String? evidenceUrl,
  }) => ClientApprovedFactory(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    factoryId: identical(factoryId, clientUnset)
        ? this.factoryId
        : factoryId as int?,
    factory: factory ?? this.factory,
    brand: brand ?? this.brand,
    approvedScope: approvedScope ?? this.approvedScope,
    approvalDate: approvalDate ?? this.approvalDate,
    expiryReview: expiryReview ?? this.expiryReview,
    restrictions: restrictions ?? this.restrictions,
    evidenceUrl: evidenceUrl ?? this.evidenceUrl,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientAuditCompliance {
  final ClientRecordMeta meta;
  final int buyerId;
  final int? factoryId;
  final String factory;
  final String brand;
  final String auditName;
  final String auditDate;
  final String expiryDate;
  final String clientRating;
  final double annualCost;
  final String reportUrl;
  final int openCap;
  final int overdueCap;

  const ClientAuditCompliance({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.factoryId,
    this.factory = '',
    this.brand = '',
    this.auditName = '',
    this.auditDate = '',
    this.expiryDate = '',
    this.clientRating = '',
    this.annualCost = 0,
    this.reportUrl = '',
    this.openCap = 0,
    this.overdueCap = 0,
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientAuditCompliance fromJson(Map<String, dynamic> json) =>
      ClientAuditCompliance(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        factoryId: (json['factoryId'] as num?)?.toInt(),
        factory: json['factory'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        auditName: json['auditName'] as String? ?? '',
        auditDate: json['auditDate'] as String? ?? '',
        expiryDate: json['expiryDate'] as String? ?? '',
        clientRating: json['clientRating'] as String? ?? '',
        annualCost: (json['annualCost'] as num?)?.toDouble() ?? 0,
        reportUrl: json['reportUrl'] as String? ?? '',
        openCap: (json['openCap'] as num?)?.toInt() ?? 0,
        overdueCap: (json['overdueCap'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'factoryId': factoryId,
    'factory': factory,
    'brand': brand,
    'auditName': auditName,
    'auditDate': auditDate,
    'expiryDate': expiryDate,
    'clientRating': clientRating,
    'annualCost': annualCost,
    'reportUrl': reportUrl,
    'openCap': openCap,
    'overdueCap': overdueCap,
  };

  ClientAuditCompliance copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    Object? factoryId = clientUnset,
    String? factory,
    String? brand,
    String? auditName,
    String? auditDate,
    String? expiryDate,
    String? clientRating,
    double? annualCost,
    String? reportUrl,
    int? openCap,
    int? overdueCap,
  }) => ClientAuditCompliance(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    factoryId: identical(factoryId, clientUnset)
        ? this.factoryId
        : factoryId as int?,
    factory: factory ?? this.factory,
    brand: brand ?? this.brand,
    auditName: auditName ?? this.auditName,
    auditDate: auditDate ?? this.auditDate,
    expiryDate: expiryDate ?? this.expiryDate,
    clientRating: clientRating ?? this.clientRating,
    annualCost: annualCost ?? this.annualCost,
    reportUrl: reportUrl ?? this.reportUrl,
    openCap: openCap ?? this.openCap,
    overdueCap: overdueCap ?? this.overdueCap,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientSamplingRequirement {
  final ClientRecordMeta meta;
  final int buyerId;
  final String sampleStage;
  final String brand;
  final int qty;
  final String uom;
  final bool colorWise;
  final String prerequisite1;
  final String prerequisite2;
  final bool neededBeforeBulk;
  final int position;

  const ClientSamplingRequirement({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.sampleStage = '',
    this.brand = '',
    this.qty = 0,
    this.uom = '',
    this.colorWise = false,
    this.prerequisite1 = '',
    this.prerequisite2 = '',
    this.neededBeforeBulk = false,
    this.position = 0,
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientSamplingRequirement fromJson(Map<String, dynamic> json) =>
      ClientSamplingRequirement(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        sampleStage: json['sampleStage'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        qty: (json['qty'] as num?)?.toInt() ?? 0,
        uom: json['uom'] as String? ?? '',
        colorWise: json['colorWise'] as bool? ?? false,
        prerequisite1: json['prerequisite1'] as String? ?? '',
        prerequisite2: json['prerequisite2'] as String? ?? '',
        neededBeforeBulk: json['neededBeforeBulk'] as bool? ?? false,
        position: (json['position'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'sampleStage': sampleStage,
    'brand': brand,
    'qty': qty,
    'uom': uom,
    'colorWise': colorWise,
    'prerequisite1': prerequisite1,
    'prerequisite2': prerequisite2,
    'neededBeforeBulk': neededBeforeBulk,
    'position': position,
  };

  ClientSamplingRequirement copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? sampleStage,
    String? brand,
    int? qty,
    String? uom,
    bool? colorWise,
    String? prerequisite1,
    String? prerequisite2,
    bool? neededBeforeBulk,
    int? position,
  }) => ClientSamplingRequirement(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    sampleStage: sampleStage ?? this.sampleStage,
    brand: brand ?? this.brand,
    qty: qty ?? this.qty,
    uom: uom ?? this.uom,
    colorWise: colorWise ?? this.colorWise,
    prerequisite1: prerequisite1 ?? this.prerequisite1,
    prerequisite2: prerequisite2 ?? this.prerequisite2,
    neededBeforeBulk: neededBeforeBulk ?? this.neededBeforeBulk,
    position: position ?? this.position,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientTestingRequirement {
  final ClientRecordMeta meta;
  final int buyerId;
  final String itemCategory;
  final String testSpecimen;
  final String brand;
  final String acceptanceCriteria;
  final String stageFrequency;
  final String lab;
  final String evidenceUrl;
  final String instructions;

  const ClientTestingRequirement({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.itemCategory = '',
    this.testSpecimen = '',
    this.brand = '',
    this.acceptanceCriteria = '',
    this.stageFrequency = '',
    this.lab = '',
    this.evidenceUrl = '',
    this.instructions = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientTestingRequirement fromJson(Map<String, dynamic> json) =>
      ClientTestingRequirement(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        itemCategory: json['itemCategory'] as String? ?? '',
        testSpecimen: json['testSpecimen'] as String? ?? '',
        brand: json['brand'] as String? ?? '',
        acceptanceCriteria: json['acceptanceCriteria'] as String? ?? '',
        stageFrequency: json['stageFrequency'] as String? ?? '',
        lab: json['lab'] as String? ?? '',
        evidenceUrl: json['evidenceUrl'] as String? ?? '',
        instructions: json['instructions'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'itemCategory': itemCategory,
    'testSpecimen': testSpecimen,
    'brand': brand,
    'acceptanceCriteria': acceptanceCriteria,
    'stageFrequency': stageFrequency,
    'lab': lab,
    'evidenceUrl': evidenceUrl,
    'instructions': instructions,
  };

  ClientTestingRequirement copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? itemCategory,
    String? testSpecimen,
    String? brand,
    String? acceptanceCriteria,
    String? stageFrequency,
    String? lab,
    String? evidenceUrl,
    String? instructions,
  }) => ClientTestingRequirement(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    itemCategory: itemCategory ?? this.itemCategory,
    testSpecimen: testSpecimen ?? this.testSpecimen,
    brand: brand ?? this.brand,
    acceptanceCriteria: acceptanceCriteria ?? this.acceptanceCriteria,
    stageFrequency: stageFrequency ?? this.stageFrequency,
    lab: lab ?? this.lab,
    evidenceUrl: evidenceUrl ?? this.evidenceUrl,
    instructions: instructions ?? this.instructions,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientQualityAssessment {
  final ClientRecordMeta meta;
  final int buyerId;
  final String brand;
  final String aqlLevel;
  final String initialRating;
  final String assessmentReason;
  final String assessedBy;
  final String assessmentDate;
  final String intelRating;

  const ClientQualityAssessment({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.brand = '',
    this.aqlLevel = '',
    this.initialRating = '',
    this.assessmentReason = '',
    this.assessedBy = '',
    this.assessmentDate = '',
    this.intelRating = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientQualityAssessment fromJson(Map<String, dynamic> json) =>
      ClientQualityAssessment(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        brand: json['brand'] as String? ?? '',
        aqlLevel: json['aqlLevel'] as String? ?? '',
        initialRating: json['initialRating'] as String? ?? '',
        assessmentReason: json['assessmentReason'] as String? ?? '',
        assessedBy: json['assessedBy'] as String? ?? '',
        assessmentDate: json['assessmentDate'] as String? ?? '',
        intelRating: json['intelRating'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'brand': brand,
    'aqlLevel': aqlLevel,
    'initialRating': initialRating,
    'assessmentReason': assessmentReason,
    'assessedBy': assessedBy,
    'assessmentDate': assessmentDate,
    'intelRating': intelRating,
  };

  ClientQualityAssessment copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? brand,
    String? aqlLevel,
    String? initialRating,
    String? assessmentReason,
    String? assessedBy,
    String? assessmentDate,
    String? intelRating,
  }) => ClientQualityAssessment(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    brand: brand ?? this.brand,
    aqlLevel: aqlLevel ?? this.aqlLevel,
    initialRating: initialRating ?? this.initialRating,
    assessmentReason: assessmentReason ?? this.assessmentReason,
    assessedBy: assessedBy ?? this.assessedBy,
    assessmentDate: assessmentDate ?? this.assessmentDate,
    intelRating: intelRating ?? this.intelRating,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientInspectionArrangement {
  final ClientRecordMeta meta;
  final int buyerId;
  final String brand;
  final String conductedBy;
  final String agency;
  final String costBorneBy;
  final double factorySharePercent;
  final String manualUrl;

  const ClientInspectionArrangement({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.brand = '',
    this.conductedBy = '',
    this.agency = '',
    this.costBorneBy = '',
    this.factorySharePercent = 0,
    this.manualUrl = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientInspectionArrangement fromJson(Map<String, dynamic> json) =>
      ClientInspectionArrangement(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        brand: json['brand'] as String? ?? '',
        conductedBy: json['conductedBy'] as String? ?? '',
        agency: json['agency'] as String? ?? '',
        costBorneBy: json['costBorneBy'] as String? ?? '',
        factorySharePercent:
            (json['factorySharePercent'] as num?)?.toDouble() ?? 0,
        manualUrl: json['manualUrl'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'brand': brand,
    'conductedBy': conductedBy,
    'agency': agency,
    'costBorneBy': costBorneBy,
    'factorySharePercent': factorySharePercent,
    'manualUrl': manualUrl,
  };

  ClientInspectionArrangement copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? brand,
    String? conductedBy,
    String? agency,
    String? costBorneBy,
    double? factorySharePercent,
    String? manualUrl,
  }) => ClientInspectionArrangement(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    brand: brand ?? this.brand,
    conductedBy: conductedBy ?? this.conductedBy,
    agency: agency ?? this.agency,
    costBorneBy: costBorneBy ?? this.costBorneBy,
    factorySharePercent: factorySharePercent ?? this.factorySharePercent,
    manualUrl: manualUrl ?? this.manualUrl,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientNominatedItem {
  final ClientRecordMeta meta;
  final int buyerId;
  final String itemCategory;
  final int? nominatedSupplierId;
  final String brand;
  final double costPerUnit;
  final String currency;
  final String validityDate;
  final String evidenceUrl;
  final String supplierName;
  final String approvedByName;
  final String approvedByRole;
  final DateTime? approvedAt;
  final String verificationStatus;

  const ClientNominatedItem({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.itemCategory = '',
    this.nominatedSupplierId,
    this.brand = '',
    this.costPerUnit = 0,
    this.currency = '',
    this.validityDate = '',
    this.evidenceUrl = '',
    this.supplierName = '',
    this.approvedByName = '',
    this.approvedByRole = '',
    this.approvedAt,
    this.verificationStatus = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientNominatedItem fromJson(Map<String, dynamic> json) =>
      ClientNominatedItem(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        itemCategory: json['itemCategory'] as String? ?? '',
        nominatedSupplierId: (json['nominatedSupplierId'] as num?)?.toInt(),
        brand: json['brand'] as String? ?? '',
        costPerUnit: (json['costPerUnit'] as num?)?.toDouble() ?? 0,
        currency: json['currency'] as String? ?? '',
        validityDate: json['validityDate'] as String? ?? '',
        evidenceUrl: json['evidenceUrl'] as String? ?? '',
        supplierName: json['supplierName'] as String? ?? '',
        approvedByName: json['approvedByName'] as String? ?? '',
        approvedByRole: json['approvedByRole'] as String? ?? '',
        approvedAt: DateTime.tryParse(json['approvedAt']?.toString() ?? ''),
        verificationStatus: json['verificationStatus'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'itemCategory': itemCategory,
    'nominatedSupplierId': nominatedSupplierId,
    'brand': brand,
    'costPerUnit': costPerUnit,
    'currency': currency,
    'validityDate': validityDate,
    'evidenceUrl': evidenceUrl,
    'supplierName': supplierName,
    'approvedByName': approvedByName,
    'approvedByRole': approvedByRole,
    'approvedAt': approvedAt?.toIso8601String(),
    'verificationStatus': verificationStatus,
  };

  ClientNominatedItem copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? itemCategory,
    Object? nominatedSupplierId = clientUnset,
    String? brand,
    double? costPerUnit,
    String? currency,
    String? validityDate,
    String? evidenceUrl,
    String? supplierName,
    String? approvedByName,
    String? approvedByRole,
    Object? approvedAt = clientUnset,
    String? verificationStatus,
  }) => ClientNominatedItem(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    itemCategory: itemCategory ?? this.itemCategory,
    nominatedSupplierId: identical(nominatedSupplierId, clientUnset)
        ? this.nominatedSupplierId
        : nominatedSupplierId as int?,
    brand: brand ?? this.brand,
    costPerUnit: costPerUnit ?? this.costPerUnit,
    currency: currency ?? this.currency,
    validityDate: validityDate ?? this.validityDate,
    evidenceUrl: evidenceUrl ?? this.evidenceUrl,
    supplierName: supplierName ?? this.supplierName,
    approvedByName: approvedByName ?? this.approvedByName,
    approvedByRole: approvedByRole ?? this.approvedByRole,
    approvedAt: identical(approvedAt, clientUnset)
        ? this.approvedAt
        : approvedAt as DateTime?,
    verificationStatus: verificationStatus ?? this.verificationStatus,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientMaterial {
  final ClientRecordMeta meta;
  final int buyerId;
  final int materialId;
  final int? nominatedSupplierId;
  final double defaultPrice;
  final String currency;
  final String notes;
  final bool isActive;
  final String materialName;
  final String department;
  final String itemCategory;
  final String subCategory;
  final String supplierName;
  final Object? certificateOverrides;
  final Object? testRequirementOverrides;

  const ClientMaterial({
    this.meta = const ClientRecordMeta(),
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
    this.certificateOverrides,
    this.testRequirementOverrides,
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientMaterial fromJson(Map<String, dynamic> json) => ClientMaterial(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    materialId: (json['materialId'] as num?)?.toInt() ?? 0,
    nominatedSupplierId: (json['nominatedSupplierId'] as num?)?.toInt(),
    defaultPrice: (json['defaultPrice'] as num?)?.toDouble() ?? 0,
    currency: json['currency'] as String? ?? '',
    notes: json['notes'] as String? ?? '',
    isActive: json['isActive'] as bool? ?? true,
    materialName: json['materialName'] as String? ?? '',
    department: json['department'] as String? ?? '',
    itemCategory: json['itemCategory'] as String? ?? '',
    subCategory: json['subCategory'] as String? ?? '',
    supplierName: json['supplierName'] as String? ?? '',
    certificateOverrides: json['certificateOverrides'],
    testRequirementOverrides: json['testRequirementOverrides'],
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'materialId': materialId,
    'nominatedSupplierId': nominatedSupplierId,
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

  ClientMaterial copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    int? materialId,
    Object? nominatedSupplierId = clientUnset,
    double? defaultPrice,
    String? currency,
    String? notes,
    bool? isActive,
    String? materialName,
    String? department,
    String? itemCategory,
    String? subCategory,
    String? supplierName,
    Object? certificateOverrides = clientUnset,
    Object? testRequirementOverrides = clientUnset,
  }) => ClientMaterial(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    materialId: materialId ?? this.materialId,
    nominatedSupplierId: identical(nominatedSupplierId, clientUnset)
        ? this.nominatedSupplierId
        : nominatedSupplierId as int?,
    defaultPrice: defaultPrice ?? this.defaultPrice,
    currency: currency ?? this.currency,
    notes: notes ?? this.notes,
    isActive: isActive ?? this.isActive,
    materialName: materialName ?? this.materialName,
    department: department ?? this.department,
    itemCategory: itemCategory ?? this.itemCategory,
    subCategory: subCategory ?? this.subCategory,
    supplierName: supplierName ?? this.supplierName,
    certificateOverrides: identical(certificateOverrides, clientUnset)
        ? this.certificateOverrides
        : certificateOverrides,
    testRequirementOverrides: identical(testRequirementOverrides, clientUnset)
        ? this.testRequirementOverrides
        : testRequirementOverrides,
  );
}
