import 'buyer_form_options.dart';
import 'cost_sheet_options.dart';

/// A buyer's nominations (Buyer Profile spec §7, #1853): the Item / process
/// choices, and how rows decide whether an item is single or multiple
/// nominated. The buyer's Nominated items and the supplier page's
/// Nomination Configuration both edit those rows.

/// The "Item / process" options: ALL, the material groups, then a specific
/// fabric category or Material Master category, each once (ignoring case).
/// A group covers categories added to the master later.
List<String> nominationScopeOptions(Iterable<String> materialMasterCategories) {
  final out = <String>[];
  for (final s in [
    ...nominationGroupScopes,
    ...costSheetFabricCategoryOptions,
    ...materialMasterCategories,
  ]) {
    final name = s.trim();
    if (name.isNotEmpty &&
        !out.any((o) => o.toLowerCase() == name.toLowerCase())) {
      out.add(name);
    }
  }
  return out;
}

/// The cost sheet section each material group covers, by any name backend2
/// accepts for it (models.nominationGroups); '' is ALL.
const Map<String, String> _nominationGroupSections = {
  'all': '',
  'all items': '',
  'all fabric': 'fabric',
  'all fabrics': 'fabric',
  'fabric': 'fabric',
  'all stitching trims': 'trim',
  'stitching trims': 'trim',
  'trim': 'trim',
  'trims': 'trim',
  'all finishing & packing trims': 'packing',
  'finishing & packing trims': 'packing',
  'packing': 'packing',
};

/// What a buyer's rows at the same matching priority share (backend2's
/// models.NominationShareKey, without the buyer): the scope, a material
/// group by any of its names, and the brand ('' for all brands). Rows of
/// one key naming different suppliers make the item multiple nominated.
String nominationShareKey(String itemCategory, String brand) {
  final scope = itemCategory.trim().toLowerCase();
  final group = _nominationGroupSections[scope];
  final scopeKey = group == null ? 'item:$scope' : 'group:$group';
  return '$scopeKey|${brand.trim().toLowerCase()}';
}

/// Whether a nomination valid through [validity] still nominates on [today]
/// (no validity: open-ended).
bool nominationLive(DateTime? validity, DateTime today) {
  if (validity == null) return true;
  final day = DateTime(today.year, today.month, today.day);
  return !DateTime(validity.year, validity.month, validity.day).isBefore(day);
}
