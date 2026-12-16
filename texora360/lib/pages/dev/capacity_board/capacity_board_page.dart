import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:texora360/widgets/clear_filters_button.dart';
import 'package:texora360/widgets/dropdown_button_widget.dart';
import 'package:texora360/widgets/monthly_projection_chart.dart';
import 'package:texora360/widgets/monthly_status_widget.dart';
import 'package:texora360/widgets/performance_overview_widget.dart';
import 'package:texora360/widgets/period_picker_widget.dart';
import 'package:texora360/widgets/stat_card_widget.dart';
import 'package:texora360/widgets/quarterly_capacity_chart.dart';
import 'package:texora360/widgets/capacity_heatmap_widget.dart';
import 'package:texora360/widgets/capacity_summary_widget.dart';
import 'package:texora360/widgets/toggle_button_widget.dart';
import '../../../model/capacity_board/capacity_board_model.dart';
import '../../../models/chart_data_model.dart';
import '../../../models/quarter_capacity_model.dart';
import '../../../providers/app_state_provider.dart';
import '../../../services/fetchapi.dart';
import '../../../services/table_filter_store.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/daily_loading_chart_widgets.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import 'capacity_board_view_data.dart';

/// The Capacity Board dashboard — every figure comes from backend2's
/// GET /capacity-board (calculated in backend2/models/capacity_formulas.go);
/// this page only fetches, formats and displays it.
///
/// Filters: unit (MIN/QTY), factories, buyers, fiscal year (April start),
/// and optionally fiscal quarters or months. Factory, buyer, quarter and
/// month are multi-select; none picked = all. Quarters/months narrow the KPI
/// cards, the Performance Overview and the breakdowns' totals (any month
/// picked wins over the quarters); the tables/charts always show the whole
/// year. A buyer filter narrows the bookings only — capacity stays the
/// factories'. Each filter combination is one request, cached, so going
/// back to one already seen is instant. The selection is saved
/// (TableFilterStore) and restored on every visit until the user presses
/// Clear filters.
class CapacityBoardPage extends StatefulWidget {
  /// Injectable for tests; defaults to a real [FetchApi].
  final FetchApi? fetchApi;

  const CapacityBoardPage({super.key, this.fetchApi});

  @override
  State<CapacityBoardPage> createState() => _CapacityBoardPageState();
}

class _CapacityBoardPageState extends State<CapacityBoardPage> {
  /// TableFilterStore key for this page's saved filters.
  static const String _filtersKey = 'capacity_board';

  late final FetchApi _api = widget.fetchApi ?? FetchApi();

  String _selectedUnit = 'MIN';

  // Filters; an empty set = not filtered. A null year lets the backend pick
  // the fiscal year containing today; the response's year is then used
  // from there on. [_yearChosen]: the user picked the year (only then is it
  // saved).
  Set<int> _factoryIds = {};
  Set<int> _buyerIds = {};
  int? _year;
  bool _yearChosen = false;
  Set<int> _quarters = {};
  Set<int> _months = {};

  /// Fetched boards by [_keyFor] of their filters.
  final Map<String, CapacityBoard> _boards = {};

  /// The fiscal year the backend picked when asked with no year (today's).
  int? _defaultYear;

  List<CapacityBoardFactory> _factories = const [];
  List<CapacityBoardBuyer> _buyers = const [];

  /// What's on screen — kept while another board loads, so the page shows
  /// the old figures under a progress bar rather than a blank.
  CapacityBoard? _shownBoard;

  bool _loading = false;
  String? _loadingKey;
  String? _error;

  // Guards against an older, slower response overwriting a newer one when
  // the filters change quickly.
  int _requestSeq = 0;

  CapacityUnit get _unit =>
      _selectedUnit == 'QTY' ? CapacityUnit.qty : CapacityUnit.minutes;

  @override
  void initState() {
    super.initState();
    _restoreFilters();
    _load();
  }

  // ── Saved filters ──

