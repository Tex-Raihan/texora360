import 'package:flutter/material.dart';

import '../../../../model/role_permission/cad_buyer_assignment_model.dart';
import '../../../../services/fetchapi.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/search_widget.dart';
import '../../../../widgets/universal_table_widget.dart';

/// CAD Buyer Assignment (Head of CAD): every CAD user with the buyers
/// assigned to them. A CAD user sees and works on the cost sheets of their
/// buyers only (plus any they created). "Assign Buyers" opens a checklist;
/// saving replaces that user's buyers (PUT /cad-buyer-assignments/:id).
/// Needs "Can assign buyers to CAD users?" (cs_assign_cad_buyer).
class CadBuyerAssignmentPage extends StatefulWidget {
  const CadBuyerAssignmentPage({super.key});

  @override
  State<CadBuyerAssignmentPage> createState() => _CadBuyerAssignmentPageState();
}

class _CadBuyerAssignmentPageState extends State<CadBuyerAssignmentPage> {
  static const _pageSize = 14;
  final FetchApi _api = FetchApi();

  List<CadUser> _users = const [];
  Map<int, CadBuyer> _buyersById = const {};
  List<CadBuyer> _buyers = const [];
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
      final data = await _api.fetchCadBuyerAssignments();
      if (!mounted) return;
      setState(() {
        _users = data.users;
        _buyers = data.buyers;
        _buyersById = {for (final b in data.buyers) b.id: b};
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

  String _buyerNames(CadUser user) {
    final names =
        user.buyerIds
            .map((id) => _buyersById[id]?.buyerName)
            .whereType<String>()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return names.isEmpty ? '—' : names.join(', ');
  }

  List<CadUser> get _filteredUsers {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return _users;
    return _users.where((u) {
      return u.name.toLowerCase().contains(query) ||
          u.email.toLowerCase().contains(query) ||
          _buyerNames(u).toLowerCase().contains(query);
    }).toList();
  }

  int get _totalPages =>
      _filteredUsers.isEmpty ? 1 : (_filteredUsers.length / _pageSize).ceil();

  Future<void> _assign(CadUser user) async {
    final picked = await showDialog<List<int>>(
      context: context,
      builder: (context) => _AssignBuyersDialog(
        userName: user.name.isEmpty ? user.email : user.name,
        buyers: _buyers,
        initial: user.buyerIds.toSet(),
      ),
    );
    if (picked == null || !mounted) return;
    try {
      final saved = await _api.saveCadUserBuyers(user.id, picked);
      if (!mounted) return;
      setState(() {
        _users = [
          for (final u in _users)
            if (u.id == user.id) u.copyWith(buyerIds: saved.buyerIds) else u,
        ];
      });
      final name = user.name.isEmpty ? user.email : user.name;
      _toast(
        saved.buyerIds.isEmpty
            ? '$name has no buyers assigned now.'
            : '$name now works on ${saved.buyerIds.length} '
                  'buyer${saved.buyerIds.length == 1 ? '' : 's'}.',
      );
    } catch (error) {
      if (!mounted) return;
      _toast(
        'Unable to save buyers: '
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
            HeaderTitle(title: 'CAD Buyer Assignment'),
            Breadcrumb(
              crumbs: [
                'Dashboard',
                'Consumption Control',
                'CAD Buyer Assignment',
              ],
              routes: ['/dev/dashboard', null, null],
            ),
          ],
        );
        final search = SearchWidget(
          compact: isLaptop,
          width: isLaptop ? 250 : null,
          onChanged: (value) => setState(() {
            _searchQuery = value;
            _currentPage = 1;
          }),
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
              search,
            ],
          );
        }
        return Row(
          children: [
            title,
            const Spacer(),
            search,
            const SizedBox(width: 8),
            const NotificationIconButton(),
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
            Text('Failed to load CAD users', style: AppTextStyles.pageTitle),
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
          _searchQuery.isEmpty
              ? 'No users have the CAD role yet'
              : 'No matching CAD users found',
        ),
      );
    }
    final start = (_currentPage - 1) * _pageSize;
    final end = (start + _pageSize).clamp(0, users.length);
    return UniversalTableWidget<CadUser>(
      pageKey: 'cad_buyer_assignment',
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
          flex: 180,
          hasFilter: true,
          valueOf: (row) => row.name.isEmpty ? '—' : row.name,
        ),
        UniversalListColumn(
          label: 'Email',
          flex: 220,
          hasFilter: true,
          valueOf: (row) => row.email,
        ),
        UniversalListColumn(
          label: 'Assigned Buyers',
          flex: 360,
          hasFilter: true,
          valueOf: _buyerNames,
          cellBuilder: (context, row) => Align(
            alignment: Alignment.centerLeft,
            child: Tooltip(
              message: _buyerNames(row),
              child: Text(
                _buyerNames(row),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.dropdownLabel.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
        UniversalListColumn(
          label: 'Action',
          flex: 150,
          textAlign: TextAlign.center,
          valueOf: (row) => '',
          cellBuilder: (context, row) => Center(
            child: PrimaryButton(
              label: 'Assign Buyers',
              width: 120,
              height: 32,
              fontSize: 13,
              borderRadius: 6,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              onPressed: () => _assign(row),
            ),
          ),
        ),
      ],
    );
  }
}

/// Checklist of every buyer, with search and select all / clear. Pops the
/// picked buyer ids on Save, null on Cancel.
class _AssignBuyersDialog extends StatefulWidget {
  final String userName;
  final List<CadBuyer> buyers;
  final Set<int> initial;

  const _AssignBuyersDialog({
    required this.userName,
    required this.buyers,
    required this.initial,
  });

  @override
  State<_AssignBuyersDialog> createState() => _AssignBuyersDialogState();
}

class _AssignBuyersDialogState extends State<_AssignBuyersDialog> {
  late final Set<int> _picked = {...widget.initial};
  String _query = '';

  List<CadBuyer> get _shown {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.buyers;
    return widget.buyers
        .where(
          (b) =>
              b.buyerName.toLowerCase().contains(q) ||
              b.buyerCode.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final allShownPicked =
        shown.isNotEmpty && shown.every((b) => _picked.contains(b.id));
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(
        'Assign buyers to ${widget.userName}',
        style: AppTextStyles.pageTitle,
      ),
      content: SizedBox(
        width: 460,
        height: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'This user will see and work on the cost sheets of the buyers '
              'you tick.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search buyer',
                prefixIcon: Icon(Icons.search, size: 18),
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '${_picked.length} selected',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: shown.isEmpty
                      ? null
                      : () => setState(() {
                          if (allShownPicked) {
                            _picked.removeAll(shown.map((b) => b.id));
                          } else {
                            _picked.addAll(shown.map((b) => b.id));
                          }
                        }),
                  child: Text(allShownPicked ? 'Clear shown' : 'Select shown'),
                ),
              ],
            ),
            const Divider(height: 1, color: AppColors.border),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text('No buyers found'))
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final b = shown[i];
                        return CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _picked.contains(b.id),
                          title: Text(b.buyerName),
                          subtitle: b.buyerCode.isEmpty
                              ? null
                              : Text(b.buyerCode),
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              _picked.add(b.id);
                            } else {
                              _picked.remove(b.id);
                            }
                          }),
                        );
                      },
                    ),
            ),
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
              onPressed: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 12),
            PrimaryButton(
              label: 'Save',
              width: 120,
              height: 40,
              fontSize: 14,
              borderRadius: 6,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              onPressed: () =>
                  Navigator.of(context).pop(_picked.toList()..sort()),
            ),
          ],
        ),
      ],
    );
  }
}
