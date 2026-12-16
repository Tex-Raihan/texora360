import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../model/permission/permission_codes.dart';
import '../../../model/sap/sap_models.dart';
import '../../../model/sourcing/procurement_dashboard_models.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../models/active_bid_list_model.dart';
import '../../../services/fetchapi.dart';
import '../../../services/permission_service.dart';
import '../../../services/table_filter_store.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/clear_filters_button.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/excel_date_filter.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/filter_widget.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/pagination_widget.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../../../widgets/stat_card_widget.dart';
import '../../../widgets/universal_table_widget.dart';
import '../items_groups/add_item_popups.dart';
import '../uns_pool/group_details_popup.dart';
import '../uns_pool/matching_groups_popup.dart';
import '../uns_pool/uns_status_popup.dart';
import '../../../widgets/live_refresh.dart';

// ── Presentation constants ──────────────────────────────────────────────
// Nothing on this page is mock data any more. The stat cards, the
// Procurement Timeline, Upcoming Bidding Releases and Consolidation
// Opportunities are one read of GET /procurement/dashboard; the five tabs
// below them read their own lists.

/// What a timeline card shows besides its figures, by the backend's
/// category key (fabric / trim / packing / mis / other). The icon and the
/// bidding window are presentation only — the backend sends neither, and
/// an unknown key falls back to the "Others" look.
class _CategoryLook {
  final String icon;
  final String sub;

  const _CategoryLook(this.icon, this.sub);
}

const _otherLook = _CategoryLook(
  'assets/icons/others.png',
  'Bidding as per rule',
);

const _categoryLooks = {
  'fabric': _CategoryLook('assets/icons/fabrics.png', 'Bidding within 3 days'),
  'trim': _CategoryLook('assets/icons/stitching.png', 'Bidding within 7 days'),
  'packing': _CategoryLook(
    'assets/icons/packing.png',
    'Bidding within 15 days',
  ),
  'mis': _CategoryLook('assets/icons/access.png', 'Bidding within 7 days'),
  'other': _otherLook,
};

/// The five cards drawn, with dashes instead of figures, until GET
/// /procurement/dashboard answers — so the row keeps its height and the
/// page doesn't jump. The backend sends these same five, in this order.
const _timelineSkeleton = [
  ProcurementCategoryTimeline(
    category: 'fabric',
    label: 'Fabric',
    totalUsn: 0,
    due: 0,
    critical: 0,
  ),
  ProcurementCategoryTimeline(
    category: 'trim',
    label: 'Stitching Trims',
    totalUsn: 0,
    due: 0,
    critical: 0,
  ),
  ProcurementCategoryTimeline(
    category: 'packing',
    label: 'Packing Trims',
    totalUsn: 0,
    due: 0,
    critical: 0,
  ),
  ProcurementCategoryTimeline(
    category: 'mis',
    label: 'Accessories',
    totalUsn: 0,
    due: 0,
    critical: 0,
  ),
  ProcurementCategoryTimeline(
    category: 'other',
    label: 'Others',
    totalUsn: 0,
    due: 0,
    critical: 0,
  ),
];

// ── Rows built from the API ─────────────────────────────────────────────

/// The Source Type column: "Non-nomination" / "Nomination" /
/// "Nomination (M)" (mixed) for the "Non-Nominated" / "Nominated" /
/// "Mixed" the API sends, on a bid as on a quotation.
String _nominationLabel(String source) {
  final s = source.toLowerCase();
  if (s == 'mixed') return 'Nomination (M)';
  if (s.startsWith('non')) return 'Non-nomination';
  return s.isEmpty ? '-' : 'Nomination';
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _dateOf(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]}, ${d.year}';

String _timeOf(DateTime d) {
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// A closed bid waiting for its quotation to be approved: one row of
/// GET /bid-quotations/complete, which carries everything the columns
/// need.
class _PendingRow {
  final String bidId;
  final String type;
  final String sourceType;
  final String items;
  final String invited;
  final String responded;
  final String launchBy;
  final String endDate;
  final String endTime;
  final String dueSince;

  const _PendingRow({
    required this.bidId,
    required this.type,
    required this.sourceType,
    required this.items,
    required this.invited,
    required this.responded,
    required this.launchBy,
    required this.endDate,
    required this.endTime,
    required this.dueSince,
  });

  /// "1 Day" / "5 Days": how long the bid has waited since it closed.
  static String _dueSinceOf(DateTime d) {
    final days = DateTime.now().difference(d).inDays;
    final n = days < 0 ? 0 : days;
    return '$n ${n == 1 ? 'Day' : 'Days'}';
  }

  factory _PendingRow.of(BidQuotationRow row) {
    final done = row.bidCompleteDate?.toLocal();
    return _PendingRow(
      bidId: row.eventCode.isEmpty ? row.quotationNo : row.eventCode,
      type: row.groupLabel.isEmpty
          ? (row.lineCount == 1 ? '1 USN' : '${row.lineCount} USNs')
          : row.groupLabel,
      sourceType: _nominationLabel(row.source),
      items: row.item.isEmpty ? '${row.lineCount}' : row.item,
      invited: '${row.inviteCount}',
      responded: row.eventAttend.toString().padLeft(2, '0'),
      launchBy: row.launchedByName.isEmpty ? '-' : row.launchedByName,
      endDate: done == null ? '-' : _dateOf(done),
      endTime: done == null ? '' : _timeOf(done),
      dueSince: done == null ? '-' : _dueSinceOf(done),
    );
  }
}

/// An approved quotation: one row of GET /bid-quotations/approved, which
/// carries everything the column needs.
class _AwardedRow {
  final String bidId;
  final String type;
  final String sourceType;
  final String items;

  /// The approved supplier's name, or how many of them when the award was
  /// split.
  final String supplier;
  final double csValue;
  final double bidValue;
  final String approvedBy;

  const _AwardedRow({
    required this.bidId,
    required this.type,
    required this.sourceType,
    required this.items,
    required this.supplier,
    required this.csValue,
    required this.bidValue,
    required this.approvedBy,
  });

  double get saved => csValue - bidValue;

  factory _AwardedRow.of(BidQuotationRow row) => _AwardedRow(
    bidId: row.eventCode.isEmpty ? row.quotationNo : row.eventCode,
    type: row.groupLabel.isEmpty
        ? (row.lineCount == 1 ? '1 USN' : '${row.lineCount} USNs')
        : row.groupLabel,
    sourceType: _nominationLabel(row.source),
    items: row.item.isEmpty ? '${row.lineCount}' : row.item,
    supplier: switch (row.approvedSuppliers.length) {
      0 => '-',
      1 => row.approvedSuppliers.first,
      final n => '$n',
    },
    csValue: row.csValue,
    bidValue: row.approvedValue,
    approvedBy: row.approvedByName.isEmpty ? '-' : row.approvedByName,
  );
}

const _cardShadow = [
  BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
];

const _tabs = [
  'USN Pool',
  "Item's Groups",
  'Active Bids',
  'Pending Approvals',
  'Awarded',
];

/// Label of the header Factory filter's "no filter" option.
const _allFactories = 'All Factories';

class ProcurementDashboardPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const ProcurementDashboardPage({super.key, this.api});

  @override
  State<ProcurementDashboardPage> createState() =>
      _ProcurementDashboardPageState();
}