  void _restoreFilters() {
    final saved = TableFilterStore.getPageFilters(_filtersKey);
    // A list under [key]; older saves held one int under [legacy].
    Set<int> setOf(String key, String legacy) {
      final v = saved[key];
      if (v is List) return {...v.whereType<num>().map((e) => e.toInt())};
      final old = saved[legacy];
      return old is num ? {old.toInt()} : {};
    }

    if (saved['unit'] == 'QTY') _selectedUnit = 'QTY';
    _factoryIds = setOf('factoryIds', 'factoryId');
    _buyerIds = setOf('buyerIds', 'buyerId');
    _year = (saved['year'] as num?)?.toInt();
    _yearChosen = _year != null;
    _quarters = setOf('quarters', 'quarter');
    _months = setOf('months', 'month');
  }

  void _saveFilters() {
    List<int> sorted(Set<int> s) => s.toList()..sort();
    TableFilterStore.setPageFilters(_filtersKey, {
      'unit': _selectedUnit,
      if (_factoryIds.isNotEmpty) 'factoryIds': sorted(_factoryIds),
      if (_buyerIds.isNotEmpty) 'buyerIds': sorted(_buyerIds),
      if (_yearChosen && _year != null) 'year': _year,
      if (_quarters.isNotEmpty) 'quarters': sorted(_quarters),
      if (_months.isNotEmpty) 'months': sorted(_months),
    });
  }

  // ── Loading ──

  /// The cache key of the current filters for fiscal year [year].
  String _keyFor(int? year) {
    String s(Set<int> v) => (v.toList()..sort()).join(',');
    return 'y=$year|f=${s(_factoryIds)}|b=${s(_buyerIds)}'
        '|q=${s(_quarters)}|m=${s(_months)}';
  }

