import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../model/permission/permission_codes.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/fetchapi.dart';
import '../../../services/permission_service.dart';
import '../../../services/table_filter_store.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/clear_filters_button.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/pagination_widget.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/server_table/server_filter_popup.dart';
import '../../../widgets/server_table/server_list.dart';
import '../../../widgets/universal_table_widget.dart';
import '../uns_pool/add_supplier_popup.dart';
import '../uns_pool/uns_list_page.dart' show allFactories;
import '../uns_pool/uns_status_popup.dart';
import 'add_item_popups.dart';
import 'group_items_status_popup.dart';
import '../../../widgets/live_refresh.dart';
import '../../../widgets/confirmation_popup.dart';

const _cardShadow = [
  BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
];

/// Item's Groups: the USN Pool's lines waiting for a group (top), and the
/// groups themselves with their lines (bottom), from backend2. A group is
/// made by "Add to Group" on a line no group fits, and goes away when its
/// last line is removed.
class ItemsGroupsListPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  /// Text the search box starts with (route `?search=`), e.g. an item name
  /// from the Procurement Dashboard's Consolidation Opportunities.
  final String initialSearch;

  const ItemsGroupsListPage({super.key, this.api, this.initialSearch = ''});

  @override
  State<ItemsGroupsListPage> createState() => _ItemsGroupsListPageState();
}

