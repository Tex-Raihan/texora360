/// A supplier's Business Configuration choices (staff Add Supplier page and
/// the supplier portal's Commercial Info): the cost sheet material sections a
/// supplier supplies, and each section's sub-categories — the same lists the
/// Cost Details page's Add Fabric / Add Stitching Trim / Add Finishing Trim
/// popups use.
///
/// The saved Item Category is the section's code (CostSheetCategory), the
/// same value a cost sheet line carries, so launching a bid can invite the
/// suppliers whose category and item name match its lines (backend2
/// internal/sourcing/invites.go). Labels are for display only.
library;

import '../model/cost_sheet/cost_sheet_model.dart';
import '../model/cost_sheet/material_master_list.dart';
import '../model/supplier/supplier_model.dart';
import 'cost_sheet_options.dart';

/// The selectable Item Categories, in cost sheet order.
const List<({String code, String label})> supplierItemCategories = [
  (code: CostSheetCategory.fabric, label: 'Fabric'),
  (code: CostSheetCategory.trim, label: 'Stitching Trims'),
  (code: CostSheetCategory.packing, label: 'Finishing & Packing Trims'),
  (code: CostSheetCategory.mis, label: 'Value Addition'),
  (code: CostSheetCategory.other, label: 'Other Charge'),
];

/// The sections whose cost sheet item names are typed by hand (Other
/// Charge): their sub-category *is* the item name, picked from the names
/// cost sheets already use (GET /business-item-names) or typed when new,
/// and their only Item Type is [supplierAnyItemType]. Value Addition used
/// to be one; it now takes its categories from the material master list,
/// like the trim sections ([supplierMasterListSections]).
const Set<String> supplierNamedSections = {CostSheetCategory.other};

/// Whether section [code]'s sub-category is an item name (see
/// [supplierNamedSections]).
bool supplierSectionIsNamed(String? code) =>
    supplierNamedSections.contains(code);

/// The Item Type option that leaves the type open: every type of the
/// sub-category matches. Saved as an empty itemType.
const String supplierAnyItemType = 'Any';

/// Core stitching-trim families that must remain selectable even when the
/// material-master API has not been seeded yet.
const List<String> supplierCoreStitchingTrimCategories = ['Zipper'];

/// Standard zipper constructions exposed as Item Types. Values returned by
/// the material master are merged with these, so company-specific types are
/// retained as well.
const List<String> supplierCoreZipperTypes = [
  'Nylon Coil',
  'Metal',
  'Plastic / Vislon',
  'Invisible',
];

/// Stitching-trim categories shared by the supplier profile and Cost Sheet.
/// Zipper remains available before the material master has been seeded.
List<String> stitchingTrimCategoryOptions(TrimMasterList? master) =>
    _mergeCaseInsensitive(
      master?.categories ?? const [],
      supplierCoreStitchingTrimCategories,
    );

/// Stitching-trim types shared by the supplier profile and Cost Sheet.
/// Standard zipper types are fallbacks; material-master additions are kept.
List<String> stitchingTrimTypeOptions(
  TrimMasterList? master,
  String? category,
) {
  final value = (category ?? '').trim();
  if (value.isEmpty) return const [];
  final masterTypes = master?.typesFor(value) ?? const <String>[];
  return _isZipper(value)
      ? _mergeCaseInsensitive(masterTypes, supplierCoreZipperTypes)
      : masterTypes;
}

/// The material master list sections the trim and Value Addition
/// categories' sub-categories are read from (GET
/// /material-master-list?section=).
const List<String> supplierMasterListSections = [
  CostSheetCategory.trim,
  CostSheetCategory.packing,
  CostSheetCategory.mis,
];

/// The dropdown labels for [supplierItemCategories].
List<String> get supplierItemCategoryLabels => [
  for (final c in supplierItemCategories) c.label,
];

/// The label for a saved Item Category; a value from before these options
/// (e.g. "Woven") is shown as it was saved.
String supplierItemCategoryLabel(String? code) {
  if (code == null || code.isEmpty) return '';
  for (final c in supplierItemCategories) {
    if (c.code == code) return c.label;
  }
  return code;
}

/// The code to save for a picked [label].
String supplierItemCategoryCode(String label) {
  for (final c in supplierItemCategories) {
    if (c.label == label) return c.code;
  }
  return label;
}

/// The Item Sub-category choices for Item Category [code] — the same lists
/// the cost sheet's own forms use, so a row names an item family the way
/// cost sheet lines record it: Add Fabric's fabric categories for Fabric,
/// the material master list's categories for the trim and Value Addition
/// sections (from [masters], keyed by section), and for Other Charge the
/// item names cost sheets already use ([usedNames], keyed by section).
List<String> supplierSubCategoryOptions(
  String? code,
  Map<String, TrimMasterList> masters, [
  Map<String, List<String>> usedNames = const {},
]) {
  final options = switch (code) {
    CostSheetCategory.fabric => costSheetFabricCategoryOptions,
    CostSheetCategory.trim ||
    CostSheetCategory.packing ||
    CostSheetCategory.mis => masters[code]?.categories ?? const [],
    CostSheetCategory.other => usedNames[code] ?? const [],
    _ => const <String>[],
  };
  return code == CostSheetCategory.trim
      ? stitchingTrimCategoryOptions(masters[code])
      : options;
}

