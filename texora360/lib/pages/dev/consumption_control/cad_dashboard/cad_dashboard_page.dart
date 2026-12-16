import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../data/mock_cad_dashboard.dart';
import '../../../../model/consumption_control/cad_dashboard_model.dart';
import '../../../../model/conversation/direct_conversation_model.dart';
import '../../dashboard/dashboard_page.dart'
    show ConversationDetailCard, RecentActivityCard;
import '../../../../model/permission/permission_codes.dart';
import '../../../../widgets/permission_guard.dart';
import '../../../../services/fetchapi.dart';
import '../../../../services/permission_service.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/clear_filters_button.dart';
import '../../../../widgets/filter_dropdown_widget.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/stat_card_widget.dart';
import '../../../../widgets/universal_table_widget.dart';

/// Consumption Control → CAD Dashboard (CCT Dashboard).
class CadDashboardPage extends StatefulWidget {
  /// The API client; tests pass their own, production uses the default.
  final FetchApi? api;

  const CadDashboardPage({super.key, this.api});

  @override
  State<CadDashboardPage> createState() => _CadDashboardPageState();
}

class _CadDashboardPageState extends State<CadDashboardPage> {
  static const _taskPageSize = 10;

  late final FetchApi _api = widget.api ?? FetchApi();

  /// The visible tab's response; null while it loads.
  CadOpenTasksPage? _openTasks;

  /// The badge count of every tab, kept across tab switches.
  Map<String, int> _taskCounts = const {};
  bool _tasksLoading = true;
  String? _tasksError;
  int _tasksRequestVersion = 0;

  /// The Factory / Buyer dropdowns' options, from the API.
  List<String> _factoryOptions = const [];
  List<String> _buyerOptions = const [];

  /// The scope the last request used; the tasks reload when the role's
  /// permissions settle on another (they arrive after the page opens).
  bool? _loadedScopeAll;

  String _selectedFactory = 'Factory';
  String _selectedBuyer = 'Buyer';
  String _selectedDateRange = 'Date & Year';
  int _selectedTaskTab = 0;

  /// The person whose chat is open in the Conversation panel; null shows
  /// the list.
  DirectConversation? _openConversation;

  @override
  void initState() {
    super.initState();
    _loadOpenTasks();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Head of CAD's "view every cost sheet" arrives with the permission
    // codes, which may land after the first request went out without it.
    final all =
        PermissionService.maybeOf(context)?.can(PermissionCodes.csViewAll) ??
        false;
    if (_loadedScopeAll != null && _loadedScopeAll != all) _loadOpenTasks();
  }

  /// Loads the visible tab from the API.
  Future<void> _loadOpenTasks() async {
    final requestVersion = ++_tasksRequestVersion;
    setState(() {
      _tasksLoading = true;
      _tasksError = null;
    });
    final range = _shipmentRange(_selectedDateRange);
    // Head of CAD (cs_view_all) sees every buyer's tasks; a CAD user only
    // the buyers Head of CAD assigned them.
    final all = canDoOrFalse(context, PermissionCodes.csViewAll);
    _loadedScopeAll = all;
    try {
      final result = await _api.fetchCadOpenTasks(
        scopeAll: all,
        tab: cadTaskTabCodes[_selectedTaskTab],
        buyer: _selectedBuyer,
        factory: _selectedFactory,
        from: range.from,
        to: range.to,
        page: 1,
        pageSize: _taskPageSize,
      );
      if (!mounted || requestVersion != _tasksRequestVersion) return;
      setState(() {
        _openTasks = result;
        _taskCounts = result.counts;
        _factoryOptions = result.factories;
        _buyerOptions = result.buyers;
        _tasksLoading = false;
      });
    } catch (error) {
      if (!mounted || requestVersion != _tasksRequestVersion) return;
      setState(() {
        _tasksError = error.toString();
        _tasksLoading = false;
      });
    }
  }

  void _selectTaskTab(int index) {
    if (index == _selectedTaskTab) return;
    // Drop any response still in flight for the tab being left behind.
    _tasksRequestVersion++;
    setState(() {
      _selectedTaskTab = index;
      // Never show one tab's rows under another tab's header.
      _openTasks = null;
      _tasksError = null;
      _tasksLoading = true;
    });
    _loadOpenTasks();
  }

