import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../model/company/factory_model.dart';
import '../../../../model/sourcing/sourcing_models.dart';
import '../../../../models/active_bid_list_model.dart';
import '../../../../services/fetchapi.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/confirmation_popup.dart';
import '../../../../widgets/dropdown_button_widget.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/row_action_menu.dart';
import '../../../../widgets/search_widget.dart';
import '../../../../widgets/server_table/server_list.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../../../../widgets/live_refresh.dart';

/// The live bids of Launch Bidding (backend2 GET /bidding-events with status
/// live). A row opens the bid; the bin cancels it and puts its lines back in
/// the pool.
class ActiveBidsListPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const ActiveBidsListPage({super.key, this.api});

  @override
  State<ActiveBidsListPage> createState() => _ActiveBidsListPageState();
}

class _ActiveBidsListPageState extends State<ActiveBidsListPage>
    with LiveRefresh<ActiveBidsListPage> {
  static const _pageSize = 20;

  late final FetchApi _api = widget.api ?? FetchApi();

  static const _pageKey = 'active_bids_list';

  late final _source = ServerListSource<BiddingEvent>.fetchApi(
    _api,
    '/bidding-events/list',
    BiddingEvent.fromJson,
  );

  /// The search box and Factory pick, ANDed with the column filters.
  String _query = '';
  Set<int> _factoryIds = {};
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // The factories for the Factory filter (bids holding a line of a picked
  // factory are kept, on the server).
  List<Factory> _factories = const [];

  /// Bumped to make the table refetch its page.
  int _reload = 0;

  @override
  void initState() {
    super.initState();
    // Live (#1464): reload when these change on the server, or after a
    // reconnect.
    listenLive(
      resources: const {'bidding_event', 'bidding_offer', 'bidding_invite'},
      onChange: () => setState(() => _reload++),
    );
    _loadFactories();
  }

  /// What the server filters on besides the column filters.
  Map<String, String> get _params => {
    'status': biddingStatusLive,
    if (_factoryIds.isNotEmpty)
      'factory': [
        for (final f in _factories)
          if (_factoryIds.contains(f.id)) f.displayName,
      ].join(','),
  };

  Future<void> _loadFactories() async {
    try {
      final factories = await _api.fetchFactories();
      if (mounted) setState(() => _factories = factories);
    } catch (_) {
      // The filter just stays empty; the bids list itself is unaffected.
    }
  }

  void _snack(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  /// Closes the bid now (POST /bidding-events/:id/close): status becomes
  /// "closed" and end_at is set to the current time, so it leaves this list.
  Future<void> _closeEvent(BiddingEvent event) async {
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Are you sure you want to close this bid now?',
    );
    if (confirmed != true || !mounted) return;
    try {
      await _api.closeBiddingEvent(event.id);
      if (!mounted) return;
      _snack('Bid ${event.code} closed');
    } catch (e) {
      if (mounted) _snack('Could not close ${event.code}: $e');
    }
    if (mounted) setState(() => _reload++);
  }

  Future<void> _cancelEvent(BiddingEvent event) async {
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Are you sure you want to cancel this active bid?',
    );
    if (confirmed != true || !mounted) return;
    try {
      await _api.cancelBiddingEvent(event.id);
      if (!mounted) return;
      _snack('Bid cancelled');
    } catch (e) {
      if (mounted) _snack('Could not cancel ${event.code}: $e');
    }
    if (mounted) setState(() => _reload++);
  }

  /// Opens the bid's page: one for a single group / USN, one for several.
  /// The route carries the event id, so the page reloads its own details
  /// on a refresh or a shared link.
  void _openEvent(BiddingEvent event, int serial) {
    final bid = ActiveBidListItem.fromEvent(event, serial: serial);
    final route = bid.isMulti ? 'multi' : 'single-group';
    context.go('/dev/active-bids-list/$route/${event.id}');
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ActiveBidsListTopBar(
                factories: [
                  for (final factory in _factories)
                    MultiSelectOption(
                      id: factory.id,
                      label: factory.displayName,
                    ),
                ],
                searchController: _searchController,
                selectedFactoryIds: _factoryIds,
                onSearchChanged: (v) => setState(() => _query = v),
                onFactoriesApplied: (ids) => setState(() => _factoryIds = ids),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: Container(
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0x1A000000)),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        offset: Offset(0, 1),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The table draws the pager (TablePager).
                      Expanded(child: _buildBody(isLaptop)),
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

  Widget _buildBody(bool isLaptop) {
    final style = AppTextStyles.tableData.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w500,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF3E3E3E),
    );
    final headerStyle = AppTextStyles.tableHeader.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w500,
      height: 1.2,
      color: const Color(0xFF3E3E3E),
    );

    // The serial is only the row's SL, which the table draws itself.
    int serialOf(BiddingEvent event) => 0;
    ActiveBidListItem itemOf(BiddingEvent event) =>
        ActiveBidListItem.fromEvent(event, serial: serialOf(event));

    Widget text(String value, TextAlign align) => Text(
      value,
      style: style,
      textAlign: align,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    Widget date(String date, String time) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: Text(
            date,
            style: style.copyWith(height: 1),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 1),
        Flexible(
          child: Text(
            time,
            style: style.copyWith(fontSize: isLaptop ? 8 : 10, height: 1),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    UniversalListColumn<BiddingEvent> column(
      String label,
      int flex,
      String Function(BiddingEvent) value, {
      String? key,
      TextAlign align = TextAlign.left,
      Widget Function(BuildContext, BiddingEvent)? cell,
    }) => UniversalListColumn<BiddingEvent>(
      label: label,
      flex: flex,
      valueOf: value,
      filterKey: key,
      headerStyle: headerStyle,
      headerAlign: label == 'SL' || label == 'Action'
          ? TextAlign.center
          : TextAlign.left,
      textAlign: align,
      cellBuilder: cell ?? (context, event) => text(value(event), align),
    );

    // A paused bid ("Bid Off") is still live, so it stays in the list with
    // a tag beside its code.
    Widget pausedTag() => Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1DC),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFE59A2F)),
      ),
      child: Text(
        'Paused',
        style: style.copyWith(
          fontSize: isLaptop ? 8 : 10,
          color: const Color(0xFFB36E00),
        ),
      ),
    );

    final table = UniversalTableWidget<BiddingEvent>(
      pageKey: _pageKey,
      rows: const [],
      server: _source,
      serverParams: _params,
      serverSearch: _query,
      serverPageSize: _pageSize,
      serverReloadToken: _reload,
      exportName: 'Active Bids List',
      // "Clear filters" clears everything: the search box and the factory
      // ticks too (the table clears its column filters).
      onClearAllFilters: () {
        _searchController.clear();
        setState(() {
          _query = '';
          _factoryIds = {};
        });
      },
      onRowTap: (event) => _openEvent(event, serialOf(event)),
      pinHeader: true,
      rowHeight: isLaptop ? 36 : 44,
      headerHeight: isLaptop ? 40 : 48,
      columns: [
        // First column: centered. The table numbers the rows: across
        // pages, and from 01 for a filtered result.
        UniversalListColumn<BiddingEvent>.serial(
          flex: 4,
          headerStyle: headerStyle,
          headerAlign: TextAlign.center,
          cell: (context, value) => text(value, TextAlign.center),
        ),
        column(
          'Bid ID',
          10,
          (event) => event.code,
          key: 'code',
          align: TextAlign.left, // NEW
          cell: (context, event) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: InkWell(
                  onTap: () => _openEvent(event, serialOf(event)),
                  child: Text(
                    event.code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style.copyWith(
                      color: const Color(0xFF2084FF),
                      decoration: TextDecoration.underline,
                      decorationColor: const Color(0xFF2084FF),
                    ),
                  ),
                ),
              ),
              if (event.paused) pausedTag(),
            ],
          ),
        ),
        column(
          'Type',
          10,
          (event) => itemOf(event).type,
          key: 'groupLabel',
          align: TextAlign.left,
          cell: (context, event) => Text(
            itemOf(event).type,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(
              color: const Color(0xFF2084FF),
              decoration: TextDecoration.underline,
              decorationColor: const Color(0xFF2084FF),
            ),
          ),
        ),
        column(
          'Source Type',
          11,
          (event) => itemOf(event).sourceType,
          key: 'sourceType',
          align: TextAlign.left,
          cell: (context, event) {
            final value = itemOf(event).sourceType;
            final nominated = value.startsWith('Nomination');
            return Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: nominated
                  ? style.copyWith(
                      color: const Color(0xFF2084FF),
                      decoration: TextDecoration.underline,
                      decorationColor: const Color(0xFF2084FF),
                    )
                  : style,
            );
          },
        ),
        column(
          'Item Name',
          17,
          (event) => itemOf(event).itemName,
          key: 'item',
        ),
        column(
          'Invited\nSuppliers',
          9,
          (event) => event.inviteCount.toString().padLeft(2, '0'),
          key: 'inviteCount',
          align: TextAlign.left, // CHANGED: was center
        ),
        column(
          'Total\nResponded',
          9,
          (event) => event.offerCount.toString().padLeft(2, '0'),
          key: 'offerCount',
          align: TextAlign.left, // CHANGED: was center
        ),
        column(
          'Launch By',
          13,
          (event) => event.createdByName.isEmpty ? '–' : event.createdByName,
          key: 'createdByName',
          align: TextAlign.left, // NEW
        ),
        column(
          'Start Date &\nTime',
          12,
          key: 'startAt',
          (event) {
            final bid = itemOf(event);
            return '${bid.startDateLabel} ${bid.startTimeLabel}';
          },
          align: TextAlign.left, // NEW
          cell: (context, event) {
            final bid = itemOf(event);
            return date(bid.startDateLabel, bid.startTimeLabel);
          },
        ),
        column(
          'Completed Date &\nTime',
          12,
          key: 'endAt',
          (event) {
            final bid = itemOf(event);
            return '${bid.completedDateLabel} ${bid.completedTimeLabel}';
          },
          align: TextAlign.left, // NEW
          cell: (context, event) {
            final bid = itemOf(event);
            return date(bid.completedDateLabel, bid.completedTimeLabel);
          },
        ),
        column(
          'Duration',
          9,
          (event) =>
              '${event.biddingDays} day${event.biddingDays == 1 ? '' : 's'}',
          key: 'biddingDays',
          align: TextAlign.left, // CHANGED: was center
        ),
        // Last column: centered
        column(
          'Action',
          10,
          (_) => '',
          align: TextAlign.center,
          // The old red delete button, kept in code for reference:
          // DeleteIconButton(filled: true, onTap: () => _cancelEvent(event)),
          cell: (context, event) => RowActionMenuButton(
            items: [
              RowMenuItem(
                label: 'Bid Close',
                icon: Image.asset(
                  'assets/icons/delete_b.png',
                  width: 18,
                  height: 18,
                ),
                onTap: () => _closeEvent(event),
              ),
              RowMenuItem(
                label: 'Bid Cancel',
                icon: Image.asset(
                  'assets/icons/Cross circle.png',
                  width: 18,
                  height: 18,
                ),
                color: AppColors.logoutRed,
                onTap: () => _cancelEvent(event),
              ),
            ],
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1100) return table;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: 1100,
            height: constraints.maxHeight,
            child: table,
          ),
        );
      },
    );
  }
}