/// The Item Type choices for sub-category [sub] of Item Category [code],
/// led by [supplierAnyItemType]: Add Fabric's types for that fabric
/// category, the material master list's types for that trim or Value
/// Addition category. [supplierAnyItemType] alone for Other Charge, whose
/// cost sheet lines record no type. Empty until a sub-category is picked.
List<String> supplierItemTypeOptions(
  String? code,
  String? sub,
  Map<String, TrimMasterList> masters,
) {
  if (sub == null || sub.trim().isEmpty) return const [];
  final types = switch (code) {
    CostSheetCategory.fabric => costSheetFabricTypesByCategory[sub] ?? const [],
    CostSheetCategory.trim => stitchingTrimTypeOptions(masters[code], sub),
    CostSheetCategory.packing ||
    CostSheetCategory.mis => masters[code]?.typesFor(sub) ?? const [],
    CostSheetCategory.other => const <String>[],
    _ => null,
  };
  if (types == null) return const [];
  return [supplierAnyItemType, ...types];
}

/// [options] with a row's saved [current] value added when it is not one
/// of them, so it still shows and stays picked — e.g. a Value Addition
/// sub-category typed by hand before those came from the material master
/// list.
List<String> supplierOptionsWithCurrent(List<String> options, String? current) {
  final value = (current ?? '').trim();
  if (value.isEmpty || options.contains(value)) return options;
  return [...options, value];
}

bool _isZipper(String value) => value.trim().toLowerCase() == 'zipper';

List<String> _mergeCaseInsensitive(
  Iterable<String> primary,
  Iterable<String> fallback,
) {
  final seen = <String>{};
  return [
    for (final value in [...primary, ...fallback])
      if (value.trim().isNotEmpty && seen.add(value.trim().toLowerCase()))
        value.trim(),
  ];
}

/// The type to save for a picked [type]: empty for [supplierAnyItemType]
/// or nothing picked.
String supplierItemTypeValue(String? type) =>
    type == null || type == supplierAnyItemType ? '' : type.trim();

/// The Unit choices for a row's Monthly Capacity QTY under Item Category
/// [code] — the cost sheet's own lists: Add Fabric's (Yard / Meter / KG)
/// for Fabric, every other Add popup's for the rest.
List<String> supplierUnitOptions(String? code) =>
    code == CostSheetCategory.fabric
    ? costSheetFabricUnitOfMeasureOptions
    : costSheetUnitOfMeasureOptions;

/// The Item Name a Business Configuration row saves (not shown), generated
/// from its picks in the cost sheet's own order (type before the
/// category, as "Woven Main Label" or "Rib (1×1, 2×2) Knit Fabric"): the
/// sub-category alone for any type, and the sub-category — the item name
/// itself — for Other Charge. '' until a sub-category is picked.
String supplierBusinessItemName(String? code, String? sub, String? type) {
  final family = (sub ?? '').trim();
  if (family.isEmpty) return '';
  if (supplierSectionIsNamed(code)) return family;
  final t = supplierItemTypeValue(type);
  return t.isEmpty ? family : '$t $family';
}

/// What makes two rows the same item, as backend2's
/// models.ValidateBusinessConfigs compares them: category, sub-category and
/// type, ignoring case and spacing — or, for a row saved before the
/// sub-categories (no sub-category), category and item name.
String supplierBusinessRowKey(
  String? code,
  String? sub,
  String? type,
  String itemName,
) {
  final family = _norm(sub);
  return family.isEmpty
      ? '${_norm(code)}|name|${_norm(itemName)}'
      : '${_norm(code)}|sub|$family|${_typeKey(type)}';
}

/// [s] lower-cased with runs of spaces collapsed, as items are matched.
String _norm(String? s) =>
    (s ?? '').trim().toLowerCase().split(RegExp(r'\s+')).join(' ');

/// A type for matching: '' for any type ([supplierAnyItemType] or none).
String _typeKey(String? type) {
  final t = _norm(supplierItemTypeValue(type));
  return t == _norm(supplierAnyItemType) ? '' : t;
}

/// An item another Business Configuration row already holds, and that
/// row's number (1-based, as the table shows it) for messages.
class SupplierBusinessTaken {
  final String? code;
  final String? sub;

  /// null or '' (or [supplierAnyItemType]) for any type.
  final String? type;
  final String name;
  final int row;