  /// Shows the board for the current filters — from the cache, or fetched.
  Future<void> _load() async {
    final key = _keyFor(_year);
    final cached = _boards[key];
    if (cached != null) {
      // A still-running request for other filters must no longer replace
      // this board when it lands.
      setState(() {
        _requestSeq++;
        _loading = false;
        _loadingKey = null;
        _error = null;
        _shownBoard = cached;
      });
      return;
    }
    if (_loading && _loadingKey == key) return;

    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _loadingKey = key;
      _error = null;
    });
    try {
      final board = await _api.fetchCapacityBoard(
        year: _year,
        factoryIds: _factoryIds,
        buyerIds: _buyerIds,
        quarters: _quarters,
        months: _months,
      );
      if (!mounted) return;
      final year = board.filters.year;
      if (_year == null) _defaultYear = year;
      _boards[key] = board; // worth keeping even if no longer wanted
      _boards[_keyFor(year)] = board;
      if (seq != _requestSeq) return;

      // Saved buyers with no booking in this year: drop them and reload.
      final buyerIds = {for (final b in board.buyers) b.id};
      final staleBuyers = _buyerIds.difference(buyerIds);
      setState(() {
        _year = year;
        _factories = board.factories;
        _buyers = board.buyers;
        _loading = false;
        _loadingKey = null;
        _shownBoard = board;
        _buyerIds = _buyerIds.difference(staleBuyers);
      });
      if (staleBuyers.isNotEmpty) {
        _saveFilters();
        _load();
      }
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      // A saved factory that's since been deleted: back to all factories.
      if (e is CapacityBoardApiException &&
          e.code == 'factory_not_found' &&
          _factoryIds.isNotEmpty) {
        setState(() {
          _loading = false;
          _loadingKey = null;
          _factoryIds = {};
        });
        _saveFilters();
        _load();
        return;
      }
      setState(() {
        _loading = false;
        _loadingKey = null;
        _error = e is CapacityBoardApiException
            ? e.message
            : 'Could not load the capacity board. Is the backend running?';
      });
    }
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  // ── Filter changes ──

  void _onUnitChanged(String unit) {
    setState(() => _selectedUnit = unit);
    _saveFilters();
  }

  void _onFactoriesApplied(Set<int> ids) {
    if (setEquals(ids, _factoryIds)) return;
    setState(() => _factoryIds = ids);
    _saveFilters();
    _load();
  }

  void _onBuyersApplied(Set<int> ids) {
    if (setEquals(ids, _buyerIds)) return;
    setState(() => _buyerIds = ids);
    _saveFilters();
    _load();
  }

  void _onPeriodApplied(MultiPeriodSelection p) {
    setState(() {
      _year = p.year;
      _yearChosen = true;
      _quarters = p.quarters;
      _months = p.months;
    });
    _saveFilters();
    _load();
  }

  void _onClearFilters() {
    TableFilterStore.clearPageFilters(_filtersKey);
    setState(() {
      _selectedUnit = 'MIN';
      _factoryIds = {};
      _buyerIds = {};
      _year = _defaultYear;
      _yearChosen = false;
      _quarters = {};
      _months = {};
    });
    _load();
  }

  String get _factoryLabel {
    if (_factoryIds.isEmpty) return 'Factory';
    if (_factoryIds.length == 1) {
      for (final f in _factories) {
        if (f.id == _factoryIds.first) return f.name;
      }
      return '1 Factory';
    }
    return '${_factoryIds.length} Factories';
  }

  String get _buyerLabel {
    if (_buyerIds.isEmpty) return 'Buyer';
    if (_buyerIds.length == 1) {
      for (final b in _buyers) {
        if (b.id == _buyerIds.first) return b.name;
      }
      return '1 Buyer';
    }
    return '${_buyerIds.length} Buyers';
  }

  String get _periodLabel {
    final year = _year;
    if (year == null) return 'Select Year';
    final fy = fiscalYearLabel(year);
    if (_months.isNotEmpty) {
      // Fiscal order: Apr … Mar.
      final months = _months.toList()
        ..sort((a, b) => ((a + 8) % 12).compareTo((b + 8) % 12));
      if (months.length == 1) {
        final m = months.single;
        return '${monthName(m)} ${m < 4 ? year + 1 : year}';
      }
      final names = months.length <= 3
          ? months.map(monthName).join(', ')
          : '${months.length} months';
      return '$fy · $names';
    }
    if (_quarters.isNotEmpty) {
      final quarters = _quarters.toList()..sort();
      return '$fy · ${quarters.map((q) => 'Q$q').join(', ')}';
    }
    return fy;
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AppStateProvider>();

    final board = _shownBoard;
    final padding = Responsive.pagePadding(context);
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final sectionGap = isLaptop ? 8.0 : 16.0;

    return PageLayout(
      content: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Sticky top bar (does not scroll) ──
            Padding(
              padding: EdgeInsets.only(
                left: padding.horizontal / 2,
                right: padding.horizontal / 2,
                top: padding.vertical / 2,
                bottom: 8,
              ),
              child: _TopBar(
                selectedUnit: _selectedUnit,
                onUnitChanged: _onUnitChanged,
                factories: _factories,
                factoryIds: _factoryIds,
                factoryLabel: _factoryLabel,
                onFactoriesApplied: _onFactoriesApplied,
                buyers: _buyers,
                buyerIds: _buyerIds,
                buyerLabel: _buyerLabel,
                onBuyersApplied: _onBuyersApplied,
                periodLabel: _periodLabel,
                year: _year,
                quarters: _quarters,
                months: _months,
                onPeriodApplied: _onPeriodApplied,
                onClearFilters: _onClearFilters,
              ),
            ),

            // Thin progress bar while a refresh is in flight over old data.
            SizedBox(
              height: 3,
              child: _loading && board != null
                  ? const LinearProgressIndicator(minHeight: 3)
                  : null,
            ),

            // ── Scrollable body ──
            Expanded(
              child: board == null
                  ? _FirstLoadState(
                      loading: _loading,
                      error: _error,
                      onRetry: _retry,
                    )
                  : SingleChildScrollView(
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: padding.horizontal / 2,
                          right: padding.horizontal / 2,
                          bottom: padding.vertical / 2,
                          top: 17,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_error != null) ...[
                              _ErrorBanner(message: _error!, onRetry: _retry),
                              SizedBox(height: sectionGap),
                            ],
                            if (board.unmatchedBookings > 0) ...[
                              _UnmatchedNotice(count: board.unmatchedBookings),
                              SizedBox(height: sectionGap),
                            ],
                            _StatCardsRow(cards: statCards(board.kpis, _unit)),
                            SizedBox(height: sectionGap),
                            _ChartsRow(
                              chartData: chartData(board, _unit),
                              quarterData: quarterData(board, _unit),
                            ),
                            SizedBox(height: sectionGap),
                            _CapacitySummarySection(
                              board: board,
                              selectedUnit: _unit == CapacityUnit.qty
                                  ? 'QTY'
                                  : 'Minutes',
                            ),
                            SizedBox(height: sectionGap),
                            // NEW: "Daily loading · from Line Planning
                            // Board" section (it was missing from the page).
                            DailyLoadingChart(
                              data: dailyLoadingData(board),
                              onOpenBoard: () {
                                // TODO: open the Line Planning Board page.
                              },
                              onPickDate: () {
                                // TODO: let the user choose the month.
                              },
                            ),
                            SizedBox(height: sectionGap),
                            PerformanceOverviewWidget(
                              metrics: performanceMetrics(board),
                            ),
                            SizedBox(height: sectionGap),
                            MonthlyStatusWidget(
                              title: 'Buyer Wise Status',
                              labelColumnTitle: 'Buyer',
                              monthLabels: fiscalMonthLabels(board),
                              rows: breakdownRows(board, board.buyerWise, 'QTY'),
                              grandTotal: breakdownGrandTotal(board, board.buyerWise, 'QTY'),
                              statusFilters: CapacityBookingStatus.values,
                              // The All / Confirmed / Projection tab picks
                              // which breakdown the rows come from.
                              rowsFor: (u, status) => breakdownRows(
                                board,
                                board.buyerWiseFor(status),
                                u,
                              ),
                              grandTotalFor: (u, status) => breakdownGrandTotal(
                                board,
                                board.buyerWiseFor(status),
                                u,
                              ),
                            ),
                            SizedBox(height: sectionGap),
                            MonthlyStatusWidget(
                              title: 'Product Category wise Status',
                              labelColumnTitle: 'Product Category',
                              monthLabels: fiscalMonthLabels(board),
                              rows: breakdownRows(board, board.categoryWise, 'QTY'),
                              grandTotal: breakdownGrandTotal(board, board.categoryWise, 'QTY'),
                              statusFilters: CapacityBookingStatus.values,
                              // The All / Confirmed / Projection tab picks
                              // which breakdown the rows come from.
                              rowsFor: (u, status) => breakdownRows(
                                board,
                                board.categoryWiseFor(status),
                                u,
                              ),
                              grandTotalFor: (u, status) => breakdownGrandTotal(
                                board,
                                board.categoryWiseFor(status),
                                u,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Before the first successful load: a spinner, or the error with Retry.
class _FirstLoadState extends StatelessWidget {
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  const _FirstLoadState({
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    if (loading || error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: _ErrorBanner(message: error!, onRetry: onRetry),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorBanner({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F0),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFFC9C4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFDC2626), size: 20),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.textPrimary),
            ),
          ),
          const SizedBox(width: 12),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// Orders/projections whose factory name matches no factory can't be placed
/// against any capacity, so the backend leaves them out — say so.
class _UnmatchedNotice extends StatelessWidget {
  final int count;

  const _UnmatchedNotice({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFFE08A)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: Color(0xFFB7791F), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$count order${count == 1 ? '' : 's'} in this year '
              '${count == 1 ? 'has a factory name' : 'have factory names'} that '
              "don't match any factory, so ${count == 1 ? "it isn't" : "they aren't"} "
              'counted. Use the factory\'s short or full name on the Order Book / '
              'Order Projection.',
              style: const TextStyle(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatefulWidget {
  final String selectedUnit;
  final ValueChanged<String> onUnitChanged;
  final List<CapacityBoardFactory> factories;
  final Set<int> factoryIds;
  final String factoryLabel;
  final ValueChanged<Set<int>> onFactoriesApplied;
  final List<CapacityBoardBuyer> buyers;
  final Set<int> buyerIds;
  final String buyerLabel;
  final ValueChanged<Set<int>> onBuyersApplied;
  final String periodLabel;
  final int? year;
  final Set<int> quarters;
  final Set<int> months;
  final ValueChanged<MultiPeriodSelection> onPeriodApplied;
  final VoidCallback onClearFilters;

  const _TopBar({
    required this.selectedUnit,
    required this.onUnitChanged,
    required this.factories,
    required this.factoryIds,
    required this.factoryLabel,
    required this.onFactoriesApplied,
    required this.buyers,
    required this.buyerIds,
    required this.buyerLabel,
    required this.onBuyersApplied,
    required this.periodLabel,
    required this.year,
    required this.quarters,
    required this.months,
    required this.onPeriodApplied,
    required this.onClearFilters,
  });

  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> {
  final GlobalKey _yearButtonKey = GlobalKey();
  OverlayEntry? _yearPopupEntry;

  void _closeYearPopup() {
    _yearPopupEntry?.remove();
    _yearPopupEntry = null;
  }

  void _showYearPopup() {
    _closeYearPopup();

    final buttonContext = _yearButtonKey.currentContext;
    if (buttonContext == null) return;

    final buttonBox = buttonContext.findRenderObject() as RenderBox;
    final buttonPosition = buttonBox.localToGlobal(Offset.zero);
    final buttonSize = buttonBox.size;
    final screenWidth = MediaQuery.sizeOf(context).width;

    const pageMargin = 24.0;
    final popupWidth = (screenWidth - pageMargin * 2).clamp(0.0, 375.0);

    _yearPopupEntry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _closeYearPopup,
            ),
          ),
          Positioned(
            top: buttonPosition.dy + buttonSize.height + 4,
            right: pageMargin,
            child: SizedBox(
              width: popupWidth,
              child: CustomDateSelectorPopup(
                anchored: true,
                width: popupWidth,
                fiscalYearStartMonth: 4,
                initialYear: widget.year,
                initialSelectedQuarter: null,
                multiSelect: true,
                initialQuarters: widget.quarters,
                initialMonths: widget.months,
                onMultiPeriodApplied: (p) {
                  _closeYearPopup();
                  widget.onPeriodApplied(p);
                },
                onDismiss: _closeYearPopup,
              ),
            ),
          ),
        ],
      ),
    );

    Overlay.of(context).insert(_yearPopupEntry!);
  }

  @override
  void dispose() {
    _closeYearPopup();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 900;
        final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
        final actionGap = isLaptop ? 8.0 : 10.0;
        final iconGap = isLaptop ? 6.0 : 10.0;

        final titleColumn = const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            HeaderTitle(title: 'Capacity Board'),
            SizedBox(height: 4),
            Breadcrumb(crumbs: ['Dashboard', 'Capacity Board']),
          ],
        );

        final actionItems = [
          UnitToggleButton(
            options: const ['MIN', 'QTY'],
            selected: widget.selectedUnit,
            onChanged: widget.onUnitChanged,
          ),

          MultiSelectDropdownButton(
            key: const ValueKey('capacity-board-factory-filter'),
            label: widget.factoryLabel,
            options: [
              for (final f in widget.factories)
                MultiSelectOption(id: f.id, label: f.name),
            ],
            selected: widget.factoryIds,
            searchHint: 'Search factories',
            onApply: widget.onFactoriesApplied,
          ),
          MultiSelectDropdownButton(
            key: const ValueKey('capacity-board-buyer-filter'),
            label: widget.buyerLabel,
            options: [
              for (final b in widget.buyers)
                MultiSelectOption(id: b.id, label: b.name),
            ],
            selected: widget.buyerIds,
            searchHint: 'Search buyers',
            onApply: widget.onBuyersApplied,
          ),
          SizedBox(
            height: isLaptop ? 37 : 46,
            child: SecondaryButton(
              key: _yearButtonKey,
              label: widget.periodLabel,
              expandForText: true,
              fontSize: isLaptop ? 12 : 14,
              borderRadius: isLaptop ? 4 : 6,
              fontWeight: FontWeight.w600,
              iconSize: isLaptop ? 12 : 16,
              iconLeading: false,
              padding: isLaptop
                  ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                  : null,
              iconWidget: ColorFiltered(
                colorFilter: const ColorFilter.mode(
                  Color(0xFF2F2F2F),
                  BlendMode.srcIn,
                ),
                child: Image.asset(
                  'assets/icons/calander.png',
                  width: isLaptop ? 12 : 16,
                  height: isLaptop ? 12 : 16,
                ),
              ),
              onPressed: _showYearPopup,
            ),
          ),

          ClearFiltersButton(
            onPressed: () {
              _closeYearPopup();
              widget.onClearFilters();
            },
          ),
        ];

        if (isMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: titleColumn),
                  SizedBox(width: actionGap),
                  const NotificationIconButton(),
                  SizedBox(width: iconGap),
                  const ChatIconButton(),
                ],
              ),

              SizedBox(height: isLaptop ? 12 : 16),

              Wrap(
                spacing: actionGap,
                runSpacing: actionGap,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actionItems,
              ),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            titleColumn,

            const Spacer(),

            Wrap(
              spacing: actionGap,
              runSpacing: actionGap,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ...actionItems,
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    NotificationIconButton(),
                    SizedBox(width: 4),
                    ChatIconButton(),
                  ],
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _ChartsRow extends StatelessWidget {
  final List<ChartData> chartData;
  final List<QuarterCapacityData> quarterData;

  const _ChartsRow({required this.chartData, required this.quarterData});

  @override
  Widget build(BuildContext context) {
    final monthly = MonthlyProjectionChart(data: chartData);
    final quarterly = QuarterlyCapacityChart(data: quarterData);

    final deviceType = Responsive.getDeviceType(context);
    final isLaptop = deviceType == DeviceType.laptop;

    final gap = isLaptop ? 8.0 : 16.0;

    // Only mobile/tablet stack. Laptop + desktop = side-by-side.
    if (deviceType == DeviceType.mobile || deviceType == DeviceType.tablet) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          monthly,
          SizedBox(height: gap),
          quarterly,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: monthly),
        SizedBox(width: gap),
        Expanded(child: quarterly),
      ],
    );
  }
}

