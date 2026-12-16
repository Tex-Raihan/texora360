import '../../../model/role_permission/role_permission_template_model.dart';

const _acronyms = {'cad', 'ie', 'ceo', 'sap'};

/// `cost_sheet` -> `Cost Sheet`. [dropPrefix] removes a leading short module
/// prefix (`cs_view` -> `View`).
String permissionLabel(String raw, {bool dropPrefix = false}) {
  var words = raw.split('_').where((w) => w.isNotEmpty).toList();
  if (dropPrefix && words.length > 1 && words.first.length <= 3) {
    words = words.sublist(1);
  }
  if (words.isEmpty) return 'General';
  return words
      .map(
        (w) => _acronyms.contains(w)
            ? w.toUpperCase()
            : '${w[0].toUpperCase()}${w.substring(1)}',
      )
      .join(' ');
}

/// The catalog nested section -> sub-section, in a stable order.
Map<String, Map<String, List<RolePermissionTemplate>>> groupTemplates(
  Iterable<RolePermissionTemplate> templates,
) {
  final sorted = [...templates]
    ..sort((a, b) {
      final bySection = a.section.compareTo(b.section);
      if (bySection != 0) return bySection;
      final bySub = a.subSection.compareTo(b.subSection);
      return bySub != 0 ? bySub : a.code.compareTo(b.code);
    });
  final out = <String, Map<String, List<RolePermissionTemplate>>>{};
  for (final t in sorted) {
    out
        .putIfAbsent(t.section, () => {})
        .putIfAbsent(t.subSection, () => [])
        .add(t);
  }
  return out;
}