  void _onFilterChanged(VoidCallback apply) {
    setState(apply);
    _loadOpenTasks();
  }

  void _clearFilters() {
    _onFilterChanged(() {
      _selectedFactory = 'Factory';
      _selectedBuyer = 'Buyer';
      _selectedDateRange = 'Date & Year';
    });
  }

  /// Opens the full list behind an Open Tasks tab: Fabric is the Fabric
  /// Review list, both trims tabs are the Trims And Others list.
  //
  // When Trims And Others grows its category tab, the two trims
  // destinations become `.../trims-and-others?category=trim` and
  // `?category=packing`, and that page filters on it.
  void _openListFor(int tab) {
    context.go(
      switch (tab) {
        0 => '/dev/consumption-control/fabric-review',
        _ => '/dev/consumption-control/trims-and-others',
      },
    );
  }

  /// Maps the date dropdown to the endpoint's ?from= / ?to= shipment dates.
  /// Anything else ("All Dates", "Date & Year") means no date filter.
  ({String from, String to}) _shipmentRange(String option) {
    final today = DateTime.now();
    String ymd(DateTime date) =>
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    switch (option) {
      case 'This Week':
        final monday = DateTime(
          today.year,
          today.month,
          today.day,
        ).subtract(Duration(days: today.weekday - 1));
        return (from: ymd(monday), to: ymd(monday.add(const Duration(days: 6))));
      case 'This Month':
        return (
          from: ymd(DateTime(today.year, today.month)),
          to: ymd(DateTime(today.year, today.month + 1, 0)),
        );
      case 'Q4 2026':
        return (from: '2026-10-01', to: '2026-12-31');
      case '2026':
        return (from: '2026-01-01', to: '2026-12-31');
      default:
        return (from: '', to: '');
    }
  }

  /// The rows of the visible tab.
  List<CadOpenTaskRow> get _currentOpenTasks =>
      _openTasks?.items ?? const [];

