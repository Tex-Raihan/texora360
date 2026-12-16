import 'package:flutter/material.dart';

import '../../../../model/role_permission/access_group_model.dart';
import '../../../../services/fetchapi.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/filter_dropdown_widget.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/search_widget.dart';
import '../../../../widgets/universal_table_widget.dart';

String _apiMessage(Object error) =>
    error is BuyerApiException ? error.message : '$error';

/// Access Groups (GID): a head picks, for one role, which buyers and/or
/// factories a group of users sees. Members become "partial"; users of the
/// role in no group stay "head".
///
/// Buyers and factories limit separately: a group holding buyers limits its
/// members to those buyers (together with their other groups' buyers), one
/// holding factories to those factories, and one holding both to records of
/// those buyers at those factories. An empty kind limits nothing. A buyer or
/// factory may be in many groups, and a user in many groups.
///
/// "New Group" and "Edit" open [AccessGroupEditorDialog]: pick the role
/// first, then members of that role, then buyers and factories. Needs "Can
/// manage access groups (GID)?" (sys_manage_buyer_group).
class AccessGroupPage extends StatefulWidget {
  const AccessGroupPage({super.key});

  @override
  State<AccessGroupPage> createState() => _AccessGroupPageState();
}

class _AccessGroupPageState extends State<AccessGroupPage> {
  static const _pageSize = 14;
  final FetchApi _api = FetchApi();