class _ItemsGroupsListPageState extends State<ItemsGroupsListPage>
    with LiveRefresh<ItemsGroupsListPage> {
  static const _groupsPerPage = 4;
  static const _poolPageSize = 5;
  static const _poolPageKey = 'item_groups_ungrouped';
  static const _groupPageKey = 'item_groups_groups';

  late final FetchApi _api = widget.api ?? FetchApi();

  final Set<int> _checkedGroups = {};
  late String _query = widget.initialSearch.trim();
  late final TextEditingController _search = TextEditingController(
    text: widget.initialSearch,
  );
  Timer? _searchDebounce;
  String? _factory;
  List<String> _factories = const [];
  int _poolReload = 0;
  late final _poolSource = ServerListSource<UnsLine>.fetchApi(
    _api,
    '/uns-pool/list',
    UnsLine.fromJson,
  );
  late final _groupSource = ServerListSource<ItemGroup>.fetchApi(
    _api,
    '/item-groups/list',
    ItemGroup.fromJson,
  );
  late final _groupServer = ServerListController<ItemGroup>(
    pageKey: _groupPageKey,
    source: _groupSource,
    pageSize: _groupsPerPage,
    search: _query,
  );

  /// True while an add or remove is in flight.
  bool _busy = false;

  Map<String, String> get _factoryParams {
    final factory = _factory;
    return factory == null ? const {} : {'factory': factory};
  }

  @override
  void initState() {
    super.initState();
    _groupServer.addListener(_onGroupListChanged);
    _load();
    // Live (#1464): reload when these change on the server, or after a
    // reconnect.
    listenLive(
      resources: const {'item_group', 'uns_pool', 'bidding_event'},
      onChange: _load,
    );
    _loadFactories();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    _groupServer.removeListener(_onGroupListChanged);
    _groupServer.dispose();
    super.dispose();
  }

  bool _can(String code) =>
      PermissionService.maybeOf(context, listen: false)?.can(code) ?? true;

  void _onGroupListChanged() {
    final page = _groupServer.page;
    if (!mounted || page == null) return;
    setState(() => _checkedGroups.retainAll(page.items.map((g) => g.id)));
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _poolReload++);
    await _groupServer.refresh();
  }

  Future<void> _loadFactories() async {
    try {
      final factories = await _api.fetchFactories();
      if (!mounted) return;
      setState(
        () => _factories = [
          for (final f in factories)
            if (f.shortName.isNotEmpty) f.shortName,
        ],
      );
    } catch (_) {
      // The filter just stays empty; the lists still load.
    }
  }

  void _onSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() {
        _query = value;
        _poolReload++;
      });
      _groupServer.setSearch(value);
    });
  }

  void _setFactory(String value) {
    setState(() {
      _factory = value == allFactories ? null : value;
      _poolReload++;
    });
    _groupServer.setParams(_factoryParams);
  }

  /// "Clear filters": everything on the page — the search box, the Factory
  /// pick, and both tables' column filters and sort.
  void _clearAllFilters() {
    _searchDebounce?.cancel();
    _search.clear();
    setState(() {
      _query = '';
      _factory = null;
      _poolReload++;
    });
    TableFilterStore.clearTable(_poolPageKey);
    _groupServer.clearAll();
  }

  void _snack(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  /// Runs [action] with the page locked, then reloads both lists.
  Future<void> _write(Future<void> Function() action, String failure) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) _snack('$failure: $e');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await _load();
      }
    }
  }

  Future<void> _addPoolLine(UnsLine line, ItemGroupRef group) =>
      _write(() async {
        final result = await _api.addItemToGroup(group.id, line.itemId);
        if (!mounted) return;
        showItemAddedNotification(
          context,
          itemName: line.itemName,
          csNumber: line.csNumber,
          groupId: result.group.code,
        );
      }, 'Could not add to group');

  /// No open group fits this line any more (the one it left was removed with
  /// its last USN): the backend starts a new one with it.
  Future<void> _addToNewGroup(UnsLine line) => _write(() async {
    final result = await _api.addUnsToGroup(line.itemId);
    if (!mounted) return;
    showItemAddedNotification(
      context,
      itemName: line.itemName,
      csNumber: line.csNumber,
      groupId: result.group.code,
    );
  }, 'Could not add to group');

  Future<void> _openAddItem(ItemGroup group) async {
    var added = false;
    await showAddItemPopup(
      context,
      api: _api,
      groupId: group.id,
      groupCode: group.code,
      onAdd: (_) => added = true,
    );
    if (added && mounted) await _load();
  }

  /// "Add Supplier" on a group: the same popup as Launch Bidding's, with the
  /// group's own USNs. "Add Now" saves the suppliers on the group in the
  /// database (no bid, no bid number) and opens Launch Bidding for the group
  /// with them; the group stays on this page until it is saved as a draft,
  /// scheduled or launched. Closing the popup adds nothing.
  Future<void> _addSupplier(ItemGroup group) async {
    if (_busy) return;
    if (group.items.isEmpty) {
      _snack('${group.code} has no USNs to take offers for.');
      return;
    }
    final ok = await showAddSupplierPopup(
      context,
      api: _api,
      lines: group.items,
      onSubmit: (rows) async {
        // A failure keeps the popup open with the error on it.
        await _api.addGroupOffers(group.id, rows);
      },
    );
    if (!mounted || !ok) return;
    context.go('/dev/launch-bidding?source=item_groups&groups=${group.id}');
  }

  Future<void> _removeItem(ItemGroup group, UnsLine item) async {
    // Removing the only item deletes the group too, so say so.
    final sure = await showConfirmationPopup(
      context,
      message: group.items.length == 1
          ? 'Remove ${item.usn} from ${group.code}? It is the last item, '
                'so the group will be deleted.'
          : 'Remove ${item.usn} from ${group.code}?',
    );
    if (sure != true || !mounted) return;
    await _write(() async {
      final groupDeleted = await _api.removeItemFromGroup(
        group.id,
        item.itemId,
      );
      if (groupDeleted && mounted) {
        _snack('${group.code} had no items left and was removed');
      }
    }, 'Could not remove');
  }

  /// Opens Launch Bidding for [groupIds].
  void _openBidding(Iterable<int> groupIds) => context.go(
    '/dev/launch-bidding?source=item_groups&groups=${groupIds.join(',')}',
  );

  void _launchBidding() {
    if (_checkedGroups.isEmpty) {
      _snack('Tick a group to send out to bid.');
      return;
    }
    if (_checkedGroups.length != 1) {
      _snack('Only one group can be sent out to bid at a time.');
      return;
    }
    _openBidding(_checkedGroups);
  }

  // ── Shared text styles ────────────────────────────────────────────────
  TextStyle get _cell => AppTextStyles.tableData.copyWith(
    fontFamily: 'Inter',
    fontWeight: FontWeight.w500,
    fontSize: 12,
    height: 1.2,
    letterSpacing: 0,
    color: const Color(0xFF2F2F2F),
  );
  TextStyle get _header => _cell.copyWith(fontWeight: FontWeight.w400);
  TextStyle get _link => _cell.copyWith(
    color: const Color(0xFF2084FF),
    decoration: TextDecoration.underline,
    decorationColor: const Color(0xFF2084FF),
  );

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return PageLayout(
      content: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: isLaptop
                ? Responsive.pagePadding(context)
                : const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(isLaptop),
                const SizedBox(height: 16),
                if (_groupServer.loading || _busy)
                  const LinearProgressIndicator(minHeight: 2),
                if (_groupServer.error != null && _groupServer.page == null)
                  _buildError()
                else if (_groupServer.page == null)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  if (_groupServer.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        "Could not refresh Item's Groups: ${_groupServer.error}",
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  _buildUngroupedTable(),
                  const SizedBox(height: 16),
                  _buildGroupsTable(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildError() => Padding(
    padding: const EdgeInsets.all(48),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text("Failed to load Item's Groups", style: AppTextStyles.pageTitle),
          const SizedBox(height: 8),
          Text('${_groupServer.error}', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          SecondaryButton(label: 'Retry', onPressed: _load),
        ],
      ),
    ),
  );

  // ── Header ────────────────────────────────────────────────────────────
  Widget _buildHeader(bool isLaptop) {
    const crumbs = ['Dashboard', "Item's Groups"];
    const routes = <String?>['/dev/dashboard'];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "Item's Groups",
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              const Breadcrumb(
                crumbs: crumbs,
                routes: routes,
              ), //final routes = <String?>['/dev/dashboard', _isUns ? _poolRoute : _groupsRoute];
            ],
          )
        : const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: "Item's Groups"),
              Breadcrumb(crumbs: crumbs, routes: routes),
            ],
          );

    final height = isLaptop ? 37.0 : 46.0;
    final labelStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 12 : 14,
      fontWeight: isLaptop ? FontWeight.w500 : FontWeight.w600,
      color: const Color(0xFF707070),
    );

    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SearchWidget(width: 340, controller: _search, onChanged: _onSearch),
        ClearFiltersButton(
          height: isLaptop ? 37 : 45,
          onPressed: _clearAllFilters,
        ),
        SizedBox(
          width: isLaptop ? 110 : 130,
          child: FilterDropdownWidget(
            label: _factory ?? 'Factory',
            options: [allFactories, ..._factories],
            onSelected: _setFactory,
            width: null,
            height: isLaptop ? 37 : 45,
            padding: isLaptop
                ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                : const EdgeInsets.symmetric(horizontal: 16, vertical: 13.5),
            trailingAsset: 'assets/icons/below_icon.png',
            trailingIconSize: 12,
            trailingIconColor: const Color(0xFF666666),
            labelStyle: labelStyle,
          ),
        ),
        PrimaryButton(
          label: 'Launch Bidding',
          icon: Icons.tune,
          iconLeading: true,
          height: height,
          borderRadius: isLaptop ? 4 : 6,
          padding: EdgeInsets.symmetric(horizontal: isLaptop ? 12 : 20),
          fontSize: isLaptop ? 12 : 16,
          fontWeight: FontWeight.w500,
          expandForText: true,
          onPressed: _launchBidding,
        ),
        NotificationIconButton(onTap: () {}),
        ChatIconButton(onTap: () {}),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        title,
        const SizedBox(width: 16),
        Expanded(child: actions),
      ],
    );
  }

  // ── Top table: lines waiting for a group ──────────────────────────────
  Widget _buildUngroupedTable() {
    final canManage = _can(PermissionCodes.srcManageGroup);

    UniversalListColumn<UnsLine> column(
      String label,
      int flex,
      String Function(UnsLine r) value, {
      String? key,
      bool isLink = false,
      Widget Function(BuildContext context, UnsLine r)? cell,
    }) => UniversalListColumn<UnsLine>(
      label: label,
      flex: flex,
      filterKey: key,
      headerStyle: _header,
      valueOf: value,
      cellBuilder:
          cell ?? (context, r) => Text(value(r), style: isLink ? _link : _cell),
    );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: UniversalTableWidget<UnsLine>(
        pageKey: _poolPageKey,
        rows: const [],
        server: _poolSource,
        serverSearch: _query,
        serverParams: {'removedFromGroup': 'true', ..._factoryParams},
        onClearAllFilters: _clearAllFilters,
        serverPageSize: _poolPageSize,
        serverReloadToken: _poolReload,
        exportName: 'USNs waiting for a group',
        rowHeight: 44,
        autoRowHeight: true,
        headerHeight: 44,
        columns: [
          column(
            'CS Number',
            8,
            (r) => r.csNumber,
            key: 'csNumber',
            isLink: true,
          ),
          column('Buyer', 9, (r) => r.buyer, key: 'buyer'),
          column('Category', 8, (r) => r.categoryLabel, key: 'category'),
          column(
            'USN',
            9,
            (r) => r.usn,
            key: 'usn',
            cell: (context, r) => InkWell(
              onTap: () => showUnsStatusPopup(context, api: _api, line: r),
              child: Text(r.usn, style: _link),
            ),
          ),
          column('Item Name', 12, (r) => r.itemName, key: 'itemName'),
          column(
            'Item Description',
            14,
            (r) => r.description,
            key: 'description',
          ),
          column('QTY', 8, (r) => r.qtyLabel, key: 'qty'),
          column('CS Price/pc', 7, (r) => money(r.price), key: 'price'),
          column(
            'Total CS Value',
            8,
            (r) => money(r.totalValue),
            key: 'totalValue',
          ),
          column(
            'Status',
            8,
            (r) => '${r.statusPercent}%',
            key: 'statusPercent',
            cell: (context, r) {
              final percentage = r.statusPercent;
              return InkWell(
                onTap: () => showUnsStatusPopup(context, api: _api, line: r),
                child: TnaProgressBar(
                  percentage: percentage,
                  progressColor: percentage >= 100
                      ? const Color(0xFF2E9E3E)
                      : const Color(0xFFE53935),
                ),
              );
            },
          ),
          column('Due Since', 6, (r) => r.dueSinceLabel, key: 'dueSince'),
          column(
            'Suggested Group',
            9,
            (r) => r.suggestedGroupLabel(none: r.groupable ? 'New group' : '-'),
          ),
          if (canManage)
            column(
              'Action',
              9,
              (r) => '',
              cell: (context, r) => !r.groupable
                  ? Text('-', style: _cell)
                  : _outlinedButton(
                      'Add to Group',
                      _busy
                          ? null
                          : () => r.suggestedGroup != null
                                ? _addPoolLine(r, r.suggestedGroup!)
                                : _addToNewGroup(r),
                    ),
            ),
        ],
      ),
    );
  }

  Widget _outlinedButton(String label, VoidCallback? onTap) {
    final color = onTap == null
        ? const Color(0xFF9CC7FF)
        : const Color(0xFF2084FF);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: color),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, size: 12, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The group's Source Type cell. Verification requests belong to the USN
  /// workflow and are intentionally not shown in the Item's Groups table.
  Widget _sourceTypeCell(ItemGroup group) {
    final nominated = _groupNominated(group);

    return Container(
      key: ValueKey('group-source-type-${group.id}'),
      decoration: const BoxDecoration(border: Border(right: _line)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            message: nominated && group.supplierName.isNotEmpty
                ? 'Nominated: ${group.supplierName}'
                : '',
            child: Text(
              _sourceTypeLabel(group),
              style: nominated
                  ? _link.copyWith(color: const Color(0xFF2D8CFF))
                  : _cell,
            ),
          ),
        ],
      ),
    );
  }

  // ── Bottom table: grouped lines ───────────────────────────────────────
  // Column proportions: SL, Group ID, Item Name, Source Type, then the
  // item rows.
  static const _lead = [4, 10, 11, 10];
  static const _leadLabels = ['SL', 'Group ID', 'Item Name', 'Source Type'];
  static const _sub = [9, 10, 10, 9, 10, 8, 9, 8, 6];
  static const _line = BorderSide(color: AppColors.border);

  /// A group's Source Type label, like the UNS Pool's: a verified group
  /// shows the buyer profile's (S)/(M), a non-verified one plain
  /// "Nominated".
  static String _sourceTypeLabel(ItemGroup g) {
    if (!_groupNominated(g)) return 'Non-nominated';
    if (g.kind == nominationKindNonVerified) return 'Nominated';
    final single =
        g.kind == nominationKindVerified &&
        g.items.isNotEmpty &&
        g.items.first.nominationType == nominationTypeSingle;
    return single ? 'Nominated (S)' : 'Nominated (M)';
  }

  /// Derive this from the group's actual lines, just as Launch Bidding does.
  /// Some item-group responses omit the aggregate `nominated` flag even
  /// though every line is nominated, which made the two tables disagree.
  static bool _groupNominated(ItemGroup g) =>
      g.items.isNotEmpty && g.items.every((item) => item.nominated);

  /// How far the group's lines are filled in: the lowest of its items'
  /// status, so the bar only reaches 100% once every line is complete.
  static int _groupPercent(ItemGroup g) => g.items.isEmpty
      ? 0
      : g.items.map((i) => i.statusPercent).reduce((a, b) => a < b ? a : b);

  /// "10030 Pcs | $20K": the group's quantity and gross value.
  static String _grossLabel(ItemGroup g) {
    final qty = g.items.fold<double>(0, (sum, i) => sum + i.qty);
    final unit = g.items.isEmpty || g.items.first.unit.isEmpty
        ? 'Pcs'
        : g.items.first.unit;
    final n = qty == qty.roundToDouble()
        ? qty.round().toString()
        : qty.toStringAsFixed(2);
    return '$n $unit | ${money(g.grossValue)}';
  }

  Widget _buildGroupsTable() {
    final groups = _groupServer.page!;
    final canManage = _can(PermissionCodes.srcManageGroup);
    // Add Supplier saves a draft bid and posts offers onto it, so it takes
    // src_manage_bid, not the src_view_bid that only opens Launch Bidding.
    final canBid = _can(PermissionCodes.srcManageBid);
    final labels = [
      'CS Number',
      'USN',
      'Item Name',
      'Buyer',
      'Required Qty',
      'CS Price/pc',
      'Total CS Value',
      'Due Days',
      'Action',
    ];
    final matchedGroups = groups.items;
    Widget headCell(int flex, String label, {String? key, bool last = false}) =>
        Expanded(
          flex: flex,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              border: Border(right: last ? BorderSide.none : _line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: _header,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (key != null)
                  ServerColumnFilterButton(
                    column: key,
                    filter: _groupServer.filters[key],
                    sorted: _groupServer.query.sort == key,
                    loadValues: (valueSearch) =>
                        _groupServer.fetchValues(key, valueSearch: valueSearch),
                    onSort: (ascending) =>
                        _groupServer.setSort(key, ascending: ascending),
                    onApply: (filter) => _groupServer.setFilter(key, filter),
                    onClear: () => _groupServer.clearColumn(key),
                  ),
              ],
            ),
          ),
        );

    final header = Container(
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: _line),
      ),
      child: Row(
        children: [
          headCell(_lead[0], _leadLabels[0]),
          headCell(_lead[1], _leadLabels[1], key: 'code'),
          headCell(_lead[2], _leadLabels[2], key: 'itemName'),
          headCell(_lead[3], _leadLabels[3], key: 'source'),
          for (var i = 0; i < labels.length; i++)
            headCell(
              _sub[i],
              labels[i],
              key: switch (i) {
                0 => 'csNumber',
                1 => 'usn',
                2 => 'lineItemName',
                3 => 'buyer',
                4 => 'qty',
                5 => 'price',
                6 => 'totalValue',
                7 => 'dueDays',
                _ => null,
              },
              last: i == labels.length - 1,
            ),
        ],
      ),
    );

    Widget subRow(ItemGroup group, UnsLine item, bool last) {
      Widget cell(int i, Widget child) => Expanded(
        flex: _sub[i],
        child: Container(
          // Minimum, not fixed: the lines share out whatever height the
          // group's lead cells need, so their dividers run the full block.
          constraints: const BoxConstraints(minHeight: 40),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            border: Border(
              right: i == _sub.length - 1 ? BorderSide.none : _line,
            ),
          ),
          child: child,
        ),
      );
      Widget text(String v) => Text(v, style: _cell);

      return DecoratedBox(
        decoration: BoxDecoration(
          // The divider on the left is the Source Type cell's right border,
          // so it runs the group's full height even when the lines are
          // shorter than the lead cells.
          border: Border(bottom: last ? BorderSide.none : _line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            cell(0, Text(item.csNumber, style: _link)),
            cell(
              1,
              InkWell(
                onTap: () => showUnsStatusPopup(context, api: _api, line: item),
                child: Text(item.usn, style: _link),
              ),
            ),
            cell(2, text(item.itemName)),
            cell(3, text(item.buyer)),
            cell(4, text(item.qtyLabel)),
            cell(5, text(money(item.price))),
            cell(6, text(money(item.totalValue))),
            cell(7, text(item.dueDays == null ? '-' : '${item.dueDays} Days')),
            cell(
              8,
              canManage
                  ? DeleteIconButton(
                      filled: true,
                      onTap: _busy ? null : () => _removeItem(group, item),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
    }

    Widget groupBlock(ItemGroup group, int serial) => Container(
      decoration: const BoxDecoration(border: Border(bottom: _line)),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // SL: the serial number, with the tick that picks the group up
            // for Launch Bidding.
            Expanded(
              flex: _lead[0],
              child: Container(
                decoration: const BoxDecoration(border: Border(right: _line)),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Checkbox(
                      activeColor: AppColors.primary,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      value: _checkedGroups.contains(group.id),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          // Launch Bidding supports one item group at a time.
                          // Picking another row replaces the previous pick.
                          _checkedGroups.clear();
                          _checkedGroups.add(group.id);
                        } else {
                          _checkedGroups.remove(group.id);
                        }
                      }),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      serial.toString().padLeft(2, '0'),
                      style: _cell.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
            // Group ID: the code and "Add Item" on top, the gross below.
            Expanded(
              flex: _lead[1],
              child: Container(
                decoration: const BoxDecoration(border: Border(right: _line)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 16,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // The code opens the group's Launch Bidding page,
                        // the same place "Launch Bidding" sends it.
                        InkWell(
                          onTap: () => _openBidding([group.id]),
                          child: Text(group.code, style: _link),
                        ),
                        const SizedBox(height: 6),
                        if (canManage)
                          _outlinedButton(
                            'Add Item',
                            _busy ? null : () => _openAddItem(group),
                          ),
                        if (canBid) ...[
                          const SizedBox(height: 6),
                          _outlinedButton(
                            'Add Supplier',
                            _busy ? null : () => _addSupplier(group),
                          ),
                        ],
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Gross:',
                          style: _cell.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w400,
                            color: const Color(0xFF707070),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _grossLabel(group),
                          style: _cell.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Item Name: completion status on top, then the group's item,
            // matching the Launch Bidding table.
            Expanded(
              flex: _lead[2],
              child: InkWell(
                key: ValueKey('group-item-name-${group.id}'),
                onTap: group.items.isEmpty
                    ? null
                    : () => showGroupItemsStatusPopup(
                        context,
                        api: _api,
                        group: group,
                      ),
                child: Container(
                  decoration: const BoxDecoration(border: Border(right: _line)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 16,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TnaProgressBar(
                        percentage: _groupPercent(group),
                        progressColor: _groupPercent(group) >= 100
                            ? const Color(0xFF2E9E3E)
                            : const Color(0xFFE53935),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            group.itemName,
                            style: _cell.copyWith(fontSize: 13),
                          ),
                          if (group.subtitle.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              group.subtitle,
                              style: _cell.copyWith(fontSize: 13),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Source Type: whether the group is nominated.
            Expanded(flex: _lead[3], child: _sourceTypeCell(group)),
            Expanded(
              flex: _sub.reduce((a, b) => a + b),
              child: Column(
                children: [
                  // Expanded: the lines split the block's height between
                  // them, so the last one reaches its bottom edge.
                  for (var i = 0; i < group.items.length; i++)
                    Expanded(
                      child: subRow(
                        group,
                        group.items[i],
                        i == group.items.length - 1,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          // Nothing to show: the header stays, with why.
          if (matchedGroups.isEmpty)
            _groupServer.isFiltered
                ? TableEmptyFilterMessage(onClearAll: _clearAllFilters)
                : Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        'No groups yet. Use "Add to Group" in the USN Pool to start one.',
                        style: _cell.copyWith(fontSize: 14),
                      ),
                    ),
                  ),
          for (var i = 0; i < matchedGroups.length; i++)
            groupBlock(matchedGroups[i], groups.serialStart + i + 1),
          // "Showing 1–4 of 9 (filtered from 30)", and the pages.
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    groups.showingLabel,
                    style: _cell.copyWith(color: AppColors.textSecondary),
                  ),
                ),
                if (groups.pageCount > 1)
                  PaginationWidget(
                    currentPage: groups.page,
                    totalPages: groups.pageCount,
                    onPageChanged: _groupServer.setPage,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
