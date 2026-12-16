import 'package:flutter/material.dart';

import '../../../data/supplier_business_options.dart';
import '../../../model/buyer/buyer_record_meta_model.dart';
import '../../../model/cost_sheet/material_master_list.dart';
import '../../../model/supplier/supplier_model.dart';

// Row state shared by the staff Add Supplier page and the supplier portal's
// Commercial Information page: one class per repeating grid (plus an upload
// slot), each knowing when it is blank, complete or only half filled in.

/// One uploaded file: its hosted URL once /upload/firebase has returned.
class SupplierUploadSlot {
  String url = '';
  String? fileName;
  bool uploading = false;

  String? get label => uploading ? 'Uploading...' : fileName;
}

/// One Business Configuration row: an item family the supplier supplies,
/// picked from the cost sheet's own lists — Item Category (section) →
/// Item Sub-category → Item Type ("Any" = every type), plus its Monthly
/// Capacity QTY and that quantity's Unit. Its Item Name is generated from
/// the picks ([name]) and saved but not shown (the sub-category already
/// says it), so it reads the way cost sheet lines are named, and bids
/// invite the supplier for every line of that family (backend2
/// internal/sourcing/invites.go).
class SupplierBusinessRow {
  /// The saved row's id (0 until saved), sent back so backend2 updates the
  /// row in place and a pending change keeps pointing at it.
  int id = 0;

  String? category;
  String? subCategory;

  /// The picked type; null or [supplierAnyItemType] means any type.
  String? itemType;

  /// The capacity's unit, from [supplierUnitOptions]; optional.
  String? unit;

  /// A new Item Category was picked: drop a unit its list doesn't offer.
  void keepUnitValidFor(String? code) {
    if (unit != null && !supplierUnitOptions(code).contains(unit)) {
      unit = null;
    }
  }

  /// The name a row saved before item families existed was typed with. It
  /// stays the row's name — and how bids match it — until the supplier
  /// picks another sub-category or type ([legacy] false).
  final itemName = TextEditingController();
  final capacity = TextEditingController();

  /// Loaded with a typed name that its picks don't generate; see [itemName].
  bool legacy = false;

  /// The name [supplierBusinessItemName] generates from the picks.
  String get generatedName =>
      supplierBusinessItemName(category, subCategory, itemType);

  /// The Item Name shown and saved.
  String get name {
    final generated = generatedName;
    if (legacy || generated.isEmpty) return itemName.text.trim();
    return generated;
  }

  /// A pick changed: the name is generated from now on.
  void picked() => legacy = false;

  /// Duplicate detection key (backend2 models.ValidateBusinessConfigs).
  String get key =>
      supplierBusinessRowKey(category, subCategory, itemType, name);

  /// The item the row names, for [supplierBusinessItemsOverlap]. Other
  /// Charge rows save no type, so they cover any.
  ({String? code, String? sub, String? type, String name}) get item => (
    code: category,
    sub: subCategory,
    type: supplierSectionIsNamed(category) ? null : itemType,
    name: name,
  );

  /// Whether the row names an item yet — a sub-category, or the typed name
  /// of a row saved before item families.
  bool get holdsItem =>
      category != null &&
      ((subCategory ?? '').trim().isNotEmpty || (legacy && name.isNotEmpty));

  bool get isBlank =>
      category == null &&
      subCategory == null &&
      itemType == null &&
      unit == null &&
      itemName.text.trim().isEmpty &&
      capacity.text.trim().isEmpty;

  /// backend2 requires itemCategory + itemName on every row; the name comes
  /// from the sub-category, so a row is complete once one is picked (or it
  /// still carries its old typed name).
  bool get isComplete => category != null && name.isNotEmpty;

  /// Nothing worth keeping: blank, or only an Item Category picked (no
  /// sub-category, capacity or unit). Such rows are dropped on save rather
  /// than blocking it; a row saved before item families keeps its name and
  /// is never one.
  bool get isPlaceholder =>
      !legacy &&
      (subCategory ?? '').trim().isEmpty &&
      itemName.text.trim().isEmpty &&
      capacity.text.trim().isEmpty &&
      unit == null;

  /// The row as backend2 stores it.
  SupplierBusinessConfig toConfig(int monthlyCapacityQty) =>
      SupplierBusinessConfig(
        meta: BuyerRecordMeta(id: id),
        itemCategory: category!,
        itemSubCategory: (subCategory ?? '').trim(),
        itemType: supplierSectionIsNamed(category)
            ? ''
            : supplierItemTypeValue(itemType),
        itemName: name,
        monthlyCapacityQty: monthlyCapacityQty,
        unit: (unit ?? '').trim(),
      );