class ActiveBidsListTopBar extends StatefulWidget {
  const ActiveBidsListTopBar({
    super.key,
    this.factories = const [],
    this.onFactoriesApplied,
    this.onSearchChanged,
    this.searchController,
    this.selectedFactoryIds = const {},
  });

  final List<MultiSelectOption> factories;

  /// The page's search text and factory ticks, so its "Clear filters"
  /// empties what the bar shows.
  final TextEditingController? searchController;
  final Set<int> selectedFactoryIds;
  final ValueChanged<Set<int>>? onFactoriesApplied;
  final ValueChanged<String>? onSearchChanged;

  @override
  State<ActiveBidsListTopBar> createState() => _ActiveBidsListTopBarState();
}

class _ActiveBidsListTopBarState extends State<ActiveBidsListTopBar> {
  Set<int> get _factoryIds => widget.selectedFactoryIds;

  String get _factoryLabel {
    if (_factoryIds.isEmpty) return 'Factory';
    if (_factoryIds.length == 1) {
      for (final factory in widget.factories) {
        if (factory.id == _factoryIds.first) return factory.label;
      }
    }
    return '${_factoryIds.length} Factories';
  }

  @override
  Widget build(BuildContext context) {
    const identity = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HeaderTitle(title: 'Active Bids List'),
        SizedBox(height: 4),
        Breadcrumb(
          crumbs: ['Dashboard', 'Active Bids List'],
          routes: ['/dev/dashboard', null],
        ),
      ],
    );

    final factoryButton = MultiSelectDropdownButton(
      key: const ValueKey('active-bids-factory-filter'),
      label: _factoryLabel,
      options: widget.factories,
      selected: _factoryIds,
      searchHint: 'Search factories',
      onApply: (ids) => widget.onFactoriesApplied?.call(Set.of(ids)),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isLaptop = Responsive.isLaptop(context);
        final searchWidth = isLaptop ? 280.0 : 438.0;
        if (constraints.maxWidth < searchWidth + 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Expanded(child: identity),
                  NotificationIconButton(),
                  SizedBox(width: 8),
                  ChatIconButton(),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SearchWidget(
                      hintText: 'Search now',
                      width: double.infinity,
                      controller: widget.searchController,
                      onChanged: widget.onSearchChanged,
                    ),
                  ),
                  const SizedBox(width: 12),
                  factoryButton,
                ],
              ),
            ],
          );
        }
        return Row(
          children: [
            const Expanded(child: identity),
            SearchWidget(
              hintText: 'Search now',
              width: searchWidth,
              controller: widget.searchController,
              onChanged: widget.onSearchChanged,
            ),
            const SizedBox(width: 16),
            factoryButton,
            const SizedBox(width: 16),
            const NotificationIconButton(),
            const SizedBox(width: 8),
            const ChatIconButton(),
          ],
        );
      },
    );
  }
}
