import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:go_router/go_router.dart';

import '../../../model/role_permission/role_model.dart';
import '../../../model/role_permission/role_permission_template_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import 'permission_labels.dart';
import 'sidebar_permission_groups.dart';

/// Read-only view of one role: its name and description and, for every
/// permission in the catalog, whether the role has it. The role's sidebar —
/// the supplier portal's for the Supplier role, the staff one for any other
/// — is shown on a "Sidebar Permission" card of its own.
class RoleDetailsPage extends StatefulWidget {
  final int roleId;

  const RoleDetailsPage({super.key, required this.roleId});

  @override
  State<RoleDetailsPage> createState() => _RoleDetailsPageState();
}

class _RoleDetailsPageState extends State<RoleDetailsPage> {
  final FetchApi _api = FetchApi();
  Role? _role;
  List<RolePermissionTemplate> _templates = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final templates = await _api.fetchRolePermissionTemplates();
      final role = await _api.fetchRole(widget.roleId);
      if (!mounted) return;
      setState(() {
        _templates = templates;
        _role = role;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _buildHeader(),
              const SizedBox(height: 20),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      runSpacing: 16,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            HeaderTitle(title: 'Role Details'),
            SizedBox(height: 4),
            Breadcrumb(
              crumbs: ['Dashboard', 'Role List', 'Role Details'],
              routes: ['/dev/dashboard', '/dev/role-permission', null],
            ),
          ],
        ),
        // Back / Edit Role in the top bar too, beside the notification icon,
        // so they're in reach without scrolling to the bottom pair.
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SecondaryButton(
              label: 'Back',
              outlined: true,
              width: 80,
              height: 36,
              fontSize: 14,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              onPressed: _back,
            ),
            PrimaryButton(
              label: 'Edit Role',
              width: 96,
              height: 36,
              fontSize: 14,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              // Nothing to edit until the role has loaded.
              onPressed: _role == null || _loading ? null : _editRole,
            ),
            const NotificationIconButton(),
            const ChatIconButton(),
          ],
        ),
      ],
    ),
  );

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final role = _role;
    if (_error != null || role == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Failed to load the role', style: AppTextStyles.pageTitle),
            const SizedBox(height: 8),
            Text(_error ?? '', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    final stored = {for (final p in role.permissions) p.code: p.value};
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _card(
            title: 'Role Information',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _info('Role name', role.name),
                const SizedBox(height: 14),
                _info(
                  'Role description',
                  role.description.isEmpty ? '—' : role.description,
                ),
                const SizedBox(height: 14),
                _info(
                  'Permissions',
                  role.permissions.isEmpty
                      ? 'Not configured'
                      : '${rolePermissionCountLabel(role, _templates)} enabled',
                ),
              ],
            ),
          ),
          if (_sidebarGroups(role).isNotEmpty) ...[
            const SizedBox(height: 16),
            _sidebarCard(role, stored),
          ],
          for (final section in groupTemplates(
            _templates.where((t) => !isSidebarSection(t.section)),
          ).entries) ...[
            const SizedBox(height: 16),
            _card(
              title: permissionLabel(section.key),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth < 800 ? 1 : 2;
                  final width =
                      (constraints.maxWidth - (columns - 1) * 24) / columns;
                  return Wrap(
                    spacing: 24,
                    runSpacing: 16,
                    children: [
                      for (final sub in section.value.entries)
                        SizedBox(
                          width: width,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                permissionLabel(sub.key, dropPrefix: true),
                                style: AppTextStyles.fieldLabel.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 6),
                              for (final t in sub.value)
                                _permissionRow(t, stored[t.code] ?? false),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.center,
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                SecondaryButton(
                  label: 'Back',
                  outlined: true,
                  onPressed: _back,
                ),
                PrimaryButton(
                  label: 'Edit Role',
                  width: 140,
                  height: 46,
                  onPressed: _editRole,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// Back to the page that opened this one or, when opened straight from a
  /// URL, to the Role List.
  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/dev/role-permission');
    }
  }

  /// Opens Edit Role (with the edit permission) and reloads on return.
  Future<void> _editRole() async {
    final role = _role;
    if (role == null) return;
    if (!await ensurePermission(context, PermissionCodes.sysEditRole) ||
        !mounted) {
      return;
    }
    await context.push('/dev/role-permission/edit/${role.id}');
    if (mounted) _load();
  }

  /// [role]'s sidebar groups: the supplier portal's for the Supplier role,
  /// the staff sidebar's for any other.
  List<SidebarPermissionGroup> _sidebarGroups(Role role) =>
      sidebarPermissionGroups(
        _templates,
        supplier: isSupplierRoleName(role.name),
      );

  /// Read-only "Sidebar Permission": every entry of the role's sidebar,
  /// grouped as the sidebar shows them, ticked when the role shows it.
  Widget _sidebarCard(Role role, Map<String, bool> stored) {
    final supplier = isSupplierRoleName(role.name);
    final groups = _sidebarGroups(role);
    // An entry the role doesn't list yet shows as the backend treats it:
    // on for the role's own sidebar (rbac.SeedSidebarDefaults).
    bool shown(RolePermissionTemplate t) => stored[t.code] ?? true;
    final total = groups.fold(0, (n, g) => n + g.entries.length);
    final on = groups.fold(0, (n, g) => n + g.entries.where(shown).length);
    return _card(
      title: 'Sidebar Permission',
      subtitle:
          '${supplier ? 'Supplier portal sidebar pages suppliers can see' : 'Sidebar pages this role can see'} '
          '($on of $total shown).',
      child: LayoutBuilder(
        builder: (context, constraints) => sidebarGroupColumns(
          width: constraints.maxWidth,
          groups: groups,
          buildGroup: (group) => Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            decoration: BoxDecoration(
              color: AppColors.inputSectionBg,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.title,
                  style: AppTextStyles.tableData.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Divider(height: 14, color: AppColors.border),
                for (final t in group.entries)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: _permissionRow(t, shown(t)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _permissionRow(RolePermissionTemplate template, bool enabled) =>
      Tooltip(
        message: template.description.isEmpty
            ? template.code
            : template.description,
        child: SizedBox(
          height: 32,
          child: Row(
            children: [
              Icon(
                enabled ? Icons.check_box : Icons.check_box_outline_blank,
                size: 20,
                color: enabled ? AppColors.primary : AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  template.name,
                  style: AppTextStyles.tableData.copyWith(fontSize: 14),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _info(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: AppTextStyles.fieldLabel),
      const SizedBox(height: 4),
      Text(value, style: AppTextStyles.tableData.copyWith(fontSize: 14)),
    ],
  );

  Widget _card({
    required String title,
    String? subtitle,
    required Widget child,
  }) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      border: Border.all(color: AppColors.border),
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [
        BoxShadow(
          color: AppColors.timelineIconShadow,
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTextStyles.pageTitle.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: AppTextStyles.tableData.copyWith(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: 16),
        child,
      ],
    ),
  );
}