  @override
  Widget build(BuildContext context) {
    final device = Responsive.getDeviceType(context);
    final pagePadding = Responsive.specFor(context).pagePadding;
    final sectionGap = switch (device) {
      DeviceType.mobile => 10.0,
      DeviceType.tablet => 12.0,
      DeviceType.laptop => 12.0,
      DeviceType.desktop => 16.0,
    };

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: pagePadding,
          child: Column(
            children: [
              _CadTopBar(
                selectedFactory: _selectedFactory,
                selectedBuyer: _selectedBuyer,
                factoryOptions: ['All Factories', ..._factoryOptions],
                buyerOptions: ['All Buyers', ..._buyerOptions],
                selectedDateRange: _selectedDateRange,
                onFactoryChanged: (v) =>
                    _onFilterChanged(() => _selectedFactory = v),
                onBuyerChanged: (v) =>
                    _onFilterChanged(() => _selectedBuyer = v),
                onDateRangeChanged: (v) =>
                    _onFilterChanged(() => _selectedDateRange = v),
                onClearFilters: _clearFilters,
              ),
              SizedBox(height: sectionGap),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _CadKpiRow(stats: MockCadDashboardData.kpiStats),
                      SizedBox(height: sectionGap),
                      _CadMiddleRow(
                        selectedTab: _selectedTaskTab,
                        onTabSelected: _selectTaskTab,
                        openTasks: _currentOpenTasks,
                        openTaskCounts: _taskCounts,
                        openTasksLoading: _tasksLoading,
                        openTasksError: _tasksError,
                        onRetryOpenTasks: _loadOpenTasks,
                        openConversation: _openConversation,
                        onOpenConversation: (c) =>
                            setState(() => _openConversation = c),
                        onCloseConversation: () =>
                            setState(() => _openConversation = null),
                        onViewAllTasks: () => _openListFor(_selectedTaskTab),
                      ),
                      SizedBox(height: sectionGap),
                      const _CadLiveCuttingAlertsCard(),
                      SizedBox(height: sectionGap),
                      const _CadFactoryPlanningCard(),
                      SizedBox(height: sectionGap),
                      const _CadConsumptionStageCard(),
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
}

class _CadTopBar extends StatelessWidget {
  const _CadTopBar({
    required this.selectedFactory,
    required this.selectedBuyer,
    required this.factoryOptions,
    required this.buyerOptions,
    required this.selectedDateRange,
    required this.onFactoryChanged,
    required this.onBuyerChanged,
    required this.onDateRangeChanged,
    required this.onClearFilters,
  });

  final String selectedFactory;
  final String selectedBuyer;
  final List<String> factoryOptions;
  final List<String> buyerOptions;
  final String selectedDateRange;
  final ValueChanged<String> onFactoryChanged;
  final ValueChanged<String> onBuyerChanged;
  final ValueChanged<String> onDateRangeChanged;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final height = isLaptop ? 36.0 : 42.0;
    final fontSize = isLaptop ? 12.0 : 13.0;
    final radius = isLaptop ? 4.0 : 6.0;

    Widget buildDropdown({
      required String label,
      required List<String> options,
      required ValueChanged<String> onSelected,
      double minWidth = 120,
      bool calendar = false,
    }) {
      return ConstrainedBox(
        constraints: BoxConstraints(minWidth: minWidth, maxWidth: 220),
        child: FilterDropdownWidget(
          label: label,
          width: null,
          menuExtraWidth: 48,
          height: height,
          borderRadius: radius,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          labelStyle: AppTextStyles.buttonSecondary.copyWith(
            fontSize: fontSize,
            height: 1.2,
          ),
          backgroundColor: const Color(0xFFEEEEEE),
          borderColor: const Color(0x1A191919),
          centerContent: true,
          trailingAsset: calendar
              ? 'assets/icons/calander.png'
              : 'assets/icons/below_icon.png',
          trailing: calendar
              ? null
              : Transform.translate(
                  offset: Offset(0, isLaptop ? -3 : -4),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: Icon(
                      Icons.arrow_drop_down,
                      size: isLaptop ? 22 : 24,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
          trailingIconSize: isLaptop ? 14 : 16,
          trailingIconColor: AppColors.textPrimary,
          options: options,
          onSelected: onSelected,
        ),
      );
    }

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const HeaderTitle(title: 'CCT Dashboard'),
        const SizedBox(height: 2),
        Text(
          'Consumption Control',
          style: AppTextStyles.breadcrumb.copyWith(
            color: AppColors.textSecondary,
            fontSize: isLaptop ? 11 : 12,
          ),
        ),
      ],
    );

    final controls = Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        buildDropdown(
          label: selectedFactory,
          options: factoryOptions,
          onSelected: onFactoryChanged,
          minWidth: isLaptop ? 110 : 124,
        ),
        buildDropdown(
          label: selectedBuyer,
          options: buyerOptions,
          onSelected: onBuyerChanged,
          minWidth: isLaptop ? 105 : 120,
        ),
        buildDropdown(
          label: selectedDateRange,
          options: MockCadDashboardData.dateYearOptions,
          onSelected: onDateRangeChanged,
          minWidth: isLaptop ? 124 : 140,
          calendar: true,
        ),
        ClearFiltersButton(
          onPressed: onClearFilters,
          height: height,
          fontSize: fontSize,
        ),
        const NotificationIconButton(),
        const ChatIconButton(),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (Responsive.isMobile(context) ||
            Responsive.isTablet(context) ||
            constraints.maxWidth < 960) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: 10),
              controls,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            titleBlock,
            const SizedBox(width: 16),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: controls,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CadKpiRow extends StatelessWidget {
  const _CadKpiRow({required this.stats});

  final List<CadKpiStat> stats;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final gap = isLaptop ? 10.0 : 14.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = switch (constraints.maxWidth) {
          < 380 => 1,
          < 680 => 2,
          < 1150 => 3,
          _ => 6,
        };
        if (columns < 6) {
          final cardWidth =
              (constraints.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final stat in stats)
                SizedBox(
                  width: cardWidth,
                  child: StatCardWidget(
                    label: stat.label,
                    value: stat.value,
                    cardHeight: 84,
                  ),
                ),
            ],
          );
        }

        return Row(
          children: [
            for (int i = 0; i < stats.length; i++) ...[
              Expanded(
                child: StatCardWidget(
                  label: stats[i].label,
                  value: stats[i].value,
                  cardHeight: isLaptop ? 80 : 90,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: isLaptop ? 12 : 16,
                    vertical: isLaptop ? 10 : 14,
                  ),
                ),
              ),
              if (i < stats.length - 1) SizedBox(width: gap),
            ],
          ],
        );
      },
    );
  }
}

