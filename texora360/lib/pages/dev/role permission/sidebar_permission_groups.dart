import 'package:flutter/widgets.dart';

import '../../../model/role_permission/role_model.dart';
import '../../../model/role_permission/role_permission_template_model.dart';
import '../../../models/nav_item.dart';
import 'permission_labels.dart';

/// The catalog section of the staff sidebar codes (backend2
/// rbac.SidebarSection).
const sidebarSection = 'sidebar';

/// The catalog section of the supplier portal's sidebar codes (backend2
/// rbac.SupplierSidebarSection). Only the Supplier role uses them.
const supplierSidebarSection = 'supplier_sidebar';

/// Whether [section] is one of the two sidebar sections, which the role
/// pages show on their own "Sidebar Permission" card.
bool isSidebarSection(String section) =>
    section == sidebarSection || section == supplierSidebarSection;

/// backend2 rbac.RoleSupplier: every supplier portal login has it, and its
/// Sidebar Permission card lists the supplier portal's (texora_supplier)
/// sidebar instead of the staff one.
bool isSupplierRoleName(String? name) =>
    name?.trim().toLowerCase() == 'supplier';

/// One sidebar group on the Sidebar Permission card.
typedef SidebarPermissionGroup = ({
  String title,
  List<RolePermissionTemplate> entries,
});

/// The supplier portal's sidebar group titles, by template sub-section.
const _supplierGroupTitles = {
  'snav_main': 'MAIN',
  'snav_bidding_item_list': 'BIDDING ITEM LIST',
  'snav_commercial': 'COMMERCIAL',
  'snav_reports_analytics': 'REPORTS & ANALYTICS',
};

/// The sidebar's groups, each with the entries the catalog has a code for
/// (an entry the backend doesn't know yet isn't offered): the staff sidebar
/// in its own order, or with [supplier] the supplier portal's, in the
/// catalog's order.
List<SidebarPermissionGroup> sidebarPermissionGroups(
  List<RolePermissionTemplate> templates, {
  required bool supplier,
}) {
  if (supplier) {
    final rows =
        templates.where((t) => t.section == supplierSidebarSection).toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    final groups = <String, List<RolePermissionTemplate>>{};
    for (final t in rows) {
      groups.putIfAbsent(t.subSection, () => []).add(t);
    }
    return [
      for (final MapEntry(key: sub, value: entries) in groups.entries)
        (
          title:
              _supplierGroupTitles[sub] ??
              permissionLabel(sub.replaceFirst('snav_', '')).toUpperCase(),
          entries: entries,
        ),
    ];
  }
  final byCode = {
    for (final t in templates)
      if (t.section == sidebarSection) t.code: t,
  };
  return [
    for (final group in sidebarGroups)
      if (group.items.any((i) => byCode.containsKey(i.sidebarCode)))
        (
          title: group.title,
          entries: [
            for (final item in group.items)
              if (byCode[item.sidebarCode] case final t?)
                t.copyWith(name: item.label),
          ],
        ),
  ];
}

/// Lays [groups] out in up to 3 columns (by [width]), masonry style: each
/// group goes under the shortest column so far, so a short group never
/// leaves a gap below it the way a row-by-row Wrap does.
Widget sidebarGroupColumns({
  required double width,
  required List<SidebarPermissionGroup> groups,
  required Widget Function(SidebarPermissionGroup group) buildGroup,
}) {
  final columns = width < 600 ? 1 : (width < 1000 ? 2 : 3);
  final stacks = List.generate(columns, (_) => <SidebarPermissionGroup>[]);
  final heights = List.filled(columns, 0.0);
  for (final group in groups) {
    var shortest = 0;
    for (var i = 1; i < columns; i++) {
      if (heights[i] < heights[shortest]) shortest = i;
    }
    stacks[shortest].add(group);
    heights[shortest] += group.entries.length + 2; // + header, gap
  }
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < columns; i++) ...[
        if (i > 0) const SizedBox(width: 16),
        Expanded(
          child: Column(
            children: [
              for (final (index, group) in stacks[i].indexed) ...[
                if (index > 0) const SizedBox(height: 16),
                buildGroup(group),
              ],
            ],
          ),
        ),
      ],
    ],
  );
}

/// The codes a role's edit page offers: every non-sidebar template plus the
/// entries of the role's own sidebar card (staff, or supplier portal for the
/// Supplier role). The other sidebar's codes are stored but never shown.
Set<String> roleApplicableCodes(
  List<RolePermissionTemplate> templates, {
  required bool supplier,
}) => {
  for (final t in templates)
    if (!isSidebarSection(t.section)) t.code,
  for (final g in sidebarPermissionGroups(templates, supplier: supplier))
    for (final t in g.entries) t.code,
};

/// "X of Y" for [role]: enabled among the codes its edit page offers.
/// Without a template catalog, falls back to the stored list.
String rolePermissionCountLabel(
  Role role,
  List<RolePermissionTemplate> templates,
) {
  if (templates.isEmpty) {
    return '${role.enabledCount} of ${role.permissions.length}';
  }
  final codes = roleApplicableCodes(
    templates,
    supplier: isSupplierRoleName(role.name),
  );
  final enabled = {
    for (final p in role.permissions)
      if (p.value && codes.contains(p.code)) p.code,
  };
  return '${enabled.length} of ${codes.length}';
}