class _StatCardsRow extends StatelessWidget {
  final List<CapacityStatCard> cards;

  const _StatCardsRow({required this.cards});

  static const double _spacing = 16;

  @override
  Widget build(BuildContext context) {
    final widgets = [
      for (final c in cards)
        StatCardWidget(
          label: c.label,
          value: c.value,
          unit: c.unit,
          trendPercent: c.trend,
          trendPositive: c.trendPositive,
          showFullTrendLabel: c.trend != null,
        ),
    ];

    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final spacing = isLaptop ? 8.0 : _spacing;

    final columns = switch (Responsive.getDeviceType(context)) {
      DeviceType.mobile => 2,
      DeviceType.tablet || DeviceType.laptop => 3,
      DeviceType.desktop => widgets.length,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final card in widgets) SizedBox(width: itemWidth, child: card),
          ],
        );
      },
    );
  }
}

class _CapacitySummarySection extends StatelessWidget {
  final CapacityBoard board;
  final String selectedUnit;

  const _CapacitySummarySection({
    required this.board,
    required this.selectedUnit,
  });

  @override
  Widget build(BuildContext context) {
    final summaryData = summaryRows(board, selectedUnit);
    final summary = CapacitySummaryWidget(
      data: summaryData,
      selectedUnit: selectedUnit,
      rowsForUnit: (unit) => summaryRows(board, unit),
      // OLD (design shows the short form "vs last FY 25"):
      // vsLastYearLabel: 'vs last FY ${board.filters.year - 1}',
      vsLastYearLabel: 'vs last ${fiscalYearShort(board.filters.year - 1)}',
    );
    final heatmap = CapacityHeatmapWidget(
      months: heatmapMonths(board),
      rows: heatmapRows(board),
    );

    final deviceType = Responsive.getDeviceType(context);
    final isLaptop = deviceType == DeviceType.laptop;

    // Only mobile and tablet stack. Laptop and desktop stay side-by-side
    // in a single row.
    final isStacked =
        deviceType == DeviceType.mobile || deviceType == DeviceType.tablet;

    // Laptop uses an 8px gap, desktop keeps the original 16px.
    final gap = isLaptop ? 8.0 : 16.0;

    Widget shadowContainer(Widget child) {
      return Container(
        decoration: BoxDecoration(
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              offset: Offset(0, 2),
              blurRadius: 6,
            ),
          ],
        ),
        child: child,
      );
    }

    if (isStacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          shadowContainer(summary),
          SizedBox(height: gap),
          shadowContainer(heatmap),
        ],
      );
    }

    final cardHeight = isLaptop
        ? 105.0 + (summaryData.length * 31)
        : 124.0 + (summaryData.length * 41);

    return SizedBox(
      height: cardHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 3, child: shadowContainer(summary)),
          SizedBox(width: gap),
          Expanded(flex: 2, child: shadowContainer(heatmap)),
        ],
      ),
    );
  }
}