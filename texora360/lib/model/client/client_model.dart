part of 'client.dart';

/// Shared record identity, ownership, audit trail and version metadata.
class ClientRecordMeta {
  final int id;
  final int ouId;
  final String ouName;
  final int ouGid;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;
  final bool visibility;
  final String createdByName;
  final String createdByRole;
  final String updatedByName;
  final String updatedByRole;
  final int version;
  final String changeReason;

  const ClientRecordMeta({
    this.id = 0,
    this.ouId = 0,
    this.ouName = '',
    this.ouGid = 0,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.visibility = true,
    this.createdByName = '',
    this.createdByRole = '',
    this.updatedByName = '',
    this.updatedByRole = '',
    this.version = 1,
    this.changeReason = '',
  });

  /// signal a grid/form uses to decide POST (create) vs PUT/PATCH (update).
  bool get isNew => id == 0;

  ClientRecordMeta fromJson(Map<String, dynamic> json) {
    return ClientRecordMeta(
      id: clientIntFrom(json['id']),
      ouId: clientIntFrom(json['ouId']),
      ouName: json['ouName'] as String? ?? '',
      ouGid: clientIntFrom(json['ouGid']),
      createdAt: clientParseDateTime(json['created_at']),
      updatedAt: clientParseDateTime(json['updated_at']),
      deletedAt: clientParseDateTime(json['deleted_at']),
      visibility: json['visibility'] as bool? ?? true,
      createdByName: json['createdByName'] as String? ?? '',
      createdByRole: json['createdByRole'] as String? ?? '',
      updatedByName: json['updatedByName'] as String? ?? '',
      updatedByRole: json['updatedByRole'] as String? ?? '',
      version: clientIntFrom(json['version'], 1),
      changeReason: json['changeReason'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    // ouId/ouName/ouGid are deliberately omitted: they're stamped
    // server-side from the caller's own identity (see
    // dbmodel.GenericService.Create/SetOrigin) precisely so a request

    // be inert at best.
    if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
    if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
    if (deletedAt != null) 'deleted_at': deletedAt!.toIso8601String(),
    'visibility': visibility,
    'createdByName': createdByName,
    'createdByRole': createdByRole,
    'updatedByName': updatedByName,
    'updatedByRole': updatedByRole,
    'version': version,
    'changeReason': changeReason,
  };

  ClientRecordMeta copyWith({
    int? id,
    int? ouId,
    String? ouName,
    int? ouGid,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool? visibility,
    String? createdByName,
    String? createdByRole,
    String? updatedByName,
    String? updatedByRole,
    int? version,
    String? changeReason,
  }) {
    return ClientRecordMeta(
      id: id ?? this.id,
      ouId: ouId ?? this.ouId,
      ouName: ouName ?? this.ouName,
      ouGid: ouGid ?? this.ouGid,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      visibility: visibility ?? this.visibility,
      createdByName: createdByName ?? this.createdByName,
      createdByRole: createdByRole ?? this.createdByRole,
      updatedByName: updatedByName ?? this.updatedByName,
      updatedByRole: updatedByRole ?? this.updatedByRole,
      version: version ?? this.version,
      changeReason: changeReason ?? this.changeReason,
    );
  }
}

/// Client model matching the buyer API JSON contract.
abstract class BaseModel<T> {
  String get modelKey;
  String get apiEndpoint;
  final String endpoint;
  final String? localId;
  final bool isEdited;
  final int id;
  final int ouId;
  final String ouName;
  final int ouGid;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;
  final bool visibility;
  final String createdByName;
  final String createdByRole;
  final String updatedByName;
  final String updatedByRole;
  final int version;
  final String changeReason;
  const BaseModel({
    this.endpoint = '',
    this.localId,
    this.isEdited = false,
    this.id = 0,
    this.ouId = 0,
    this.ouName = '',
    this.ouGid = 0,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.visibility = true,
    this.createdByName = '',
    this.createdByRole = '',
    this.updatedByName = '',
    this.updatedByRole = '',
    this.version = 1,
    this.changeReason = '',
  });
  bool get isNew => id == 0;
  T fromJson(Map<String, dynamic> json);
  Map<String, dynamic> toJson();
  Map<String, dynamic> baseJson() => {
    'id': id,
    'created_at': createdAt?.toIso8601String(),
    'updated_at': updatedAt?.toIso8601String(),
    'deleted_at': deletedAt?.toIso8601String(),
    'visibility': visibility,
    'createdByName': createdByName,
    'createdByRole': createdByRole,
    'updatedByName': updatedByName,
    'updatedByRole': updatedByRole,
    'version': version,
    'changeReason': changeReason,
  };
}

class Client extends BaseModel<Client> {
  @override
  String get modelKey => 'Client';
  @override
  String get apiEndpoint => 'buyers';
  final String buyerCode;
  final String clientType;
  final String clientLegalName;
  final String buyerName;
  final String label;
  final String buyerGroup;
  final String country;
  final String region;
  final String registrationNo;
  final String taxId;
  final String vendorCodeAtBuyer;
  final String managementTeam;
  final String website;
  final String registeredAddress;
  final String billingAddress;
  final bool billingSameAsRegistered;
  final String buyerPictureUrl;
  final int? billToBuyerId;
  final int? payerBuyerId;
  final String status;
  final int submittedById;
  final String submittedByName;
  final DateTime? submittedAt;
  final int approvedById;
  final String approvedByName;
  final DateTime? approvedAt;
  final int pendingOwnerId;
  final String pendingOwnerName;
  final String pendingOwnerRole;
  final String returnReason;
  final String returnedByName;
  final DateTime? returnedAt;
  final String inactiveReason;
  final String deactivatedByName;
  final DateTime? deactivatedAt;
  final Map<String, ClientSectionOwner> sectionOwners;
  final List<ClientBrand> brands;
  final List<ClientContact> contacts;
  final List<ClientShippingDestination> shippingDestinations;
  final List<ClientDocument> documents;
  final List<ClientBusinessInfo> businessInfo;
  final List<ClientSizeList> sizeList;
  final List<ClientCurrency> currencies;
  final List<ClientPaymentTerm> paymentTerms;
  final List<ClientOtherCharge> otherCharges;
  final List<ClientCommercialExpense> commercialExpenses;
  final List<ClientEarlyPaymentDiscount> earlyPaymentDiscounts;
  final List<ClientDefaultFunding> defaultFundings;
  final List<ClientFacility> facilities;
  final List<ClientFacilityCost> facilityCosts;
  final List<ClientCreditRating> creditRatings;
  final List<ClientExposure> exposures;
  final List<ClientInsurancePolicy> insurancePolicies;
  final List<ClientInsuranceCover> insuranceCovers;
  final List<ClientInsuranceCharge> insuranceCharges;
  final List<ClientBankInfo> bankInfo;
  final List<ClientCertificateRequirement> certificateRequirements;
  final List<ClientApprovedFactory> approvedFactories;
  final List<ClientAuditCompliance> auditCompliance;
  final List<ClientSamplingRequirement> samplingRequirements;
  final List<ClientTestingRequirement> testingRequirements;
  final List<ClientQualityAssessment> qualityAssessments;
  final List<ClientInspectionArrangement> inspectionArrangements;
  final List<ClientNominatedItem> nominatedItems;
  final List<ClientMaterial> materials;
  final String statusLabel;
  final ClientSetupResult setup;

  const Client({
    super.endpoint = 'buyers',
    super.localId,
    super.isEdited,
    super.id,
    super.ouId,
    super.ouName,
    super.ouGid,
    super.createdAt,
    super.updatedAt,
    super.deletedAt,
    super.visibility,
    super.createdByName,
    super.createdByRole,
    super.updatedByName,
    super.updatedByRole,
    super.version,
    super.changeReason,
    this.buyerCode = '',
    this.clientType = '',
    this.clientLegalName = '',
    this.buyerName = '',
    this.label = '',
    this.buyerGroup = '',
    this.country = '',
    this.region = '',
    this.registrationNo = '',
    this.taxId = '',
    this.vendorCodeAtBuyer = '',
    this.managementTeam = '',
    this.website = '',
    this.registeredAddress = '',
    this.billingAddress = '',
    this.billingSameAsRegistered = false,
    this.buyerPictureUrl = '',
    this.billToBuyerId,
    this.payerBuyerId,
    this.status = '',
    this.submittedById = 0,
    this.submittedByName = '',
    this.submittedAt,
    this.approvedById = 0,
    this.approvedByName = '',
    this.approvedAt,
    this.pendingOwnerId = 0,
    this.pendingOwnerName = '',
    this.pendingOwnerRole = '',
    this.returnReason = '',
    this.returnedByName = '',
    this.returnedAt,
    this.inactiveReason = '',
    this.deactivatedByName = '',
    this.deactivatedAt,
    this.sectionOwners = const {},
    this.brands = const [],
    this.contacts = const [],
    this.shippingDestinations = const [],
    this.documents = const [],
    this.businessInfo = const [],
    this.sizeList = const [],
    this.currencies = const [],
    this.paymentTerms = const [],
    this.otherCharges = const [],
    this.commercialExpenses = const [],
    this.earlyPaymentDiscounts = const [],
    this.defaultFundings = const [],
    this.facilities = const [],
    this.facilityCosts = const [],
    this.creditRatings = const [],
    this.exposures = const [],
    this.insurancePolicies = const [],
    this.insuranceCovers = const [],
    this.insuranceCharges = const [],
    this.bankInfo = const [],
    this.certificateRequirements = const [],
    this.approvedFactories = const [],
    this.auditCompliance = const [],
    this.samplingRequirements = const [],
    this.testingRequirements = const [],
    this.qualityAssessments = const [],
    this.inspectionArrangements = const [],
    this.nominatedItems = const [],
    this.materials = const [],
    this.statusLabel = '',
    this.setup = const ClientSetupResult(),
  });

  @override
  Client fromJson(Map<String, dynamic> json) => Client(
    id: clientIntFrom(json['id'], id),
    ouId: clientIntFrom(json['ouId']),
    ouName: json['ouName'] as String? ?? '',
    ouGid: clientIntFrom(json['ouGid']),
    createdAt: clientParseDateTime(json['created_at']),
    updatedAt: clientParseDateTime(json['updated_at']),
    deletedAt: clientParseDateTime(json['deleted_at']),
    visibility: json['visibility'] as bool? ?? true,
    createdByName: json['createdByName'] as String? ?? '',
    createdByRole: json['createdByRole'] as String? ?? '',
    updatedByName: json['updatedByName'] as String? ?? '',
    updatedByRole: json['updatedByRole'] as String? ?? '',
    version: clientIntFrom(json['version'], 1),
    changeReason: json['changeReason'] as String? ?? '',
    localId: localId,
    isEdited: false,
    buyerCode: json['buyerCode'] as String? ?? '',
    clientType: json['clientType'] as String? ?? '',
    clientLegalName: json['clientLegalName'] as String? ?? '',
    buyerName: json['buyerName'] as String? ?? '',
    label: json['label'] as String? ?? '',
    buyerGroup: json['buyerGroup'] as String? ?? '',
    country: json['country'] as String? ?? '',
    region: json['region'] as String? ?? '',
    registrationNo: json['registrationNo'] as String? ?? '',
    taxId: json['taxId'] as String? ?? '',
    vendorCodeAtBuyer: json['vendorCodeAtBuyer'] as String? ?? '',
    managementTeam: json['managementTeam'] as String? ?? '',
    website: json['website'] as String? ?? '',
    registeredAddress: json['registeredAddress'] as String? ?? '',
    billingAddress: json['billingAddress'] as String? ?? '',
    billingSameAsRegistered: json['billingSameAsRegistered'] as bool? ?? false,
    buyerPictureUrl: json['buyerPictureUrl'] as String? ?? '',
    billToBuyerId: (json['billToBuyerId'] as num?)?.toInt(),
    payerBuyerId: (json['payerBuyerId'] as num?)?.toInt(),
    status: json['status'] as String? ?? '',
    submittedById: (json['submittedById'] as num?)?.toInt() ?? 0,
    submittedByName: json['submittedByName'] as String? ?? '',
    submittedAt: DateTime.tryParse(json['submittedAt']?.toString() ?? ''),
    approvedById: (json['approvedById'] as num?)?.toInt() ?? 0,
    approvedByName: json['approvedByName'] as String? ?? '',
    approvedAt: DateTime.tryParse(json['approvedAt']?.toString() ?? ''),
    pendingOwnerId: (json['pendingOwnerId'] as num?)?.toInt() ?? 0,
    pendingOwnerName: json['pendingOwnerName'] as String? ?? '',
    pendingOwnerRole: json['pendingOwnerRole'] as String? ?? '',
    returnReason: json['returnReason'] as String? ?? '',
    returnedByName: json['returnedByName'] as String? ?? '',
    returnedAt: DateTime.tryParse(json['returnedAt']?.toString() ?? ''),
    inactiveReason: json['inactiveReason'] as String? ?? '',
    deactivatedByName: json['deactivatedByName'] as String? ?? '',
    deactivatedAt: DateTime.tryParse(json['deactivatedAt']?.toString() ?? ''),
    sectionOwners: clientMapFrom(json['sectionOwners']).map(
      (key, value) =>
          MapEntry(key, ClientSectionOwner().fromJson(clientMapFrom(value))),
    ),
    brands: clientListFrom(
      json['brands'],
      (value) => ClientBrand().fromJson(clientMapFrom(value)),
    ),
    contacts: clientListFrom(
      json['contacts'],
      (value) => ClientContact().fromJson(clientMapFrom(value)),
    ),
    shippingDestinations: clientListFrom(
      json['shippingDestinations'],
      (value) => ClientShippingDestination().fromJson(clientMapFrom(value)),
    ),
    documents: clientListFrom(
      json['documents'],
      (value) => ClientDocument().fromJson(clientMapFrom(value)),
    ),
    businessInfo: clientListFrom(
      json['businessInfo'],
      (value) => ClientBusinessInfo().fromJson(clientMapFrom(value)),
    ),
    sizeList: clientListFrom(
      json['sizeList'],
      (value) => ClientSizeList().fromJson(clientMapFrom(value)),
    ),
    currencies: clientListFrom(
      json['currencies'],
      (value) => ClientCurrency().fromJson(clientMapFrom(value)),
    ),
    paymentTerms: clientListFrom(
      json['paymentTerms'],
      (value) => ClientPaymentTerm().fromJson(clientMapFrom(value)),
    ),
    otherCharges: clientListFrom(
      json['otherCharges'],
      (value) => ClientOtherCharge().fromJson(clientMapFrom(value)),
    ),
    commercialExpenses: clientListFrom(
      json['commercialExpenses'],
      (value) => ClientCommercialExpense().fromJson(clientMapFrom(value)),
    ),
    earlyPaymentDiscounts: clientListFrom(
      json['earlyPaymentDiscounts'],
      (value) => ClientEarlyPaymentDiscount().fromJson(clientMapFrom(value)),
    ),
    defaultFundings: clientListFrom(
      json['defaultFundings'],
      (value) => ClientDefaultFunding().fromJson(clientMapFrom(value)),
    ),
    facilities: clientListFrom(
      json['facilities'],
      (value) => ClientFacility().fromJson(clientMapFrom(value)),
    ),
    facilityCosts: clientListFrom(
      json['facilityCosts'],
      (value) => ClientFacilityCost().fromJson(clientMapFrom(value)),
    ),
    creditRatings: clientListFrom(
      json['creditRatings'],
      (value) => ClientCreditRating().fromJson(clientMapFrom(value)),
    ),
    exposures: clientListFrom(
      json['exposures'],
      (value) => ClientExposure().fromJson(clientMapFrom(value)),
    ),
    insurancePolicies: clientListFrom(
      json['insurancePolicies'],
      (value) => ClientInsurancePolicy().fromJson(clientMapFrom(value)),
    ),
    insuranceCovers: clientListFrom(
      json['insuranceCovers'],
      (value) => ClientInsuranceCover().fromJson(clientMapFrom(value)),
    ),
    insuranceCharges: clientListFrom(
      json['insuranceCharges'],
      (value) => ClientInsuranceCharge().fromJson(clientMapFrom(value)),
    ),
    bankInfo: clientListFrom(
      json['bankInfo'],
      (value) => ClientBankInfo().fromJson(clientMapFrom(value)),
    ),
    certificateRequirements: clientListFrom(
      json['certificateRequirements'],
      (value) => ClientCertificateRequirement().fromJson(clientMapFrom(value)),
    ),
    approvedFactories: clientListFrom(
      json['approvedFactories'],
      (value) => ClientApprovedFactory().fromJson(clientMapFrom(value)),
    ),
    auditCompliance: clientListFrom(
      json['auditCompliance'],
      (value) => ClientAuditCompliance().fromJson(clientMapFrom(value)),
    ),
    samplingRequirements: clientListFrom(
      json['samplingRequirements'],
      (value) => ClientSamplingRequirement().fromJson(clientMapFrom(value)),
    ),
    testingRequirements: clientListFrom(
      json['testingRequirements'],
      (value) => ClientTestingRequirement().fromJson(clientMapFrom(value)),
    ),
    qualityAssessments: clientListFrom(
      json['qualityAssessments'],
      (value) => ClientQualityAssessment().fromJson(clientMapFrom(value)),
    ),
    inspectionArrangements: clientListFrom(
      json['inspectionArrangements'],
      (value) => ClientInspectionArrangement().fromJson(clientMapFrom(value)),
    ),
    nominatedItems: clientListFrom(
      json['nominatedItems'],
      (value) => ClientNominatedItem().fromJson(clientMapFrom(value)),
    ),
    materials: clientListFrom(
      json['materials'],
      (value) => ClientMaterial().fromJson(clientMapFrom(value)),
    ),
    statusLabel: json['statusLabel'] as String? ?? '',
    setup: ClientSetupResult().fromJson(clientMapFrom(json['setup'])),
  );

  @override
  Map<String, dynamic> toJson() => {
    ...baseJson(),
    'buyerCode': buyerCode,
    'clientType': clientType,
    'clientLegalName': clientLegalName,
    'buyerName': buyerName,
    'label': label,
    'buyerGroup': buyerGroup,
    'country': country,
    'region': region,
    'registrationNo': registrationNo,
    'taxId': taxId,
    'vendorCodeAtBuyer': vendorCodeAtBuyer,
    'managementTeam': managementTeam,
    'website': website,
    'registeredAddress': registeredAddress,
    'billingAddress': billingAddress,
    'billingSameAsRegistered': billingSameAsRegistered,
    'buyerPictureUrl': buyerPictureUrl,
    'billToBuyerId': billToBuyerId,
    'payerBuyerId': payerBuyerId,
    'status': status,
    'submittedById': submittedById,
    'submittedByName': submittedByName,
    'submittedAt': submittedAt?.toIso8601String(),
    'approvedById': approvedById,
    'approvedByName': approvedByName,
    'approvedAt': approvedAt?.toIso8601String(),
    'pendingOwnerId': pendingOwnerId,
    'pendingOwnerName': pendingOwnerName,
    'pendingOwnerRole': pendingOwnerRole,
    'returnReason': returnReason,
    'returnedByName': returnedByName,
    'returnedAt': returnedAt?.toIso8601String(),
    'inactiveReason': inactiveReason,
    'deactivatedByName': deactivatedByName,
    'deactivatedAt': deactivatedAt?.toIso8601String(),
    'sectionOwners': sectionOwners.map(
      (key, value) => MapEntry(key, value.toJson()),
    ),
    'brands': brands.map((value) => value.toJson()).toList(),
    'contacts': contacts.map((value) => value.toJson()).toList(),
    'shippingDestinations': shippingDestinations
        .map((value) => value.toJson())
        .toList(),
    'documents': documents.map((value) => value.toJson()).toList(),
    'businessInfo': businessInfo.map((value) => value.toJson()).toList(),
    'sizeList': sizeList.map((value) => value.toJson()).toList(),
    'currencies': currencies.map((value) => value.toJson()).toList(),
    'paymentTerms': paymentTerms.map((value) => value.toJson()).toList(),
    'otherCharges': otherCharges.map((value) => value.toJson()).toList(),
    'commercialExpenses': commercialExpenses
        .map((value) => value.toJson())
        .toList(),
    'earlyPaymentDiscounts': earlyPaymentDiscounts
        .map((value) => value.toJson())
        .toList(),
    'defaultFundings': defaultFundings.map((value) => value.toJson()).toList(),
    'facilities': facilities.map((value) => value.toJson()).toList(),
    'facilityCosts': facilityCosts.map((value) => value.toJson()).toList(),
    'creditRatings': creditRatings.map((value) => value.toJson()).toList(),
    'exposures': exposures.map((value) => value.toJson()).toList(),
    'insurancePolicies': insurancePolicies
        .map((value) => value.toJson())
        .toList(),
    'insuranceCovers': insuranceCovers.map((value) => value.toJson()).toList(),
    'insuranceCharges': insuranceCharges
        .map((value) => value.toJson())
        .toList(),
    'bankInfo': bankInfo.map((value) => value.toJson()).toList(),
    'certificateRequirements': certificateRequirements
        .map((value) => value.toJson())
        .toList(),
    'approvedFactories': approvedFactories
        .map((value) => value.toJson())
        .toList(),
    'auditCompliance': auditCompliance.map((value) => value.toJson()).toList(),
    'samplingRequirements': samplingRequirements
        .map((value) => value.toJson())
        .toList(),
    'testingRequirements': testingRequirements
        .map((value) => value.toJson())
        .toList(),
    'qualityAssessments': qualityAssessments
        .map((value) => value.toJson())
        .toList(),
    'inspectionArrangements': inspectionArrangements
        .map((value) => value.toJson())
        .toList(),
    'nominatedItems': nominatedItems.map((value) => value.toJson()).toList(),
    'materials': materials.map((value) => value.toJson()).toList(),
    'statusLabel': statusLabel,
    'setup': setup.toJson(),
  };

  Client copyWith({
    int? id,
    int? ouId,
    String? ouName,
    int? ouGid,
    Object? createdAt = clientUnset,
    Object? updatedAt = clientUnset,
    Object? deletedAt = clientUnset,
    bool? visibility,
    String? createdByName,
    String? createdByRole,
    String? updatedByName,
    String? updatedByRole,
    int? version,
    String? changeReason,
    String? endpoint,
    String? localId,
    bool? isEdited,
    String? buyerCode,
    String? clientType,
    String? clientLegalName,
    String? buyerName,
    String? label,
    String? buyerGroup,
    String? country,
    String? region,
    String? registrationNo,
    String? taxId,
    String? vendorCodeAtBuyer,
    String? managementTeam,
    String? website,
    String? registeredAddress,
    String? billingAddress,
    bool? billingSameAsRegistered,
    String? buyerPictureUrl,
    Object? billToBuyerId = clientUnset,
    Object? payerBuyerId = clientUnset,
    String? status,
    int? submittedById,
    String? submittedByName,
    Object? submittedAt = clientUnset,
    int? approvedById,
    String? approvedByName,
    Object? approvedAt = clientUnset,
    int? pendingOwnerId,
    String? pendingOwnerName,
    String? pendingOwnerRole,
    String? returnReason,
    String? returnedByName,
    Object? returnedAt = clientUnset,
    String? inactiveReason,
    String? deactivatedByName,
    Object? deactivatedAt = clientUnset,
    Map<String, ClientSectionOwner>? sectionOwners,
    List<ClientBrand>? brands,
    List<ClientContact>? contacts,
    List<ClientShippingDestination>? shippingDestinations,
    List<ClientDocument>? documents,
    List<ClientBusinessInfo>? businessInfo,
    List<ClientSizeList>? sizeList,
    List<ClientCurrency>? currencies,
    List<ClientPaymentTerm>? paymentTerms,
    List<ClientOtherCharge>? otherCharges,
    List<ClientCommercialExpense>? commercialExpenses,
    List<ClientEarlyPaymentDiscount>? earlyPaymentDiscounts,
    List<ClientDefaultFunding>? defaultFundings,
    List<ClientFacility>? facilities,
    List<ClientFacilityCost>? facilityCosts,
    List<ClientCreditRating>? creditRatings,
    List<ClientExposure>? exposures,
    List<ClientInsurancePolicy>? insurancePolicies,
    List<ClientInsuranceCover>? insuranceCovers,
    List<ClientInsuranceCharge>? insuranceCharges,
    List<ClientBankInfo>? bankInfo,
    List<ClientCertificateRequirement>? certificateRequirements,
    List<ClientApprovedFactory>? approvedFactories,
    List<ClientAuditCompliance>? auditCompliance,
    List<ClientSamplingRequirement>? samplingRequirements,
    List<ClientTestingRequirement>? testingRequirements,
    List<ClientQualityAssessment>? qualityAssessments,
    List<ClientInspectionArrangement>? inspectionArrangements,
    List<ClientNominatedItem>? nominatedItems,
    List<ClientMaterial>? materials,
    String? statusLabel,
    ClientSetupResult? setup,
  }) => Client(
    id: id ?? this.id,
    ouId: ouId ?? this.ouId,
    ouName: ouName ?? this.ouName,
    ouGid: ouGid ?? this.ouGid,
    createdAt: identical(createdAt, clientUnset)
        ? this.createdAt
        : createdAt as DateTime?,
    updatedAt: identical(updatedAt, clientUnset)
        ? this.updatedAt
        : updatedAt as DateTime?,
    deletedAt: identical(deletedAt, clientUnset)
        ? this.deletedAt
        : deletedAt as DateTime?,
    visibility: visibility ?? this.visibility,
    createdByName: createdByName ?? this.createdByName,
    createdByRole: createdByRole ?? this.createdByRole,
    updatedByName: updatedByName ?? this.updatedByName,
    updatedByRole: updatedByRole ?? this.updatedByRole,
    version: version ?? this.version,
    changeReason: changeReason ?? this.changeReason,
    endpoint: endpoint ?? this.endpoint,
    localId: localId ?? this.localId,
    isEdited: isEdited ?? this.isEdited,
    buyerCode: buyerCode ?? this.buyerCode,
    clientType: clientType ?? this.clientType,
    clientLegalName: clientLegalName ?? this.clientLegalName,
    buyerName: buyerName ?? this.buyerName,
    label: label ?? this.label,
    buyerGroup: buyerGroup ?? this.buyerGroup,
    country: country ?? this.country,
    region: region ?? this.region,
    registrationNo: registrationNo ?? this.registrationNo,
    taxId: taxId ?? this.taxId,
    vendorCodeAtBuyer: vendorCodeAtBuyer ?? this.vendorCodeAtBuyer,
    managementTeam: managementTeam ?? this.managementTeam,
    website: website ?? this.website,
    registeredAddress: registeredAddress ?? this.registeredAddress,
    billingAddress: billingAddress ?? this.billingAddress,
    billingSameAsRegistered:
        billingSameAsRegistered ?? this.billingSameAsRegistered,
    buyerPictureUrl: buyerPictureUrl ?? this.buyerPictureUrl,
    billToBuyerId: identical(billToBuyerId, clientUnset)
        ? this.billToBuyerId
        : billToBuyerId as int?,
    payerBuyerId: identical(payerBuyerId, clientUnset)
        ? this.payerBuyerId
        : payerBuyerId as int?,
    status: status ?? this.status,
    submittedById: submittedById ?? this.submittedById,
    submittedByName: submittedByName ?? this.submittedByName,
    submittedAt: identical(submittedAt, clientUnset)
        ? this.submittedAt
        : submittedAt as DateTime?,
    approvedById: approvedById ?? this.approvedById,
    approvedByName: approvedByName ?? this.approvedByName,
    approvedAt: identical(approvedAt, clientUnset)
        ? this.approvedAt
        : approvedAt as DateTime?,
    pendingOwnerId: pendingOwnerId ?? this.pendingOwnerId,
    pendingOwnerName: pendingOwnerName ?? this.pendingOwnerName,
    pendingOwnerRole: pendingOwnerRole ?? this.pendingOwnerRole,
    returnReason: returnReason ?? this.returnReason,
    returnedByName: returnedByName ?? this.returnedByName,
    returnedAt: identical(returnedAt, clientUnset)
        ? this.returnedAt
        : returnedAt as DateTime?,
    inactiveReason: inactiveReason ?? this.inactiveReason,
    deactivatedByName: deactivatedByName ?? this.deactivatedByName,
    deactivatedAt: identical(deactivatedAt, clientUnset)
        ? this.deactivatedAt
        : deactivatedAt as DateTime?,
    sectionOwners: sectionOwners ?? this.sectionOwners,
    brands: brands ?? this.brands,
    contacts: contacts ?? this.contacts,
    shippingDestinations: shippingDestinations ?? this.shippingDestinations,
    documents: documents ?? this.documents,
    businessInfo: businessInfo ?? this.businessInfo,
    sizeList: sizeList ?? this.sizeList,
    currencies: currencies ?? this.currencies,
    paymentTerms: paymentTerms ?? this.paymentTerms,
    otherCharges: otherCharges ?? this.otherCharges,
    commercialExpenses: commercialExpenses ?? this.commercialExpenses,
    earlyPaymentDiscounts: earlyPaymentDiscounts ?? this.earlyPaymentDiscounts,
    defaultFundings: defaultFundings ?? this.defaultFundings,
    facilities: facilities ?? this.facilities,
    facilityCosts: facilityCosts ?? this.facilityCosts,
    creditRatings: creditRatings ?? this.creditRatings,
    exposures: exposures ?? this.exposures,
    insurancePolicies: insurancePolicies ?? this.insurancePolicies,
    insuranceCovers: insuranceCovers ?? this.insuranceCovers,
    insuranceCharges: insuranceCharges ?? this.insuranceCharges,
    bankInfo: bankInfo ?? this.bankInfo,
    certificateRequirements:
        certificateRequirements ?? this.certificateRequirements,
    approvedFactories: approvedFactories ?? this.approvedFactories,
    auditCompliance: auditCompliance ?? this.auditCompliance,
    samplingRequirements: samplingRequirements ?? this.samplingRequirements,
    testingRequirements: testingRequirements ?? this.testingRequirements,
    qualityAssessments: qualityAssessments ?? this.qualityAssessments,
    inspectionArrangements:
        inspectionArrangements ?? this.inspectionArrangements,
    nominatedItems: nominatedItems ?? this.nominatedItems,
    materials: materials ?? this.materials,
    statusLabel: statusLabel ?? this.statusLabel,
    setup: setup ?? this.setup,
  );
}