class _CadMiddleRow extends StatelessWidget {
  const _CadMiddleRow({
    required this.selectedTab,
    required this.onTabSelected,
    required this.openTasks,
    required this.openTaskCounts,
    required this.openTasksLoading,
    required this.openTasksError,
    required this.onRetryOpenTasks,
    required this.openConversation,
    required this.onOpenConversation,
    required this.onCloseConversation,
    required this.onViewAllTasks,
  });

  final int selectedTab;
  final ValueChanged<int> onTabSelected;
  final List<CadOpenTaskRow> openTasks;

  /// The badge count of every Open Tasks tab; empty until the first response.
  final Map<String, int> openTaskCounts;
  final bool openTasksLoading;
  final String? openTasksError;
  final VoidCallback onRetryOpenTasks;
  final DirectConversation? openConversation;
  final ValueChanged<DirectConversation> onOpenConversation;
  final VoidCallback onCloseConversation;
  final VoidCallback onViewAllTasks;

  /// The same Conversation panel as the main dashboard: the people list,
  /// or the chat with the person picked.
  Widget _conversationPanel() {
    final open = openConversation;
    if (open != null) {
      return ConversationDetailCard(
        key: ValueKey(open.id),
        conversation: open,
        onBack: onCloseConversation,
      );
    }
    return RecentActivityCard(onConversationTap: onOpenConversation);
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final gap = isLaptop ? 12.0 : 16.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (Responsive.isMobile(context) ||
            Responsive.isTablet(context) ||
            constraints.maxWidth < 1050) {
          return Column(
            children: [
              _CadOpenTasksCard(
                selectedTab: selectedTab,
                onTabSelected: onTabSelected,
                rows: openTasks,
                counts: openTaskCounts,
                loading: openTasksLoading,
                error: openTasksError,
                onRetry: onRetryOpenTasks,
                onViewAll: onViewAllTasks,
              ),
              SizedBox(height: gap),
              SizedBox(height: 419, child: _conversationPanel()),
            ],
          );
        }

        return SizedBox(
          height: 520,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 20,
                child: _CadOpenTasksCard(
                  selectedTab: selectedTab,
                  onTabSelected: onTabSelected,
                  rows: openTasks,
                  counts: openTaskCounts,
                  loading: openTasksLoading,
                  error: openTasksError,
                  onRetry: onRetryOpenTasks,
                  onViewAll: onViewAllTasks,
                  scrollableBody: true,
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                flex: 10,
                child: _conversationPanel(),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CadOpenTasksCard extends StatelessWidget {
  const _CadOpenTasksCard({
    required this.selectedTab,
    required this.onTabSelected,
    required this.rows,
    required this.counts,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.onViewAll,
    this.scrollableBody = false,
  });

  final int selectedTab;
  final ValueChanged<int> onTabSelected;
  final List<CadOpenTaskRow> rows;

  /// The badge count of every tab code ("fabric", "stitching", "packing");
  /// empty until the first response.
  final Map<String, int> counts;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final VoidCallback onViewAll;
  final bool scrollableBody;

  static const _tabs = [
    'Fabric',
    'Stitching Trims',
    'Finishing & Packing Trims',
  ];

  @override
  Widget build(BuildContext context) {
    return _DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              'Open Tasks',
              style: AppTextStyles.sectionTitle.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (int i = 0; i < _tabs.length; i++) ...[
                            _TaskTabChip(
                              label: _tabs[i],
                              badge: _badgeFor(i),
                              selected: selectedTab == i,
                              onTap: () => onTabSelected(i),
                            ),
                            if (i < _tabs.length - 1) const SizedBox(width: 4),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                _ViewAllButton(onTap: onViewAll),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          if (loading && rows.isNotEmpty)
            const LinearProgressIndicator(minHeight: 2),
          if (error != null && rows.isNotEmpty) _buildRefreshError(),
          if (scrollableBody)
            Expanded(child: _body(context, scrollable: true))
          else
            _body(context, scrollable: false),
        ],
      ),
    );
  }

  /// A tab's badge: the count from the latest response, hidden until the
  /// first one arrives.
  String _badgeFor(int index) {
    final code = index < cadTaskTabCodes.length ? cadTaskTabCodes[index] : '';
    if (!counts.containsKey(code)) return '';
    final count = counts[code] ?? 0;
    return count > 99 ? '99+' : '$count';
  }

  /// A refresh failed while older rows are still on screen.
  Widget _buildRefreshError() {
    return Container(
      width: double.infinity,
      color: const Color(0xFFFEF2F2),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Could not refresh open tasks.',
              style: AppTextStyles.tableData.copyWith(
                fontSize: 12,
                color: const Color(0xFFB91C1C),
              ),
            ),
          ),
          InkWell(
            onTap: onRetry,
            child: Text(
              'Retry',
              style: AppTextStyles.tableData.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFB91C1C),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, {required bool scrollable}) {
    if (rows.isEmpty) {
      if (loading) {
        return const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (error != null) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Could not load open tasks.',
                style: AppTextStyles.tableData.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Text(
            'No open tasks',
            style: AppTextStyles.tableData.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),
      );
    }
    final table = _buildTable(context);
    return scrollable ? SingleChildScrollView(child: table) : table;
  }

  Widget _buildTable(BuildContext context) {
    return _ResponsiveTableShell(
      minWidth: 1000,
      child: UniversalTableWidget<CadOpenTaskRow>(
            pageKey: 'cad_dashboard_open_tasks_$selectedTab',
            rows: rows,
            onRowTap: selectedTab == 0
                ? null
                : (row) => context.go(
                    '/dev/consumption-control/trims-and-others/details'
                    '?cs=${Uri.encodeQueryComponent(row.csNumber)}'
                    '&costSheetId=${row.costSheetId}'
                    '&orderBookId=${row.orderBookId}',
                  ),
            rowHeight: 40,
            headerHeight: 36,
            autoRowHeight: true,
            autoAlign: false,
            columns: [
              UniversalListColumn<CadOpenTaskRow>(
                label: 'CS Number',
                flex: 12,
                hasFilter: true,
                valueOf: (r) => r.csNumber,
                cellCursor: SystemMouseCursors.click,
                cellBuilder: (context, r) => _LinkText(text: r.csNumber),
              ),
              UniversalListColumn<CadOpenTaskRow>(
                label: 'Buyer',
                flex: 9,
                hasFilter: true,
                valueOf: (r) => r.buyer,
                textCursor: true,
              ),
              UniversalListColumn<CadOpenTaskRow>(
                label: 'Style',
                flex: 12,
                hasFilter: true,
                valueOf: (r) => r.style,
                cellBuilder: (context, r) => _StyleThumbnailCell(style: r.style),
              ),
              UniversalListColumn<CadOpenTaskRow>(
                label: 'Material',
                flex: 14,
                hasFilter: true,
                valueOf: (r) => '${r.material} ${r.materialSub}'.trim(),
                cellBuilder: (context, r) => _TwoLineCell(
                  primary: r.material,
                  secondary: r.materialSub,
                ),
              ),
              UniversalListColumn<CadOpenTaskRow>(
                label: 'Costed',
                flex: 10,
                hasFilter: true,
                valueOf: (r) => '${r.costed} ${r.costedSub}'.trim(),
                cellBuilder: (context, r) => _TwoLineCell(
                  primary: r.costed,
                  secondary: r.costedSub,
                ),
              ),
              UniversalListColumn<CadOpenTaskRow>(
                label: 'Merchant',
                flex: 11,
                hasFilter: true,
                valueOf: (r) => r.merchant,
                textCursor: true,
              ),
              UniversalListColumn<CadOpenTaskRow>(
                label: 'Assigned',
                flex: 11,
                hasFilter: true,
                valueOf: (r) => r.assigned,
                textCursor: true,
              ),
              UniversalListColumn<CadOpenTaskRow>(
                label: 'Due Day',
                flex: 11,
                hasFilter: true,
                valueOf: (r) => r.dueDay,
                textCursor: true,
              ),
              UniversalListColumn<CadOpenTaskRow>(
                label: 'Status',
                flex: 11,
                hasFilter: true,
                textAlign: TextAlign.right,
                headerAlign: TextAlign.right,
                valueOf: (r) => r.status,
                cellBuilder: (context, r) => _StatusDotCell(status: r.status),
              ),
            ],
          ),
        );
  }
}

class _CadLiveCuttingAlertsCard extends StatelessWidget {
  const _CadLiveCuttingAlertsCard();

  @override
  Widget build(BuildContext context) {
    return _DashboardSectionTableCard(
      title: 'Live cutting alerts',
      onViewAll: () => context.go('/dev/consumption-control/fabric-review'),
      child: _ResponsiveTableShell(
        minWidth: 900,
        child: UniversalTableWidget<CadLiveCuttingAlertRow>(
        pageKey: 'cad_dashboard_live_cutting_alerts',
        rows: MockCadDashboardData.liveCuttingAlerts,
        rowHeight: 42,
        headerHeight: 38,
        columns: [
          UniversalListColumn<CadLiveCuttingAlertRow>.serial(flex: 5),
          UniversalListColumn<CadLiveCuttingAlertRow>(
            label: 'Order',
            flex: 11,
            hasFilter: true,
            valueOf: (r) => r.order,
            cellCursor: SystemMouseCursors.click,
            cellBuilder: (context, r) => _LinkText(text: r.order),
          ),
          UniversalListColumn<CadLiveCuttingAlertRow>(
            label: 'Style',
            flex: 13,
            hasFilter: true,
            valueOf: (r) => r.style,
            cellBuilder: (context, r) => _StyleThumbnailCell(style: r.style),
          ),
          UniversalListColumn<CadLiveCuttingAlertRow>(
            label: 'Item Name',
            flex: 13,
            hasFilter: true,
            valueOf: (r) => r.itemName,
            textCursor: true,
          ),
          UniversalListColumn<CadLiveCuttingAlertRow>(
            label: 'Approved',
            flex: 9,
            hasFilter: true,
            valueOf: (r) => r.approved,
            textCursor: true,
          ),
          UniversalListColumn<CadLiveCuttingAlertRow>(
            label: 'Live actual',
            flex: 9,
            hasFilter: true,
            valueOf: (r) => r.liveActual,
            textCursor: true,
          ),
          UniversalListColumn<CadLiveCuttingAlertRow>(
            label: 'Variance',
            flex: 9,
            hasFilter: true,
            valueOf: (r) => r.variance,
            cellBuilder: (context, r) => _VariancePill(
              text: r.variance,
              isNegativeGood: !r.variancePositive,
            ),
          ),
          UniversalListColumn<CadLiveCuttingAlertRow>(
            label: 'Cut so far',
            flex: 12,
            hasFilter: true,
            valueOf: (r) => r.cutSoFar,
            textCursor: true,
          ),
          UniversalListColumn<CadLiveCuttingAlertRow>(
            label: 'Alerted to',
            flex: 14,
            hasFilter: true,
            valueOf: (r) => r.alertedTo,
            textCursor: true,
          ),
          UniversalListColumn<CadLiveCuttingAlertRow>(
            label: 'Since',
            flex: 8,
            hasFilter: true,
            valueOf: (r) => r.since,
            textCursor: true,
          ),
        ],
      ),
    ),
    );
  }
}

class _CadFactoryPlanningCard extends StatelessWidget {
  const _CadFactoryPlanningCard();

  @override
  Widget build(BuildContext context) {
    return _DashboardSectionTableCard(
      title: 'Waiting on Factory Planning',
      onViewAll: () => context.go('/dev/consumption-control/trims-and-others'),
      child: _ResponsiveTableShell(
        minWidth: 760,
        child: UniversalTableWidget<CadFactoryPlanningRow>(
        pageKey: 'cad_dashboard_factory_planning',
        rows: MockCadDashboardData.waitingOnFactoryPlanning,
        rowHeight: 42,
        headerHeight: 38,
        autoAlign: false,
        columns: [
          UniversalListColumn<CadFactoryPlanningRow>.serial(flex: 5),
          UniversalListColumn<CadFactoryPlanningRow>(
            label: 'Ref',
            flex: 10,
            hasFilter: true,
            valueOf: (r) => r.ref,
            cellCursor: SystemMouseCursors.click,
            cellBuilder: (context, r) => _LinkText(text: r.ref),
          ),
          UniversalListColumn<CadFactoryPlanningRow>(
            label: 'Style',
            flex: 14,
            hasFilter: true,
            valueOf: (r) => r.style,
            cellBuilder: (context, r) => _StyleThumbnailCell(style: r.style),
          ),
          UniversalListColumn<CadFactoryPlanningRow>(
            label: 'Item Name',
            flex: 15,
            hasFilter: true,
            valueOf: (r) => r.itemName,
            textCursor: true,
          ),
          UniversalListColumn<CadFactoryPlanningRow>(
            label: 'Assigned to',
            flex: 26,
            hasFilter: true,
            valueOf: (r) => r.assignedTo,
            textCursor: true,
          ),
          UniversalListColumn<CadFactoryPlanningRow>(
            label: 'Needed by',
            flex: 10,
            hasFilter: true,
            valueOf: (r) => r.neededBy,
            textCursor: true,
          ),
          UniversalListColumn<CadFactoryPlanningRow>(
            label: 'Status',
            flex: 18,
            hasFilter: true,
            textAlign: TextAlign.right,
            headerAlign: TextAlign.right,
            valueOf: (r) => r.status,
            cellBuilder: (context, r) => _StatusDotCell(status: r.status),
          ),
        ],
      ),
    ),
    );
  }
}

class _CadConsumptionStageCard extends StatelessWidget {
  const _CadConsumptionStageCard();

  @override
  Widget build(BuildContext context) {
    return _DashboardSectionTableCard(
      title:
          'Consumption by stage — Costed → CCT approved → Actual (recent closed orders)',
      onViewAll: () => context.go('/dev/consumption-control/fabric-review'),
      child: _ResponsiveTableShell(
        minWidth: 920,
        child: UniversalTableWidget<CadConsumptionStageRow>(
        pageKey: 'cad_dashboard_consumption_stage',
        rows: MockCadDashboardData.consumptionByStage,
        rowHeight: 40,
        headerHeight: 38,
        columns: [
          UniversalListColumn<CadConsumptionStageRow>.serial(flex: 5),
          UniversalListColumn<CadConsumptionStageRow>(
            label: 'Order',
            flex: 11,
            hasFilter: true,
            valueOf: (r) => r.order,
            cellCursor: SystemMouseCursors.click,
            cellBuilder: (context, r) => _LinkText(text: r.order),
          ),
          UniversalListColumn<CadConsumptionStageRow>(
            label: 'Material',
            flex: 12,
            hasFilter: true,
            valueOf: (r) => r.material,
            textCursor: true,
          ),
          UniversalListColumn<CadConsumptionStageRow>(
            label: 'Costed',
            flex: 9,
            hasFilter: true,
            valueOf: (r) => r.costed,
            textCursor: true,
          ),
          UniversalListColumn<CadConsumptionStageRow>(
            label: 'CCT approved',
            flex: 10,
            hasFilter: true,
            valueOf: (r) => r.cctApproved,
            textCursor: true,
          ),
          UniversalListColumn<CadConsumptionStageRow>(
            label: 'Saving at approval',
            flex: 11,
            hasFilter: true,
            valueOf: (r) => r.savingAtApproval,
            textCursor: true,
          ),
          UniversalListColumn<CadConsumptionStageRow>(
            label: 'Actual used',
            flex: 9,
            hasFilter: true,
            valueOf: (r) => r.actualUsed,
            textCursor: true,
          ),
          UniversalListColumn<CadConsumptionStageRow>(
            label: 'Variance vs approved',
            flex: 12,
            hasFilter: true,
            valueOf: (r) => r.varianceVsApproved,
            cellBuilder: (context, r) => _VariancePill(
              text: r.varianceVsApproved,
              isNegativeGood: !r.isOverApproved,
            ),
          ),
          UniversalListColumn<CadConsumptionStageRow>(
            label: 'Marker eff.',
            flex: 9,
            hasFilter: true,
            valueOf: (r) => r.markerEff,
            textCursor: true,
          ),
          UniversalListColumn<CadConsumptionStageRow>(
            label: 'Root cause',
            flex: 11,
            hasFilter: true,
            valueOf: (r) => r.rootCause,
            textCursor: true,
          ),
        ],
      ),
    ),
    );
  }
}

/// Ensures wide multi-column tables stay readable on mobile/tablet by allowing
/// horizontal scrolling below [minWidth], while filling 100% width on desktop.
class _ResponsiveTableShell extends StatelessWidget {
  const _ResponsiveTableShell({required this.minWidth, required this.child});

  final double minWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final targetWidth = constraints.maxWidth < minWidth
            ? minWidth
            : constraints.maxWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: targetWidth, child: child),
        );
      },
    );
  }
}

