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
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/row_action_menu.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/universal_table_widget.dart';
import 'create_user_dialog.dart';
import 'sidebar_permission_groups.dart';
import 'user_activity_log.dart';

/// The roles table. Same universal table the Order Book uses: filter + sort
/// buttons in every header, 56px rows, bordered cells and a row action menu.
class RolePermissionListPage extends StatefulWidget {
  const RolePermissionListPage({super.key});

  @override
  State<RolePermissionListPage> createState() => _RolePermissionListPageState();
}

class _RolePermissionListPageState extends State<RolePermissionListPage> {
  static const _pageSize = 14;
  final FetchApi _api = FetchApi();
  List<Role> _roles = const [];
  List<RolePermissionTemplate> _templates = const [];
  String _searchQuery = '';
  int _currentPage = 1;
  bool _loading = true;
  String? _error;

  /// Same laptop range the Order Book page uses (1024-1440).
  bool get _isLaptop =>
      MediaQuery.sizeOf(context).width >= 1024 &&
      MediaQuery.sizeOf(context).width < 1441;

  @override
  void initState() {
    super.initState();
    _loadRoles();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _loadRoles() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final roles = await _api.fetchRoles();
      List<RolePermissionTemplate> templates;
      try {
        templates = await _api.fetchRolePermissionTemplates();
      } catch (_) {
        templates = const [];
      }
      if (!mounted) return;
      setState(() {
        _roles = roles;
        _templates = templates;
        _currentPage = 1;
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

  List<Role> get _filteredRoles {
    final query = _searchQuery.trim().toLowerCase();
    final list = query.isEmpty
        ? [..._roles]
        : _roles.where((role) {
            return role.name.toLowerCase().contains(query) ||
                role.description.toLowerCase().contains(query);
          }).toList();
    // Increasing ID order, applied before pagination.
    list.sort((a, b) => a.id.compareTo(b.id));
    return list;
  }

  int get _totalPages =>
      _filteredRoles.isEmpty ? 1 : (_filteredRoles.length / _pageSize).ceil();

  void _onSearchChanged(String value) {
    setState(() {
      _searchQuery = value;
      _currentPage = 1;
    });
  }

  Future<void> _openCreateUser() async {
    if (!await ensurePermission(context, PermissionCodes.sysCreateUser) ||
        !mounted) {
      return;
    }
    final created = await showCreateUserDialog(
      context,
      api: _api,
      roles: _roles,
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('User created. A verification email has been sent.'),
        ),
      );
    }
  }

  /// "Can open the User List?" or "Can manage user accounts?" — either
  /// opens the User List and its log (manage also changes roles there).
  bool get _canSeeUsers =>
      canDo(context, PermissionCodes.sysViewUser) ||
      canDo(context, PermissionCodes.sysManageUser);

  /// The top bar's chat icon: the conversation log of user accounts
  /// created and role changes made from the User List. Only for roles that
  /// can see the User List (the endpoint needs it); for anyone else the
  /// icon keeps its default popup.
  VoidCallback? get _openUserActivityLog {
    if (!_canSeeUsers) return null;
    return () => showUserActivityLog(context, _api);
  }

  Future<void> _handleRowAction(Role row, RowAction action) async {
    final code = switch (action) {
      RowAction.edit => PermissionCodes.sysEditRole,
      RowAction.delete => PermissionCodes.sysDeleteRole,
      _ => PermissionCodes.sysViewRoleDetails,
    };
    if (!await ensurePermission(context, code) || !mounted) return;
    switch (action) {
      case RowAction.viewPo: // the menu's "View Details"
        await context.push('/dev/role-permission/view/${row.id}');
        if (mounted) _loadRoles();
      case RowAction.edit:
        await context.push('/dev/role-permission/edit/${row.id}');
        if (mounted) _loadRoles();
      case RowAction.delete:
        final confirmed = await showConfirmationPopup(
          context,
          message: 'Delete role "${row.name}"?',
        );
        if (confirmed != true) return;
        try {
          await _api.deleteRole(row);
          if (mounted) _loadRoles();
        } catch (error) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Unable to delete role: $error')),
          );
        }
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = _isLaptop;
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: isLaptop
              ? const EdgeInsets.only(left: 10, right: 10, top: 12, bottom: 12)
              : const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopBar(isLaptop),
              const SizedBox(height: 20),
              Expanded(
                child: Container(
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border.fromBorderSide(
                      BorderSide(color: AppColors.border),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // The table draws the pager (TablePager).
                      Expanded(child: _buildTable()),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(bool isLaptop) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 900;
        const title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            HeaderTitle(title: 'Role List'),
            Breadcrumb(
              crumbs: ['Dashboard', 'Role List'],
              routes: ['/dev/dashboard', null],
            ),
          ],
        );
        final actions = Wrap(
          spacing: isLaptop ? 8 : 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SearchWidget(
              compact: isLaptop,
              width: isLaptop ? 250 : null,
              onChanged: _onSearchChanged,
            ),
            // Only roles with "Can open the User List?" or "Can manage user
            // accounts?" see User List.
            if (_canSeeUsers)
              SecondaryButton(
                label: 'User List',
                icon: Icons.people_alt_outlined,
                iconLeading: true,
                outlined: true,
                width: isLaptop ? 100 : 130,
                iconSize: isLaptop ? 15 : 18,
                fontSize: isLaptop ? 12 : 16,
                height: isLaptop ? 34 : 46,
                borderRadius: isLaptop ? 4 : 6,
                padding: isLaptop
                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                    : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                onPressed: () => context.go('/dev/role-permission/userlist'),
              ),
            // Only roles with "Can create a user?" see Create User.
            if (canDo(context, PermissionCodes.sysCreateUser))
              PrimaryButton(
                label: 'Create User',
                icon: Icons.person_add_alt_1_outlined,
                iconLeading: true,
                iconSize: isLaptop ? 15 : 18,
                fontSize: isLaptop ? 12 : 16,
                height: isLaptop ? 34 : 46,
                borderRadius: isLaptop ? 4 : 6,
                padding: isLaptop
                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                    : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                onPressed: _openCreateUser,
              ),
            PrimaryButton(
              label: 'Add Role',
              icon: Icons.add,
              iconLeading: true,
              iconSize: isLaptop ? 15 : 18,
              fontSize: isLaptop ? 12 : 16,
              height: isLaptop ? 34 : 46,
              borderRadius: isLaptop ? 4 : 6,
              padding: isLaptop
                  ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                  : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              onPressed: () async {
                if (!await ensurePermission(
                      context,
                      PermissionCodes.sysCreateRole,
                    ) ||
                    !context.mounted) {
                  return;
                }
                await context.push('/dev/role-permission/add');
                if (mounted) _loadRoles();
              },
            ),
          ],
        );
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(child: title),
                  const SizedBox(width: 10),
                  const NotificationIconButton(),
                  const SizedBox(width: 8),
                  ChatIconButton(onTap: _openUserActivityLog),
                ],
              ),
              const SizedBox(height: 16),
              actions,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            title,
            const Spacer(),
            actions,
            const SizedBox(width: 8),
            const NotificationIconButton(),
            const SizedBox(width: 8),
            ChatIconButton(onTap: _openUserActivityLog),
          ],
        );
      },
    );
  }

  Widget _buildTable() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Failed to load roles', style: AppTextStyles.pageTitle),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadRoles, child: const Text('Retry')),
          ],
        ),
      );
    }
    final roles = _filteredRoles;
    if (roles.isEmpty) {
      return Center(
        child: Text(
          _searchQuery.isEmpty ? 'No roles found' : 'No matching roles found',
        ),
      );
    }
    final start = (_currentPage - 1) * _pageSize;
    final end = (start + _pageSize).clamp(0, roles.length);
    return UniversalTableWidget<Role>(
      pageKey: 'role',
      pinHeader: true,
      rows: roles.sublist(start, end),
      allRows: roles,
      // The table draws the pager, and pages a column-filtered result
      // itself.
      pager: TablePager(
        page: _currentPage,
        pageCount: _totalPages,
        onPageChanged: (page) => setState(() => _currentPage = page),
        pageSize: _pageSize,
      ),
      columns: [
        UniversalListColumn(
          label: 'ID',
          flex: 70,
          hasFilter: true,
          textAlign: TextAlign.center,
          valueOf: (row) => '${row.id}',
        ),
        UniversalListColumn(
          label: 'Role Name',
          flex: 180,
          hasFilter: true,
          valueOf: (row) => row.name,
        ),
        UniversalListColumn(
          label: 'Description',
          flex: 300,
          hasFilter: true,
          valueOf: (row) => row.description.isEmpty ? '—' : row.description,
        ),
        UniversalListColumn(
          label: 'Permissions',
          flex: 120,
          hasFilter: true,
          textAlign: TextAlign.center,
          valueOf: (row) => row.permissions.isEmpty
              ? 'Not configured'
              : rolePermissionCountLabel(row, _templates),
        ),
        UniversalListColumn(
          label: 'Action',
          flex: 60,
          textAlign: TextAlign.center,
          valueOf: (row) => '',
          cellBuilder: (context, row) => RowActionMenuButton(
            showAddPo: false,
            showViewDetails: true,
            onSelected: (action) => _handleRowAction(row, action),
          ),
        ),
      ],
    );
  }
}
