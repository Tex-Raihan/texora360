import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../model/permission/permission_codes.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/fetchapi.dart';
import '../../../services/permission_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/permission_guard.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/server_table/server_list.dart';
import '../../../widgets/universal_table_widget.dart';
import '../items_groups/add_item_popups.dart';
import 'group_details_popup.dart';
import 'matching_groups_popup.dart';
import 'uns_status_popup.dart';
import '../../../widgets/live_refresh.dart';

/// Label of the Factory filter's "no filter" option.
const allFactories = 'All Factories';

/// The USN Pool: every line of a CEO-approved cost sheet that is not in an
/// item group yet (backend2 GET /uns-pool), with the group each one would
/// join. "Add to Group" puts the line in that group, creating it when there
/// is none, and the line leaves the pool.
class UnsListPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const UnsListPage({super.key, this.api});

  @override
  State<UnsListPage> createState() => _UnsListPageState();
}

class _UnsListPageState extends State<UnsListPage>
    with LiveRefresh<UnsListPage> {
  static const _pageSize = 20;
  static const _pageKey = 'uns_pool';

  late final FetchApi _api = widget.api ?? FetchApi();

  late String _query = ServerListStore.savedSearch(_pageKey);
  late final TextEditingController _searchController = TextEditingController(
    text: _query,
  );
  late final _source = ServerListSource<UnsLine>.fetchApi(
    _api,
    '/uns-pool/list',
    UnsLine.fromJson,
  );
  Timer? _searchDebounce;
  String? _factory;
  List<String> _factories = const [];
  int _reload = 0;

  /// The line being added, so its button can't be pressed twice.
  int? _adding;

  /// The line whose verification request is in flight, same reason.
  int? _verifying;

  /// True while the "added to group" message is showing; the page is dimmed
  /// and locked until it goes away.
  bool _notifying = false;

  @override
  void initState() {
    super.initState();
    _load();
    // Live (#1464): reload when these change on the server, or after a
    // reconnect.
    listenLive(
      resources: const {
        'uns_pool',
        'uns_verification',
        'item_group',
        'bidding_event',
      },
      onChange: _load,
    );
    _loadFactories();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  bool _can(String code) =>
      PermissionService.maybeOf(context, listen: false)?.can(code) ?? true;

  Map<String, String> get _factoryParams {
    final factory = _factory;
    return factory == null ? const {} : {'factory': factory};
  }

  Future<void> _load() async {
    if (mounted) setState(() => _reload++);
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
      // The filter just stays empty; the pool itself still loads.
    }
  }

  void _onSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() => _query = value);
    });
  }

  void _setFactory(String value) {
    setState(() {
      _factory = value == allFactories ? null : value;
    });
  }

  /// The "added to the group" message; the page stays dimmed and locked
  /// while it shows.
  void _notifyAdded(UnsLine item, GroupedUns result) {
    // setState(() => _notifying = true);
    showItemAddedNotification(
      //here-1
      context,
      itemName: item.itemName,
      csNumber: item.csNumber,
      groupId: result.group.code,
    );
    //.closed.then((_) {
    //   if (mounted) setState(() => _notifying = false);
    // });
  }

  Future<void> _addToGroup(UnsLine item) async {
    final group = item.suggestedGroup;
    final name = item.itemName.isEmpty ? 'this item' : item.itemName;
    final confirmed = await showConfirmationPopup(
      context,
      message: group == null
          ? 'Do you want to add $name to a new group?'
          : 'Do you want to add $name to ${group.code}?',
    );
    if (confirmed != true || !mounted) return;
    setState(() => _adding = item.itemId);
    try {
      final result = await _api.addUnsToGroup(item.itemId);
      if (!mounted) return;
      _notifyAdded(item, result);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text('Could not add to group: $e')));
      await _load();
    } finally {
      if (mounted) setState(() => _adding = null);
    }
  }

  /// "Next" on a nominated line: the Group Suggestion of a non-verified
  /// line (Individual Bid, its group or a new one), or a group of a single
  /// nominated line's item; then shows the "added" message and reloads the
  /// pool.
  Future<void> _goWithGroup(UnsLine item) async {
    final result = await showMatchingGroupsPopup(
      context,
      api: _api,
      line: item,
      onIndividualBid: () => _bidAlone(item),
    );
    if (result == null || !mounted) return;
    _notifyAdded(item, result);
    await _load();
  }

  /// Individual Bid: Launch Bidding with [item] alone.
  void _bidAlone(UnsLine item) {
    if (!mounted) return;
    context.go('/dev/launch-bidding?source=uns_pool&items=${item.itemId}');
  }

  /// The Suggested Group popup for [item]'s [group]; reloads the pool when
  /// a line was added to or taken out of the group there.
  Future<void> _openGroup(UnsLine item, ItemGroupRef group) async {
    final changed = await showGroupDetailsPopup(
      context,
      api: _api,
      groupId: group.id,
      line: item,
      canManage: _can(PermissionCodes.srcManageGroup),
      onAdded: (result) {
        if (mounted) _notifyAdded(item, result);
      },
    );
    if (changed && mounted) await _load();
  }

  /// The CS Number link: opens the line's cost sheet at this USN (#1452),
  /// as the Cost sheet list does.
  Future<void> _openCostSheet(UnsLine line) async {
    if (!await ensurePermission(context, PermissionCodes.csViewLess) ||
        !mounted) {
      return;
    }
    if (line.orderBookId == 0) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('This cost sheet is not linked to an order'),
        ),
      );
      return;
    }
    context.go(
      '/dev/cost-sheet/details?orderBookId=${line.orderBookId}'
      '&usn=${Uri.encodeQueryComponent(line.usn)}',
    );
  }

  // ── Styles ────────────────────────────────────────────────────────────
  TextStyle get _cell => AppTextStyles.tableData.copyWith(
    fontWeight: FontWeight.w500,
    fontSize: 12,
    height: 1.2,
    letterSpacing: 0,
    color: const Color(0xFF2F2F2F),
  );
  TextStyle get _header => _cell.copyWith(fontWeight: FontWeight.w400);
  TextStyle get _link => _cell.copyWith(
    color: AppColors.primary,
    decoration: TextDecoration.underline,
    decorationColor: AppColors.primary,
  );

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return PageLayout(
      content: Stack(
        children: [
          SafeArea(
            child: Padding(
              padding: isLaptop
                  ? Responsive.pagePadding(context)
                  : const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(isLaptop),
                  const SizedBox(height: 16),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.all(Radius.circular(8)),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x14000000),
                            offset: Offset(0, 1),
                            blurRadius: 20,
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Expanded(child: _buildBody())],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_notifying)
            const Positioned.fill(
              child: AbsorbPointer(child: ColoredBox(color: Color(0x1A000000))),
            ),
        ],
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────
  Widget _buildHeader(bool isLaptop) {
    const crumbs = ['Dashboard', 'USN Pool'];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'USN Pool',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              const Breadcrumb(crumbs: crumbs),
            ],
          )
        : const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'USN Pool'),
              Breadcrumb(crumbs: crumbs),
            ],
          );

    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SearchWidget(
          width: 340,
          controller: _searchController,
          onChanged: _onSearch,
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
            labelStyle: AppTextStyles.dropdownLabel.copyWith(
              fontSize: isLaptop ? 12 : 14,
              color: const Color(0xFF707070),
            ),
          ),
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

  // ── Table ─────────────────────────────────────────────────────────────
  /// A verified nominated line shows "Nominated (S)" or "(M)": the buyer
  /// profile nominates one supplier for the item, or several. A line
  /// nominated on the cost sheet only shows "Nominated".
  static String _sourceTypeLabel(UnsLine r) {
    if (!r.nominated) return 'Non-nominated';
    if (!r.isNominationVerified) return 'Nominated';
    return r.nominationType == nominationTypeMultiple
        ? 'Nominated (M)'
        : 'Nominated (S)';
  }

  /// How much of the line's sourcing spec is filled in, 0-100 (from the API).
  static int _statusPercent(UnsLine r) => r.statusPercent;

  /// Asks whether to send the merchant a verification request for [r]; on
  /// YES the request goes out and the line keeps its place in the pool.
  Future<void> _confirmVerifyRequest(UnsLine r) async {
    final send = await showConfirmationPopup(
      context,
      message:
          'Do you want to send a request to the merchant '
          'to verify this ${r.itemName.isEmpty ? 'item' : r.itemName}?',
    );
    if (send != true || !mounted) return;
    setState(() => _verifying = r.itemId);
    try {
      // The item's status becomes "verified" in the database: it is the
      // merchandiser's open task, and stays in the pool meanwhile.
      await _api.requestUnsVerify(r.itemId);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            'Verification request sent to the merchant for ${r.usn}. '
            'It stays in the pool, tagged Non-Verified, until they answer.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Could not send the verification request: $e')),
      );
    } finally {
      if (mounted) setState(() => _verifying = null);
    }
    if (mounted) await _load();
  }

  /// A nominated line's "Verify Request", shown until the request is
  /// sent. From then on the line shows its group instead, like the rest of
  /// the pool, while the merchandiser's answer is awaited.
  Widget _verifyRequestButton(UnsLine r) {
    // 120 x 24, radius 2, padding 5, gap 4.
    return Align(
      alignment: Alignment.centerLeft,
      child: Tooltip(
        message: 'Ask the merchant to verify this nominated USN.',
        child: InkWell(
          // Asks before sending.
          onTap: _verifying != null ? null : () => _confirmVerifyRequest(r),
          borderRadius: BorderRadius.circular(2),
          child: Container(
            width: 120,
            height: 24,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: const Color(0xFF2D8CFF),
              borderRadius: BorderRadius.circular(2),
            ),
            // Scales down only if the column is narrower than the button.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/icons/verify_request.png',
                    width: 14,
                    height: 14,
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'Verify Request',
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The `+` beside a line's suggested group: puts the line in that group,
  /// or in a new one when it has none.
  Widget _addToGroupButton(UnsLine item) {
    final busy = _adding != null;
    final color = busy ? const Color(0xFF9CC7FF) : AppColors.primary;
    return Tooltip(
      message: item.suggestedGroup == null
          ? 'Add to a new group'
          : 'Add to ${item.suggestedGroup!.code}',
      child: InkWell(
        key: ValueKey('add-to-group-${item.itemId}'),
        onTap: busy ? null : () => _addToGroup(item),
        borderRadius: BorderRadius.circular(3),
        child: Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: color),
          ),
          child: Icon(Icons.add, size: 16, color: color),
        ),
      ),
    );
  }

  /// The Suggested Group cell: the group's code, which opens its popup, or
  /// "New group" / the single nominated label; and the `+` for a line that
  /// can be grouped.
  Widget _suggestedGroupCell(UnsLine item, bool canManage) {
    final group = item.suggestedGroup;
    // A non-verified line (its Verify Request sent) goes through the Group
    // Suggestion, even when its group exists; a single nominated line may
    // go with a nominated group of its item and supplier.
    if (canManage &&
        (item.isNominationNonVerified ||
            (group == null && item.isSingleNominated))) {
      return NominationNextButton(
        line: item,
        onPressed: _adding != null || _notifying
            ? null
            : () => _goWithGroup(item),
      );
    }
    final label = group != null
        ? InkWell(
            onTap: () => _openGroup(item, group),
            child: Text(group.code, style: _link),
          )
        : Tooltip(
            // A single nominated line is the only one that never joins a
            // group: no other USN of this item is nominated to the same
            // supplier. The rest start a group with the `+`.
            message: item.isSingleNominated
                ? 'Single nominated: this USN is not grouped, as no other '
                      'USN of this item is nominated to the same supplier.'
                : 'No open group for this item yet; "+" starts one.',
            child: Text(
              item.suggestedGroupLabel(none: 'New group'),
              style: _cell,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          );
    return Row(
      children: [
        Expanded(
          child: Align(alignment: Alignment.centerLeft, child: label),
        ),
        if (canManage && item.groupable) ...[
          const SizedBox(width: 8),
          _addToGroupButton(item),
        ],
      ],
    );
  }

  Widget _buildBody() {
    final canManage = _can(PermissionCodes.srcManageGroup);

    UniversalListColumn<UnsLine> column(
      String label,
      int flex,
      String Function(UnsLine r) value, {
      String? key,
      bool link = false,
      VoidCallback? Function(UnsLine r)? onTap,
      TextAlign align = TextAlign.left,
    }) => UniversalListColumn<UnsLine>(
      label: label,
      flex: flex,
      textAlign: align,
      filterKey: key,
      headerStyle: _header,
      valueOf: value,
      cellBuilder: (context, r) {
        final text = Text(
          value(r),
          style: link ? _link : _cell,
          textAlign: align,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        );
        final tap = onTap?.call(r);
        return tap == null ? text : InkWell(onTap: tap, child: text);
      },
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<UnsLine>(
        pageKey: _pageKey,
        rows: const [],
        server: _source,
        serverSearch: _query,
        serverParams: _factoryParams,
        serverPageSize: _pageSize,
        serverReloadToken: _reload,
        exportName: 'USN Pool',
        // "Clear filters" clears everything: the search box and the
        // Factory pick too (the table clears its column filters).
        onClearAllFilters: () {
          _searchDebounce?.cancel();
          _searchController.clear();
          setState(() {
            _query = '';
            _factory = null;
          });
        },
        onRowTap: _openCostSheet,
        // No row click (#1452: bidding isn't launched from here); the links
        // and the group / status buttons inside a row keep their own.
        pinHeader: true,
        rowHeight: 52,
        headerHeight: 48,
        columns: [
          // The table numbers the rows: across pages, and from 01 for a
          // filtered result.
          UniversalListColumn<UnsLine>.serial(
            flex: 4,
            headerStyle: _header,
            cell: (context, text) => Text(
              text,
              style: _cell,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          column(
            'CS Number',
            8,
            (r) => r.csNumber,
            key: 'csNumber',
            link: true,
            onTap: (r) =>
                () => _openCostSheet(r),
          ),
          column('Buyer', 9, (r) => r.buyer, key: 'buyer'),
          column('Category', 8, (r) => r.categoryLabel, key: 'category'),
          column(
            'USN',
            10,
            (r) => r.usn,
            key: 'usn',
            link: true,
            // Same popup as the Status bar's.
            onTap: (r) =>
                () => showUnsStatusPopup(
                  context,
                  api: _api,
                  line: r,
                  allowQuery: true,
                ),
          ),
          column('Item Name', 12, (r) => r.itemName, key: 'itemName'),
          column(
            'Item Description',
            15,
            (r) => r.description,
            key: 'description',
          ),
          UniversalListColumn<UnsLine>(
            label: 'Source Type',
            flex: 11,
            filterKey: 'source',
            headerStyle: _header,
            valueOf: _sourceTypeLabel,
            cellBuilder: (context, r) {
              if (!r.nominated) return Text(_sourceTypeLabel(r), style: _cell);
              // The pill is as wide as the link above it.
              // Unconstrained vertically: link + gap + pill is a little taller
              // than the cell's padded height, but well inside the row.
              return OverflowBox(
                alignment: Alignment.centerLeft,
                minHeight: 0,
                maxHeight: double.infinity,
                child: IntrinsicWidth(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: () {}, // TODO: Source Type click
                        child: Text(
                          _sourceTypeLabel(r),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                          // Tight line height: the cell is 32px tall inside its
                          // padding, and link + gap + pill must fit in it.
                          style: _link.copyWith(
                            color: const Color(0xFF2D8CFF),
                            height: 1.1,
                          ),
                        ),
                      ),
                      // Verified when the buyer profile backs the
                      // nomination, else Non-Verified.
                      ...[
                        const SizedBox(height: 5),
                        Container(
                          key: ValueKey('nomination-tag-${r.itemId}'),
                          width: 91,
                          height: 16,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: r.isNominationVerified
                                ? const Color(0xFF16A34A)
                                : const Color(0xFFFF0000),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          // Shrinks to fit instead of cutting the text off.
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              r.isNominationVerified
                                  ? 'Verified'
                                  : 'Non -Verified',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w500,
                                height: 1.2,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
          column('QTY', 8, (r) => r.qtyLabel, key: 'qty'),
          column('CS Price/pc', 7, (r) => money(r.price), key: 'price'),
          UniversalListColumn<UnsLine>(
            label: 'Status',
            flex: 8,
            textAlign: TextAlign.center,
            filterKey: 'statusPercent',
            headerStyle: _header,
            valueOf: (r) => '${_statusPercent(r)}%',
            cellBuilder: (context, r) {
              final pct = _statusPercent(r);
              return InkWell(
                onTap: () => showUnsStatusPopup(
                  context,
                  api: _api,
                  line: r,
                  allowQuery: true,
                ),
                child: TnaProgressBar(
                  percentage: pct,
                  progressColor: pct >= 100
                      ? const Color(0xFF2E9E3E)
                      : const Color(0xFFE53935),
                ),
              );
            },
          ),
          // Days the USN has waited in sourcing: since its cost sheet was
          // approved, when it entered the pool (#1452).
          column(
            'Due Day',
            6,
            (r) => r.dueSinceLabel,
            key: 'dueSince',
            align: TextAlign.center,
          ),
          // Nominated lines show Verify Request / Next; the rest show their
          // group (which opens its popup) or "New group", and the `+`.
          UniversalListColumn<UnsLine>(
            label: 'Suggested Group',
            flex: 14,
            textAlign: TextAlign.center,
            headerStyle: _header,
            valueOf: (r) => r.suggestedGroupLabel(none: 'New group'),
            cellBuilder: (context, r) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              // A non-verified nominated line (the buyer profile doesn't
              // back it) offers "Verify Request" until it is sent; a
              // verified one never does.
              // After that the line works like the rest of the pool — its
              // group, or the `+` to start one — while it waits on the
              // merchandiser, Source Type carrying the "Non -Verified"
              // tag meanwhile. A single nominated line shows "Next": it may
              // go with a group in its category when other USNs exist there.
              child: r.isNominationNonVerified && !r.verifyRequested
                  ? _verifyRequestButton(r)
                  : _suggestedGroupCell(r, canManage),
            ),
          ),
        ],
      ),
    );
  }
}
