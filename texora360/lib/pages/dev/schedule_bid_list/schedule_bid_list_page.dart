import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/filter_dropdown_widget.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/search_widget.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import '../../../widgets/live_refresh.dart';

/// A scheduled bid: one row of backend2 GET /bidding-events (status
/// scheduled) plus its lines, which only the single-event read returns.
class _ScheduleBidRow {
  /// The bidding event's id, for opening its details page.
  final int eventId;
  final String bidId;
  final String type;
  final String sourceType;
  final String itemName;
  final String invitedSuppliers;
  final String scheduleBy;
  final String startDate;
  final String startTime;
  final String completedDate;
  final String completedTime;
  final String duration;

  const _ScheduleBidRow({
    required this.eventId,
    required this.bidId,
    required this.type,
    required this.sourceType,
    required this.itemName,
    required this.invitedSuppliers,
    required this.scheduleBy,
    required this.startDate,
    required this.startTime,
    required this.completedDate,
    required this.completedTime,
    required this.duration,
  });

  /// Only a nominated bid's source type is a link; "Non-nomination" is text.
  bool get isNominated => sourceType.startsWith('Nominat');

  static const _months = [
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

  /// The bid's group code or USN, or how many of them when it has several.
  static String _typeOf(BiddingEvent list, BiddingEvent? full) {
    final lines = full?.items ?? const <BiddingLine>[];
    if (lines.isEmpty) {
      return list.lineCount == 1 ? '1 USN' : '${list.lineCount} USNs';
    }
    final groups = {
      for (final l in lines)
        if (l.groupCode.isNotEmpty) l.groupCode,
    };
    if (groups.isNotEmpty) {
      return groups.length == 1 ? groups.first : '${groups.length} Groups';
    }
    return lines.length == 1 ? lines.first.line.usn : '${lines.length} USNs';
  }

  /// "Non-nomination" / "Nomination" / "Nomination (M)" (mixed).
  static String _sourceTypeOf(BiddingEvent? full) {
    final lines = full?.items ?? const <BiddingLine>[];
    if (lines.isEmpty) return '-';
    final nominated = lines.where((l) => l.line.nominated).length;
    if (nominated == 0) return 'Non-nomination';
    return nominated == lines.length ? 'Nomination' : 'Nomination (M)';
  }

  /// The item's name, or the first one and how many more.
  static String _itemNameOf(BiddingEvent? full) {
    final names = {
      for (final l in full?.items ?? const <BiddingLine>[])
        if (l.line.itemName.isNotEmpty) l.line.itemName,
    };
    if (names.isEmpty) return '-';
    return names.length == 1
        ? names.first
        : '${names.first} +${names.length - 1}';
  }

  /// "16 Oct,2026".
  static String _dateOf(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]},${d.year}';

  /// "12:02 PM".
  static String _timeOf(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$hour:${d.minute.toString().padLeft(2, '0')} '
        '${d.hour < 12 ? 'AM' : 'PM'}';
  }

  factory _ScheduleBidRow.of(BiddingEvent event, BiddingEvent? full) {
    final start = event.startAt?.toLocal();
    // The end the backend sent, or the start plus the timeline.
    final end =
        (event.endAt ?? event.startAt?.add(Duration(days: event.biddingDays)))
            ?.toLocal();
    return _ScheduleBidRow(
      eventId: event.id,
      bidId: event.code,
      // Without the event's lines, the labels the list endpoint sends.
      type: full == null && event.groupLabel.isNotEmpty
          ? event.groupLabel
          : _typeOf(event, full),
      sourceType: full == null && event.sourceType.isNotEmpty
          ? event.sourceType
          : _sourceTypeOf(full),
      itemName: full == null && event.item.isNotEmpty
          ? event.item
          : _itemNameOf(full),
      invitedSuppliers: '${event.inviteCount}',
      scheduleBy: event.createdByName.isEmpty ? '-' : event.createdByName,
      startDate: start == null ? '-' : _dateOf(start),
      startTime: start == null ? '' : _timeOf(start),
      completedDate: end == null ? '-' : _dateOf(end),
      completedTime: end == null ? '' : _timeOf(end),
      duration:
          '${event.biddingDays} ${event.biddingDays == 1 ? 'Day' : 'Days'}',
    );
  }
}

enum _RowAction { viewDetails }

/// Schedule Bid List (backend2 GET /bidding-events, status scheduled). Search
/// and paging run on the server.
class ScheduleBidListPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const ScheduleBidListPage({super.key, this.api});

  @override
  State<ScheduleBidListPage> createState() => _ScheduleBidListPageState();
}

