import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../model/permission/permission_codes.dart';
import '../../../model/role_permission/app_user_model.dart';
import '../../../model/role_permission/role_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/permission_guard.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/universal_table_widget.dart';
import 'user_activity_log.dart';

/// Every user account with its role. Each row's Role is a dropdown: pick
/// another role and Save, and backend2 (PATCH /users/:id/role) stores it on
/// the user. Opened from the Role List with "Can open the User List?" (read
/// only) or "Can manage user accounts?" (role changes too).
class UserListPage extends StatefulWidget {
  const UserListPage({super.key});

  @override
  State<UserListPage> createState() => _UserListPageState();
}

class _UserListPageState extends State<UserListPage> {
  static const _pageSize = 14;
  final FetchApi _api = FetchApi();

  List<AppUser> _users = const [];
  List<String> _roleNames = const [];
  String _searchQuery = '';
  int _currentPage = 1;
  bool _loading = true;
  String? _error;

  /// Roles picked in a row's dropdown but not saved yet, by user id.
  final Map<int, String> _pendingRoles = {};

  /// Users whose role change is being saved.
  final Set<int> _saving = {};

  bool get _isLaptop =>
      MediaQuery.sizeOf(context).width >= 1024 &&
      MediaQuery.sizeOf(context).width < 1441;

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
      // A role that can only open the list ("Can open the User List?")
      // sees roles as text, so it needs no roles list.
      final canManage = _canManage;
      final results = await Future.wait([
        _api.fetchUsers(),
        if (canManage) _api.fetchRoles(),
      ]);
      if (!mounted) return;
      final users = results[0] as List<AppUser>;
      final roles = canManage ? results[1] as List<Role> : const <Role>[];
      setState(() {
        _users = users;
        _roleNames = roles
            .map((r) => r.name)
            .where((n) => n.isNotEmpty)
            .toList();
        _pendingRoles.clear();
        _currentPage = 1;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is BuyerApiException ? error.message : '$error';
        _loading = false;
      });
    }
  }

  List<AppUser> get _filteredUsers {
    final query = _searchQuery.trim().toLowerCase();
    final list = query.isEmpty
        ? [..._users]
        : _users.where((u) {
            return u.name.toLowerCase().contains(query) ||
                u.email.toLowerCase().contains(query) ||
                u.role.toLowerCase().contains(query);
          }).toList();
    list.sort((a, b) => a.id.compareTo(b.id));
    return list;
  }

  int get _totalPages =>
      _filteredUsers.isEmpty ? 1 : (_filteredUsers.length / _pageSize).ceil();

  void _onSearchChanged(String value) {
    setState(() {
      _searchQuery = value;
      _currentPage = 1;
    });
  }

  /// The role a row's dropdown shows: the unsaved pick, else the saved role.
  String _roleShown(AppUser user) => _pendingRoles[user.id] ?? user.role;

  bool _hasChange(AppUser user) {
    final pending = _pendingRoles[user.id];
    return pending != null && pending != user.role;
  }

  void _pickRole(AppUser user, String role) {
    setState(() {
      if (role == user.role) {
        _pendingRoles.remove(user.id);
      } else {
        _pendingRoles[user.id] = role;
      }
    });
  }

  Future<void> _saveRole(AppUser user) async {
    final newRole = _pendingRoles[user.id];
    if (newRole == null || newRole == user.role || _saving.contains(user.id)) {
      return;
    }
    final name = user.name.isEmpty ? user.email : user.name;
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Change $name\'s role from ${user.role} to $newRole?',
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving.add(user.id));
    try {
      final updated = await _api.updateUserRole(user.id, newRole);
      if (!mounted) return;
      setState(() {
        _users = [
          for (final u in _users)
            if (u.id == user.id) updated else u,
        ];
        _pendingRoles.remove(user.id);
        _saving.remove(user.id);
      });
      _toast(
        '$name is now ${updated.role}. It applies fully after they log in '
        'again.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving.remove(user.id));
      _toast(
        'Unable to change role: '
        '${error is BuyerApiException ? error.message : error}',
      );
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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
                  child: _buildTable(),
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
            HeaderTitle(title: 'User List'),
            Breadcrumb(
              crumbs: ['Dashboard', 'Role List', 'User List'],
              routes: ['/dev/dashboard', '/dev/role-permission', null],
            ),
          ],
        );
        final search = SearchWidget(
          compact: isLaptop,
          width: isLaptop ? 250 : null,
          onChanged: _onSearchChanged,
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
                  ChatIconButton(
                    onTap: () => showUserActivityLog(context, _api),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              search,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            title,
            const Spacer(),
            search,
            const SizedBox(width: 8),
            const NotificationIconButton(),
            const SizedBox(width: 8),
            ChatIconButton(onTap: () => showUserActivityLog(context, _api)),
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
            Text('Failed to load users', style: AppTextStyles.pageTitle),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    final users = _filteredUsers;
    if (users.isEmpty) {
      return Center(
        child: Text(
          _searchQuery.isEmpty ? 'No users found' : 'No matching users found',
        ),
      );
    }
    final start = (_currentPage - 1) * _pageSize;
    final end = (start + _pageSize).clamp(0, users.length);
    return UniversalTableWidget<AppUser>(
      pageKey: 'user',
      pinHeader: true,
      rows: users.sublist(start, end),
      allRows: users,
      pager: TablePager(
        page: _currentPage,
        pageCount: _totalPages,
        onPageChanged: (page) => setState(() => _currentPage = page),
        pageSize: _pageSize,
      ),
      columns: [
        UniversalListColumn(
          label: 'ID',
          flex: 60,
          hasFilter: true,
          textAlign: TextAlign.center,
          valueOf: (row) => '${row.id}',
        ),
        UniversalListColumn(
          label: 'Name',
          flex: 200,
          hasFilter: true,
          valueOf: (row) => row.name.isEmpty ? '—' : row.name,
        ),
        UniversalListColumn(
          label: 'Email',
          flex: 260,
          hasFilter: true,
          valueOf: (row) => row.email,
        ),
        UniversalListColumn(
          label: 'Role',
          flex: 200,
          hasFilter: true,
          valueOf: (row) => row.role,
          cellBuilder: (context, row) => _roleCell(row),
        ),
        if (_canManage)
          UniversalListColumn(
            label: 'Action',
            flex: 140,
            textAlign: TextAlign.center,
            valueOf: (row) => '',
            cellBuilder: (context, row) => _saveCell(row),
          ),
      ],
    );
  }

  /// "Can manage user accounts?": change a user's role here. Without it
  /// ("Can open the User List?" only) the list is read-only.
  bool get _canManage => canDo(context, PermissionCodes.sysManageUser);

  Widget _roleCell(AppUser user) {
    final shown = _roleShown(user);
    if (!_canManage) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(
          shown.isEmpty ? '—' : shown,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.dropdownLabel.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }
    // A role the user holds that isn't in the roles table still shows.
    final options = [
      ..._roleNames,
      if (shown.isNotEmpty && !_roleNames.contains(shown)) shown,
    ];
    // The table already pads each cell (10px top and bottom on a 56px row),
    // so the dropdown takes the rest without padding of its own; its label
    // centres vertically.
    return IgnorePointer(
      ignoring: _saving.contains(user.id),
      child: FilterDropdownWidget(
        label: shown.isEmpty ? 'Select role' : shown,
        options: options,
        onSelected: (role) => _pickRole(user, role),
        width: double.infinity,
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        backgroundColor: AppColors.dropdownBg,
        borderColor: _hasChange(user)
            ? AppColors.primary
            : AppColors.dropdownBorder,
        labelStyle: AppTextStyles.dropdownLabel.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        searchable: true,
        fitMenuToOptions: true,
      ),
    );
  }

  Widget _saveCell(AppUser user) {
    final saving = _saving.contains(user.id);
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PrimaryButton(
            label: saving ? 'Saving...' : 'Save',
            width: 80,
            height: 32,
            fontSize: 13,
            borderRadius: 6,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            backgroundColor: _hasChange(user) ? null : AppColors.flagBg,
            onPressed: _hasChange(user) && !saving
                ? () => _saveRole(user)
                : null,
          ),
          const SizedBox(width: 6),
          _permissionsButton(user),
        ],
      ),
    );
  }

  /// Opens the user's own permissions (User Permission page).
  Widget _permissionsButton(AppUser user) => Tooltip(
    message: 'Permissions',
    child: InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () =>
          context.go('/dev/role-permission/userlist/${user.id}/permissions'),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: AppColors.uploadBarBg,
          border: Border.all(color: AppColors.uploadBarBorder),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Icon(
          Icons.manage_accounts_outlined,
          size: 18,
          color: AppColors.primary,
        ),
      ),
    ),
  );
}
