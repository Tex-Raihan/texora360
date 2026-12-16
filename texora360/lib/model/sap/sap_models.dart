// The SAP team's data from backend2 (models/sap.go,
// controllers/sap_controller.go): the Bill of Materials and Material Master
// imported from SAP's Excel exports, and material requests approved into
// the Material Master. JSON keys match backend2 exactly.

import '../status/statusmap.dart';

String _str(Object? v) => v is String ? v : (v == null ? '' : '$v');
double? _num(Object? v) => v is num ? v.toDouble() : null;
int _int(Object? v) => v is num ? v.toInt() : 0;

/// One Bill of Materials line.
class SapBom {
  final int id;
  final String fgSfgMaterial;
  final String plant;
  final String bomUsage;
  final String validFrom;
  final String component;
  final double? consumptionQty;
  final double? wastagePercent;

  const SapBom({
    required this.id,
    this.fgSfgMaterial = '',
    this.plant = '',
    this.bomUsage = '',
    this.validFrom = '',
    this.component = '',
    this.consumptionQty,
    this.wastagePercent,
  });

  factory SapBom.fromJson(Map<String, dynamic> json) => SapBom(
    id: _int(json['id']),
    fgSfgMaterial: _str(json['fgSfgMaterial']),
    plant: _str(json['plant']),
    bomUsage: _str(json['bomUsage']),
    validFrom: _str(json['validFrom']),
    component: _str(json['component']),
    consumptionQty: _num(json['consumptionQty']),
    wastagePercent: _num(json['wastagePercent']),
  );
}

/// One Material Master row, keyed by its SAP material code.
class SapMaterial {
  final int id;
  final String plant;
  final String purchasingGroup;
  final String mrpType;
  final String materialGroup;
  final String material;
  final String materialDescription;
  final double? price;
  final String materialType;
  final String valuationClass;
  final String priceControl;
  final String priceUnit;
  final String baseUnitOfMeasure;
  final String currency;
  final String valuationType;
  final String abcIndicator;
  final String sapCreatedBy;
  final String lastChange;

  const SapMaterial({
    this.id = 0,
    this.plant = '',
    this.purchasingGroup = '',
    this.mrpType = '',
    this.materialGroup = '',
    this.material = '',
    this.materialDescription = '',
    this.price,
    this.materialType = '',
    this.valuationClass = '',
    this.priceControl = '',
    this.priceUnit = '',
    this.baseUnitOfMeasure = '',
    this.currency = '',
    this.valuationType = '',
    this.abcIndicator = '',
    this.sapCreatedBy = '',
    this.lastChange = '',
  });

  factory SapMaterial.fromJson(Map<String, dynamic> json) => SapMaterial(
    id: _int(json['id']),
    plant: _str(json['plant']),
    purchasingGroup: _str(json['purchasingGroup']),
    mrpType: _str(json['mrpType']),
    materialGroup: _str(json['materialGroup']),
    material: _str(json['material']),
    materialDescription: _str(json['materialDescription']),
    price: _num(json['price']),
    materialType: _str(json['materialType']),
    valuationClass: _str(json['valuationClass']),
    priceControl: _str(json['priceControl']),
    priceUnit: _str(json['priceUnit']),
    baseUnitOfMeasure: _str(json['baseUnitOfMeasure']),
    currency: _str(json['currency']),
    valuationType: _str(json['valuationType']),
    abcIndicator: _str(json['abcIndicator']),
    sapCreatedBy: _str(json['sapCreatedBy']),
    lastChange: _str(json['lastChange']),
  );

  /// The fields a material request's approval sends (id and the SAP
  /// "created by" stamp are the server's).
  Map<String, dynamic> toApprovalJson() => {
    'plant': plant,
    'purchasingGroup': purchasingGroup,
    'mrpType': mrpType,
    'materialGroup': materialGroup,
    'material': material,
    'materialDescription': materialDescription,
    'price': ?price,
    'materialType': materialType,
    'valuationClass': valuationClass,
    'priceControl': priceControl,
    'priceUnit': priceUnit,
    'baseUnitOfMeasure': baseUnitOfMeasure,
    'currency': currency,
    'valuationType': valuationType,
    'abcIndicator': abcIndicator,
  };
}

/// One page of a SAP list (backend2's dbmodel.Page).
class SapPage<T> {
  final List<T> items;
  final int page;
  final int pageSize;
  final int totalCount;

