import 'package:flutter/material.dart';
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
import 'permission_matrix_table.dart';
import 'sidebar_permission_groups.dart';

class RolePermissionPage extends StatefulWidget {
  /// The role being edited; null when adding a new one.
  final int? roleId;

  const RolePermissionPage({super.key, this.roleId});

  @override
  State<RolePermissionPage> createState() => _RolePermissionPageState();
}

class _RolePermissionPageState extends State<RolePermissionPage> {
  final FetchApi _api = FetchApi();
  final _roleNameController = TextEditingController();
  final _roleDescriptionController = TextEditingController();
  final Set<String> _selectedCodes = {};
  List<RolePermissionTemplate> _templates = const [];
  Role? _role;
  bool _loading = true;
  bool _isSaving = false;
  String? _loadError;
  String? _roleNameError;

  bool get _isEdit => widget.roleId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _roleNameController.dispose();
    _roleDescriptionController.dispose();
    _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final templates = await _api.fetchRolePermissionTemplates();
      final role = _isEdit ? await _api.fetchRole(widget.roleId!) : null;
      if (!mounted) return;
      setState(() {
        _templates = templates;
        _role = role;
        _roleNameController.text = role?.name ?? '';
        _roleDescriptionController.text = role?.description ?? '';
        _selectedCodes
          ..clear()
          ..addAll(_initialSelection(templates, role));
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _loading = false;
      });
    }
  }

  /// A new role starts with nothing ticked but the sidebar entries (shown
  /// by default). A saved role shows what it stored; a template added to the
  /// catalog since then shows unticked, or its default for a sidebar entry.
  Set<String> _initialSelection(
    List<RolePermissionTemplate> templates,
    Role? role,
  ) {
    final stored = {for (final p in role?.permissions ?? const []) p.code};
    final supplier = isSupplierRoleName(role?.name);
    return {
      for (final p in role?.permissions ?? const [])
        if (p.value) p.code,
      // An entry of the role's own sidebar it doesn't list yet starts shown.
      for (final t in templates)
        if (!stored.contains(t.code) &&
            (supplier
                ? t.section == supplierSidebarSection
                : t.section == sidebarSection && t.value))
          t.code,
    };
  }

  /// The Supplier role: its Sidebar Permission card lists the supplier
  /// portal's (texora_supplier) sidebar instead of the staff one.
  bool get _isSupplierRole => isSupplierRoleName(_role?.name);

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

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_loadError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Failed to load the role', style: AppTextStyles.pageTitle),
            const SizedBox(height: 8),
            Text(_loadError!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _roleInformation(),
          if (_sidebarGroups().isNotEmpty) ...[
            const SizedBox(height: 16),
            _sidebarPermissions(),
          ],
          const SizedBox(height: 16),
          _modulePermissions(),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.center,
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                SecondaryButton(
                  label: 'Cancel',
                  outlined: true,
                  onPressed: _isSaving ? null : () => context.pop(),
                ),
                PrimaryButton(
                  label: _isSaving ? 'Saving...' : 'Save Role',
                  width: 140,
                  height: 46,
                  onPressed: _isSaving ? null : _saveRole,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final title = _isEdit ? 'Edit Role' : 'Add Role';
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: title),
              const SizedBox(height: 4),
              Breadcrumb(
                crumbs: ['Dashboard', 'Role List', title],
                routes: const ['/dev/dashboard', '/dev/role-permission', null],
              ),
            ],
          ),
          // Save Role / Cancel sit in the top bar, beside the notification
          // icon, so they stay in reach however long the permission list is.
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SecondaryButton(
                label: 'Cancel',
                outlined: true,
                width: 80,
                height: 36,
                fontSize: 14,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                onPressed: _isSaving ? null : _leave,
              ),
              PrimaryButton(
                label: _isSaving ? 'Saving...' : 'Save Role',
                width: 96,
                height: 36,
                fontSize: 14,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                // Nothing to save until the role and catalog have loaded.
                onPressed: _isSaving || _loading || _loadError != null
                    ? null
                    : _saveRole,
              ),
              const NotificationIconButton(),
              const ChatIconButton(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _roleInformation() => _sectionCard(
    title: 'Role Information',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _textField(
          label: 'Role name',
          hint: 'Enter role name',
          controller: _roleNameController,
          isRequired: true,
          enabled: !_isEdit,
          errorText: _roleNameError,
          onChanged: (_) {
            if (_roleNameError != null) setState(() => _roleNameError = null);
          },
        ),
        const SizedBox(height: 14),
        _textField(
          label: 'Role description',
          hint: 'Describe this role and its responsibilities',
          controller: _roleDescriptionController,
        ),
      ],
    ),
  );

  /// This role's sidebar groups: the supplier portal's for the Supplier
  /// role, the staff sidebar's for any other.
  List<SidebarPermissionGroup> _sidebarGroups() =>
      sidebarPermissionGroups(_templates, supplier: _isSupplierRole);

  /// True when all of [codes] are ticked, false when none, null when some.
  bool? _tickState(Iterable<String> codes) {
    final ticked = codes.where(_selectedCodes.contains).length;
    if (ticked == 0) return false;
    return ticked == codes.length ? true : null;
  }

  /// Ticks all of [codes], or clears them when all already are.
  void _toggleAll(Iterable<String> codes) => setState(() {
    if (_tickState(codes) == true) {
      _selectedCodes.removeAll(codes);
    } else {
      _selectedCodes.addAll(codes);
    }
  });

  /// "Sidebar Permission": every sidebar entry, grouped as the sidebar shows
  /// them. An unticked entry is hidden from this role's sidebar.
  Widget _sidebarPermissions() {
    final groups = _sidebarGroups();
    final allCodes = [
      for (final g in groups)
        for (final t in g.entries) t.code,
    ];
    final ticked = allCodes.where(_selectedCodes.contains).length;
    return _sectionCard(
      title: 'Sidebar Permission',
      subtitle:
          '${_isSupplierRole ? 'Choose which supplier portal sidebar pages suppliers can see' : 'Choose which sidebar pages this role can see'} '
          '($ticked of ${allCodes.length} shown).',
      trailing: _checkOption(
        label: 'Select all',
        value: _tickState(allCodes),
        tristate: true,
        onChanged: (_) => _toggleAll(allCodes),
      ),
      child: PermissionMatrixTable(
        title: 'Sidebar Group',
        columns: const ['Show in Sidebar'],
        columnOf: (_) => 0,
        rows: [
          for (final g in groups)
            (
              label: g.title,
              icon: Icons.view_sidebar_outlined,
              templates: g.entries,
            ),
        ],
        selected: _selectedCodes,
        onChanged: _setCodes,
      ),
    );
  }

  /// "Module Permission": every non-sidebar permission as a matrix, one row
  /// per catalog section and one column per action.
  Widget _modulePermissions() {
    final sections = groupTemplates(
      _templates.where((t) => !isSidebarSection(t.section)),
    );
    final allCodes = [
      for (final subs in sections.values)
        for (final list in subs.values)
          for (final t in list) t.code,
    ];
    final ticked = allCodes.where(_selectedCodes.contains).length;
    return _sectionCard(
      title: 'Module Permission',
      subtitle:
          'Tick a column to grant that action across a module, or click '
          'a module to pick permissions one by one '
          '($ticked of ${allCodes.length} enabled).',
      trailing: _checkOption(
        label: 'Select all',
        value: _tickState(allCodes),
        tristate: true,
        onChanged: (_) => _toggleAll(allCodes),
      ),
      child: PermissionMatrixTable(
        title: 'Module',
        columns: permissionActionColumns,
        columnOf: permissionActionColumn,
        rows: [
          for (final MapEntry(key: section, value: subs) in sections.entries)
            (
              label:
                  permissionModuleLabels[section] ?? permissionLabel(section),
              icon: permissionModuleIcons[section] ?? Icons.widgets_outlined,
              templates: [for (final list in subs.values) ...list],
            ),
        ],
        selected: _selectedCodes,
        onChanged: _setCodes,
      ),
    );
  }

  /// Turns [codes] on or off.
  void _setCodes(Iterable<String> codes, bool on) => setState(() {
    if (on) {
      _selectedCodes.addAll(codes);
    } else {
      _selectedCodes.removeAll(codes);
    }
  });

  Widget _sectionCard({
    required String title,
    String? subtitle,
    Widget? trailing,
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
        Row(
          children: [
            Expanded(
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
                ],
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );

  Widget _textField({
    required String label,
    required String hint,
    required TextEditingController controller,
    bool isRequired = false,
    bool enabled = true,
    String? errorText,
    ValueChanged<String>? onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            style: AppTextStyles.fieldLabel,
            children: [
              if (isRequired)
                const TextSpan(
                  text: ' *',
                  style: TextStyle(color: AppColors.statusAtRiskText),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          enabled: enabled,
          onChanged: onChanged,
          style: AppTextStyles.dropdownLabel.copyWith(fontSize: 14),
          cursorColor: AppColors.primary,
          decoration: InputDecoration(
            hintText: hint,
            errorText: errorText,
            hintStyle: AppTextStyles.searchHint,
            filled: true,
            fillColor: AppColors.inputSectionBg,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: AppColors.inputFieldBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: const BorderSide(color: AppColors.primary),
            ),
          ),
        ),
      ],
    );
  }

  Widget _checkOption({
    required String label,
    required bool? value,
    required ValueChanged<bool?> onChanged,
    bool tristate = false,
    bool bold = false,
  }) => SizedBox(
    height: 32,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Checkbox(
          value: value,
          tristate: tristate,
          onChanged: onChanged,
          activeColor: AppColors.primary,
          side: const BorderSide(color: AppColors.textSecondary),
        ),
        Flexible(
          child: Text(
            label,
            style: AppTextStyles.tableData.copyWith(
              fontSize: 14,
              fontWeight: bold ? FontWeight.w600 : null,
            ),
          ),
        ),
      ],
    ),
  );

  /// Back to the page that opened this one — with [saved] so the Role List
  /// reloads — or, when opened straight from a URL, to the Role List.
  void _leave({bool saved = false}) {
    if (context.canPop()) {
      context.pop(saved);
    } else {
      context.go('/dev/role-permission');
    }
  }

  Future<void> _saveRole() async {
    final name = _roleNameController.text.trim();
    if (name.isEmpty) {
      setState(() => _roleNameError = 'Role name is required');
      return;
    }
    final description = _roleDescriptionController.text.trim();
    final permissions = [
      for (final t in _templates)
        RolePermissionSelection(
          code: t.code,
          value: _selectedCodes.contains(t.code),
        ),
    ];

    setState(() => _isSaving = true);
    try {
      if (_isEdit) {
        await _api.updateRole(
          _role!,
          description: description,
          permissions: permissions,
        );
      } else {
        await _api.createRole(
          name: name,
          description: description,
          permissions: permissions,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Role saved successfully.')));
      _leave(saved: true);
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      final message = switch (error.statusCode) {
        409 when !_isEdit => 'This role name already exists.',
        409 => 'This role was changed by someone else. Reload and try again.',
        _ => 'Unable to save role: ${error.message}',
      };
      if (error.statusCode == 409 && !_isEdit) {
        setState(() => _roleNameError = message);
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Unable to save role: $error')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}