  /// A row loaded from backend2's [config].
  static SupplierBusinessRow fromConfig(
    SupplierBusinessConfig config,
    String capacityText,
  ) {
    String? option(String value) => value.trim().isEmpty ? null : value;
    final row = SupplierBusinessRow()
      ..id = config.meta.id
      ..category = option(config.itemCategory)
      ..subCategory = option(config.itemSubCategory)
      ..itemType = option(config.itemType)
      ..unit = option(config.unit)
      ..capacity.text = capacityText;
    row.itemName.text = config.itemName;
    row.legacy =
        config.itemName.trim().isNotEmpty &&
        config.itemName.trim() != row.generatedName;
    return row;
  }

  void dispose() {
    itemName.dispose();
    capacity.dispose();
  }
}

/// What stops [rows] from being saved, as the form's "Required/invalid"
/// label, or null when they can be: at least one complete item, no row
/// half filled in (placeholders don't count — they are dropped), and no
/// item listed twice.
String? supplierBusinessRowsProblem(Iterable<SupplierBusinessRow> rows) {
  if (rows.any((r) => !r.isPlaceholder && !r.isComplete)) {
    return 'Business configuration (pick a sub-category for each row, '
        'or remove it)';
  }
  if (!rows.any((r) => r.isComplete)) {
    return 'Business configuration (item category and sub-category)';
  }
  final conflict = supplierBusinessRowConflict(rows);
  if (conflict != null) {
    return 'Business configuration (row ${conflict.row} repeats row '
        '${conflict.other}: ${conflict.item} — remove it or pick another '
        'type)';
  }
  return null;
}

/// What the rows other than [except] already hold, numbered as the grid
/// shows them, so [except]'s dropdowns can leave those items out.
List<SupplierBusinessTaken> supplierBusinessTakenBy(
  List<SupplierBusinessRow> rows,
  SupplierBusinessRow except,
) => [
  for (var i = 0; i < rows.length; i++)
    if (!identical(rows[i], except) && rows[i].holdsItem)
      SupplierBusinessTaken(
        code: rows[i].item.code,
        sub: rows[i].item.sub,
        type: rows[i].item.type,
        name: rows[i].item.name,
        row: i + 1,
      ),
];

/// What a row's Item Sub-category and Item Type dropdowns offer once the
/// items other rows hold ([taken]) are left out (#1795), with the tooltips
/// naming them and the Type cell's value and hint.
class SupplierBusinessRowChoices {
  final List<String> subCategories;
  final String subCategoryTooltip;
  final List<String> types;
  final String typeTooltip;

  /// Another row holds the sub-category, so "Any" — which would cover it —
  /// is not offered.
  final bool anyTaken;

  final SupplierBusinessRow _row;

  const SupplierBusinessRowChoices._(
    this._row, {
    required this.subCategories,
    required this.subCategoryTooltip,
    required this.types,
    required this.typeTooltip,
    required this.anyTaken,
  });

  /// The Type cell's shown value: the picked type, else "Any" when it is
  /// still free; null (showing [typeHint]) otherwise.
  String? get typeValue {
    if (_row.subCategory == null) return null;
    return _row.itemType ?? (anyTaken ? null : supplierAnyItemType);
  }

  String get typeHint => _row.subCategory == null
      ? 'Select sub-category first'
      : anyTaken
      ? 'Pick a type (Any is already added)'
      : supplierAnyItemType;
}

/// [row]'s dropdown choices, leaving out what [taken] holds (see
/// [supplierTakenSubCategories] / [supplierTakenItemTypes]); the row's own
/// picks always stay.
SupplierBusinessRowChoices supplierBusinessRowChoices(
  SupplierBusinessRow row,
  List<SupplierBusinessTaken> taken,
  Map<String, TrimMasterList> masters,
  Map<String, List<String>> usedNames,
) {
  final allSubs = supplierOptionsWithCurrent(
    supplierSubCategoryOptions(row.category, masters, usedNames),
    row.subCategory,
  );
  final hiddenSubs = supplierTakenSubCategories(
    row.category,
    allSubs,
    taken,
    (sub) => supplierItemTypeOptions(row.category, sub, masters),
  );
  final allTypes = supplierItemTypeOptions(
    row.category,
    row.subCategory,
    masters,
  );
  final hiddenTypes = supplierTakenItemTypes(
    row.category,
    row.subCategory,
    allTypes,
    taken,
  );
  final currentType = row.itemType ?? supplierAnyItemType;
  return SupplierBusinessRowChoices._(
    row,
    subCategories: supplierOptionsWithout(
      allSubs,
      hiddenSubs,
      row.subCategory,
    ),
    subCategoryTooltip: supplierTakenTooltip(
      hiddenSubs,
      except: row.subCategory,
    ),
    types: supplierOptionsWithout(allTypes, hiddenTypes, row.itemType),
    typeTooltip: supplierTakenTooltip(hiddenTypes, except: currentType),
    anyTaken: hiddenTypes.containsKey(supplierAnyItemType),
  );
}