class _DashboardCard extends StatelessWidget {
  const _DashboardCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _DashboardSectionTableCard extends StatelessWidget {
  const _DashboardSectionTableCard({
    required this.title,
    required this.onViewAll,
    required this.child,
  });

  final String title;
  final VoidCallback onViewAll;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return _DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: AppTextStyles.sectionTitle.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                _ViewAllButton(onTap: onViewAll),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          child,
        ],
      ),
    );
  }
}

class _TaskTabChip extends StatelessWidget {
  const _TaskTabChip({
    required this.label,
    required this.badge,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String badge;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF111827) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppTextStyles.tableData.copyWith(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? Colors.white : AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 6),
            if (badge.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ViewAllButton extends StatelessWidget {
  const _ViewAllButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'View All',
              style: AppTextStyles.tableData.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.arrow_forward,
              size: 14,
              color: AppColors.textPrimary,
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkText extends StatelessWidget {
  const _LinkText({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.tableData.copyWith(
        color: const Color(0xFF2563EB),
        fontWeight: FontWeight.w500,
        decoration: TextDecoration.underline,
        decorationColor: const Color(0xFF2563EB),
      ),
    );
  }
}

class _StyleThumbnailCell extends StatelessWidget {
  const _StyleThumbnailCell({required this.style});

  final String style;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Image.asset(
            'assets/images/shirt.png',
            width: 24,
            height: 24,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              width: 24,
              height: 24,
              color: const Color(0xFFF3F4F6),
              child: const Icon(Icons.checkroom, size: 14),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.tableData,
          ),
        ),
      ],
    );
  }
}