  const SupplierBusinessTaken({
    required this.code,
    required this.sub,
    required this.type,
    required this.name,
    required this.row,
  });

  /// What a saved [config] holds, as row [row].
  factory SupplierBusinessTaken.fromConfig(
    SupplierBusinessConfig config,
    int row,
  ) => SupplierBusinessTaken(
    code: config.itemCategory,
    sub: config.itemSubCategory,
    type: config.itemType,
    name: config.itemName,
    row: row,
  );

  /// The item as messages name it: "Hanger", "Zipper – Metal".
  String get label {
    final family = (sub ?? '').trim().isEmpty ? name : sub!.trim();
    final t = supplierItemTypeValue(type);
    return t.isEmpty ? family : '$family – $t';
  }
}

/// Whether two Business Configuration rows name the same item, as backend2's
/// models.BusinessConfigsOverlap decides it: the same category and
/// sub-category with the same type — or with any type on either side, since
/// "Any" covers every type — or, for two rows without a sub-category (saved
/// before item families), the same category and item name. Case and
/// spacing are ignored.
bool supplierBusinessItemsOverlap(
  ({String? code, String? sub, String? type, String name}) a,
  ({String? code, String? sub, String? type, String name}) b,
) {
  if (_norm(a.code) != _norm(b.code)) return false;
  final subA = _norm(a.sub), subB = _norm(b.sub);
  if (subA.isEmpty || subB.isEmpty) {
    return subA == subB && _norm(a.name) == _norm(b.name);
  }
  if (subA != subB) return false;
  final typeA = _typeKey(a.type), typeB = _typeKey(b.type);
  return typeA.isEmpty || typeB.isEmpty || typeA == typeB;
}

/// The Item Sub-category choices of [code] to leave out because other rows
/// ([taken]) already hold them, each with the first such row: a
/// sub-category held with any type, or whose every specific type
/// ([typesOf], without [supplierAnyItemType]) is held — and one with no
/// types to pick (Other Charge) once it is held at all.
Map<String, int> supplierTakenSubCategories(
  String? code,
  List<String> options,
  Iterable<SupplierBusinessTaken> taken,
  List<String> Function(String sub) typesOf,
) {
  final hidden = <String, int>{};
  for (final sub in options) {
    final holders = [
      for (final t in taken)
        if (_norm(t.code) == _norm(code) && _norm(t.sub) == _norm(sub)) t,
    ];
    if (holders.isEmpty) continue;
    final anyHolder = holders.where((t) => _typeKey(t.type).isEmpty);
    if (anyHolder.isNotEmpty) {
      hidden[sub] = anyHolder.first.row;
      continue;
    }
    final types = [
      for (final t in typesOf(sub))
        if (_typeKey(t).isNotEmpty) _typeKey(t),
    ];
    final held = {for (final t in holders) _typeKey(t.type)};
    if (types.isEmpty || types.every(held.contains)) {
      hidden[sub] = holders.first.row;
    }
  }
  return hidden;
}

/// The Item Type choices of sub-category [sub] to leave out because other
/// rows ([taken]) already hold them, each with its row: every type once
/// another row holds the sub-category with any type; otherwise
/// [supplierAnyItemType] (it would cover the held types) and each held type.
Map<String, int> supplierTakenItemTypes(
  String? code,
  String? sub,
  List<String> options,
  Iterable<SupplierBusinessTaken> taken,
) {
  if (_norm(sub).isEmpty) return const {};
  final holders = [
    for (final t in taken)
      if (_norm(t.code) == _norm(code) && _norm(t.sub) == _norm(sub)) t,
  ];
  if (holders.isEmpty) return const {};
  final anyHolder = holders.where((t) => _typeKey(t.type).isEmpty);
  if (anyHolder.isNotEmpty) {
    return {for (final o in options) o: anyHolder.first.row};
  }
  final hidden = <String, int>{supplierAnyItemType: holders.first.row};
  for (final o in options) {
    for (final t in holders) {
      if (_typeKey(o).isNotEmpty && _typeKey(o) == _typeKey(t.type)) {
        hidden.putIfAbsent(o, () => t.row);
      }
    }
  }
  return hidden;
}

/// [options] without the [hidden] ones, keeping the row's own [current]
/// value so it still shows.
List<String> supplierOptionsWithout(
  List<String> options,
  Map<String, int> hidden,
  String? current,
) => [
  for (final o in options)
    if (!hidden.containsKey(o) || o == current) o,
];

/// The tooltip of a cell whose list leaves out [hidden] choices:
/// "Already added: Hang Tag String (row 1), Hanger (row 2)"; '' when none.
String supplierTakenTooltip(Map<String, int> hidden, {String? except}) {
  final shown = [
    for (final e in hidden.entries)
      if (e.key != except) '${e.key} (row ${e.value})',
  ];
  return shown.isEmpty ? '' : 'Already added: ${shown.join(', ')}';
}
