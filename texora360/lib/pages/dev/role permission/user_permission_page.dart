import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../model/role_permission/role_model.dart';
import '../../../model/role_permission/role_permission_template_model.dart';
import '../../../model/role_permission/user_permissions_model.dart';
import '../../../services/auth_storage.dart';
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

/// One user's own permissions, opened from the User List. It offers the
/// same permissions as the Add / Edit Role page and starts from what the
/// user's role gives them; anything ticked differently is marked "Custom"
/// and stored for this user alone (backend2 PUT /users/:id/permissions).
/// Everything else keeps following the role.
class UserPermissionPage extends StatefulWidget {
  final int userId;

  /// The API client; tests pass one with a fake HTTP client.
  final FetchApi? api;

  const UserPermissionPage({super.key, required this.userId, this.api});

  @override
  State<UserPermissionPage> createState() => _UserPermissionPageState();
}

class _UserPermissionPageState extends State<UserPermissionPage> {
  late final FetchApi _api = widget.api ?? FetchApi();
  final Set<String> _selected = {};
  List<RolePermissionTemplate> _templates = const [];
  UserPermissions? _data;
  Map<String, bool> _roleValues = const {};
  bool _loading = true;
  bool _saving = false;
  bool _isSelf = false;
  String? _loadError;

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
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        _api.fetchRolePermissionTemplates(),
        _api.fetchUserPermissions(widget.userId),
        AuthStorage.userId,
      ]);
      if (!mounted) return;
      final data = results[1] as UserPermissions;
      setState(() {
        _templates = results[0] as List<RolePermissionTemplate>;
        _isSelf = results[2] == widget.userId;
        _apply(data);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error is BuyerApiException ? error.message : '$error';
        _loading = false;
      });
    }
  }

  void _apply(UserPermissions data) {
    _data = data;
    _roleValues = data.roleValues;
    _selected
      ..clear()
      ..addAll(data.effectiveCodes);
  }

  bool get _isSupplier => isSupplierRoleName(_data?.user.role);

  /// The codes this page offers: what the Add / Edit Role page offers for
  /// the user's role.
  Set<String> get _offered =>
      roleApplicableCodes(_templates, supplier: _isSupplier);

  /// Offered codes ticked differently from the role.
  Set<String> get _custom => {
    for (final code in _offered)
      if (_selected.contains(code) != (_roleValues[code] ?? false)) code,
  };

  void _setCodes(Iterable<String> codes, bool on) => setState(() {
    if (on) {
      _selected.addAll(codes);
    } else {
      _selected.removeAll(codes);
    }
  });

  /// Back to the role's values (saved with Save).
  void _resetToRole() => setState(() {
    _selected
      ..clear()
      ..addAll({
        for (final e in _roleValues.entries)
          if (e.value) e.key,
      });
  });

  Future<void> _save() async {
    final data = _data;
    if (data == null || _saving) return;
    setState(() => _saving = true);
    try {
      // Only the offered codes go out; the rest keep following the role.
      final updated = await _api.updateUserPermissions(widget.userId, [
        for (final code in _offered)
          RolePermissionSelection(code: code, value: _selected.contains(code)),
      ]);
      if (!mounted) return;
      setState(() {
        _apply(updated);
        _saving = false;
      });
      final name = _displayName(updated.user.name, updated.user.email);
      _toast(
        updated.overrides.isEmpty
            ? '$name now follows the ${updated.user.role} role.'
            : 'Saved $name\'s permissions. They apply in the app the next '
                  'time $name signs in or reloads.',
      );
      // Saved: back to a freshly loaded User List.
      context.go(_userListRoute);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(
        'Unable to save permissions: '
        '${error is BuyerApiException ? error.message : error}',
      );
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(_userListRoute);
    }
  }

  static const _userListRoute = '/dev/role-permission/userlist';

  static String _displayName(String name, String email) =>
      name.trim().isEmpty ? email : name;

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

  Widget _buildHeader() {
    final canSave = !_saving && !_loading && _loadError == null && !_isSelf;
    return SizedBox(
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
              HeaderTitle(title: 'User Permission'),
              SizedBox(height: 4),
              Breadcrumb(
                crumbs: ['Dashboard', 'Role List', 'User List', 'Permission'],
                routes: [
                  '/dev/dashboard',
                  '/dev/role-permission',
                  _userListRoute,
                  null,
                ],
              ),
            ],
          ),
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
                onPressed: _saving ? null : _leave,
              ),
              PrimaryButton(
                label: _saving ? 'Saving...' : 'Save',
                width: 96,
                height: 36,
                fontSize: 14,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                onPressed: canSave ? _save : null,
              ),
              const NotificationIconButton(),
              const ChatIconButton(),
            ],
          ),
        ],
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
            Text('Failed to load permissions', style: AppTextStyles.pageTitle),
            const SizedBox(height: 8),
            Text(_loadError!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    final custom = _custom;
    final groups = sidebarPermissionGroups(_templates, supplier: _isSupplier);
    final sections = groupTemplates(
      _templates.where((t) => !isSidebarSection(t.section)),
    );
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _userCard(custom.length),
          if (groups.isNotEmpty) ...[
            const SizedBox(height: 16),
            _card(
              title: 'Sidebar Permission',
              subtitle: 'Which sidebar pages this user can see.',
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
                selected: _selected,
                highlighted: custom,
                onChanged: _setCodes,
              ),
            ),
          ],
          const SizedBox(height: 16),
          _card(
            title: 'Module Permission',
            subtitle:
                'Tick a column to grant that action across a module, or '
                'click a module to pick permissions one by one.',
            child: PermissionMatrixTable(
              title: 'Module',
              columns: permissionActionColumns,
              columnOf: permissionActionColumn,
              rows: [
                for (final MapEntry(key: section, value: subs)
                    in sections.entries)
                  (
                    label:
                        permissionModuleLabels[section] ??
                        permissionLabel(section),
                    icon:
                        permissionModuleIcons[section] ??
                        Icons.widgets_outlined,
                    templates: [for (final list in subs.values) ...list],
                  ),
              ],
              selected: _selected,
              highlighted: custom,
              onChanged: _setCodes,
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// The user, their role, how many permissions are set for them alone,
  /// and a way back to the role's values.
  Widget _userCard(int customCount) {
    final user = _data!.user;
    final offered = _offered;
    final enabled = offered.where(_selected.contains).length;
    return _card(
      title: 'User Information',
      trailing: customCount == 0
          ? null
          : SecondaryButton(
              label: 'Reset to role',
              outlined: true,
              width: 120,
              height: 34,
              fontSize: 13,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              onPressed: _saving || _isSelf ? null : _resetToRole,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 40,
            runSpacing: 14,
            children: [
              _info('Name', user.name.isEmpty ? '—' : user.name),
              _info('Email', user.email),
              _info('Role', user.role.isEmpty ? '—' : user.role),
              _info('Permissions', '$enabled of ${offered.length} enabled'),
            ],
          ),
          // Only when Save is off: an admin can't change their own.
          if (_isSelf) ...[
            const SizedBox(height: 14),
            _notice(
              'You can\'t change your own permissions. Ask another '
              'administrator.',
              warning: true,
            ),
          ],
        ],
      ),
    );
  }

  Widget _info(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: AppTextStyles.tableData.copyWith(
          fontSize: 12,
          color: AppColors.textSecondary,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        value,
        style: AppTextStyles.tableData.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
        ),
      ),
    ],
  );

  Widget _notice(String text, {required bool warning}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: warning ? AppColors.statusCriticalBg : AppColors.uploadBarBg,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      children: [
        Icon(
          warning ? Icons.info_outline : Icons.check_circle_outline,
          size: 18,
          color: warning ? AppColors.statusCriticalText : AppColors.primary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.tableData.copyWith(
              fontSize: 13,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _card({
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
}
