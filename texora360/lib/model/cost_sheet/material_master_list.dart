// The Trims Material Master from backend2 (GET /material-master-list,
// models/material_master_list.go): which Type and Construction / Count a
// trim Category comes in. Add Stitching Trim suggests its Type and
// Construction from it. JSON keys match backend2 exactly.

String _str(Object? v) => v is String ? v.trim() : '';

/// One master row. [id], [groupName], [uom] and [mergedCodes] come with
/// SAP Data's Material List tab (GET /sap/material-master-list); the Cost
/// Details page's GET /material-master-list leaves them empty.
class MaterialMasterRow {
  final int id;
  final String materialCode;

  /// The cost sheet section: "trim" (Stitching Trims), "packing"
  /// (Finishing & Packing Trims) or "mis" (Value Addition), each behind
  /// its own cost sheet popup and supplier sub-categories.
  final String section;
  final String groupName;
  final String category;
  final String type;
  final String construction;
  final String uom;
  final String mergedCodes;
  final int supplierCount;
  // Nullable for rows retained through hot reload before details were added.
  final List<MaterialSupplier>? supplierDetails;

  const MaterialMasterRow({
    this.id = 0,
    this.materialCode = '',
    this.section = '',
    this.groupName = '',
    required this.category,
    this.type = '',
    this.construction = '',
    this.uom = '',
    this.mergedCodes = '',
    this.supplierCount = 0,
    List<MaterialSupplier>? suppliers = const [],
  }) : supplierDetails = suppliers;

  factory MaterialMasterRow.fromJson(Map<String, dynamic> json) =>
      MaterialMasterRow(
        id: (json['id'] as num?)?.toInt() ?? 0,
        materialCode: _str(json['materialCode']),
        section: _str(json['section']),
        groupName: _str(json['groupName']),
        category: _str(json['category']),
        type: _str(json['type']),
        construction: _str(json['construction']),
        uom: _str(json['uom']),
        mergedCodes: _str(json['mergedCodes']),
        supplierCount: (json['supplierCount'] as num?)?.toInt() ?? 0,
        suppliers: (json['suppliers'] as List? ?? const [])
            .map((e) => MaterialSupplier.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  /// [section] as the cost sheet names it.
  String get sectionLabel => materialSectionLabel(section);
}

class MaterialSupplier {
  final int id;
  final String name;

  const MaterialSupplier({required this.id, required this.name});

  factory MaterialSupplier.fromJson(Map<String, dynamic> json) =>
      MaterialSupplier(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: _str(json['name']),
      );
}

/// The material list's section codes and the names the sheet and the cost
/// sheet use for them.
const materialSectionLabels = {
  'trim': 'Stitching Trims',
  'packing': 'Finishing & Packing Trims',
  'mis': 'Value Addition',
};

/// A section code's name; an unknown code as it is.
String materialSectionLabel(String section) =>
    materialSectionLabels[section] ?? section;

/// The section code a [materialSectionLabel] names.
String materialSectionCode(String label) => materialSectionLabels.entries
    .firstWhere((e) => e.value == label, orElse: () => MapEntry(label, label))
    .key;

/// One section's master list, asked the way Add Stitching Trim asks it.
class TrimMasterList {
  final List<MaterialMasterRow> rows;

  TrimMasterList(this.rows);

  /// Every Category, once each, in the sheet's order.
  late final List<String> categories = _distinct(rows.map((r) => r.category));

  /// The Types used with [category], once each.
  List<String> typesFor(String? category) =>
      _distinct(_rowsOf(category).map((r) => r.type));

  /// [category]'s Constructions, once each: those listed with [type] (when
  /// it is one of the category's Types, ignoring case) first, then the
  /// rest of the category's.
  List<String> constructionsFor(String? category, String? type) {
    final rows = _rowsOf(category);
    final typeKey = (type ?? '').trim().toLowerCase();
    final ofType = typeKey.isEmpty
        ? const <MaterialMasterRow>[]
        : rows.where((r) => r.type.toLowerCase() == typeKey);
    return _distinct([
      ...ofType.map((r) => r.construction),
      ...rows.map((r) => r.construction),
    ]);
  }

  Iterable<MaterialMasterRow> _rowsOf(String? category) {
    final key = (category ?? '').trim().toLowerCase();
    if (key.isEmpty) return const [];
    return rows.where((r) => r.category.toLowerCase() == key);
  }

  static List<String> _distinct(Iterable<String> values) {
    final seen = <String>{};
    return [
      for (final v in values)
        if (v.isNotEmpty && seen.add(v.toLowerCase())) v,
    ];
  }
}