/// The first row (1-based) naming an item an earlier row already names
/// ([supplierBusinessItemsOverlap] — "Any" overlaps every type), with that
/// earlier row and the item; null when every item is listed once.
({int row, int other, String item})? supplierBusinessRowConflict(
  Iterable<SupplierBusinessRow> rows,
) {
  final list = rows.toList();
  for (var j = 0; j < list.length; j++) {
    if (!list[j].holdsItem) continue;
    for (var i = 0; i < j; i++) {
      if (!list[i].holdsItem) continue;
      if (supplierBusinessItemsOverlap(list[i].item, list[j].item)) {
        final family = (list[j].subCategory ?? '').trim();
        return (
          row: j + 1,
          other: i + 1,
          item: family.isEmpty ? list[j].name : family,
        );
      }
    }
  }
  return null;
}

/// The Business Configuration rows that list the same item twice, so the
/// form can say so before backend2 refuses the save.
bool supplierBusinessRowsHaveDuplicates(Iterable<SupplierBusinessRow> rows) =>
    supplierBusinessRowConflict(rows) != null;

class SupplierCertificationRow {
  final name = TextEditingController();
  DateTime? expiry;
  final file = SupplierUploadSlot();

  bool get isBlank =>
      name.text.trim().isEmpty && expiry == null && file.url.isEmpty;

  /// backend2 requires certificateName on every row.
  bool get isComplete => name.text.trim().isNotEmpty;

  void dispose() => name.dispose();
}

class SupplierNominationRow {
  String? productCategory;
  String? productSubCategory;
  final buyerName = TextEditingController();
  final brand = TextEditingController();
  final letter = SupplierUploadSlot();
  DateTime? validity;

  bool get isBlank =>
      productCategory == null &&
      productSubCategory == null &&
      buyerName.text.trim().isEmpty &&
      brand.text.trim().isEmpty &&
      letter.url.isEmpty &&
      validity == null;

  /// Has productCategory + buyerName. backend2 no longer requires them (the
  /// staff Add Supplier page saves any non-blank row); the supplier portal's
  /// Commercial Information page still asks for both.
  bool get isComplete =>
      productCategory != null && buyerName.text.trim().isNotEmpty;

  void dispose() {
    buyerName.dispose();
    brand.dispose();
  }
}

/// One row of the staff Add / Edit Supplier page's Nomination Configuration
/// (#1853d): a buyer nominating the supplier for an Item / process. The
/// row is one of the buyer's Nominated items ([nominationId], the very row
/// the buyer's profile lists), a nomination the supplier declared itself
/// ([declared], free text until a buyer is picked for it), or a new one.
class SupplierBuyerNominationRow {
  /// The buyer's stored row; 0 for none.
  int nominationId = 0;

  /// The supplier-declared nomination the row came from.
  SupplierNomination? declared;

  int? buyerId;
  String? itemCategory;

  /// One of the buyer's brands; null for all of them.
  String? brand;
  final letter = SupplierUploadSlot();
  DateTime? validity;

  /// Kept as the buyer's profile set them (the supplier page doesn't show
  /// them).
  double costPerUnit = 0;
  String currency = '';

  /// The buyer + item + brand the stored row had, and how many suppliers
  /// the buyer nominates for it (backend2's count): shown while the row
  /// still names them.
  String savedKey = '';
  int savedSupplierCount = 0;

  bool get isBlank =>
      nominationId == 0 &&
      declared == null &&
      buyerId == null &&
      itemCategory == null &&
      brand == null &&
      letter.url.isEmpty &&
      validity == null;

  /// Names a buyer and an Item / process: it is (or becomes) the buyer's
  /// nomination.
  bool get isComplete => buyerId != null && itemCategory != null;

  /// What backend2 refuses: a row with something in it but no buyer or no
  /// Item / process. A declared row may stay without a buyer (it stays
  /// declared), not with a buyer but no item.
  bool get isHalfFilled =>
      !isBlank && !isComplete && (declared == null || buyerId != null);
}
