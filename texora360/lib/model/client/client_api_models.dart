part of 'client.dart';

/// Client model matching the buyer API JSON contract.
class ClientSectionOwner {
  final int userId;
  final String name;
  final String role;

  const ClientSectionOwner({this.userId = 0, this.name = '', this.role = ''});

  ClientSectionOwner fromJson(Map<String, dynamic> json) => ClientSectionOwner(
    userId: (json['userId'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    role: json['role'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'name': name,
    'role': role,
  };

  ClientSectionOwner copyWith({int? userId, String? name, String? role}) =>
      ClientSectionOwner(
        userId: userId ?? this.userId,
        name: name ?? this.name,
        role: role ?? this.role,
      );
}

/// Client model matching the buyer API JSON contract.
class ClientSectionStatus {
  final String key;
  final String label;
  final String ownerRole;
  final ClientSectionOwner? owner;
  final bool blocking;
  final bool complete;
  final List<ClientFieldError> missing;

  const ClientSectionStatus({
    this.key = '',
    this.label = '',
    this.ownerRole = '',
    this.owner,
    this.blocking = false,
    this.complete = false,
    this.missing = const [],
  });

  ClientSectionStatus fromJson(Map<String, dynamic> json) =>
      ClientSectionStatus(
        key: json['key'] as String? ?? '',
        label: json['label'] as String? ?? '',
        ownerRole: json['ownerRole'] as String? ?? '',
        owner: json['owner'] == null
            ? null
            : ClientSectionOwner().fromJson(clientMapFrom(json['owner'])),
        blocking: json['blocking'] as bool? ?? false,
        complete: json['complete'] as bool? ?? false,
        missing: clientListFrom(
          json['missing'],
          (value) => ClientFieldError().fromJson(clientMapFrom(value)),
        ),
      );

  Map<String, dynamic> toJson() => {
    'key': key,
    'label': label,
    'ownerRole': ownerRole,
    'owner': owner?.toJson(),
    'blocking': blocking,
    'complete': complete,
    'missing': missing.map((value) => value.toJson()).toList(),
  };

  ClientSectionStatus copyWith({
    String? key,
    String? label,
    String? ownerRole,
    Object? owner = clientUnset,
    bool? blocking,
    bool? complete,
    List<ClientFieldError>? missing,
  }) => ClientSectionStatus(
    key: key ?? this.key,
    label: label ?? this.label,
    ownerRole: ownerRole ?? this.ownerRole,
    owner: identical(owner, clientUnset)
        ? this.owner
        : owner as ClientSectionOwner?,
    blocking: blocking ?? this.blocking,
    complete: complete ?? this.complete,
    missing: missing ?? this.missing,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientSetupResult {
  final List<ClientSectionStatus> sections;
  final bool canSubmit;
  final bool selectable;
  final List<ClientFieldError> missing;

  const ClientSetupResult({
    this.sections = const [],
    this.canSubmit = false,
    this.selectable = false,
    this.missing = const [],
  });

  ClientSetupResult fromJson(Map<String, dynamic> json) => ClientSetupResult(
    sections: clientListFrom(
      json['sections'],
      (value) => ClientSectionStatus().fromJson(clientMapFrom(value)),
    ),
    canSubmit: json['canSubmit'] as bool? ?? false,
    selectable: json['selectable'] as bool? ?? false,
    missing: clientListFrom(
      json['missing'],
      (value) => ClientFieldError().fromJson(clientMapFrom(value)),
    ),
  );

  Map<String, dynamic> toJson() => {
    'sections': sections.map((value) => value.toJson()).toList(),
    'canSubmit': canSubmit,
    'selectable': selectable,
    'missing': missing.map((value) => value.toJson()).toList(),
  };

  ClientSetupResult copyWith({
    List<ClientSectionStatus>? sections,
    bool? canSubmit,
    bool? selectable,
    List<ClientFieldError>? missing,
  }) => ClientSetupResult(
    sections: sections ?? this.sections,
    canSubmit: canSubmit ?? this.canSubmit,
    selectable: selectable ?? this.selectable,
    missing: missing ?? this.missing,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientFieldError {
  final String field;
  final String tag;
  final String message;

  const ClientFieldError({this.field = '', this.tag = '', this.message = ''});

  ClientFieldError fromJson(Map<String, dynamic> json) => ClientFieldError(
    field: json['field'] as String? ?? '',
    tag: json['tag'] as String? ?? '',
    message: json['message'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'field': field,
    'tag': tag,
    'message': message,
  };

  ClientFieldError copyWith({String? field, String? tag, String? message}) =>
      ClientFieldError(
        field: field ?? this.field,
        tag: tag ?? this.tag,
        message: message ?? this.message,
      );
}

/// Client model matching the buyer API JSON contract.
class ClientValidationErrors {
  final List<ClientFieldError> errors;

  const ClientValidationErrors({this.errors = const []});

  ClientValidationErrors fromJson(Map<String, dynamic> json) =>
      ClientValidationErrors(
        errors: clientListFrom(
          json['errors'],
          (value) => ClientFieldError().fromJson(clientMapFrom(value)),
        ),
      );

  Map<String, dynamic> toJson() => {
    'errors': errors.map((value) => value.toJson()).toList(),
  };

  ClientValidationErrors copyWith({List<ClientFieldError>? errors}) =>
      ClientValidationErrors(errors: errors ?? this.errors);
}

/// Client model matching the buyer API JSON contract.
class ClientSummary {
  final int id;
  final int version;
  final String buyerCode;
  final String buyerName;
  final String clientLegalName;
  final String clientType;
  final String label;
  final String buyerGroup;
  final String country;
  final String region;
  final String status;
  final String statusLabel;
  final bool selectable;
  final String pendingOwnerName;
  final String pendingOwnerRole;
  final String returnReason;
  final String contactPersonName;
  final String email;
  final String phoneNumber;
  final String brand;
  final List<String> brands;
  final List<String> shippingDestinations;
  final List<String> departments;
  final List<ClientSizeListOption> sizeList;

  const ClientSummary({
    this.id = 0,
    this.version = 1,
    this.buyerCode = '',
    this.buyerName = '',
    this.clientLegalName = '',
    this.clientType = '',
    this.label = '',
    this.buyerGroup = '',
    this.country = '',
    this.region = '',
    this.status = '',
    this.statusLabel = '',
    this.selectable = false,
    this.pendingOwnerName = '',
    this.pendingOwnerRole = '',
    this.returnReason = '',
    this.contactPersonName = '',
    this.email = '',
    this.phoneNumber = '',
    this.brand = '',
    this.brands = const [],
    this.shippingDestinations = const [],
    this.departments = const [],
    this.sizeList = const [],
  });

  ClientSummary fromJson(Map<String, dynamic> json) => ClientSummary(
    id: (json['id'] as num?)?.toInt() ?? 0,
    version: (json['version'] as num?)?.toInt() ?? 1,
    buyerCode: json['buyerCode'] as String? ?? '',
    buyerName: json['buyerName'] as String? ?? '',
    clientLegalName: json['clientLegalName'] as String? ?? '',
    clientType: json['clientType'] as String? ?? '',
    label: json['label'] as String? ?? '',
    buyerGroup: json['buyerGroup'] as String? ?? '',
    country: json['country'] as String? ?? '',
    region: json['region'] as String? ?? '',
    status: json['status'] as String? ?? '',
    statusLabel: json['statusLabel'] as String? ?? '',
    selectable: json['selectable'] as bool? ?? false,
    pendingOwnerName: json['pendingOwnerName'] as String? ?? '',
    pendingOwnerRole: json['pendingOwnerRole'] as String? ?? '',
    returnReason: json['returnReason'] as String? ?? '',
    contactPersonName: json['contactPersonName'] as String? ?? '',
    email: json['email'] as String? ?? '',
    phoneNumber: json['phoneNumber'] as String? ?? '',
    brand: json['brand'] as String? ?? '',
    brands: clientListFrom(json['brands'], (value) => value as String? ?? ''),
    shippingDestinations: clientListFrom(
      json['shippingDestinations'],
      (value) => value as String? ?? '',
    ),
    departments: clientListFrom(
      json['departments'],
      (value) => value as String? ?? '',
    ),
    sizeList: clientListFrom(
      json['sizeList'],
      (value) => ClientSizeListOption().fromJson(clientMapFrom(value)),
    ),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'version': version,
    'buyerCode': buyerCode,
    'buyerName': buyerName,
    'clientLegalName': clientLegalName,
    'clientType': clientType,
    'label': label,
    'buyerGroup': buyerGroup,
    'country': country,
    'region': region,
    'status': status,
    'statusLabel': statusLabel,
    'selectable': selectable,
    'pendingOwnerName': pendingOwnerName,
    'pendingOwnerRole': pendingOwnerRole,
    'returnReason': returnReason,
    'contactPersonName': contactPersonName,
    'email': email,
    'phoneNumber': phoneNumber,
    'brand': brand,
    'brands': brands,
    'shippingDestinations': shippingDestinations,
    'departments': departments,
    'sizeList': sizeList.map((value) => value.toJson()).toList(),
  };

  ClientSummary copyWith({
    int? id,
    int? version,
    String? buyerCode,
    String? buyerName,
    String? clientLegalName,
    String? clientType,
    String? label,
    String? buyerGroup,
    String? country,
    String? region,
    String? status,
    String? statusLabel,
    bool? selectable,
    String? pendingOwnerName,
    String? pendingOwnerRole,
    String? returnReason,
    String? contactPersonName,
    String? email,
    String? phoneNumber,
    String? brand,
    List<String>? brands,
    List<String>? shippingDestinations,
    List<String>? departments,
    List<ClientSizeListOption>? sizeList,
  }) => ClientSummary(
    id: id ?? this.id,
    version: version ?? this.version,
    buyerCode: buyerCode ?? this.buyerCode,
    buyerName: buyerName ?? this.buyerName,
    clientLegalName: clientLegalName ?? this.clientLegalName,
    clientType: clientType ?? this.clientType,
    label: label ?? this.label,
    buyerGroup: buyerGroup ?? this.buyerGroup,
    country: country ?? this.country,
    region: region ?? this.region,
    status: status ?? this.status,
    statusLabel: statusLabel ?? this.statusLabel,
    selectable: selectable ?? this.selectable,
    pendingOwnerName: pendingOwnerName ?? this.pendingOwnerName,
    pendingOwnerRole: pendingOwnerRole ?? this.pendingOwnerRole,
    returnReason: returnReason ?? this.returnReason,
    contactPersonName: contactPersonName ?? this.contactPersonName,
    email: email ?? this.email,
    phoneNumber: phoneNumber ?? this.phoneNumber,
    brand: brand ?? this.brand,
    brands: brands ?? this.brands,
    shippingDestinations: shippingDestinations ?? this.shippingDestinations,
    departments: departments ?? this.departments,
    sizeList: sizeList ?? this.sizeList,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientSizeListOption {
  final String department;
  final String productCategory;
  final String sizeType;

  const ClientSizeListOption({
    this.department = '',
    this.productCategory = '',
    this.sizeType = '',
  });

  ClientSizeListOption fromJson(Map<String, dynamic> json) =>
      ClientSizeListOption(
        department: json['department'] as String? ?? '',
        productCategory: json['productCategory'] as String? ?? '',
        sizeType: json['sizeType'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    'department': department,
    'productCategory': productCategory,
    'sizeType': sizeType,
  };

  ClientSizeListOption copyWith({
    String? department,
    String? productCategory,
    String? sizeType,
  }) => ClientSizeListOption(
    department: department ?? this.department,
    productCategory: productCategory ?? this.productCategory,
    sizeType: sizeType ?? this.sizeType,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientEntityRef {
  final int id;
  final String buyerCode;
  final String buyerName;
  final String clientLegalName;
  final String status;

  const ClientEntityRef({
    this.id = 0,
    this.buyerCode = '',
    this.buyerName = '',
    this.clientLegalName = '',
    this.status = '',
  });

  ClientEntityRef fromJson(Map<String, dynamic> json) => ClientEntityRef(
    id: (json['id'] as num?)?.toInt() ?? 0,
    buyerCode: json['buyerCode'] as String? ?? '',
    buyerName: json['buyerName'] as String? ?? '',
    clientLegalName: json['clientLegalName'] as String? ?? '',
    status: json['status'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'buyerCode': buyerCode,
    'buyerName': buyerName,
    'clientLegalName': clientLegalName,
    'status': status,
  };

  ClientEntityRef copyWith({
    int? id,
    String? buyerCode,
    String? buyerName,
    String? clientLegalName,
    String? status,
  }) => ClientEntityRef(
    id: id ?? this.id,
    buyerCode: buyerCode ?? this.buyerCode,
    buyerName: buyerName ?? this.buyerName,
    clientLegalName: clientLegalName ?? this.clientLegalName,
    status: status ?? this.status,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientOrderContext {
  final ClientEntityRef buyer;
  final String buyerGroup;
  final bool selectable;
  final ClientEntityRef billTo;
  final ClientEntityRef payer;
  final ClientEntityRef paymentTermsFrom;
  final ClientEntityRef creditExposureFrom;
  final List<ClientPaymentTerm> paymentTerms;
  final List<ClientExposure> exposures;
  final List<ClientFacility> facilities;
  final List<ClientCreditRating> creditRatings;
  final List<ClientInsurancePolicy> insurancePolicies;
  final List<ClientCurrency> currencies;
  final Map<String, ClientContact?> primaryContacts;
  final List<ClientSamplingRequirement> samplingPlan;
  final List<ClientDocument> supplierDocuments;
  /// Where the buyer ships, with consignee and ports (#1850).
  final List<ClientShippingDestination> shippingDestinations;

  const ClientOrderContext({
    this.buyer = const ClientEntityRef(),
    this.buyerGroup = '',
    this.selectable = false,
    this.billTo = const ClientEntityRef(),
    this.payer = const ClientEntityRef(),
    this.paymentTermsFrom = const ClientEntityRef(),
    this.creditExposureFrom = const ClientEntityRef(),
    this.paymentTerms = const [],
    this.exposures = const [],
    this.facilities = const [],
    this.creditRatings = const [],
    this.insurancePolicies = const [],
    this.currencies = const [],
    this.primaryContacts = const {},
    this.samplingPlan = const [],
    this.supplierDocuments = const [],
    this.shippingDestinations = const [],
  });

  ClientOrderContext fromJson(Map<String, dynamic> json) => ClientOrderContext(
    buyer: ClientEntityRef().fromJson(clientMapFrom(json['buyer'])),
    buyerGroup: json['buyerGroup'] as String? ?? '',
    selectable: json['selectable'] as bool? ?? false,
    billTo: ClientEntityRef().fromJson(clientMapFrom(json['billTo'])),
    payer: ClientEntityRef().fromJson(clientMapFrom(json['payer'])),
    paymentTermsFrom: ClientEntityRef().fromJson(
      clientMapFrom(json['paymentTermsFrom']),
    ),
    creditExposureFrom: ClientEntityRef().fromJson(
      clientMapFrom(json['creditExposureFrom']),
    ),
    paymentTerms: clientListFrom(
      json['paymentTerms'],
      (value) => ClientPaymentTerm().fromJson(clientMapFrom(value)),
    ),
    exposures: clientListFrom(
      json['exposures'],
      (value) => ClientExposure().fromJson(clientMapFrom(value)),
    ),
    facilities: clientListFrom(
      json['facilities'],
      (value) => ClientFacility().fromJson(clientMapFrom(value)),
    ),
    creditRatings: clientListFrom(
      json['creditRatings'],
      (value) => ClientCreditRating().fromJson(clientMapFrom(value)),
    ),
    insurancePolicies: clientListFrom(
      json['insurancePolicies'],
      (value) => ClientInsurancePolicy().fromJson(clientMapFrom(value)),
    ),
    currencies: clientListFrom(
      json['currencies'],
      (value) => ClientCurrency().fromJson(clientMapFrom(value)),
    ),
    primaryContacts: clientMapFrom(json['primaryContacts']).map(
      (key, value) => MapEntry(
        key,
        value == null ? null : ClientContact().fromJson(clientMapFrom(value)),
      ),
    ),
    samplingPlan: clientListFrom(
      json['samplingPlan'],
      (value) => ClientSamplingRequirement().fromJson(clientMapFrom(value)),
    ),
    supplierDocuments: clientListFrom(
      json['supplierDocuments'],
      (value) => ClientDocument().fromJson(clientMapFrom(value)),
    ),
    shippingDestinations: clientListFrom(
      json['shippingDestinations'],
      (value) => ClientShippingDestination().fromJson(clientMapFrom(value)),
    ),
  );

  Map<String, dynamic> toJson() => {
    'buyer': buyer.toJson(),
    'buyerGroup': buyerGroup,
    'selectable': selectable,
    'billTo': billTo.toJson(),
    'payer': payer.toJson(),
    'paymentTermsFrom': paymentTermsFrom.toJson(),
    'creditExposureFrom': creditExposureFrom.toJson(),
    'paymentTerms': paymentTerms.map((value) => value.toJson()).toList(),
    'exposures': exposures.map((value) => value.toJson()).toList(),
    'facilities': facilities.map((value) => value.toJson()).toList(),
    'creditRatings': creditRatings.map((value) => value.toJson()).toList(),
    'insurancePolicies': insurancePolicies
        .map((value) => value.toJson())
        .toList(),
    'currencies': currencies.map((value) => value.toJson()).toList(),
    'primaryContacts': primaryContacts.map(
      (key, value) => MapEntry(key, value?.toJson()),
    ),
    'samplingPlan': samplingPlan.map((value) => value.toJson()).toList(),
    'supplierDocuments': supplierDocuments
        .map((value) => value.toJson())
        .toList(),
    'shippingDestinations': shippingDestinations
        .map((value) => value.toJson())
        .toList(),
  };

  ClientOrderContext copyWith({
    ClientEntityRef? buyer,
    String? buyerGroup,
    bool? selectable,
    ClientEntityRef? billTo,
    ClientEntityRef? payer,
    ClientEntityRef? paymentTermsFrom,
    ClientEntityRef? creditExposureFrom,
    List<ClientPaymentTerm>? paymentTerms,
    List<ClientExposure>? exposures,
    List<ClientFacility>? facilities,
    List<ClientCreditRating>? creditRatings,
    List<ClientInsurancePolicy>? insurancePolicies,
    List<ClientCurrency>? currencies,
    Map<String, ClientContact?>? primaryContacts,
    List<ClientSamplingRequirement>? samplingPlan,
    List<ClientDocument>? supplierDocuments,
    List<ClientShippingDestination>? shippingDestinations,
  }) => ClientOrderContext(
    buyer: buyer ?? this.buyer,
    buyerGroup: buyerGroup ?? this.buyerGroup,
    selectable: selectable ?? this.selectable,
    billTo: billTo ?? this.billTo,
    payer: payer ?? this.payer,
    paymentTermsFrom: paymentTermsFrom ?? this.paymentTermsFrom,
    creditExposureFrom: creditExposureFrom ?? this.creditExposureFrom,
    paymentTerms: paymentTerms ?? this.paymentTerms,
    exposures: exposures ?? this.exposures,
    facilities: facilities ?? this.facilities,
    creditRatings: creditRatings ?? this.creditRatings,
    insurancePolicies: insurancePolicies ?? this.insurancePolicies,
    currencies: currencies ?? this.currencies,
    primaryContacts: primaryContacts ?? this.primaryContacts,
    samplingPlan: samplingPlan ?? this.samplingPlan,
    supplierDocuments: supplierDocuments ?? this.supplierDocuments,
    shippingDestinations: shippingDestinations ?? this.shippingDestinations,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientDuplicate {
  final int id;
  final String buyerCode;
  final String buyerName;
  final String clientLegalName;
  final String country;
  final String status;
  final String statusLabel;
  final List<String> matchedOn;

  const ClientDuplicate({
    this.id = 0,
    this.buyerCode = '',
    this.buyerName = '',
    this.clientLegalName = '',
    this.country = '',
    this.status = '',
    this.statusLabel = '',
    this.matchedOn = const [],
  });

  ClientDuplicate fromJson(Map<String, dynamic> json) => ClientDuplicate(
    id: (json['id'] as num?)?.toInt() ?? 0,
    buyerCode: json['buyerCode'] as String? ?? '',
    buyerName: json['buyerName'] as String? ?? '',
    clientLegalName: json['clientLegalName'] as String? ?? '',
    country: json['country'] as String? ?? '',
    status: json['status'] as String? ?? '',
    statusLabel: json['statusLabel'] as String? ?? '',
    matchedOn: clientListFrom(
      json['matchedOn'],
      (value) => value as String? ?? '',
    ),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'buyerCode': buyerCode,
    'buyerName': buyerName,
    'clientLegalName': clientLegalName,
    'country': country,
    'status': status,
    'statusLabel': statusLabel,
    'matchedOn': matchedOn,
  };

  ClientDuplicate copyWith({
    int? id,
    String? buyerCode,
    String? buyerName,
    String? clientLegalName,
    String? country,
    String? status,
    String? statusLabel,
    List<String>? matchedOn,
  }) => ClientDuplicate(
    id: id ?? this.id,
    buyerCode: buyerCode ?? this.buyerCode,
    buyerName: buyerName ?? this.buyerName,
    clientLegalName: clientLegalName ?? this.clientLegalName,
    country: country ?? this.country,
    status: status ?? this.status,
    statusLabel: statusLabel ?? this.statusLabel,
    matchedOn: matchedOn ?? this.matchedOn,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientDuplicateResult {
  final List<ClientDuplicate> possibleDuplicates;
  final bool blocksSave;

  const ClientDuplicateResult({
    this.possibleDuplicates = const [],
    this.blocksSave = false,
  });

  ClientDuplicateResult fromJson(Map<String, dynamic> json) =>
      ClientDuplicateResult(
        possibleDuplicates: clientListFrom(
          json['possibleDuplicates'],
          (value) => ClientDuplicate().fromJson(clientMapFrom(value)),
        ),
        blocksSave: json['blocksSave'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
    'possibleDuplicates': possibleDuplicates
        .map((value) => value.toJson())
        .toList(),
    'blocksSave': blocksSave,
  };

  ClientDuplicateResult copyWith({
    List<ClientDuplicate>? possibleDuplicates,
    bool? blocksSave,
  }) => ClientDuplicateResult(
    possibleDuplicates: possibleDuplicates ?? this.possibleDuplicates,
    blocksSave: blocksSave ?? this.blocksSave,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientDuplicateRequest {
  final int id;
  final String clientLegalName;
  final String country;
  final String registrationNo;
  final String taxId;

  const ClientDuplicateRequest({
    this.id = 0,
    this.clientLegalName = '',
    this.country = '',
    this.registrationNo = '',
    this.taxId = '',
  });

  ClientDuplicateRequest fromJson(Map<String, dynamic> json) =>
      ClientDuplicateRequest(
        id: (json['id'] as num?)?.toInt() ?? 0,
        clientLegalName: json['clientLegalName'] as String? ?? '',
        country: json['country'] as String? ?? '',
        registrationNo: json['registrationNo'] as String? ?? '',
        taxId: json['taxId'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'clientLegalName': clientLegalName,
    'country': country,
    'registrationNo': registrationNo,
    'taxId': taxId,
  };

  ClientDuplicateRequest copyWith({
    int? id,
    String? clientLegalName,
    String? country,
    String? registrationNo,
    String? taxId,
  }) => ClientDuplicateRequest(
    id: id ?? this.id,
    clientLegalName: clientLegalName ?? this.clientLegalName,
    country: country ?? this.country,
    registrationNo: registrationNo ?? this.registrationNo,
    taxId: taxId ?? this.taxId,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientDecisionRequest {
  final String reason;
  final int approverId;

  const ClientDecisionRequest({this.reason = '', this.approverId = 0});

  ClientDecisionRequest fromJson(Map<String, dynamic> json) =>
      ClientDecisionRequest(
        reason: json['reason'] as String? ?? '',
        approverId: (json['approverId'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {'reason': reason, 'approverId': approverId};

  ClientDecisionRequest copyWith({String? reason, int? approverId}) =>
      ClientDecisionRequest(
        reason: reason ?? this.reason,
        approverId: approverId ?? this.approverId,
      );
}

/// The section keys accepted by PUT /buyers/:id/sections/:section.
enum ClientSection {
  identityContacts('identity_contacts', {
    'clientType',
    'clientLegalName',
    'buyerName',
    'label',
    'buyerGroup',
    'country',
    'region',
    'registrationNo',
    'taxId',
    'vendorCodeAtBuyer',
    'managementTeam',
    'website',
    'registeredAddress',
    'billingAddress',
    'billingSameAsRegistered',
    'buyerPictureUrl',
    'brands',
    'contacts',
    'shippingDestinations',
    'documents',
    'businessInfo',
    'sizeList',
  }),
  commercialFinance('commercial_finance', {
    'billToBuyerId',
    'payerBuyerId',
    'currencies',
    'paymentTerms',
    'otherCharges',
    'commercialExpenses',
    'earlyPaymentDiscounts',
    'defaultFundings',
    'facilities',
    'facilityCosts',
    'creditRatings',
    'exposures',
    'insurancePolicies',
    'insuranceCovers',
    'insuranceCharges',
    'bankInfo',
  }),
  complianceQuality('compliance_quality', {
    'certificateRequirements',
    'approvedFactories',
    'auditCompliance',
    'samplingRequirements',
    'testingRequirements',
    'qualityAssessments',
    'inspectionArrangements',
    'nominatedItems',
    'materials',
  });

  final String key;
  final Set<String> fields;
  const ClientSection(this.key, this.fields);
}

/// A partial section save. Omitted keys stay unchanged; [] clears a grid,
/// and null clears billToBuyerId or payerBuyerId.
class ClientSectionUpdateRequest {
  final ClientSection section;
  final Map<String, dynamic> _changes;

  /// Reads the raw section-edit body. The section comes from the URL,
  /// and only keys present in the JSON are included in the update.
  ClientSectionUpdateRequest fromJson(
    Map<String, dynamic> json, {
    required ClientSection section,
  }) => ClientSectionUpdateRequest(section: section, changes: json);

  ClientSectionUpdateRequest({
    required this.section,
    required Map<String, dynamic> changes,
  }) : _changes = Map.unmodifiable(changes) {
    if (changes.isEmpty ||
        changes.keys.any((key) => !section.fields.contains(key))) {
      throw ArgumentError(
        'Supply at least one field belonging to ${section.key}',
      );
    }
  }

  /// Saves every field in the section, including empty grids. Use the
  /// constructor with changes for a partial save.
  factory ClientSectionUpdateRequest.fromClient(
    Client client,
    ClientSection section,
  ) => ClientSectionUpdateRequest(
    section: section,
    changes: {
      for (final entry in client.toJson().entries)
        if (section.fields.contains(entry.key)) entry.key: entry.value,
    },
  );

  Map<String, dynamic> toJson() => Map.of(_changes);
}

/// PUT /buyers/:id/section-owners uses a bare section map. Null removes
/// an assignment; omitted sections retain their owner.
class ClientSectionOwnersRequest {
  final Map<ClientSection, int?> assignments;

  ClientSectionOwnersRequest fromJson(Map<String, dynamic> json) =>
      ClientSectionOwnersRequest(
        json.map((key, value) {
          final section = ClientSection.values.firstWhere(
            (section) => section.key == key,
            orElse: () => throw ArgumentError('Unknown client section: $key'),
          );
          final id = value == null
              ? null
              : clientIntFrom(clientMapFrom(value)['userId']);
          return MapEntry(section, id == 0 ? null : id);
        }),
      );

  ClientSectionOwnersRequest(Map<ClientSection, int?> assignments)
    : assignments = Map.unmodifiable(assignments) {
    if (assignments.values.any((id) => id != null && id <= 0)) {
      throw ArgumentError('Assigned user IDs must be positive');
    }
  }

  Map<String, dynamic> toJson() => {
    for (final entry in assignments.entries)
      entry.key.key: entry.value == null ? null : {'userId': entry.value},
  };
}

/// GET /buyers/approvals returns a bare `List<ClientSummary>`.
class ClientApprovalsQuery {
  final bool mine;
  const ClientApprovalsQuery({this.mine = false});
  Map<String, String> toQueryParameters() => {'mine': mine.toString()};
}
