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
import '../../items_groups/add_item_popups.dart';
import '../../items_groups/launch_bidding_form.dart' show formatBiddingDate;
import 'waiting_bid_tabs.dart';
import '../../../../widgets/live_refresh.dart';

/// The saved drafts of Launch Bidding (backend2 GET /bidding-events with
/// status draft). A row opens its draft for editing; the bin deletes it and
/// puts its lines back in the pool.
class BidDraftListPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const BidDraftListPage({super.key, this.api});

  @override
  State<BidDraftListPage> createState() => _BidDraftListPageState();
}

class _BidDraftListPageState extends State<BidDraftListPage>
    with LiveRefresh<BidDraftListPage> {
  static const _pageSize = 25;

  late final FetchApi _api = widget.api ?? FetchApi();

  static const _pageKey = 'bidding_draft_list';

  late final _source = ServerListSource<BiddingEvent>.fetchApi(
    _api,
    '/bidding-events/list',
    BiddingEvent.fromJson,
  );

  /// Kept when the user opens a draft and comes Back.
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

  Future<void> _deleteEvent(BiddingEvent event) async {
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Are you sure you want to delete ${event.code}?',
    );
    if (confirmed != true || !mounted) return;
    try {
      await _api.deleteBiddingEvent(event.id);
      if (!mounted) return;
      _snack('Draft deleted');
    } catch (e) {
      if (mounted) _snack('Could not delete ${event.code}: $e');
    }
    if (mounted) setState(() => _reload++);
  }

  /// Opens the draft on the Launch Bidding page it was saved from.
  void _openDraft(BiddingEvent event) {
    context.go('/dev/launch-bidding?source=${event.source}&event=${event.id}');
  }

  static String _sourceLabel(String source) =>
      source == biddingSourceItemGroups ? "Item's Groups" : 'USN Pool';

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
    const crumbs = ['Dashboard', 'Waiting Price Bidding', 'Draft List'];
    const routes = <String?>['/dev/dashboard', '/dev/waiting-price-bidding'];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Draft List',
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
              HeaderTitle(title: 'Draft List'),
              Breadcrumb(crumbs: crumbs, routes: routes),
            ],
          );

    // The Item Name / Category dropdowns are left out: the API cannot filter
    // by them yet.
    final actions = Row(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const WaitingBidTabs(selected: WaitingBidTab.draft),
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
      bool centered = false, // NEW: only SL passes true
      String? key,
    }) => UniversalListColumn<BiddingEvent>(
      label: label,
      flex: flex,
      textAlign: centered ? TextAlign.center : TextAlign.left, // CHANGED
      headerStyle: headerStyle,
      // Every data column filters and sorts on the server (B5).
      filterKey: key,
      valueOf: value,
      cellBuilder: (context, event) => Align(
        alignment: centered ? Alignment.center : Alignment.centerLeft, // NEW
        child: Text(
          value(event),
          style: cellStyle,
          textAlign: centered ? TextAlign.center : TextAlign.left, // CHANGED
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<BiddingEvent>(
        pageKey: _pageKey,
        onRowTap: _openDraft,
        rows: const [],
        pinHeader: true,
        server: _source,
        serverParams: const {'status': biddingStatusDraft},
        serverSearch: _query,
        serverPageSize: _pageSize,
        serverReloadToken: _reload,
        exportName: 'Draft List',
        onClearAllFilters: () => setState(() {
          _query = '';
          _searchController.clear();
        }),
        columns: [
          // First column: centered. The table numbers the rows, across
          // pages and over a filtered result.
          UniversalListColumn<BiddingEvent>.serial(
            flex: 4,
            headerStyle: headerStyle,
            format: (n) => '$n',
            cell: (context, text) => Align(
              alignment: Alignment.center,
              child: Text(
                text,
                style: cellStyle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          // Middle columns: left (default)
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
          column(
            'No. of Groups',
            10,
            (event) => '${event.groupCount}',
            key: 'groupCount',
          ),
          column(
            'Total Value',
            12,
            (event) => money(event.totalValue),
            key: 'totalValue',
          ),
          column(
            'Target Price',
            12,
            (event) =>
                '${event.targetPrice.toStringAsFixed(6)} ${event.currency}',
            key: 'targetPrice',
          ),
          column(
            'Created Date',
            10,
            (event) => event.createdAt == null
                ? '–'
                : formatBiddingDate(event.createdAt!),
            key: 'createdAt',
          ),
          column(
            'Created By',
            10,
            (event) => event.createdByName,
            key: 'createdByName',
          ),
          // Last column: centered (unchanged)
          UniversalListColumn<BiddingEvent>(
            label: 'Action',
            flex: 6,
            textAlign: TextAlign.center,
            headerStyle: headerStyle,
            valueOf: (event) => '',
            cellBuilder: (context, event) => Center(
              child: DeleteIconButton(
                filled: true,
                onTap: () => _deleteEvent(event),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