  List<AccessGroup> _groups = const [];
  List<AccessGroupRole> _roles = const [];
  List<AccessGroupBuyer> _buyers = const [];
  Map<int, AccessGroupBuyer> _buyersById = const {};
  List<AccessGroupFactory> _factories = const [];
  Map<int, AccessGroupFactory> _factoriesById = const {};
  int? _roleFilter;
  String _searchQuery = '';
  int _currentPage = 1;
  bool _loading = true;
  String? _error;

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
      final results = await Future.wait([
        _api.fetchAccessGroups(),
        _api.fetchAccessGroupOptions(),
      ]);
      if (!mounted) return;
      final options = results[1] as AccessGroupOptions;
      setState(() {
        _groups = results[0] as List<AccessGroup>;
        _roles = options.roles;
        _buyers = options.buyers;
        _buyersById = {for (final b in options.buyers) b.id: b};
        _factories = options.factories;
        _factoriesById = {for (final f in options.factories) f.id: f};
        _currentPage = 1;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _apiMessage(error);
        _loading = false;
      });
    }
  }

  String _buyerNames(AccessGroup g) {
    final names =
        g.buyerIds
            .map((id) => _buyersById[id]?.buyerName)
            .whereType<String>()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return names.isEmpty ? '—' : names.join(', ');
  }

  String _factoryNames(AccessGroup g) {
    final names =
        g.factoryIds
            .map((id) => _factoriesById[id]?.label)
            .whereType<String>()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return names.isEmpty ? '—' : names.join(', ');
  }

  String _memberNames(AccessGroup g) {
    final names = g.members.map((m) => m.label).toList();
    return names.isEmpty ? '—' : names.join(', ');
  }

  List<AccessGroup> get _filteredGroups {
    final query = _searchQuery.trim().toLowerCase();
    return _groups.where((g) {
      if (_roleFilter != null && g.memberRoleId != _roleFilter) return false;
      if (query.isEmpty) return true;
      return g.groupCode.toLowerCase().contains(query) ||
          g.name.toLowerCase().contains(query) ||
          g.memberRoleName.toLowerCase().contains(query) ||
          _buyerNames(g).toLowerCase().contains(query) ||
          _factoryNames(g).toLowerCase().contains(query) ||
          _memberNames(g).toLowerCase().contains(query);
    }).toList();
  }

  int get _totalPages =>
      _filteredGroups.isEmpty ? 1 : (_filteredGroups.length / _pageSize).ceil();

  /// Opens the create (group null) or edit dialog; the dialog saves itself
  /// and pops the saved group.
  Future<void> _openEditor([AccessGroup? group]) async {
    final saved = await showDialog<AccessGroup>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AccessGroupEditorDialog(
        api: _api,
        group: group,
        roles: _roles,
        buyers: _buyers,
        factories: _factories,
        allGroups: _groups,
      ),
    );
    if (saved == null || !mounted) return;
    setState(() {
      final exists = _groups.any((g) => g.id == saved.id);
      _groups = exists
          ? [for (final g in _groups) g.id == saved.id ? saved : g]
          : [saved, ..._groups];
    });
    _toast(
      group == null
          ? '${saved.groupCode} created.'
          : '${saved.groupCode} saved.',
    );
  }

  Future<void> _delete(AccessGroup group) async {
    final members = group.members.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Delete ${group.groupCode}?',
          style: AppTextStyles.pageTitle,
        ),
        content: Text(
          members == 0
              ? '"${group.name}" has no members.'
              : 'Its $members member${members == 1 ? '' : 's'} will no longer '
                    'be limited by its buyers and factories, unless another '
                    'group limits them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.statusCancelText,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _api.deleteAccessGroup(group.id);
      if (!mounted) return;
      setState(() => _groups = _groups.where((g) => g.id != group.id).toList());
      _toast('${group.groupCode} deleted.');
    } catch (error) {
      if (!mounted) return;
      _toast('Unable to delete: ${_apiMessage(error)}');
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
        final compact = constraints.maxWidth < 1000;
        const title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            HeaderTitle(title: 'Access Groups'),
            Breadcrumb(
              crumbs: ['Dashboard', 'Settings', 'Access Groups'],
              routes: ['/dev/dashboard', null, null],
            ),
          ],
        );
        // The searchable dropdown used across the app; "All roles" clears
        // the filter.
        const allRoles = 'All roles';
        final filterName = _roles
            .where((r) => r.id == _roleFilter)
            .map((r) => r.name)
            .firstOrNull;
        final roleFilter = FilterDropdownWidget(
          key: const ValueKey('access-group-role-filter'),
          label: filterName ?? allRoles,
          selectableLabel: true,
          options: [allRoles, for (final r in _roles) r.name],
          onSelected: (name) => setState(() {
            _roleFilter = name == allRoles
                ? null
                : _roles.where((r) => r.name == name).firstOrNull?.id;
            _currentPage = 1;
          }),
          width: 200,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          labelStyle: AppTextStyles.dropdownLabel.copyWith(fontSize: 14),
          searchable: true,
          fitMenuToOptions: true,
          // Room for every role at once; the rest scroll.
          menuListMaxHeight: 320,
        );
        final search = SearchWidget(
          compact: isLaptop,
          width: isLaptop ? 220 : null,
          onChanged: (value) => setState(() {
            _searchQuery = value;
            _currentPage = 1;
          }),
        );
        final newGroup = PrimaryButton(
          label: '+ New Group',
          width: 130,
          height: 40,
          fontSize: 14,
          borderRadius: 6,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          onPressed: _loading || _error != null ? null : () => _openEditor(),
        );
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: title),
                  SizedBox(width: 10),
                  NotificationIconButton(),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [roleFilter, search, newGroup],
              ),
            ],
          );
        }
        return Row(
          children: [
            title,
            const Spacer(),
            roleFilter,
            const SizedBox(width: 8),
            search,
            const SizedBox(width: 8),
            newGroup,
            const SizedBox(width: 8),
            const NotificationIconButton(),
          ],
        );
      },
    );
  }

  Widget _wrapText(String text) => Align(
    alignment: Alignment.centerLeft,
    child: Tooltip(
      message: text,
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.dropdownLabel.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );

  /// A Buyers / Factories cell for a group that holds none of that kind.
  Widget _notLimited(String text, String tooltip) => Align(
    alignment: Alignment.centerLeft,
    child: Tooltip(
      message: tooltip,
      child: Text(
        text,
        style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
      ),
    ),
  );

  Widget _buildTable() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Failed to load access groups',
              style: AppTextStyles.pageTitle,
            ),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    final groups = _filteredGroups;
    if (groups.isEmpty) {
      return Center(
        child: Text(
          _groups.isEmpty
              ? 'No access groups yet — "+ New Group" makes the first one'
              : 'No matching access groups found',
        ),
      );
    }
    final start = (_currentPage - 1) * _pageSize;
    final end = (start + _pageSize).clamp(0, groups.length);
    return UniversalTableWidget<AccessGroup>(
      pageKey: 'access_groups',
      pinHeader: true,
      rows: groups.sublist(start, end),
      allRows: groups,
      pager: TablePager(
        page: _currentPage,
        pageCount: _totalPages,
        onPageChanged: (page) => setState(() => _currentPage = page),
        pageSize: _pageSize,
      ),
      columns: [
        UniversalListColumn(
          label: 'GID',
          flex: 90,
          hasFilter: true,
          textAlign: TextAlign.center,
          valueOf: (row) => row.groupCode,
        ),
        UniversalListColumn(
          label: 'Name',
          flex: 160,
          hasFilter: true,
          valueOf: (row) => row.name,
        ),
        UniversalListColumn(
          label: 'Role',
          flex: 130,
          hasFilter: true,
          valueOf: (row) => row.memberRoleName,
        ),
        UniversalListColumn(
          label: 'Members',
          flex: 200,
          hasFilter: true,
          valueOf: _memberNames,
          cellBuilder: (context, row) => _wrapText(_memberNames(row)),
        ),
        UniversalListColumn(
          label: 'Buyers',
          flex: 220,
          hasFilter: true,
          valueOf: (row) =>
              row.buyerIds.isEmpty ? 'All buyers' : _buyerNames(row),
          cellBuilder: (context, row) => row.buyerIds.isEmpty
              ? _notLimited(
                  'All buyers',
                  'This group does not limit its members by buyer',
                )
              : _wrapText(_buyerNames(row)),
        ),
        UniversalListColumn(
          label: 'Factories',
          flex: 200,
          hasFilter: true,
          valueOf: (row) =>
              row.factoryIds.isEmpty ? 'All factories' : _factoryNames(row),
          cellBuilder: (context, row) => row.factoryIds.isEmpty
              ? _notLimited(
                  'All factories',
                  'This group does not limit its members by factory',
                )
              : _wrapText(_factoryNames(row)),
        ),
        UniversalListColumn(
          label: 'Status',
          flex: 90,
          hasFilter: true,
          textAlign: TextAlign.center,
          valueOf: (row) => row.isActive ? 'Active' : 'Inactive',
          cellBuilder: (context, row) => Center(
            child: Text(
              row.isActive ? 'Active' : 'Inactive',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: row.isActive
                    ? AppColors.statusConfirmText
                    : AppColors.textSecondary,
              ),
            ),
          ),
        ),
        UniversalListColumn(
          label: 'Action',
          flex: 150,
          textAlign: TextAlign.center,
          valueOf: (row) => '',
          cellBuilder: (context, row) => Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PrimaryButton(
                label: 'Edit',
                width: 70,
                height: 32,
                fontSize: 13,
                borderRadius: 6,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                onPressed: () => _openEditor(row),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: AppColors.statusCancelText,
                ),
                onPressed: () => _delete(row),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Create / edit one group, in the order the rule needs: the role first
/// (fixed once the group exists), then members of that role, then buyers
/// and factories (either, both or neither). Saves itself and pops the saved
/// group; Cancel pops null.
class AccessGroupEditorDialog extends StatefulWidget {
  final FetchApi api;
  final AccessGroup? group;
  final List<AccessGroupRole> roles;
  final List<AccessGroupBuyer> buyers;
  final List<AccessGroupFactory> factories;

  /// Every group, for the "also in GID-…" hint next to a buyer or factory.
  final List<AccessGroup> allGroups;

  const AccessGroupEditorDialog({
    super.key,
    required this.api,
    required this.group,
    required this.roles,
    required this.buyers,
    this.factories = const [],
    required this.allGroups,
  });

  @override
  State<AccessGroupEditorDialog> createState() =>
      _AccessGroupEditorDialogState();
}

class _AccessGroupEditorDialogState extends State<AccessGroupEditorDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.group?.name ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.group?.description ?? '',
  );
  late int? _roleId = widget.group?.memberRoleId;
  late bool _isActive = widget.group?.isActive ?? true;
  late final Set<int> _memberIds = {...?widget.group?.memberIds};
  late final Set<int> _buyerIds = {...?widget.group?.buyerIds};
  late final Set<int> _factoryIds = {...?widget.group?.factoryIds};

  List<AccessGroupUser> _roleUsers = const [];
  bool _loadingUsers = false;
  String? _usersError;
  String _memberQuery = '';
  String _buyerQuery = '';
  String _factoryQuery = '';
  bool _saving = false;
  String? _saveError;

  bool get _editing => widget.group != null;

  /// buyer id -> GIDs of the other groups holding it.
  late final Map<int, List<String>> _otherGroupsByBuyer = _otherGroups(
    (g) => g.buyerIds,
  );

  /// factory id -> GIDs of the other groups holding it.
  late final Map<int, List<String>> _otherGroupsByFactory = _otherGroups(
    (g) => g.factoryIds,
  );

  Map<int, List<String>> _otherGroups(List<int> Function(AccessGroup) idsOf) {
    final out = <int, List<String>>{};
    for (final g in widget.allGroups) {
      if (g.id == widget.group?.id) continue;
      for (final id in idsOf(g)) {
        (out[id] ??= []).add(g.groupCode);
      }
    }
    return out;
  }

  @override
  void initState() {
    super.initState();
    if (_roleId != null) _loadUsers(_roleId!);
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _loadUsers(int roleId) async {
    setState(() {
      _loadingUsers = true;
      _usersError = null;
    });
    try {
      final options = await widget.api.fetchAccessGroupOptions(roleId: roleId);
      if (!mounted || _roleId != roleId) return;
      setState(() {
        _roleUsers = options.users;
        // A member whose role has changed since is not offered any more.
        _memberIds.retainAll(options.users.map((u) => u.id));
        _loadingUsers = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _usersError = _apiMessage(error);
        _loadingUsers = false;
      });
    }
  }

  void _pickRole(int? roleId) {
    if (roleId == null || roleId == _roleId) return;
    setState(() {
      _roleId = roleId;
      _memberIds.clear();
      _roleUsers = const [];
    });
    _loadUsers(roleId);
  }

  List<int> _sorted(Set<int> ids) => ids.toList()..sort();

  bool _sameIds(Set<int> a, List<int> b) =>
      a.length == b.length && b.every(a.contains);

  Future<void> _save() async {
    final name = _name.text.trim();
    if (_roleId == null || name.isEmpty) {
      setState(() => _saveError = 'Pick a role and give the group a name.');
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final api = widget.api;
      AccessGroup saved;
      final old = widget.group;
      if (old == null) {
        saved = await api.createAccessGroup(
          name: name,
          description: _description.text.trim(),
          memberRoleId: _roleId!,
          buyerIds: _sorted(_buyerIds),
          factoryIds: _sorted(_factoryIds),
          memberIds: _sorted(_memberIds),
        );
      } else {
        saved = old;
        final description = _description.text.trim();
        if (name != old.name ||
            description != old.description ||
            _isActive != old.isActive) {
          saved = await api.updateAccessGroup(
            old.id,
            name: name != old.name ? name : null,
            description: description != old.description ? description : null,
            isActive: _isActive != old.isActive ? _isActive : null,
          );
        }
        if (!_sameIds(_memberIds, old.memberIds)) {
          saved = await api.saveAccessGroupMembers(old.id, _sorted(_memberIds));
        }
        if (!_sameIds(_buyerIds, old.buyerIds)) {
          saved = await api.saveAccessGroupBuyers(old.id, _sorted(_buyerIds));
        }
        if (!_sameIds(_factoryIds, old.factoryIds)) {
          saved = await api.saveAccessGroupFactories(
            old.id,
            _sorted(_factoryIds),
          );
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = _apiMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final roleName = widget.roles
        .where((r) => r.id == _roleId)
        .map((r) => r.name)
        .firstOrNull;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(
        _editing ? 'Edit ${widget.group!.groupCode}' : 'New Access Group',
        style: AppTextStyles.pageTitle,
      ),
      content: SizedBox(
        width: 1080,
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _step1(),
            const SizedBox(height: 16),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _members(roleName)),
                  const SizedBox(width: 16),
                  Expanded(child: _buyersList()),
                  const SizedBox(width: 16),
                  Expanded(child: _factoriesList()),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _scopeSummary(),
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
            if (_saveError != null) ...[
              const SizedBox(height: 8),
              Text(
                _saveError!,
                style: const TextStyle(
                  color: AppColors.statusCancelText,
                  fontSize: 13,
                ),
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      actions: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SecondaryButton(
              label: 'Cancel',
              outlined: true,
              width: 120,
              height: 40,
              fontSize: 14,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 12),
            PrimaryButton(
              label: _saving ? 'Saving…' : (_editing ? 'Save' : 'Create'),
              width: 120,
              height: 40,
              fontSize: 14,
              borderRadius: 6,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ],
    );
  }

  /// Step 1's role picker: the searchable dropdown used across the app
  /// (Create User's Role), listing every role the options call returned.
  /// Locked while editing (a group keeps its role) or saving.
  Widget _roleField() {
    final roleName = widget.roles
        .where((r) => r.id == _roleId)
        .map((r) => r.name)
        .firstOrNull;
    final locked = _editing || _saving;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        IgnorePointer(
          ignoring: locked,
          child: FilterDropdownWidget(
            key: const ValueKey('access-group-role'),
            label:
                roleName ??
                (widget.roles.isEmpty ? 'No roles available' : '1. Role'),
            selectableLabel: true,
            options: [for (final r in widget.roles) r.name],
            onSelected: (name) => _pickRole(
              widget.roles.where((r) => r.name == name).firstOrNull?.id,
            ),
            width: double.infinity,
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            backgroundColor: AppColors.dropdownBg,
            borderColor: AppColors.dropdownBorder,
            labelStyle: roleName == null
                ? AppTextStyles.dropdownLabel.copyWith(
                    color: AppColors.textSecondary,
                  )
                : AppTextStyles.dropdownLabel.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
            searchable: true,
            fitMenuToOptions: true,
            // Room for every role at once; the rest scroll.
            menuListMaxHeight: 320,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _editing
              ? 'A group keeps its role'
              : 'Only users of this role can join',
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      ],
    );
  }

  /// Step 1: role (fixed when editing), name, description, active.
  Widget _step1() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 220, child: _roleField()),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: _name,
            enabled: !_saving,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: 'Group name',
              isDense: true,
              border: OutlineInputBorder(),
              counterText: '',
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: _description,
            enabled: !_saving,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
        ),
        if (_editing) ...[
          const SizedBox(width: 12),
          Column(
            children: [
              Switch(
                value: _isActive,
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _isActive = v),
              ),
              Text(
                _isActive ? 'Active' : 'Inactive',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// Step 2: members, from the users of the picked role.
  Widget _members(String? roleName) {
    Widget body;
    if (_roleId == null) {
      body = const Center(child: Text('Pick a role first'));
    } else if (_loadingUsers) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_usersError != null) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_usersError!, textAlign: TextAlign.center),
            TextButton(
              onPressed: () => _loadUsers(_roleId!),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    } else {
      final q = _memberQuery.trim().toLowerCase();
      final shown = _roleUsers
          .where(
            (u) =>
                q.isEmpty ||
                u.name.toLowerCase().contains(q) ||
                u.email.toLowerCase().contains(q),
          )
          .toList();
      body = _checklist<AccessGroupUser>(
        items: shown,
        picked: _memberIds,
        idOf: (u) => u.id,
        title: (u) => u.label,
        subtitle: (u) => u.email,
        empty: _roleUsers.isEmpty
            ? 'No users have the ${roleName ?? ''} role'
            : 'No users found',
      );
    }
    return _section(
      title: '2. Members${roleName == null ? '' : ' ($roleName)'}',
      count: _memberIds.length,
      hint: 'Limited by the buyers and factories picked here.',
      onSearch: _roleId == null
          ? null
          : (v) => setState(() => _memberQuery = v),
      child: body,
    );
  }

  /// What the members will be limited to, in words, under the panels.
  String _scopeSummary() {
    final b = _buyerIds.length;
    final f = _factoryIds.length;
    final buyers = '$b ${b == 1 ? 'buyer' : 'buyers'}';
    final factories = '$f ${f == 1 ? 'factory' : 'factories'}';
    if (b == 0 && f == 0) {
      return 'No buyers or factories picked: this group does not limit its '
          'members.';
    }
    if (f == 0) return 'Members see only $buyers, at every factory.';
    if (b == 0) return 'Members see only $factories, for every buyer.';
    return 'Members see only records of $buyers at $factories (both must '
        'match).';
  }

  /// Step 3: buyers. A buyer may be in other groups too.
  Widget _buyersList() {
    final q = _buyerQuery.trim().toLowerCase();
    final shown = widget.buyers
        .where(
          (b) =>
              q.isEmpty ||
              b.buyerName.toLowerCase().contains(q) ||
              b.buyerCode.toLowerCase().contains(q),
        )
        .toList();
    return _section(
      title: '3. Buyers',
      count: _buyerIds.length,
      hint: 'Leave empty for every buyer.',
      onSearch: (v) => setState(() => _buyerQuery = v),
      child: _checklist<AccessGroupBuyer>(
        items: shown,
        picked: _buyerIds,
        idOf: (b) => b.id,
        title: (b) => b.buyerName,
        subtitle: (b) {
          final others = _otherGroupsByBuyer[b.id];
          final parts = [
            if (b.buyerCode.isNotEmpty) b.buyerCode,
            if (others != null) 'also in ${others.join(', ')}',
          ];
          return parts.join(' · ');
        },
        empty: 'No buyers found',
      ),
    );
  }

  /// Step 4: factories. A factory may be in other groups too.
  Widget _factoriesList() {
    final q = _factoryQuery.trim().toLowerCase();
    final shown = widget.factories
        .where(
          (f) =>
              q.isEmpty ||
              f.fullName.toLowerCase().contains(q) ||
              f.shortName.toLowerCase().contains(q),
        )
        .toList();
    return _section(
      title: '4. Factories',
      count: _factoryIds.length,
      hint: 'Leave empty for every factory.',
      onSearch: (v) => setState(() => _factoryQuery = v),
      child: _checklist<AccessGroupFactory>(
        items: shown,
        picked: _factoryIds,
        idOf: (f) => f.id,
        title: (f) => f.label,
        subtitle: (f) {
          final others = _otherGroupsByFactory[f.id];
          final parts = [
            if (f.shortName.isNotEmpty && f.shortName != f.label) f.shortName,
            if (others != null) 'also in ${others.join(', ')}',
          ];
          return parts.join(' · ');
        },
        empty: widget.factories.isEmpty
            ? 'No factories yet'
            : 'No factories found',
      ),
    );
  }

  Widget _section({
    required String title,
    required int count,
    required String hint,
    required ValueChanged<String>? onSearch,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(6),
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              Text(
                '$count selected',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          Text(
            hint,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            enabled: onSearch != null && !_saving,
            decoration: const InputDecoration(
              hintText: 'Search',
              prefixIcon: Icon(Icons.search, size: 18),
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: onSearch,
          ),
          const SizedBox(height: 6),
          const Divider(height: 1, color: AppColors.border),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _checklist<T>({
    required List<T> items,
    required Set<int> picked,
    required int Function(T) idOf,
    required String Function(T) title,
    required String Function(T) subtitle,
    required String empty,
  }) {
    if (items.isEmpty) return Center(child: Text(empty));
    final allPicked = items.every((e) => picked.contains(idOf(e)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _saving
                ? null
                : () => setState(() {
                    if (allPicked) {
                      picked.removeAll(items.map(idOf));
                    } else {
                      picked.addAll(items.map(idOf));
                    }
                  }),
            child: Text(allPicked ? 'Clear shown' : 'Select shown'),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, i) {
              final item = items[i];
              final id = idOf(item);
              final sub = subtitle(item);
              return CheckboxListTile(
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                value: picked.contains(id),
                title: Text(title(item)),
                subtitle: sub.isEmpty ? null : Text(sub),
                onChanged: _saving
                    ? null
                    : (v) => setState(() {
                        if (v == true) {
                          picked.add(id);
                        } else {
                          picked.remove(id);
                        }
                      }),
              );
            },
          ),
        ),
      ],
    );
  }
}
