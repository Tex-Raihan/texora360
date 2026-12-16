part of 'client.dart';

/// Client model matching the buyer API JSON contract.
class ClientBrand {
  final ClientRecordMeta meta;
  final int buyerId;
  final String brandName;
  final String brandCode;
  final String department;
  final String productCategory;
  final String logoUrl;
  final String evidenceUrl;

  const ClientBrand({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.brandName = '',
    this.brandCode = '',
    this.department = '',
    this.productCategory = '',
    this.logoUrl = '',
    this.evidenceUrl = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientBrand fromJson(Map<String, dynamic> json) => ClientBrand(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    brandName: json['brandName'] as String? ?? '',
    brandCode: json['brandCode'] as String? ?? '',
    department: json['department'] as String? ?? '',
    productCategory: json['productCategory'] as String? ?? '',
    logoUrl: json['logoUrl'] as String? ?? '',
    evidenceUrl: json['evidenceUrl'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'brandName': brandName,
    'brandCode': brandCode,
    'department': department,
    'productCategory': productCategory,
    'logoUrl': logoUrl,
    'evidenceUrl': evidenceUrl,
  };

  ClientBrand copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? brandName,
    String? brandCode,
    String? department,
    String? productCategory,
    String? logoUrl,
    String? evidenceUrl,
  }) => ClientBrand(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    brandName: brandName ?? this.brandName,
    brandCode: brandCode ?? this.brandCode,
    department: department ?? this.department,
    productCategory: productCategory ?? this.productCategory,
    logoUrl: logoUrl ?? this.logoUrl,
    evidenceUrl: evidenceUrl ?? this.evidenceUrl,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientContact {
  final ClientRecordMeta meta;
  final int buyerId;
  final String contactName;
  final String designation;
  final String department;
  final String email;
  final String telephone;
  final String brand;
  final String buyerOffice;
  final List<String> roles;
  final bool isPrimary;

  const ClientContact({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.contactName = '',
    this.designation = '',
    this.department = '',
    this.email = '',
    this.telephone = '',
    this.brand = '',
    this.buyerOffice = '',
    this.roles = const [],
    this.isPrimary = false,
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientContact fromJson(Map<String, dynamic> json) => ClientContact(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    contactName: json['contactName'] as String? ?? '',
    designation: json['designation'] as String? ?? '',
    department: json['department'] as String? ?? '',
    email: json['email'] as String? ?? '',
    telephone: json['telephone'] as String? ?? '',
    brand: json['brand'] as String? ?? '',
    buyerOffice: json['buyerOffice'] as String? ?? '',
    roles: clientListFrom(json['roles'], (value) => value as String? ?? ''),
    isPrimary: json['isPrimary'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'contactName': contactName,
    'designation': designation,
    'department': department,
    'email': email,
    'telephone': telephone,
    'brand': brand,
    'buyerOffice': buyerOffice,
    'roles': roles,
    'isPrimary': isPrimary,
  };

  ClientContact copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? contactName,
    String? designation,
    String? department,
    String? email,
    String? telephone,
    String? brand,
    String? buyerOffice,
    List<String>? roles,
    bool? isPrimary,
  }) => ClientContact(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    contactName: contactName ?? this.contactName,
    designation: designation ?? this.designation,
    department: department ?? this.department,
    email: email ?? this.email,
    telephone: telephone ?? this.telephone,
    brand: brand ?? this.brand,
    buyerOffice: buyerOffice ?? this.buyerOffice,
    roles: roles ?? this.roles,
    isPrimary: isPrimary ?? this.isPrimary,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientShippingDestination {
  final ClientRecordMeta meta;
  final int buyerId;
  final String destinationCountry;
  final String destinationName;
  final String address;
  final String cityRegion;
  final String postal;
  final String consignee;
  final String portOrigin;
  final String portDestination;

  const ClientShippingDestination({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.destinationCountry = '',
    this.destinationName = '',
    this.address = '',
    this.cityRegion = '',
    this.postal = '',
    this.consignee = '',
    this.portOrigin = '',
    this.portDestination = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientShippingDestination fromJson(Map<String, dynamic> json) =>
      ClientShippingDestination(
        meta: ClientRecordMeta().fromJson(json),
        buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
        destinationCountry: json['destinationCountry'] as String? ?? '',
        destinationName: json['destinationName'] as String? ?? '',
        address: json['address'] as String? ?? '',
        cityRegion: json['cityRegion'] as String? ?? '',
        postal: json['postal'] as String? ?? '',
        consignee: json['consignee'] as String? ?? '',
        portOrigin: json['portOrigin'] as String? ?? '',
        portDestination: json['portDestination'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'destinationCountry': destinationCountry,
    'destinationName': destinationName,
    'address': address,
    'cityRegion': cityRegion,
    'postal': postal,
    'consignee': consignee,
    'portOrigin': portOrigin,
    'portDestination': portDestination,
  };

  ClientShippingDestination copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? destinationCountry,
    String? destinationName,
    String? address,
    String? cityRegion,
    String? postal,
    String? consignee,
    String? portOrigin,
    String? portDestination,
  }) => ClientShippingDestination(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    destinationCountry: destinationCountry ?? this.destinationCountry,
    destinationName: destinationName ?? this.destinationName,
    address: address ?? this.address,
    cityRegion: cityRegion ?? this.cityRegion,
    postal: postal ?? this.postal,
    consignee: consignee ?? this.consignee,
    portOrigin: portOrigin ?? this.portOrigin,
    portDestination: portDestination ?? this.portDestination,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientDocument {
  final ClientRecordMeta meta;
  final int buyerId;
  final String docType;
  final String title;
  final String brand;
  final String docVersion;
  final String issueDate;
  final String effectiveDate;
  final String source;
  final String fileUrl;
  final bool shareWithSuppliers;

  const ClientDocument({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.docType = '',
    this.title = '',
    this.brand = '',
    this.docVersion = '',
    this.issueDate = '',
    this.effectiveDate = '',
    this.source = '',
    this.fileUrl = '',
    this.shareWithSuppliers = false,
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientDocument fromJson(Map<String, dynamic> json) => ClientDocument(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    docType: json['docType'] as String? ?? '',
    title: json['title'] as String? ?? '',
    brand: json['brand'] as String? ?? '',
    docVersion: json['docVersion'] as String? ?? '',
    issueDate: json['issueDate'] as String? ?? '',
    effectiveDate: json['effectiveDate'] as String? ?? '',
    source: json['source'] as String? ?? '',
    fileUrl: json['fileUrl'] as String? ?? '',
    shareWithSuppliers: json['shareWithSuppliers'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'docType': docType,
    'title': title,
    'brand': brand,
    'docVersion': docVersion,
    'issueDate': issueDate,
    'effectiveDate': effectiveDate,
    'source': source,
    'fileUrl': fileUrl,
    'shareWithSuppliers': shareWithSuppliers,
  };

  ClientDocument copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? docType,
    String? title,
    String? brand,
    String? docVersion,
    String? issueDate,
    String? effectiveDate,
    String? source,
    String? fileUrl,
    bool? shareWithSuppliers,
  }) => ClientDocument(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    docType: docType ?? this.docType,
    title: title ?? this.title,
    brand: brand ?? this.brand,
    docVersion: docVersion ?? this.docVersion,
    issueDate: issueDate ?? this.issueDate,
    effectiveDate: effectiveDate ?? this.effectiveDate,
    source: source ?? this.source,
    fileUrl: fileUrl ?? this.fileUrl,
    shareWithSuppliers: shareWithSuppliers ?? this.shareWithSuppliers,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientBusinessInfo {
  final ClientRecordMeta meta;
  final int buyerId;
  final String businessCategory;
  final String productCategory;
  final String annualBusinessTurnover;
  final String annualOrderQuantity;

  const ClientBusinessInfo({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.businessCategory = '',
    this.productCategory = '',
    this.annualBusinessTurnover = '',
    this.annualOrderQuantity = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientBusinessInfo fromJson(Map<String, dynamic> json) => ClientBusinessInfo(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    businessCategory: json['businessCategory'] as String? ?? '',
    productCategory: json['productCategory'] as String? ?? '',
    annualBusinessTurnover: json['annualBusinessTurnover'] as String? ?? '',
    annualOrderQuantity: json['annualOrderQuantity'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'businessCategory': businessCategory,
    'productCategory': productCategory,
    'annualBusinessTurnover': annualBusinessTurnover,
    'annualOrderQuantity': annualOrderQuantity,
  };

  ClientBusinessInfo copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? businessCategory,
    String? productCategory,
    String? annualBusinessTurnover,
    String? annualOrderQuantity,
  }) => ClientBusinessInfo(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    businessCategory: businessCategory ?? this.businessCategory,
    productCategory: productCategory ?? this.productCategory,
    annualBusinessTurnover:
        annualBusinessTurnover ?? this.annualBusinessTurnover,
    annualOrderQuantity: annualOrderQuantity ?? this.annualOrderQuantity,
  );
}

/// Client model matching the buyer API JSON contract.
class ClientSizeList {
  final ClientRecordMeta meta;
  final int buyerId;
  final String department;
  final String productCategory;
  final String productType;
  final String sizeType;

  const ClientSizeList({
    this.meta = const ClientRecordMeta(),
    this.buyerId = 0,
    this.department = '',
    this.productCategory = '',
    this.productType = '',
    this.sizeType = '',
  });

  int get id => meta.id;
  bool get isNew => meta.isNew;

  ClientSizeList fromJson(Map<String, dynamic> json) => ClientSizeList(
    meta: ClientRecordMeta().fromJson(json),
    buyerId: (json['buyerId'] as num?)?.toInt() ?? 0,
    department: json['department'] as String? ?? '',
    productCategory: json['productCategory'] as String? ?? '',
    productType: json['productType'] as String? ?? '',
    sizeType: json['sizeType'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    ...meta.toJson(),
    'buyerId': buyerId,
    'department': department,
    'productCategory': productCategory,
    'productType': productType,
    'sizeType': sizeType,
  };

  ClientSizeList copyWith({
    ClientRecordMeta? meta,
    int? buyerId,
    String? department,
    String? productCategory,
    String? productType,
    String? sizeType,
  }) => ClientSizeList(
    meta: meta ?? this.meta,
    buyerId: buyerId ?? this.buyerId,
    department: department ?? this.department,
    productCategory: productCategory ?? this.productCategory,
    productType: productType ?? this.productType,
    sizeType: sizeType ?? this.sizeType,
  );
}