class _ScheduleBidListPageState extends State<ScheduleBidListPage>
    with LiveRefresh<ScheduleBidListPage> {
  static const _pageSize = 20;

  late final FetchApi _api = widget.api ?? FetchApi();

  // The Factory pick keeps bids holding a line of that factory (server).
  List<String> _factories = const [];
  String? _factory;

  static const _pageKey = 'schedule_bid_list';

  /// The scheduled bids from GET /bidding-events/list, as table rows: the
  /// Group / USN, source type and item name come with each bid, so no read
  /// per row is needed.
  late final _source = ServerListSource<_ScheduleBidRow>(
    fetchPage: (q) async => (await _api.fetchListPage(
      '/bidding-events/list',
      q,
      BiddingEvent.fromJson,
    )).map((e) => _ScheduleBidRow.of(e, null)),
    fetchValues: (q, column, {valueSearch = ''}) => _api.fetchListValues(
      '/bidding-events/list',
      q,
      column,
      valueSearch: valueSearch,
    ),
    downloadExcel: (q, columns) =>
        _api.downloadListExcel('/bidding-events/list', q, columns: columns),
  );

  /// Kept when the user opens a bid and comes Back.
  late String _search = ServerListStore.savedSearch(_pageKey);

  late final _searchController = TextEditingController(text: _search);

  /// Bumped to make the table refetch its page.
  int _reload = 0;

  /// What the server filters on besides the column filters and search.
  Map<String, String> get _params => {
    'status': biddingStatusScheduled,
    'factory': ?_factory,
  };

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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
      // The dropdown just stays empty; the list itself is unaffected.
    }
  }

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
                      Expanded(child: _buildTable()),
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

  // ── Header ──

  Widget _buildHeader(bool isLaptop) {
    const crumbs = ['Dashboard', 'Schedule Bid List'];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Schedule Bid List',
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
              HeaderTitle(title: 'Schedule Bid List'),
              Breadcrumb(crumbs: crumbs),
            ],
          );

    final labelStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 12 : 14,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF2F2F2F),
    );

    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SearchWidget(
          hintText: 'Search now',
          controller: _searchController,
          onChanged: (v) => setState(() => _search = v.trim()),
        ),
        SizedBox(
          width: isLaptop ? 110 : 130,
          child: FilterDropdownWidget(
            label: _factory ?? 'Factory',
            options: _factories,
            onSelected: (v) => setState(() => _factory = v),
            width: null,
            height: isLaptop ? 37 : 45,
            padding: isLaptop
                ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                : const EdgeInsets.symmetric(horizontal: 16, vertical: 13.5),
            backgroundColor: const Color(0xFFEDEDED),
            trailingAsset: 'assets/icons/below_icon.png',
            trailingIconSize: 12,
            trailingIconColor: const Color(0xFF666666),
            labelStyle: labelStyle,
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

  // ── Table ──

  /// Opens the scheduled bid's read-only details page.
  void _openDetails(_ScheduleBidRow row) =>
      context.go('/dev/schedule-bid-list/details?event=${row.eventId}');

  PopupMenuItem<_RowAction> _actionItem(_RowAction value, String label) =>
      PopupMenuItem<_RowAction>(
        value: value,
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          label,
          style: AppTextStyles.tableData.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF2F2F2F),
          ),
        ),
      );

  Widget _buildTable() {
    final cellStyle = AppTextStyles.tableData.copyWith(
      fontWeight: FontWeight.w500,
      fontSize: 14,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF2F2F2F),
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);

    // Every cell's text is selectable and copyable in full (never cut off with
    // "…"). A drag selects; a plain click on the text still opens the bid,
    // which the selection area would otherwise take.
    Widget clickable(_ScheduleBidRow row, Widget child) =>
        ClickNotDrag(onClick: () => _openDetails(row), child: child);

    // A link-looking text: the hand over it, still copyable.
    Widget link(_ScheduleBidRow row, String text) => clickable(
      row,
      MouseRegion(
        cursor: SystemMouseCursors.click,
        child: DefaultSelectionStyle.merge(
          mouseCursor: SystemMouseCursors.click,
          child: SelectableOverflowText(
            tooltip: true,
            text,
            style: cellStyle.copyWith(
              color: AppColors.primary,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.primary,
            ),
          ),
        ),
      ),
    );

    Widget plain(
      _ScheduleBidRow row,
      String text, {
      TextAlign align = TextAlign.left,
    }) => clickable(
      row,
      DefaultSelectionStyle.merge(
        mouseCursor: SystemMouseCursors.text,
        child: SelectableOverflowText(
          text,
          style: cellStyle,
          textAlign: align,
          tooltip: true,
        ),
      ),
    );

    // Date on top, small time underneath: one selectable group, so a drag
    // copies both.
    Widget dateTime(_ScheduleBidRow row, String date, String time) => clickable(
      row,
      DefaultSelectionStyle.merge(
        mouseCursor: SystemMouseCursors.text,
        child: SelectableTextGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(date, style: cellStyle),
              Text(
                time,
                style: cellStyle.copyWith(
                  fontSize: 11,
                  color: const Color(0xFF707070),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    UniversalListColumn<_ScheduleBidRow> column(
      String label,
      int flex,
      String Function(_ScheduleBidRow row) value, {
      String? key,
      TextAlign align = TextAlign.left,
      Widget Function(BuildContext context, _ScheduleBidRow row)? cell,
      MouseCursor? cellCursor,
    }) => UniversalListColumn<_ScheduleBidRow>(
      label: label,
      flex: flex,
      textAlign: align,
      // The I-beam over the whole cell; a link column shows the hand instead.
      // The Action column (a button) has neither.
      textCursor: key != null && cellCursor == null,
      cellCursor: cellCursor,
      headerAlign: align == TextAlign.center
          ? TextAlign.center
          : TextAlign.left,
      filterKey: key,
      headerStyle: headerStyle,
      valueOf: value,
      cellBuilder:
          cell ?? (context, row) => plain(row, value(row), align: align),
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<_ScheduleBidRow>(
        pageKey: _pageKey,
        rows: const [],
        server: _source,
        serverParams: _params,
        serverSearch: _search,
        serverPageSize: _pageSize,
        serverReloadToken: _reload,
        exportName: 'Schedule Bid List',
        onClearAllFilters: () => setState(() {
          _search = '';
          _factory = null;
          _searchController.clear();
        }),
        onRowTap: _openDetails,
        pinHeader: true,
        columns: [
          // The table numbers the rows: across pages, and from 01 for a
          // filtered result.
          UniversalListColumn<_ScheduleBidRow>.serial(
            flex: 4,
            headerStyle: headerStyle,
            textAlign: TextAlign.left,
            headerAlign: TextAlign.left,
            cell: (context, text) => SelectableOverflowText(
              text,
              style: cellStyle,
              textAlign: TextAlign.left,
              tooltip: true,
            ),
          ),
          column(
            'SU. Bid ID',
            9,
            (row) => row.bidId,
            cellCursor: SystemMouseCursors.click,
            cell: (context, row) => link(row, row.bidId),
            key: 'code',
          ),
          column(
            'Type',
            11,
            (row) => row.type,
            cellCursor: SystemMouseCursors.click,
            cell: (context, row) => link(row, row.type),
            key: 'groupLabel',
          ),
          column(
            'Source Type',
            10,
            (row) => row.sourceType,
            // Only a nominated bid's source type is a link.
            cell: (context, row) => row.isNominated
                ? link(row, row.sourceType)
                : plain(row, row.sourceType),
            key: 'sourceType',
          ),
          column('Item Name', 16, (row) => row.itemName, key: 'item'),
          column(
            'Invited Suppliers',
            8,
            (row) => row.invitedSuppliers,
            align: TextAlign.center,
            key: 'inviteCount',
          ),
          column(
            'Schedule By',
            12,
            (row) => row.scheduleBy,
            key: 'createdByName',
          ),
          column(
            'Start Date & Time',
            10,
            (row) => '${row.startDate} ${row.startTime}',
            cell: (context, row) => dateTime(row, row.startDate, row.startTime),
            key: 'startAt',
          ),
          column(
            'Completed Date & Time',
            10,
            (row) => '${row.completedDate} ${row.completedTime}',
            cell: (context, row) =>
                dateTime(row, row.completedDate, row.completedTime),
            key: 'endAt',
          ),
          column(
            'Duration',
            8,
            (row) => row.duration,
            align: TextAlign.center,
            key: 'biddingDays',
          ),
          column(
            'Action',
            7,
            (row) => '',
            align: TextAlign.center,
            cell: (context, row) => Center(
              child: PopupMenuButton<_RowAction>(
                tooltip: '',
                padding: EdgeInsets.zero,
                color: Colors.white,
                surfaceTintColor: Colors.transparent,
                elevation: 8,
                shadowColor: const Color(0x33000000),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                offset: const Offset(0, 30),
                icon: const Icon(
                  Icons.more_vert,
                  size: 20,
                  color: Color(0xFF2F2F2F),
                ),
                onSelected: (action) {
                  switch (action) {
                    case _RowAction.viewDetails:
                      _openDetails(row);
                  }
                },
                itemBuilder: (context) => [
                  _actionItem(_RowAction.viewDetails, 'View Details'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