  const SapPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalCount,
  });

  int get pageCount =>
      totalCount == 0 ? 1 : ((totalCount + pageSize - 1) ~/ pageSize);

  factory SapPage.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) item,
  ) => SapPage(
    items: (json['items'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(item)
        .toList(),
    page: _int(json['page']),
    pageSize: _int(json['pageSize']),
    totalCount: _int(json['totalCount']),
  );
}

/// The SAP Data page's tabs, and which Excel an upload is: SAP's Bill of
/// Materials, or the cost sheet's material master list (trims catalogue —
/// uploads add new material codes).
enum SapDataKind {
  bom('/sap/bom', 'BOM'),
  materialList('/sap/material-master-list', 'Material List');

  const SapDataKind(this.path, this.label);
  final String path;
  final String label;
}

/// What one Excel import did.
class SapImportResult {
  final int eligible;
  final int duplicateCount;
  final List<String> duplicates;
  final int totalRecords;
  final int inserted;
  final int updated;
  final int skipped;
  final int failed;
  final String message;
  final List<String> errors;

  const SapImportResult({
    this.eligible = 0,
    this.duplicateCount = 0,
    this.duplicates = const [],
    this.totalRecords = 0,
    this.inserted = 0,
    this.updated = 0,
    this.skipped = 0,
    this.failed = 0,
    this.message = '',
    this.errors = const [],
  });

  factory SapImportResult.fromJson(Map<String, dynamic> json) =>
      SapImportResult(
        eligible: _int(json['eligible']),
        duplicateCount: _int(json['duplicateCount']),
        duplicates: (json['duplicates'] as List? ?? const [])
            .map(
              (d) => "Row ${d['row']}: ${d['materialCode']} — ${d['reason']}",
            )
            .toList(),
        totalRecords: _int(json['totalRecords']),
        inserted: _int(json['inserted']),
        updated: _int(json['updated']),
        skipped: _int(json['skipped']),
        failed: _int(json['failed']),
        message: _str(json['message']),
        errors: (json['errors'] as List? ?? const []).map(_str).toList(),
      );
}

/// What approving a [MaterialRequest] adds (backend2 models/sap.go).
abstract final class MaterialRequestKind {
  /// A SAP Material Master row — the SAP team's own requests.
  static const sapMaterial = 'sap_material';

  /// A material master list row (Category / Type / Construction), asked
  /// for from Add Stitching Trim, Finishing & Packing Trim or Value
  /// Addition.
  static const trimCategory = 'trim_category';

  static String label(String kind) =>
      kind == trimCategory ? 'Trim Category' : 'SAP Material';
}

/// A request to the SAP team: a material for the SAP Material Master, or
/// (a [MaterialRequestKind.trimCategory] one) a Category for the Trims
/// Material Master.
class MaterialRequest {
  final int id;
  final int version;
  final String kind;
  final String material;
  final String materialDescription;
  final int quantity;
  final String requestedBy;
  final String requestDate;
  final String status;
  final String decisionNote;
  final String decidedByName;
  final DateTime? decidedAt;
  final int? sapMaterialId;

  /// A trim-category request's row, and the master-list row approving it
  /// created. [section] is the master list section it is for: "trim",
  /// "packing" or "mis" (Value Addition); empty on a SAP material request.
  final String section;
  final String category;
  final String type;
  final String construction;
  final int? masterListId;

  const MaterialRequest({
    required this.id,
    this.version = 1,
    this.kind = MaterialRequestKind.sapMaterial,
    this.material = '',
    this.materialDescription = '',
    this.quantity = 0,
    this.requestedBy = '',
    this.requestDate = '',
    this.status = MaterialRequestStatus.pending,
    this.decisionNote = '',
    this.decidedByName = '',
    this.decidedAt,
    this.sapMaterialId,
    this.section = '',
    this.category = '',
    this.type = '',
    this.construction = '',
    this.masterListId,
  });

  bool get isPending => status == MaterialRequestStatus.pending;
  bool get isTrimCategory => kind == MaterialRequestKind.trimCategory;

  factory MaterialRequest.fromJson(Map<String, dynamic> json) =>
      MaterialRequest(
        id: _int(json['id']),
        version: _int(json['version']),
        kind: _str(json['kind']).isEmpty
            ? MaterialRequestKind.sapMaterial
            : _str(json['kind']),
        section: _str(json['section']),
        category: _str(json['category']),
        type: _str(json['type']),
        construction: _str(json['construction']),
        masterListId: json['masterListId'] is num
            ? (json['masterListId'] as num).toInt()
            : null,
        material: _str(json['material']),
        materialDescription: _str(json['materialDescription']),
        quantity: _int(json['quantity']),
        requestedBy: _str(json['requestedBy']),
        requestDate: _str(json['requestDate']),
        status: _str(json['status']),
        decisionNote: _str(json['decisionNote']),
        decidedByName: _str(json['decidedByName']),
        decidedAt: DateTime.tryParse(_str(json['decidedAt']))?.toLocal(),
        sapMaterialId: json['sapMaterialId'] is num
            ? (json['sapMaterialId'] as num).toInt()
            : null,
      );
}
