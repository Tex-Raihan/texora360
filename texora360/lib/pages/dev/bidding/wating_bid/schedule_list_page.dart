import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../../model/sourcing/sourcing_models.dart';
import '../../../../services/fetchapi.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/confirmation_popup.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/search_widget.dart';
import '../../../../widgets/server_table/server_list.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../../items_groups/launch_bidding_form.dart' show formatBiddingDate;
import 'waiting_bid_tabs.dart';
import '../../../../widgets/live_refresh.dart';

/// The scheduled bids of Launch Bidding (backend2 GET /bidding-events with
/// status scheduled). A row opens the bid; the bin cancels the schedule and
/// puts its lines back in the pool.
class ScheduleListPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const ScheduleListPage({super.key, this.api});

  @override
  State<ScheduleListPage> createState() => _ScheduleListPageState();
}

class _ScheduleListPageState extends State<ScheduleListPage>
    with LiveRefresh<ScheduleListPage> {
  static const _pageSize = 25;

  late final FetchApi _api = widget.api ?? FetchApi();

  static const _pageKey = 'bidding_schedule_list';

  late final _source = ServerListSource<BiddingEvent>.fetchApi(
    _api,
    '/bidding-events/list',
    BiddingEvent.fromJson,
  );

  /// Kept when the user opens a bid and comes Back.
  late String _query = ServerListStore.savedSearch(_pageKey);
  late final _searchController = TextEditingController(text: _query);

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
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _snack(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  Future<void> _cancelEvent(BiddingEvent event) async {
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Cancel this scheduled bid?',
    );
    if (confirmed != true || !mounted) return;
    try {
      await _api.cancelBiddingEvent(event.id);
      if (!mounted) return;
      _snack('Schedule cancelled');
    } catch (e) {
      if (mounted) _snack('Could not cancel ${event.code}: $e');
    }
    if (mounted) setState(() => _reload++);
  }

  /// Opens the bid on the Launch Bidding page it was scheduled from.
  void _openEvent(BiddingEvent event) {
    context.go('/dev/launch-bidding?source=${event.source}&event=${event.id}');
  }

  static String _sourceLabel(String source) =>
      source == biddingSourceItemGroups ? "Item's Groups" : 'USN Pool';

  /// "10:58 AM".
  static String _timeLabel(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    return '${hour.toString().padLeft(2, '0')}:$minute '
        '${d.hour < 12 ? 'AM' : 'PM'}';
  }

  /// When the bid closes: the end the backend sent, or the start plus the
  /// timeline.
  static DateTime? _endOf(BiddingEvent event) =>
      event.endAt ?? event.startAt?.add(Duration(days: event.biddingDays));

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: isLaptop
              ? Responsive.pagePadding(context)
              : const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(isLaptop),
              const SizedBox(height: 20),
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

  Widget _buildHeader(bool isLaptop) {
    const crumbs = ['Dashboard', 'Waiting Price Bidding', 'Schedule List'];
    const routes = <String?>['/dev/dashboard', '/dev/waiting-price-bidding'];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Schedule List',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              const Breadcrumb(crumbs: crumbs, routes: routes),
            ],
          )
        : const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Schedule List'),
              Breadcrumb(crumbs: crumbs, routes: routes),
            ],
          );

    // The Item Name / Category dropdowns are left out: the API cannot filter
    // by them yet.
    final actions = Row(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const WaitingBidTabs(selected: WaitingBidTab.schedule),
        const SizedBox(width: 10),
        Flexible(
          child: SearchWidget(
            width: 438,
            controller: _searchController,
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        const SizedBox(width: 10),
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

  Widget _buildBody(bool isLaptop) {
    final cellStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontWeight: FontWeight.w500,
      fontSize: 14,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF2F2F2F),
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);

    UniversalListColumn<BiddingEvent> column(
      String label,
      int flex,
      String Function(BiddingEvent event) value, {
      String? key,
    }) => UniversalListColumn<BiddingEvent>(
      label: label,
      flex: flex,
      textAlign: TextAlign.center,
      headerStyle: headerStyle,
      // Every data column filters and sorts on the server (B5).
      filterKey: key,
      valueOf: value,
      cellBuilder: (context, event) => Text(
        value(event),
        style: cellStyle,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    // Date over a smaller time line, as in the design.
    UniversalListColumn<BiddingEvent> dateTimeColumn(
      String label,
      int flex,
      DateTime? Function(BiddingEvent event) at, {
      String? key,
    }) => UniversalListColumn<BiddingEvent>(
      label: label,
      flex: flex,
      textAlign: TextAlign.center,
      headerStyle: headerStyle,
      filterKey: key,
      valueOf: (event) {
        final d = at(event);
        return d == null ? '–' : formatBiddingDate(d);
      },
      cellBuilder: (context, event) {
        final d = at(event);
        if (d == null) {
          return Text('–', style: cellStyle, textAlign: TextAlign.center);
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatBiddingDate(d),
              style: cellStyle,
              textAlign: TextAlign.center,
            ),
            Text(
              _timeLabel(d),
              style: cellStyle.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w400,
                color: const Color(0xFF707070),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        );
      },
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<BiddingEvent>(
        pageKey: _pageKey,
        onRowTap: _openEvent,
        rows: const [],
        pinHeader: true,
        server: _source,
        serverParams: const {'status': biddingStatusScheduled},
        serverSearch: _query,
        serverPageSize: _pageSize,
        serverReloadToken: _reload,
        exportName: 'Schedule List',
        onClearAllFilters: () => setState(() {
          _query = '';
          _searchController.clear();
        }),
        columns: [
          // The table numbers the rows: across pages, and from 1 for a
          // filtered result.
          UniversalListColumn<BiddingEvent>.serial(
            flex: 4,
            headerStyle: headerStyle,
            format: (n) => '$n',
            cell: (context, text) => Text(
              text,
              style: cellStyle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          column('Bid ID', 10, (event) => event.code, key: 'code'),
          column(
            'Source',
            12,
            (event) => _sourceLabel(event.source),
            key: 'source',
          ),
          column(
            'No. of USN',
            10,
            (event) => '${event.lineCount}',
            key: 'lineCount',
          ),
          dateTimeColumn(
            'Bid Start Date',
            14,
            (event) => event.startAt,
            key: 'startAt',
          ),
          dateTimeColumn('Bid End Date', 14, _endOf, key: 'endAt'),
          column(
            'Duration',
            10,
            (event) =>
                '${event.biddingDays} day${event.biddingDays == 1 ? '' : 's'}',
            key: 'biddingDays',
          ),
          UniversalListColumn<BiddingEvent>(
            label: 'Action',
            flex: 6,
            textAlign: TextAlign.center,
            headerStyle: headerStyle,
            valueOf: (event) => '',
            cellBuilder: (context, event) => DeleteIconButton(
              filled: true,
              onTap: () => _cancelEvent(event),
            ),
          ),
        ],
      ),
    );
  }
}