class _ProcurementDashboardPageState extends State<ProcurementDashboardPage>
    with LiveRefresh<ProcurementDashboardPage> {
  static const _pageSize = 10;

  /// A group block is tall (one row per line), so fewer per page.
  static const _groupsPerPage = 4;

  late final FetchApi _api = widget.api ?? FetchApi();

  int _tab = 0;
  int _page = 1;

  /// The topbar search: narrows the whole dashboard — the tabs, the
  /// upcoming releases and the consolidation opportunities.
  String _query = '';

  /// Row five's own search box: narrows only the tab table, on top of
  /// [_query] (backend2 `tabSearch`).
  String _tabQuery = '';
  Timer? _searchDebounce;
  Timer? _tabSearchDebounce;

  /// The header's Excel-style date filter (null: none). It narrows every
  /// part of the page, each by its own dates — see [_datesQuery].
  ExcelDateFilterValue? _dateFilter;
  String? _factory;
  final TextEditingController _headerSearch = TextEditingController();
  final TextEditingController _tableSearch = TextEditingController();

  // ── Data, one holder per tab ──────────────────────────────────────────
  SapPage<UnsLine>? _pool;
  List<UnsLine> _allPoolRows = const [];
  SapPage<ItemGroup>? _groups;
  SapPage<BiddingEvent>? _events;
  List<BiddingEvent> _allEvents = const [];
  BidQuotationList? _pendingList;
  List<_PendingRow> _pendingRows = const [];
  List<_PendingRow> _allPendingRows = const [];
  BidQuotationList? _awardedList;
  List<_AwardedRow> _awardedRows = const [];
  List<_AwardedRow> _allAwardedRows = const [];

  /// The header's Factory dropdown.
  List<String> _factories = const [];

  /// The stat cards and the Procurement Timeline, counted by the backend
  /// in one read; null until they arrive.
  ProcurementDashboard? _dashboard;

  /// Why the cards and the timeline are still empty, if the call failed.
  /// Shown above them with a Retry, so a dead endpoint doesn't just look
  /// like six zeros.
  String? _statsError;

  bool _loading = false;
  String? _error;

  /// True while a write (add to group, remove, cancel) is in flight.
  bool _busy = false;

  /// The pool line being added, so its button can't be pressed twice.
  int? _adding;

  /// The line whose verification request is in flight, same reason.
  int? _verifying;

  /// Bumped on every load, so an answer to an older request is ignored.
  int _request = 0;

  /// The same for [_loadStats], and the `dates` it sent last.
  int _statsRequest = 0;
  String? _statsDates;

  /// The days the date filter offers, as the dashboard read sends them.
  ProcurementDateOptions get _dateOptions =>
      _dashboard?.dateOptions ?? ProcurementDateOptions.empty;

  /// The date filter as the `dates` query parameter every read sends;
  /// null when no date filter is set.
  String? get _datesQuery => _dateFilter?.toQuery(
    _dateOptions.dates,
    hasBlanks: _dateOptions.hasBlanks,
  );

  @override
  void initState() {
    super.initState();
    _load();
    _loadStats();
    // Live (#1464): the tabs and the stat cards follow the pool, the groups,
    // the bids and the quotations, and refresh after a reconnect.
    listenLive(
      resources: const {
        'uns_pool',
        'item_group',
        'bidding_event',
        'bid_quotation',
      },
      onChange: () => Future.wait([_load(), _loadStats()]),
    );
    _loadFactories();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _tabSearchDebounce?.cancel();
    _headerSearch.dispose();
    _tableSearch.dispose();
    super.dispose();
  }

  bool _can(String code) =>
      PermissionService.maybeOf(context, listen: false)?.can(code) ?? true;

  // ── Loading ───────────────────────────────────────────────────────────
  Future<void> _load() async {
    final request = ++_request;
    final dates = _datesQuery;
    // A live refresh (#1464) happens behind the board: no progress bar, and
    // a failure keeps the rows (the next change retries).
    final quiet = liveRefreshing && _error == null;
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      switch (_tab) {
        case 0:
          final page = await _api.fetchUnsPool(
            page: _page,
            pageSize: _pageSize,
            search: _query,
            tabSearch: _tabQuery,
            factory: _factory,
            dates: dates,
          );
          if (!mounted || request != _request) return;
          final allRows = await _fetchAllPoolRows(dates);
          if (!mounted || request != _request) return;
          setState(() {
            _pool = page;
            _allPoolRows = allRows;
          });
          // Adding the last row of the last page to a group empties it.
          if (page.items.isEmpty && _page > 1) {
            _page = page.pageCount;
            await _load();
          }
        case 1:
          final page = await _api.fetchItemGroups(
            page: _page,
            pageSize: _groupsPerPage,
            search: _query,
            tabSearch: _tabQuery,
            factory: _factory,
            dates: dates,
          );
          if (!mounted || request != _request) return;
          setState(() => _groups = page);
          if (page.items.isEmpty && _page > 1) {
            _page = page.pageCount;
            await _load();
          }
        case 2:
          final page = await _api.fetchBiddingEvents(
            statuses: const [biddingStatusLive],
            page: _page,
            pageSize: _pageSize,
            search: _query,
            tabSearch: _tabQuery,
            factory: _factory,
            dates: dates,
          );
          if (!mounted || request != _request) return;
          final allRows = await _fetchAllEvents(dates);
          if (!mounted || request != _request) return;
          setState(() {
            _events = page;
            _allEvents = allRows;
          });
          if (page.items.isEmpty && _page > 1) {
            _page = page.pageCount;
            await _load();
          }
        case 3:
          await _loadQuotations(request, dates, pending: true);
        default:
          await _loadQuotations(request, dates, pending: false);
      }
    } catch (e) {
      if (mounted && request == _request && !quiet) {
        setState(() => _error = '$e');
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<List<UnsLine>> _fetchAllPoolRows(String? dates) async {
    const size = 100;
    Future<SapPage<UnsLine>> fetch(int page) => _api.fetchUnsPool(
      page: page,
      pageSize: size,
      search: _query,
      tabSearch: _tabQuery,
      factory: _factory,
      dates: dates,
    );
    final first = await fetch(1);
    final rows = <UnsLine>[...first.items];
    for (var page = 2; page <= first.pageCount; page++) {
      rows.addAll((await fetch(page)).items);
    }
    return rows;
  }

  Future<List<BiddingEvent>> _fetchAllEvents(String? dates) async {
    const size = 100;
    Future<SapPage<BiddingEvent>> fetch(int page) => _api.fetchBiddingEvents(
      statuses: const [biddingStatusLive],
      page: page,
      pageSize: size,
      search: _query,
      tabSearch: _tabQuery,
      factory: _factory,
      dates: dates,
    );
    final first = await fetch(1);
    final rows = <BiddingEvent>[...first.items];
    for (var page = 2; page <= first.pageCount; page++) {
      rows.addAll((await fetch(page)).items);
    }
    return rows;
  }

  /// Pending Approvals and Awarded are both a page of the quotation list.
  /// It carries what the bidding event knows too — the launcher, the
  /// invited count, the group / USN and the CS value — so neither tab
  /// reads an event per row.
  Future<void> _loadQuotations(
    int request,
    String? dates, {
    required bool pending,
  }) async {
    final list = pending
        ? await _api.fetchCompleteBids(
            search: _query,
            tabSearch: _tabQuery,
            factory: _factory,
            dates: dates,
            page: _page,
            pageSize: _pageSize,
          )
        : await _api.fetchApprovedQuotations(
            search: _query,
            tabSearch: _tabQuery,
            factory: _factory,
            dates: dates,
            page: _page,
            pageSize: _pageSize,
          );
    if (!mounted || request != _request) return;
    final allRows = await _fetchAllQuotationRows(dates, pending: pending);
    if (!mounted || request != _request) return;
    setState(() {
      if (pending) {
        _pendingList = list;
        _pendingRows = [for (final r in list.items) _PendingRow.of(r)];
        _allPendingRows = [for (final r in allRows) _PendingRow.of(r)];
      } else {
        _awardedList = list;
        _awardedRows = [for (final r in list.items) _AwardedRow.of(r)];
        _allAwardedRows = [for (final r in allRows) _AwardedRow.of(r)];
      }
    });
  }

  Future<List<BidQuotationRow>> _fetchAllQuotationRows(
    String? dates, {
    required bool pending,
  }) async {
    const size = 100;
    Future<BidQuotationList> fetch(int page) => pending
        ? _api.fetchCompleteBids(
            search: _query,
            tabSearch: _tabQuery,
            factory: _factory,
            dates: dates,
            page: page,
            pageSize: size,
          )
        : _api.fetchApprovedQuotations(
            search: _query,
            tabSearch: _tabQuery,
            factory: _factory,
            dates: dates,
            page: page,
            pageSize: size,
          );
    final first = await fetch(1);
    final rows = <BidQuotationRow>[...first.items];
    for (var page = 2; page <= first.pageCount; page++) {
      rows.addAll((await fetch(page)).items);
    }
    return rows;
  }

  /// The cards, the timeline, the upcoming releases, the consolidation
  /// opportunities and the date filter's days, in one read narrowed by the
  /// header's factory, date and search (search narrows the two tables
  /// only). Read again whenever a header filter changes, and after a write
  /// that changes the counts (adding to a group, cancelling a bid, see
  /// [_write]).
  ///
  /// The date filter is sent as the days it keeps among the days the last
  /// read offered. If this read offers other days (the factory changed),
  /// and so the filter now keeps other days, the page is read again with
  /// them; the days offered don't depend on the date filter, so that
  /// settles at once.
  Future<void> _loadStats() async {
    final request = ++_statsRequest;
    final dates = _datesQuery;
    // A live refresh (#1464) that fails keeps the cards as they are.
    final quiet = liveRefreshing && _dashboard != null;
    try {
      final dashboard = await _api.fetchProcurementDashboard(
        factory: _factory,
        dates: dates,
        search: _query,
      );
      if (!mounted || request != _statsRequest) return;
      setState(() {
        _dashboard = dashboard;
        _statsDates = dates;
        _statsError = null;
      });
      if (_dateFilter != null && _datesQuery != _statsDates) {
        _load();
        _loadStats();
      }
    } catch (e) {
      // The tables still load; only the cards say what went wrong.
      if (mounted && request == _statsRequest && !quiet) {
        setState(() => _statsError = '$e');
      }
    }
  }

  /// Every read of the page, after a header filter changed.
  void _reloadAll() {
    _page = 1;
    _load();
    _loadStats();
  }

  Future<void> _loadFactories() async {
    try {
      final factories = await _api.fetchFactories();
      if (!mounted) return;
      setState(
        () => _factories = [
          for (final f in factories)
            if ((f.shortName.isEmpty ? f.fullName : f.shortName).isNotEmpty)
              f.shortName.isEmpty ? f.fullName : f.shortName,
        ],
      );
    } catch (_) {
      // The dropdowns just stay empty; the tables themselves still load.
    }
  }

  void _snack(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  /// Runs [action] with the tab locked, then reloads it.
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
        await _loadStats();
      }
    }
  }

  /// The topbar search: narrows the whole dashboard — the tabs, the
  /// upcoming releases and the consolidation opportunities.
  void _onHeaderSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      _query = value.trim();
      _reloadAll();
    });
  }

  /// Row five's search box: narrows only the tab table (on top of the
  /// topbar search); the cards, timeline, releases and consolidation keep
  /// their figures, so the dashboard read is not repeated.
  void _onTabSearch(String value) {
    _tabSearchDebounce?.cancel();
    _tabSearchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() {
        _tabQuery = value.trim();
        _page = 1;
      });
      _load();
    });
  }

  void _setDateFilter(ExcelDateFilterValue? value) {
    if (value == _dateFilter) return;
    setState(() => _dateFilter = value);
    _reloadAll();
  }

  void _setTab(int tab) {
    setState(() {
      _tab = tab;
      _page = 1;
    });
    _load();
  }

  void _setPage(int page) {
    setState(() => _page = page);
    _load();
  }

  /// The page keys of this page's tables, whose column filters and sort
  /// "Clear filters" resets too.
  static const _tableKeys = [
    'procurement_releases',
    'procurement_opportunities',
    'procurement_uns_pool',
    'procurement_active',
    'procurement_pending',
    'procurement_awarded',
  ];

  /// "Clear filters": every table's column filters and sort, the header's
  /// Factory and date, and both search boxes (their text too, not just the
  /// value behind them).
  void _clearAllFilters() {
    for (final key in _tableKeys) {
      TableFilterStore.clearTable(key);
    }
    _searchDebounce?.cancel();
    _tabSearchDebounce?.cancel();
    _headerSearch.clear();
    _tableSearch.clear();
    setState(() {
      _factory = null;
      _dateFilter = null;
      _query = '';
      _tabQuery = '';
    });
    _reloadAll();
  }

  /// A text that can be selected and copied, on its own — one group per
  /// text, so a drag never reaches into the neighbouring cell or card.
  Widget _t(
    String text, {
    TextStyle? style,
    TextAlign? textAlign,
    int? maxLines,
    TextOverflow? overflow,
    // False for links / pills: they keep their own cursor.
    bool textCursor = true,
  }) {
    Widget content = Text(
      text,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
    if (textCursor) {
      // The Text draws its own cursor over the letters (the selection
      // style's), so set it there too, besides the region around it.
      content = MouseRegion(
        cursor: SystemMouseCursors.text,
        child: DefaultSelectionStyle.merge(
          mouseCursor: SystemMouseCursors.text,
          child: content,
        ),
      );
    }
    return _LazySelectable(child: content);
  }

  // ── Styles ────────────────────────────────────────────────────────────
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
    color: AppColors.primary,
    decoration: TextDecoration.underline,
    decorationColor: AppColors.primary,
  );
  TextStyle get _title => AppTextStyles.pageTitle.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w500,
  );

  String _two(int v) => v.toString().padLeft(2, '0');

  // ── Page ──────────────────────────────────────────────────────────────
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
                _buildStatCards(isLaptop),
                const SizedBox(height: 16),
                _buildTimeline(),
                const SizedBox(height: 16),
                _buildReleasesAndOpportunities(),
                const SizedBox(height: 16),
                _buildTabsCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card({
    required Widget child,
    EdgeInsets? padding,
    bool clip = false,
  }) => Container(
    width: double.infinity,
    padding: padding ?? const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      boxShadow: _cardShadow,
    ),
    clipBehavior: clip ? Clip.antiAlias : Clip.none,
    child: child,
  );

  // ── Header ────────────────────────────────────────────────────────────
  Widget _buildHeader(bool isLaptop) {
    final height = isLaptop ? 37.0 : 46.0;
    final radius = isLaptop ? 4.0 : 6.0;
    final fontSize = isLaptop ? 12.0 : 16.0;
    final padding = EdgeInsets.symmetric(horizontal: isLaptop ? 12 : 20);

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Procurement Dashboard',
          style: AppTextStyles.pageTitle.copyWith(
            fontSize: isLaptop ? 16 : 24,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Welcome back, Joybordhan Sarkar!',
          style: _cell.copyWith(
            fontSize: isLaptop ? 11 : 13,
            fontWeight: FontWeight.w400,
            color: const Color(0xFF505050),
          ),
        ),
      ],
    );

    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SearchWidget(
          width: 320,
          controller: _headerSearch,
          onChanged: _onHeaderSearch,
        ),
        SizedBox(
          width: isLaptop ? 110 : 130,
          child: FilterDropdownWidget(
            label: _factory ?? 'Factory',
            options: [_allFactories, ..._factories],
            onSelected: (v) {
              final factory = v == _allFactories ? null : v;
              if (factory == _factory) return;
              setState(() => _factory = factory);
              _reloadAll();
            },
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
        // Excel's date AutoFilter over every date the dashboard holds.
        ExcelDateFilterButton(
          available: _dateOptions.dates,
          hasBlanks: _dateOptions.hasBlanks,
          value: _dateFilter,
          onChanged: _setDateFilter,
          builder: (context, label, active, onPressed) => SecondaryButton(
            label: label,
            icon: Icons.calendar_today_outlined,
            iconLeading: true,
            iconSize: 16,
            backgroundColor: active
                ? AppColors.primary.withValues(alpha: 0.08)
                : const Color(0x1A000000),
            borderColor: active ? AppColors.primary : const Color(0x1A191919),
            textColor: active ? AppColors.primary : null,
            height: height,
            borderRadius: radius,
            padding: padding,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
            expandForText: true,
            onPressed: onPressed,
          ),
        ),
        ClearFiltersButton(onPressed: _clearAllFilters, height: height),
        PrimaryButton(
          label: 'Create Manual Bid',
          icon: Icons.add,
          iconLeading: true,
          height: height,
          borderRadius: radius,
          padding: padding,
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          expandForText: true,
          onPressed: () => context.go('/dev/price-quotation-maker'),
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

  // ── Stat cards ────────────────────────────────────────────────────────
  Widget _buildStatCards(bool isLaptop) {
    const color = Color(0xFF2F2F2F);
    // Each card is its own selectable group (label + value copy together),
    // so a drag never reaches into the neighbouring card. The shared
    // StatCardWidget itself is untouched.
    Widget card(String label, String value) => _LazySelectable(
      child: StatCardWidget(
        label: label,
        value: value,
        labelColor: color,
        valueColor: color,
        boxShadow: _cardShadow,
      ),
    );
    final stats = _dashboard?.stats;
    // A dash until GET /procurement/dashboard answers, so a card never
    // shows a figure that isn't the backend's.
    String value(int Function(ProcurementDashboardStats s) of) =>
        stats == null ? '—' : '${of(stats)}';
    final cards = [
      card('Total Open USN', value((s) => s.totalOpenUsn)),
      card('Due for Bidding', value((s) => s.dueForBidding)),
      card('Accumulating', value((s) => s.accumulating)),
      card('Active Bids', value((s) => s.activeBids)),
      card('Bidding Due Soon', value((s) => s.biddingDueSoon)),
      card('Quotes Received', value((s) => s.quotesReceived)),
    ];
    final spacing = isLaptop ? 8.0 : 16.0;
    final columns = switch (Responsive.getDeviceType(context)) {
      DeviceType.mobile => 2,
      DeviceType.tablet => 3,
      _ => cards.length,
    };

    final grid = LayoutBuilder(
      builder: (context, constraints) {
        final w = (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final c in cards) SizedBox(width: w, child: c)],
        );
      },
    );
    final error = _statsError;
    if (error == null) return grid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Could not load the dashboard figures: $error',
                  style: _cell.copyWith(color: const Color(0xFFD32F2F)),
                ),
              ),
              const SizedBox(width: 12),
              SecondaryButton(
                label: 'Retry',
                height: 28,
                borderRadius: 4,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                fontSize: 12,
                expandForText: true,
                onPressed: _loadStats,
              ),
            ],
          ),
        ),
        grid,
      ],
    );
  }

  // ── Procurement timeline (GET /procurement/dashboard) ─────────────────
  Widget _buildTimeline() {
    final timeline = _dashboard?.timeline;
    // Until the read answers (or when it failed) the same five cards are
    // drawn with dashes; _buildStatCards carries the error and the Retry.
    final loaded = timeline != null && timeline.isNotEmpty;
    final entries = loaded ? timeline : _timelineSkeleton;

    // Due: green when 0-1, orange for 2-9, red from 10. Critical is always red.
    Color dueColor(int v) => v >= 10
        ? const Color(0xFFFF0000)
        : (v >= 2 ? const Color(0xFFF59E0B) : const Color(0xFF22BB33));
    const criticalColor = Color(0xFFFF0000);

    Widget stat(
      String label,
      String value,
      Color color, {
      bool divider = true,
    }) => Expanded(
      child: Container(
        decoration: BoxDecoration(
          border: divider
              ? const Border(right: BorderSide(color: AppColors.border))
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _t(
              value,
              style: _cell.copyWith(
                fontSize: 14,
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            _t(
              label,
              style: _cell.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: const Color(0xFF505050),
              ),
            ),
          ],
        ),
      ),
    );

    // Blue = ungrouped USN on track, orange = grouped (due) USN on track,
    // red = critical (either); the grey tail is a fixed ~10% track so the
    // bar never looks full. Total USN and Due are separate USNs, so each
    // USN is one slice.
    Widget bar(ProcurementCategoryTimeline c) {
      // Not loaded yet, or a category with no open USN: the grey track
      // alone, so an empty bar never reads as "all on track".
      final criticalPool = (c.critical - c.criticalDue).clamp(0, c.critical);
      final segments = [
        loaded ? (c.totalUsn - criticalPool).clamp(0, c.totalUsn) : 0,
        loaded ? (c.due - c.criticalDue).clamp(0, c.due) : 0,
        loaded ? c.critical : 0,
        ((c.totalUsn + c.due) / 9).round().clamp(1, 1 << 30),
      ];
      const colors = [
        Color(0xFF2084FF),
        Color(0xFFF59E0B),
        Color(0xFFFF0000),
        Color(0x1A2F2F2F),
      ];
      return ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: SizedBox(
          height: 20,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < segments.length; i++)
                if (segments[i] > 0)
                  Expanded(
                    flex: segments[i],
                    child: ColoredBox(color: colors[i]),
                  ),
            ],
          ),
        ),
      );
    }

    Widget item(ProcurementCategoryTimeline c) {
      final look = _categoryLooks[c.category.toLowerCase()] ?? _otherLook;
      String figure(int v) => loaded ? '$v' : '—';

      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE5E5E5),
                    shape: BoxShape.circle,
                  ),
                  child: Image.asset(look.icon, width: 20, height: 20),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _t(
                        c.label,
                        style: _cell.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      _t(
                        look.sub,
                        style: _cell.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: const Color(0xFF505050),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                stat('Total USN', figure(c.totalUsn), AppColors.textPrimary),
                stat('Due', figure(c.due), dueColor(loaded ? c.due : 0)),
                stat(
                  'Critical',
                  figure(c.critical),
                  criticalColor,
                  divider: false,
                ),
              ],
            ),
            const SizedBox(height: 14),
            bar(c),
          ],
        ),
      );
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _t('Procurement Timeline by Material Category', style: _title),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth < 700
                  ? 1
                  : (constraints.maxWidth < 1100 ? 3 : entries.length);
              const gap = 12.0;
              final w = (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final c in entries) SizedBox(width: w, child: item(c)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ── Releases + consolidation ──────────────────────────────────────────
  Widget _smallButton(String label, VoidCallback? onTap) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(3),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: onTap == null ? const Color(0xFF9CC7FF) : AppColors.primary,
        ),
      ),
      // Always one line ("View Group" wrapped and was cut off in a narrow
      // cell); it only shrinks when the cell is narrower than the button.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: onTap == null ? const Color(0xFF9CC7FF) : AppColors.primary,
          ),
        ),
      ),
    ),
  );

  Widget _pill(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(999),
    ),
    child: _t(
      label,
      textCursor: false,
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: 10,
        fontWeight: FontWeight.w500,
        color: color,
      ),
    ),
  );

  Color _statusColor(String status) => switch (status) {
    'Ready to Review' => const Color(0xFF22BB33),
    'Critical' => const Color(0xFFFF0000),
    _ => AppColors.primary,
  };

  UniversalListColumn<T> _col<T>(
    String label,
    int flex,
    String Function(T r) value, {
    bool filter = false,
    bool link = false,
    TextAlign align = TextAlign.center,
    Widget Function(BuildContext context, T r)? cell,
  }) => UniversalListColumn<T>(
    label: label,
    flex: flex,
    textAlign: align,
    hasFilter: filter,
    headerStyle: _header,
    textCursor: cell == null && !link,
    valueOf: value,
    cellBuilder:
        cell ??
        (context, r) => SizedBox(
          width: double.infinity,
          child: _t(
            value(r),
            style: link ? _link : _cell,
            textCursor: !link,
            textAlign: align,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
  );

  /// "12,000 Pcs" — a quantity with its unit, the unit defaulting to Pcs
  /// the way the group blocks do, and no decimals on a whole number.
  String _qtyLabel(double qty, String unit) {
    final whole = qty == qty.roundToDouble();
    final n = (whole ? qty.round().toString() : qty.toStringAsFixed(2))
        .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return '$n ${unit.isEmpty ? 'Pcs' : unit}';
  }

  /// A card of the third row, with its own header and a message in place
  /// of the table while the read is in flight or when it found nothing.
  Widget _tableCard({
    required String title,
    required Widget action,
    required Widget? table,
    required String empty,
  }) => _card(
    clip: true,
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(child: _t(title, style: _title)),
              action,
            ],
          ),
        ),
        table ?? _emptyBox(empty),
      ],
    ),
  );

  /// A Consolidation Opportunities row's View: the open group its USNs
  /// would join, opened as a group code opens elsewhere (Launch Bidding for
  /// that group); with no group yet, the Item's Groups page searched for
  /// the item.
  void _openOpportunity(ProcurementConsolidationOpportunity r) {
    final group = r.groupId;
    context.go(
      group != null
          ? '/dev/launch-bidding?source=item_groups&groups=$group'
          : '/dev/items-groups?search=${Uri.encodeQueryComponent(r.itemName)}',
    );
  }

  Widget _buildReleasesAndOpportunities() {
    final dashboard = _dashboard;
    final releaseRows = dashboard?.upcomingReleases ?? const [];
    final opportunityRows = dashboard?.consolidationOpportunities ?? const [];

    final releases = _tableCard(
      title: 'Upcoming Bidding Releases',
      empty: dashboard == null
          ? 'Loading scheduled releases…'
          : _filtered
          ? 'No scheduled releases match the filters'
          : 'No bidding events are scheduled yet',
      // Every scheduled bid: the Schedule Bid List.
      action: SecondaryButton(
        key: const ValueKey('releases-view-all'),
        label: 'View All',
        height: 32,
        borderRadius: 4,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        fontSize: 12,
        fontWeight: FontWeight.w500,
        expandForText: true,
        onPressed: () => context.go('/dev/schedule-bid-list'),
      ),
      table: releaseRows.isEmpty
          ? null
          : UniversalTableWidget<ProcurementUpcomingRelease>(
              pageKey: 'procurement_releases',
              rows: releaseRows,
              rowHeight: 42,
              headerHeight: 44,
              columns: [
                _col<ProcurementUpcomingRelease>(
                  'Release Date',
                  12,
                  (r) => r.releaseAt == null
                      ? '-'
                      : _dateOf(r.releaseAt!.toLocal()),
                ),
                _col<ProcurementUpcomingRelease>(
                  'Category',
                  12,
                  (r) => r.category,
                ),
                _col<ProcurementUpcomingRelease>(
                  'Suggested\nGroups',
                  10,
                  (r) => '${r.groupCount}',
                ),
                _col<ProcurementUpcomingRelease>(
                  'USN',
                  7,
                  (r) => '${r.usnCount}',
                ),
                // The header says USD; a bid in another currency says so
                // in the cell rather than being passed off as dollars.
                _col<ProcurementUpcomingRelease>(
                  'Value (USD)',
                  11,
                  (r) => r.currency.isEmpty || r.currency.toUpperCase() == 'USD'
                      ? money(r.totalValue)
                      : '${r.currency} ${money(r.totalValue).substring(1)}',
                ),
                _col<ProcurementUpcomingRelease>(
                  'Status',
                  13,
                  (r) => r.status,
                  cell: (context, r) => _pill(r.status, _statusColor(r.status)),
                ),
                _col<ProcurementUpcomingRelease>(
                  'Action',
                  9,
                  (r) => '',
                  // The scheduled bid's details: its price quotation
                  // sheet, as the Schedule Bid List opens it.
                  cell: (context, r) => _smallButton(
                    'Review',
                    r.eventId == 0
                        ? null
                        : () => context.go(
                            '/dev/schedule-bid-list/details?event=${r.eventId}',
                          ),
                  ),
                ),
              ],
            ),
    );

    final opportunities = _tableCard(
      title: 'Consolidation Opportunities',
      empty: dashboard == null
          ? 'Loading consolidation opportunities…'
          : _filtered
          ? 'No consolidation opportunities match the filters'
          : 'No USNs in the pool match closely enough to consolidate',
      // Every group: the Item's Groups page.
      action: SecondaryButton(
        key: const ValueKey('opportunities-view-all'),
        label: 'View All',
        height: 32,
        borderRadius: 4,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        fontSize: 12,
        fontWeight: FontWeight.w500,
        expandForText: true,
        onPressed: () => context.go('/dev/items-groups'),
      ),
      table: opportunityRows.isEmpty
          ? null
          : UniversalTableWidget<ProcurementConsolidationOpportunity>(
              pageKey: 'procurement_opportunities',
              rows: opportunityRows,
              rowHeight: 42,
              headerHeight: 44,
              columns: [
                _col<ProcurementConsolidationOpportunity>(
                  'Item Description',
                  18,
                  (r) => r.description,
                  align: TextAlign.left,
                ),
                _col<ProcurementConsolidationOpportunity>(
                  'Category',
                  12,
                  (r) => r.category,
                ),
                // Group Item Summary: the item's USNs in the pool and in
                // its open group, and their quantity.
                _col<ProcurementConsolidationOpportunity>(
                  'USN',
                  6,
                  (r) => '${r.usnCount}',
                ),
                _col<ProcurementConsolidationOpportunity>(
                  'Total QTY',
                  10,
                  (r) => _qtyLabel(r.totalQty, r.unit),
                ),
                _col<ProcurementConsolidationOpportunity>(
                  'Match %',
                  8,
                  (r) => '${r.matchPercent}%',
                  cell: (context, r) => _t(
                    '${r.matchPercent}%',
                    style: _cell.copyWith(color: const Color(0xFF22BB33)),
                  ),
                ),
                _col<ProcurementConsolidationOpportunity>(
                  'Action',
                  10,
                  (r) => '',
                  cell: (context, r) => _smallButton(
                    r.groupId != null ? 'View Group' : 'View',
                    () => _openOpportunity(r),
                  ),
                ),
              ],
            ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 1000) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [releases, const SizedBox(height: 16), opportunities],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: releases),
            const SizedBox(width: 16),
            Expanded(child: opportunities),
          ],
        );
      },
    );
  }

  // ── Tabs card ─────────────────────────────────────────────────────────
  /// Every tab with a button opens its own full list page, where the rows
  /// can be picked and sent out to bid. The UNS Pool tab has no button:
  /// its rows open Launch Bidding one USN at a time, and a group's code
  /// does the same for that one group.
  void _tabAction() {
    switch (_tab) {
      case 0:
        context.go('/dev/uns-pool');
      case 1:
        context.go('/dev/items-groups');
      case 2:
        context.go('/dev/active-bids-list');
      case 3:
        context.go('/dev/pending-approvals');
      default:
        context.go('/dev/approved-quotation-list');
    }
  }

  Widget _buildTabsCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (var i = 0; i < _tabs.length; i++)
                      InkWell(
                        onTap: () => _setTab(i),
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: _tab == i
                                ? AppColors.primary
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: _tab == i
                                  ? AppColors.primary
                                  : AppColors.filterButtonBorder,
                            ),
                          ),
                          child: Text(
                            _tabs[i],
                            style: _cell.copyWith(
                              fontSize: 13,
                              color: _tab == i
                                  ? Colors.white
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    // The tabs' own search (only the tab table; the topbar
                    // search narrows the whole dashboard). One more item of
                    // the same Wrap, so it sits right beside the last tab
                    // instead of being pushed to the far edge, and wraps
                    // under the tabs when the card is narrow.
                    SizedBox(
                      width: 320,
                      child: SearchWidget(
                        key: const ValueKey('tab-search'),
                        hintText: 'Search in tabs',
                        height: 36,
                        controller: _tableSearch,
                        onChanged: _onTabSearch,
                      ),
                    ),
                  ],
                ),
              ),
              // Item's Groups carries "Next"; the three bid tabs their
              // "View All". The UNS Pool tab has neither.

              const SizedBox(width: 12),
              PrimaryButton(
                label: 'View All',
                // icon: _tab == 1 ? Icons.arrow_forward : null,
                backgroundColor: const Color(0xFF191919),
                borderColor: const Color(0xFF191919),
                height: 40,
                borderRadius: 4,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                fontSize: 14,
                fontWeight: FontWeight.w500,
                expandForText: true,
                onPressed: _tabAction,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          _buildTabContent(),
        ],
      ),
    );
  }

  Widget _buildTabContent() {
    if (_error != null) return _buildError();
    return switch (_tab) {
      0 => _unsPoolTable(),
      1 => _groupsTable(),
      2 => _activeBidsTable(),
      3 => _pendingTable(),
      _ => _awardedTable(),
    };
  }

  Widget _buildError() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Failed to load ${_tabs[_tab]}', style: AppTextStyles.pageTitle),
          const SizedBox(height: 8),
          Text(_error!, textAlign: TextAlign.center, style: _cell),
          const SizedBox(height: 16),
          SecondaryButton(label: 'Retry', onPressed: _load),
        ],
      ),
    ),
  );

  Widget _loadingBox() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 48),
    child: Center(child: CircularProgressIndicator()),
  );

  Widget _emptyBox(String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Center(child: Text(message, style: _cell.copyWith(fontSize: 14))),
  );

  /// True when a filter or the search box is narrowing the list, so an
  /// empty tab says "none found" rather than "none yet".
  bool get _filtered =>
      _query.isNotEmpty ||
      _tabQuery.isNotEmpty ||
      _factory != null ||
      _dateFilter != null;

  /// The page's paging for a table that draws its own pager (and pages a
  /// column-filtered result itself): pass `pages: 1` to [_tableShell] then.
  TablePager _pager(int pageCount) => TablePager(
    page: _page,
    pageCount: pageCount,
    onPageChanged: _setPage,
    pageSize: _pageSize,
  );

  /// The SL column of a table with a [_pager]: the table numbers the rows,
  /// across pages and over a filtered result.
  UniversalListColumn<T> _serialCol<T>() => UniversalListColumn<T>.serial(
    flex: 4,
    headerStyle: _header,
    cell: (context, text) => SizedBox(
      width: double.infinity,
      child: _t(
        text,
        style: _cell,
        textCursor: true,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    ),
  );

  Widget _tableShell({required Widget table, required int pages}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(4),
        ),
        clipBehavior: Clip.antiAlias,
        child: table,
      ),
      if (pages > 1)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Align(
            alignment: Alignment.centerRight,
            child: PaginationWidget(
              currentPage: _page,
              totalPages: pages,
              onPageChanged: _setPage,
            ),
          ),
        ),
    ],
  );

  // ── UNS Pool (GET /uns-pool) ──────────────────────────────────────────
  /// As the UNS Pool's: a verified line shows the buyer profile's
  /// "Nominated (S)" (single) or "(M)" (multiple), a non-verified one
  /// plain "Nominated".
  static String _sourceTypeLabel(UnsLine r) {
    if (!r.nominated) return 'Non-nominated';
    if (!r.isNominationVerified) return 'Nominated';
    return r.nominationType == nominationTypeMultiple
        ? 'Nominated (M)'
        : 'Nominated (S)';
  }

  Future<void> _addToGroup(UnsLine item) async {
    setState(() => _adding = item.itemId);
    try {
      final result = await _api.addUnsToGroup(item.itemId);
      if (!mounted) return;
      showItemAddedNotification(
        context,
        itemName: item.itemName,
        csNumber: item.csNumber,
        groupId: result.group.code,
      );
    } catch (e) {
      if (mounted) _snack('Could not add to group: $e');
    } finally {
      if (mounted) {
        setState(() => _adding = null);
        await _load();
        await _loadStats();
      }
    }
  }

  /// "Next" on a nominated line: the Group Suggestion of a non-verified
  /// line (Individual Bid, its group or a new one), or a group of a single
  /// nominated line's item; then shows the "added" message and reloads the
  /// pool and the figures.
  Future<void> _goWithGroup(UnsLine item) async {
    final result = await showMatchingGroupsPopup(
      context,
      api: _api,
      line: item,
      onIndividualBid: () {
        if (mounted) {
          context.go(
            '/dev/launch-bidding?source=uns_pool&items=${item.itemId}',
          );
        }
      },
    );
    if (result == null || !mounted) return;
    showItemAddedNotification(
      context,
      itemName: item.itemName,
      csNumber: item.csNumber,
      groupId: result.group.code,
    );
    await _load();
    await _loadStats();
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
        if (!mounted) return;
        showItemAddedNotification(
          context,
          itemName: item.itemName,
          csNumber: item.csNumber,
          groupId: result.group.code,
        );
      },
    );
    if (changed && mounted) {
      await _load();
      await _loadStats();
    }
  }

  /// Asks whether to send the merchant a verification request for [r]. On
  /// yes the item's status becomes "verified": it is the merchandiser's
  /// open task, and keeps its place in the pool, tagged "Non -Verified".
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
      await _api.requestUnsVerify(r.itemId);
      if (!mounted) return;
      _snack(
        'Verification request sent to the merchant for ${r.usn}. '
        'It stays in the pool, tagged Non-Verified, until they answer.',
      );
    } catch (e) {
      if (mounted) _snack('Could not send the verification request: $e');
    } finally {
      if (mounted) {
        setState(() => _verifying = null);
        await _load();
        await _loadStats();
      }
    }
  }

  /// A nominated line's "Verify Request", shown until the request is
  /// sent. From then on the line shows its group instead, like the rest of
  /// the pool, while the merchandiser's answer is awaited.
  Widget _verifyRequestButton(UnsLine r) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Tooltip(
        message: 'Ask the merchant to verify this nominated USN.',
        child: InkWell(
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
    final busy = _adding != null || _busy;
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
        onPressed: _adding != null || _busy ? null : () => _goWithGroup(item),
      );
    }
    final label = group != null
        ? InkWell(
            onTap: () => _openGroup(item, group),
            child: _t(group.code, style: _link, textCursor: false),
          )
        : _t(
            item.suggestedGroupLabel(none: 'New group'),
            style: _cell,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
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

  /// The Source Type cell: plain text for a non-nominated line; for a
  /// nominated one the label as a link, with the "Non -Verified" tag until
  /// the merchandiser has answered.
  Widget _sourceTypeCell(UnsLine r) {
    if (!r.nominated) return _t(_sourceTypeLabel(r), style: _cell);
    // The pill is as wide as the link above it. Unconstrained vertically:
    // link + gap + pill is a little taller than the cell's padded height,
    // but well inside the row.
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
              child: _t(
                _sourceTypeLabel(r),
                textCursor: false,
                maxLines: 1,
                overflow: TextOverflow.visible,
                // Tight line height: the cell is 32px tall inside its
                // padding, and link + gap + pill must fit in it.
                style: _link.copyWith(
                  color: const Color(0xFF2D8CFF),
                  height: 1.1,
                ),
              ),
            ),
            // Only a line the merchandiser has not verified yet carries
            // the tag.
            if (!r.verified) ...[
              const SizedBox(height: 5),
              Container(
                width: 91,
                height: 16,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF0000),
                  borderRadius: BorderRadius.circular(999),
                ),
                // Shrinks to fit instead of cutting the text off.
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'Non -Verified',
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
  }

  Widget _unsPoolTable() {
    final pool = _pool;
    if (pool == null) return _loadingBox();
    final rows = pool.items;
    if (rows.isEmpty) {
      return _emptyBox(
        _filtered
            ? 'No USNs found'
            : 'No USNs waiting. Lines of CEO-approved cost sheets show up here.',
      );
    }
    final canManage = _can(PermissionCodes.srcManageGroup);

    return _tableShell(
      pages: 1, // the table draws the pager
      table: UniversalTableWidget<UnsLine>(
        pageKey: 'procurement_uns_pool',
        rows: rows,
        allRows: _allPoolRows,
        pager: _pager(pool.pageCount),
        // A row opens Launch Bidding for just that USN (Item Information
        // view), as on the UNS Pool page. The links and the buttons inside
        // the row keep their own clicks.
        onRowTap: (r) => context.go(
          '/dev/launch-bidding?source=uns_pool&items=${r.itemId}&view=item',
        ),
        rowHeight: 52,
        headerHeight: 48,
        columns: [
          _serialCol<UnsLine>(),
          _col<UnsLine>(
            'CS Number',
            8,
            (r) => r.csNumber,
            filter: true,
            link: true,
            align: TextAlign.left,
          ),
          _col<UnsLine>(
            'Buyer',
            9,
            (r) => r.buyer,
            filter: true,
            align: TextAlign.left,
          ),
          _col<UnsLine>(
            'Category',
            8,
            (r) => r.categoryLabel,
            filter: true,
            align: TextAlign.left,
          ),
          // The USN opens the same Status popup as the Status bar.
          _col<UnsLine>(
            'USN',
            10,
            (r) => r.usn,
            filter: true,
            link: true,
            align: TextAlign.left,
            cell: (context, r) => Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: () => showUnsStatusPopup(context, api: _api, line: r),
                child: _t(
                  r.usn,
                  style: _link,
                  textCursor: false,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          _col<UnsLine>(
            'Item Name',
            12,
            (r) => r.itemName,
            filter: true,
            align: TextAlign.left,
          ),
          _col<UnsLine>(
            'Item Description',
            15,
            (r) => r.description,
            filter: true,
            align: TextAlign.left,
          ),
          _col<UnsLine>(
            'Source Type',
            11,
            _sourceTypeLabel,
            filter: true,
            align: TextAlign.left,
            cell: (context, r) => _sourceTypeCell(r),
          ),
          _col<UnsLine>(
            'QTY',
            8,
            (r) => r.qtyLabel,
            filter: true,
            align: TextAlign.left,
          ),
          _col<UnsLine>(
            'CS Price/pc',
            7,
            (r) => money(r.price),
            filter: true,
            align: TextAlign.left,
          ),
          // How much of the line's sourcing spec is filled in; green only
          // once it is complete.
          _col<UnsLine>(
            'Status',
            8,
            (r) => '${r.statusPercent}%',
            filter: true,
            cell: (context, r) => InkWell(
              onTap: () => showUnsStatusPopup(context, api: _api, line: r),
              child: TnaProgressBar(
                percentage: r.statusPercent,
                progressColor: r.statusPercent >= 100
                    ? const Color(0xFF2E9E3E)
                    : const Color(0xFFE53935),
              ),
            ),
          ),
          _col<UnsLine>(
            'Due Day',
            6,
            (r) => r.dueDaysLabel,
            filter: true,
            align: TextAlign.center,
          ),
          // A non-verified line (the buyer profile doesn't back its
          // nomination) offers "Verify Request" until it is sent, then
          // "Next": the Group Suggestion. The rest show their group, or
          // the `+` to start one.
          _col<UnsLine>(
            'Suggested Group',
            14,
            (r) => r.suggestedGroupLabel(none: 'New group'),
            filter: true,
            align: TextAlign.left,
            cell: (context, r) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: r.isNominationNonVerified && !r.verifyRequested
                  ? _verifyRequestButton(r)
                  : _suggestedGroupCell(r, canManage),
            ),
          ),
        ],
      ),
    );
  }

  // ── Item's Groups (GET /item-groups) ──────────────────────────────────
  // Column proportions: SL, Group ID, Item Name, Source Type, then the
  // group's lines.
  static const _lead = [4, 10, 11, 10];
  static const _leadLabels = ['SL', 'Group ID', 'Item Name', 'Source Type'];
  static const _sub = [9, 10, 10, 9, 10, 8, 9, 8, 6];
  static const _line = BorderSide(color: AppColors.border);

  /// A group's Source Type label, like the UNS Pool's: a nominated group
  /// holds the nominated lines of one supplier.
  static String _groupSourceType(ItemGroup g) =>
      g.nominated ? 'Nominated (M)' : 'Non-nominated';

  /// How far the group's lines are filled in: the lowest of its items'
  /// status, so the bar only reaches 100% once every line is complete.
  static int _groupPercent(ItemGroup g) => g.items.isEmpty
      ? 0
      : g.items.map((i) => i.statusPercent).reduce((a, b) => a < b ? a : b);

  /// How many of the group's lines the merchandiser has not answered for;
  /// 0 means the whole group is verified.
  static int _groupUnverified(ItemGroup g) =>
      g.items.where((i) => !i.verified).length;

  /// "10030 Pcs | $20,000.00": the group's quantity and gross value.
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

  Future<void> _removeItem(ItemGroup group, UnsLine item) => _write(() async {
    final groupDeleted = await _api.removeItemFromGroup(group.id, item.itemId);
    if (groupDeleted && mounted) {
      _snack('${group.code} had no items left and was removed');
    }
  }, 'Could not remove');

  Future<void> _openAddItem(ItemGroup group) async {
    var added = false;
    await showAddItemPopup(
      context,
      api: _api,
      groupId: group.id,
      groupCode: group.code,
      onAdd: (_) => added = true,
    );
    if (added && mounted) {
      await _load();
      await _loadStats();
    }
  }

  /// The group's Source Type cell: the nomination label and, while the
  /// merchandiser has not answered for every line, the "Non -Verified"
  /// tag with its "Verify Request" button. The status bar sits in the
  /// Item Name cell beside it.
  Widget _groupSourceTypeCell(ItemGroup group) {
    final unverified = _groupUnverified(group);
    final pending = group.nominated && unverified > 0;

    return Container(
      decoration: const BoxDecoration(border: Border(right: _line)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Spacer(),
          if (pending) ...[
            Container(
              height: 16,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFFF0000),
                borderRadius: BorderRadius.circular(999),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Non -Verified ($unverified)',
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Tooltip(
            message: group.nominated && group.supplierName.isNotEmpty
                ? 'Nominated: ${group.supplierName}'
                : '',
            child: _t(
              _groupSourceType(group),
              textCursor: !group.nominated,
              style: group.nominated
                  ? _link.copyWith(color: const Color(0xFF2D8CFF))
                  : _cell,
            ),
          ),
          const Spacer(),
          if (pending)
            // The request itself is still the UNS Pool's; here it is the
            // group's tag only.
            Container(
              width: 120,
              height: 24,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: const Color(0xFF2D8CFF),
                borderRadius: BorderRadius.circular(2),
              ),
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
        ],
      ),
    );
  }

  Widget _groupsTable() {
    final groups = _groups;
    if (groups == null) return _loadingBox();
    final canManage = _can(PermissionCodes.srcManageGroup);

    const labels = [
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

    Widget headCell(
      int flex,
      String label, {
      bool filter = true,
      bool last = false,
    }) => Expanded(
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
              child: _t(
                label,
                style: _header,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (filter) ColumnFilterIcon(onTap: () {}),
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
          headCell(_lead[0], _leadLabels[0], filter: false),
          for (var i = 1; i < _leadLabels.length; i++)
            headCell(_lead[i], _leadLabels[i]),
          for (var i = 0; i < labels.length; i++)
            headCell(
              _sub[i],
              labels[i],
              filter: i < labels.length - 1,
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
      Widget text(String v) =>
          _t(v, style: _cell, maxLines: 2, overflow: TextOverflow.ellipsis);

      return DecoratedBox(
        decoration: BoxDecoration(
          // The divider on the left is the Source Type cell's right
          // border, so it runs the group's full height even when the
          // lines are shorter than the lead cells.
          border: Border(bottom: last ? BorderSide.none : _line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            cell(0, _t(item.csNumber, style: _link, textCursor: false)),
            cell(1, _t(item.usn, style: _link, textCursor: false)),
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
            // SL: the group's number in the whole list.
            Expanded(
              flex: _lead[0],
              child: Container(
                decoration: const BoxDecoration(border: Border(right: _line)),
                alignment: Alignment.center,
                child: _t(
                  _two(serial),
                  style: _cell.copyWith(fontWeight: FontWeight.w600),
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
                        // The code opens Launch Bidding for this group,
                        // the same place the Item's Groups page sends it.
                        InkWell(
                          onTap: () => context.go(
                            '/dev/launch-bidding?source=item_groups'
                            '&groups=${group.id}',
                          ),
                          child: _t(
                            group.code,
                            style: _link,
                            textCursor: false,
                          ),
                        ),
                        if (canManage) ...[
                          const SizedBox(height: 6),
                          _smallButton(
                            '+ Add Item',
                            _busy ? null : () => _openAddItem(group),
                          ),
                        ],
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _t(
                          'Gross:',
                          style: _cell.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.w400,
                            color: const Color(0xFF707070),
                          ),
                        ),
                        const SizedBox(height: 2),
                        _t(
                          _grossLabel(group),
                          style: _cell.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Item Name: how far the group is filled in on top, its item
            // (and the first line's description) against its lines.
            Expanded(
              flex: _lead[2],
              child: Container(
                decoration: const BoxDecoration(border: Border(right: _line)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TnaProgressBar(
                      percentage: _groupPercent(group),
                      progressColor: _groupPercent(group) >= 100
                          ? const Color(0xFF2E9E3E)
                          : const Color(0xFFE53935),
                    ),
                    const Spacer(),
                    _t(group.itemName, style: _cell.copyWith(fontSize: 13)),
                    if (group.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _t(group.subtitle, style: _cell.copyWith(fontSize: 13)),
                    ],
                    const Spacer(),
                  ],
                ),
              ),
            ),
            // Source Type: whether the group is nominated, and the
            // merchandiser's verification.
            Expanded(flex: _lead[3], child: _groupSourceTypeCell(group)),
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

    if (groups.items.isEmpty) {
      return _tableShell(
        pages: 1,
        table: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            _emptyBox(
              _filtered
                  ? 'No groups found'
                  : 'No groups yet. Use "+ Add to Group" in the USN Pool to '
                        'start one.',
            ),
          ],
        ),
      );
    }

    return _tableShell(
      pages: groups.pageCount,
      table: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          for (var i = 0; i < groups.items.length; i++)
            groupBlock(groups.items[i], (_page - 1) * _groupsPerPage + i + 1),
        ],
      ),
    );
  }

  // ── Active Bids (GET /bidding-events, status live) ─────────────────────
  Widget _kebab(List<(String, IconData, Color?, VoidCallback?)> actions) =>
      PopupMenuButton<String>(
        tooltip: '',
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.more_vert, size: 20, color: Color(0xFF191919)),
        onSelected: (label) {
          for (final (name, _, _, onTap) in actions) {
            if (name == label) onTap?.call();
          }
        },
        itemBuilder: (context) => [
          for (final (label, icon, color, onTap) in actions)
            PopupMenuItem<String>(
              value: label,
              height: 36,
              enabled: onTap != null,
              child: Row(
                children: [
                  Icon(icon, size: 16, color: color ?? AppColors.textPrimary),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: _cell.copyWith(
                      color: color ?? AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );

  Widget _twoLine(String top, String bottom) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _t(top, style: _cell),
      _t(
        bottom,
        style: _cell.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w400,
          color: const Color(0xFF707070),
        ),
      ),
    ],
  );

  void _openEvent(BiddingEvent event) {
    final bid = ActiveBidListItem.fromEvent(event, serial: 1);
    context.go(
      '/dev/active-bids-list/${bid.isMulti ? 'multi' : 'single-group'}'
      '/${event.id}',
    );
  }

  Future<void> _cancelEvent(BiddingEvent event) async {
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Are you sure you want to cancel this active bid?',
    );
    if (confirmed != true || !mounted) return;
    await _write(() async {
      await _api.cancelBiddingEvent(event.id);
      if (mounted) _snack('Bid ${event.code} cancelled');
    }, 'Could not cancel ${event.code}');
  }

  Widget _activeBidsTable() {
    final events = _events;
    if (events == null) return _loadingBox();

    final rows = events.items;
    if (rows.isEmpty) {
      return _emptyBox(_filtered ? 'No active bids found' : 'No active bids');
    }

    ActiveBidListItem bidOf(BiddingEvent e) =>
        ActiveBidListItem.fromEvent(e, serial: 1);

    return _tableShell(
      pages: 1, // the table draws the pager
      table: UniversalTableWidget<BiddingEvent>(
        pageKey: 'procurement_active',
        rows: rows,
        allRows: _allEvents,
        pager: _pager(events.pageCount),
        rowHeight: 48,
        headerHeight: 48,
        onRowTap: _openEvent,
        columns: [
          _serialCol<BiddingEvent>(),
          _col<BiddingEvent>('Bid ID', 9, (r) => r.code, link: true),
          // What the bid is for: its group's code, its USN, or how many of
          // them. The API works it out, so the list needs no second read.
          _col<BiddingEvent>(
            'Type',
            10,
            (r) => r.groupLabel.isEmpty ? '-' : r.groupLabel,
            filter: true,
            link: true,
          ),
          // Only a nominated bid's source type is a link.
          _col<BiddingEvent>(
            'Source Type',
            10,
            (r) => _nominationLabel(r.sourceType),
            filter: true,
            cell: (context, r) {
              final label = _nominationLabel(r.sourceType);
              final nominated = label.startsWith('Nomination');
              return SizedBox(
                width: double.infinity,
                child: _t(
                  label,
                  style: nominated ? _link : _cell,
                  textCursor: !nominated,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            },
          ),
          _col<BiddingEvent>(
            'Item Name',
            13,
            (r) => r.item.isEmpty ? '-' : r.item,
            filter: true,
          ),
          _col<BiddingEvent>(
            'Invited Suppliers',
            9,
            (r) => '${r.inviteCount}',
            filter: true,
          ),
          _col<BiddingEvent>(
            'Total Responded',
            9,
            (r) => _two(r.offerCount),
            filter: true,
          ),
          _col<BiddingEvent>(
            'Launch By',
            11,
            (r) => r.createdByName.isEmpty ? '-' : r.createdByName,
            filter: true,
          ),
          _col<BiddingEvent>(
            'Start Date & Time',
            11,
            (r) => '${bidOf(r).startDateLabel} ${bidOf(r).startTimeLabel}',
            filter: true,
            cell: (context, r) =>
                _twoLine(bidOf(r).startDateLabel, bidOf(r).startTimeLabel),
          ),
          _col<BiddingEvent>(
            'Completed Date & Time',
            12,
            (r) =>
                '${bidOf(r).completedDateLabel} ${bidOf(r).completedTimeLabel}',
            filter: true,
            cell: (context, r) => _twoLine(
              bidOf(r).completedDateLabel,
              bidOf(r).completedTimeLabel,
            ),
          ),
          _col<BiddingEvent>(
            'Duration',
            8,
            (r) => bidOf(r).durationLabel,
            filter: true,
          ),
          _col<BiddingEvent>(
            'Action',
            6,
            (r) => '',
            cell: (context, r) => _kebab([
              ('Bid Edit', Icons.edit_outlined, null, () => _openEvent(r)),
              (
                'Bid Cancel',
                Icons.delete_outline,
                const Color(0xFFFF0000),
                _busy ? null : () => _cancelEvent(r),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  // ── Pending Approvals (GET /bid-quotations/complete) ──────────────────
  Widget _pendingTable() {
    final list = _pendingList;
    if (list == null) return _loadingBox();

    final rows = _pendingRows;
    if (rows.isEmpty) {
      return _emptyBox(
        _filtered
            ? 'No bids waiting for approval found'
            : 'No bids waiting for approval',
      );
    }

    return _tableShell(
      pages: 1, // the table draws the pager
      table: UniversalTableWidget<_PendingRow>(
        pageKey: 'procurement_pending',
        rows: rows,
        allRows: _allPendingRows,
        pager: _pager(list.pageCount),
        rowHeight: 48,
        headerHeight: 44,
        onRowTap: (r) =>
            context.go('/dev/pending-approvals/details?no=${r.bidId}'),
        columns: [
          _serialCol<_PendingRow>(),
          _col<_PendingRow>('Bid ID', 9, (r) => r.bidId, link: true),
          _col<_PendingRow>(
            'Type',
            10,
            (r) => r.type,
            filter: true,
            link: true,
          ),
          // Only a nominated bid's source type is a link.
          _col<_PendingRow>(
            'Source Type',
            10,
            (r) => r.sourceType,
            filter: true,
            cell: (context, r) {
              final nominated = r.sourceType.startsWith('Nomination');
              return SizedBox(
                width: double.infinity,
                child: _t(
                  r.sourceType,
                  style: nominated ? _link : _cell,
                  textCursor: !nominated,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            },
          ),
          _col<_PendingRow>('Item Name', 13, (r) => r.items, filter: true),
          _col<_PendingRow>(
            'Invited Suppliers',
            9,
            (r) => r.invited,
            filter: true,
          ),
          _col<_PendingRow>(
            'Total Responded',
            9,
            (r) => r.responded,
            filter: true,
          ),
          _col<_PendingRow>('Launch By', 12, (r) => r.launchBy, filter: true),
          _col<_PendingRow>(
            'Complete Date & Time',
            12,
            (r) => '${r.endDate} ${r.endTime}',
            filter: true,
            cell: (context, r) => _twoLine(r.endDate, r.endTime),
          ),
          _col<_PendingRow>('Due Since', 9, (r) => r.dueSince, filter: true),
          _col<_PendingRow>(
            'Action',
            6,
            (r) => '',
            // Neither action has an endpoint yet (same as the Pending
            // Approvals page), so both only say so.
            cell: (context, r) => _kebab([
              (
                'Send for approval',
                Icons.send_outlined,
                null,
                () => _snack('Sending for approval is not available yet.'),
              ),
              (
                'Re-Bid New',
                Icons.refresh,
                null,
                () => _snack('Re-bidding is not available yet.'),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  // ── Awarded (GET /bid-quotations/approved) ────────────────────────────
  Widget _awardedTable() {
    final list = _awardedList;
    if (list == null) return _loadingBox();

    final rows = _awardedRows;
    if (rows.isEmpty) {
      return _emptyBox(
        _filtered ? 'No awarded quotations found' : 'No awarded quotations',
      );
    }

    return _tableShell(
      pages: 1, // the table draws the pager
      table: UniversalTableWidget<_AwardedRow>(
        pageKey: 'procurement_awarded',
        rows: rows,
        allRows: _allAwardedRows,
        pager: _pager(list.pageCount),
        rowHeight: 44,
        headerHeight: 48,
        onRowTap: (r) =>
            context.go('/dev/approved-quotation-list/details?no=${r.bidId}'),
        columns: [
          _serialCol<_AwardedRow>(),
          _col<_AwardedRow>('Bid ID', 9, (r) => r.bidId, link: true),
          _col<_AwardedRow>('Type', 9, (r) => r.type, filter: true, link: true),
          // Only a nominated bid's source type is a link.
          _col<_AwardedRow>(
            'Source Type',
            10,
            (r) => r.sourceType,
            filter: true,
            cell: (context, r) {
              final nominated = r.sourceType.startsWith('Nomination');
              return SizedBox(
                width: double.infinity,
                child: _t(
                  r.sourceType,
                  style: nominated ? _link : _cell,
                  textCursor: !nominated,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            },
          ),
          _col<_AwardedRow>(
            'Item Name',
            14,
            (r) => r.items,
            filter: true,
            align: TextAlign.left,
          ),
          _col<_AwardedRow>(
            'Total Approved Supplier/Name',
            16,
            (r) => r.supplier,
            filter: true,
            align: TextAlign.left,
          ),
          _col<_AwardedRow>(
            'Total CS Value',
            10,
            (r) => money(r.csValue),
            filter: true,
          ),
          _col<_AwardedRow>(
            'Total Bid Value',
            10,
            (r) => money(r.bidValue),
            filter: true,
          ),
          _col<_AwardedRow>(
            'Total Saved Value',
            10,
            (r) => money(r.saved),
            filter: true,
          ),
          // Whoever gave the final (CEO) approval.
          _col<_AwardedRow>('Approve By', 8, (r) => r.approvedBy, filter: true),
        ],
      ),
    );
  }
}

/// Plain until the mouse first enters it, then a [SelectableTextGroup]. A
/// dashboard has hundreds of texts, and a selection area for each — with its
/// tap listener — made scrolling and clicking lag; only the ones the user
/// actually reaches for are built as selectable.
/// TEMP: set to false to rule selection in or out as the cause of lag.
const bool _kSelectableText = true;

class _LazySelectable extends StatefulWidget {
  final Widget child;

  const _LazySelectable({required this.child});

  @override
  State<_LazySelectable> createState() => _LazySelectableState();
}

class _LazySelectableState extends State<_LazySelectable> {
  bool _active = false;

  @override
  Widget build(BuildContext context) {
    if (!_kSelectableText) return widget.child;
    if (_active) return SelectableTextGroup(child: widget.child);
    return MouseRegion(
      onEnter: (_) => setState(() => _active = true),
      child: widget.child,
    );
  }
}