class _TwoLineCell extends StatelessWidget {
  const _TwoLineCell({required this.primary, required this.secondary});

  final String primary;
  final String secondary;

  @override
  Widget build(BuildContext context) {
    if (secondary.isEmpty) {
      return Text(
        primary,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.tableData,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          primary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.tableData,
        ),
        Text(
          secondary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.tableData.copyWith(
            fontSize: 11,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _StatusDotCell extends StatelessWidget {
  const _StatusDotCell({required this.status});

  final String status;

  Color _colorFor(String s) {
    final lower = s.toLowerCase();
    if (lower.contains('overdue') || lower.contains('over authority')) {
      return const Color(0xFFDC2626);
    }
    if (lower.contains('pending approval')) {
      return const Color(0xFFD97706);
    }
    if (lower.contains('awaiting merchant')) {
      return const Color(0xFFEA580C);
    }
    if (lower.contains('awaiting planning') || lower.contains('data received')) {
      return const Color(0xFF2563EB);
    }
    if (lower.contains('assigned')) {
      return const Color(0xFF16A34A);
    }
    return AppColors.textSecondary;
  }

  @override
  Widget build(BuildContext context) {
    final color = _colorFor(status);
    return SizedBox(
      width: double.infinity,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Flexible(
            child: Text(
              status,
              maxLines: 2,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.tableData.copyWith(
                color: color,
                fontWeight: FontWeight.w500,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ],
      ),
    );
  }
}

class _VariancePill extends StatelessWidget {
  const _VariancePill({required this.text, required this.isNegativeGood});

  final String text;
  final bool isNegativeGood;

  @override
  Widget build(BuildContext context) {
    final bg = isNegativeGood
        ? const Color(0xFF16A34A)
        : const Color(0xFFDC2626);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}
