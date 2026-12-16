import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/pages/dev/pending_approvals/send_bid_for_approval.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/confirmation_popup.dart';
import 'package:texora360/widgets/filter_dropdown_widget.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/search_widget.dart';
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import '../../../widgets/live_refresh.dart';

/// A closed bid waiting for its quotation to be approved: one row of the
/// Complete Bid List (backend2 GET /bid-quotations/complete) plus what only
/// the bidding event knows (who launched it, how many suppliers it invited,
/// its group or USN).
class _PendingApprovalRow {
  final int eventId;
  final String bidId;
  final String type;
  final String sourceType;
  final String itemName;
  final String invitedSuppliers;
  final String totalResponded;
  final String launchBy;
  final String completeDate;
  final String completeTime;
  final String dueSince;

  const _PendingApprovalRow({
    required this.eventId,
    required this.bidId,
    required this.type,
    required this.sourceType,
    required this.itemName,
    required this.invitedSuppliers,
    required this.totalResponded,
    required this.launchBy,
    required this.completeDate,
    required this.completeTime,
    required this.dueSince,
  });

  /// Only a nominated bid's source type is a link; "Non-nomination" is text.
  bool get isNominated => sourceType.startsWith('Nomination');
  bool get hasBids =>
      int.tryParse(totalResponded) != null && int.parse(totalResponded) > 0;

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
  static String _typeOf(BidQuotationRow row, BiddingEvent? event) {
    final lines = event?.items ?? const <BiddingLine>[];
    if (lines.isEmpty) {
      return row.lineCount == 1 ? '1 USN' : '${row.lineCount} USNs';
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
  static String _sourceTypeOf(String source) {
    final s = source.toLowerCase();
    if (s == 'mixed') return 'Nomination (M)';
    if (s.startsWith('non')) return 'Non-nomination';
    return s.isEmpty ? '-' : 'Nomination';
  }

  /// "20 Oct,2026".
  static String _dateOf(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]},${d.year}';

  /// "12:00 AM".
  static String _timeOf(DateTime d) {
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  /// "1 Day" / "5 Days": how long the bid has waited since it closed.
  static String _dueSinceOf(DateTime d) {
    final days = DateTime.now().difference(d).inDays;
    final n = days < 0 ? 0 : days;
    return '$n ${n == 1 ? 'Day' : 'Days'}';
  }

  factory _PendingApprovalRow.of(BidQuotationRow row, BiddingEvent? event) {
    final done = row.bidCompleteDate?.toLocal();
    return _PendingApprovalRow(
      eventId: row.eventId,
      bidId: row.eventCode.isEmpty ? row.quotationNo : row.eventCode,
      type: event == null && row.groupLabel.isNotEmpty
          ? row.groupLabel
          : _typeOf(row, event),
      sourceType: _sourceTypeOf(row.source),
      itemName: row.item,
      invitedSuppliers: '${event?.inviteCount ?? row.inviteCount}',
      totalResponded: row.eventAttend.toString().padLeft(2, '0'),
      launchBy: (event?.createdByName ?? row.launchedByName).isEmpty
          ? '-'
          : (event?.createdByName ?? row.launchedByName),
      completeDate: done == null ? '-' : _dateOf(done),
      completeTime: done == null ? '' : _timeOf(done),
      dueSince: done == null ? '-' : _dueSinceOf(done),
    );
  }
}

enum _RowAction { sendForApproval, reBidNow }

/// Pending Approvals (backend2 GET /bid-quotations/complete): the closed bids
/// whose quotation is not approved yet, latest first. Search and paging run on
/// the server.
class PendingApprovalsPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const PendingApprovalsPage({super.key, this.api});

  @override
  State<PendingApprovalsPage> createState() => _PendingApprovalsPageState();
}

class _PendingApprovalsPageState extends State<PendingApprovalsPage>
    with LiveRefresh<PendingApprovalsPage> {
  static const _pageSize = 20;

  late final FetchApi _api = widget.api ?? FetchApi();

  // The Factory pick keeps bids holding a line of that factory (server).
  List<String> _factories = const [];
  String? _factory;

  static const _pageKey = 'pending_approvals';
  static const _path = '/bid-quotations/complete/list';

  /// The closed bids not yet sent to Audit or the CEO, from the server, as
  /// table rows (the launcher, invite count and group / USN come with each
  /// row, so no read per row is needed).
  late final _source = ServerListSource<_PendingApprovalRow>(
    fetchPage: (q) async => (await _api.fetchListPage(
      _path,
      q,
      BidQuotationRow.fromJson,
    )).map((r) => _PendingApprovalRow.of(r, null)),
    fetchValues: (q, column, {valueSearch = ''}) =>
        _api.fetchListValues(_path, q, column, valueSearch: valueSearch),
    downloadExcel: (q, columns) =>
        _api.downloadListExcel(_path, q, columns: columns),
  );

  /// Kept when the user opens a bid and comes Back.
  late String _search = ServerListStore.savedSearch(_pageKey);
  late final _searchController = TextEditingController(text: _search);

  /// Bumped to make the table refetch its page.
  int _reload = 0;

  Map<String, String> get _params => {
    'excludeStatus': biddingQuotationSentStatuses.join(','),
    'factory': ?_factory,
  };

  @override
  void initState() {
    super.initState();
    // Live (#1464): reload when these change on the server, or after a
    // reconnect.
    listenLive(
      resources: const {'bid_quotation', 'bidding_event'},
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

  void _snack(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  /// "Re-Bid Now": opens the closed bid on Launch Bidding, to save as a draft,
  /// schedule or launch again. The backend puts the same bid back to draft —
  /// its bidding id and suppliers stay as they are (the bid then leaves this
  /// list, since it is no longer closed).
  Future<void> _reBidNow(_PendingApprovalRow row) async {
    try {
      final next = await _api.relaunchBiddingEvent(row.eventId);
      if (!mounted) return;
      context.go('/dev/launch-bidding?source=${next.source}&event=${next.id}');
    } catch (e) {
      if (mounted) _snack('Could not re-bid ${row.bidId}: $e');
    }
  }

  /// "Send for approval": after a confirmation, awards every USN to its lowest
  /// offer and sends the quotation straight to the CEO (past Audit). The bid
  /// then shows on the CEO's Price Approvals page and leaves this list.
  Future<void> _sendForApproval(_PendingApprovalRow row) async {
    if (!row.hasBids) {
      _snack(
        '${row.bidId} has no supplier bids and cannot be sent for approval.',
      );
      return;
    }
    final confirmed = await showConfirmationPopup(
      context,
      message: int.tryParse(row.totalResponded) == 1
          ? 'Only one supplier bid was received. Send ${row.bidId} for approval as a single bid?'
          : 'Send ${row.bidId} for approval?',
    );
    if (confirmed != true || !mounted) return;
    try {
      await sendBidToCeo(_api, row.eventId);
      if (!mounted) return;
      _snack('${row.bidId} is sent to the CEO for approval.');
      setState(() => _reload++);
    } catch (e) {
      if (mounted) _snack('Could not send ${row.bidId} for approval: $e');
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

  Widget _buildHeader(bool isLaptop) {
    const crumbs = ['Dashboard', 'Pending Approvals'];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Pending Approvals',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              const Breadcrumb(
                crumbs: crumbs,
                routes: ['/dev/dashboard', null],
              ),
            ],
          )
        : const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Pending Approvals'),
              Breadcrumb(crumbs: crumbs, routes: ['/dev/dashboard', null]),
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

  PopupMenuItem<_RowAction> _actionItem(
    _RowAction value,
    String label,
    String iconAsset, {
    Color color = const Color(0xFF2F2F2F),
  }) => PopupMenuItem<_RowAction>(
    value: value,
    height: 40,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(iconAsset, width: 16, height: 16),
        const SizedBox(width: 10),
        Text(
          label,
          style: AppTextStyles.tableData.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: color,
          ),
        ),
      ],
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

    Widget link(String text, {VoidCallback? onTap}) => InkWell(
      onTap: onTap,
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: cellStyle.copyWith(
          color: AppColors.primary,
          decoration: TextDecoration.underline,
          decorationColor: AppColors.primary,
        ),
      ),
    );

    Widget plain(String text, {TextAlign align = TextAlign.left}) => Text(
      text,
      style: cellStyle,
      textAlign: align,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    UniversalListColumn<_PendingApprovalRow> column(
      String label,
      int flex,
      String Function(_PendingApprovalRow row) value, {
      String? key,
      TextAlign align = TextAlign.left,
      Widget Function(BuildContext context, _PendingApprovalRow row)? cell,
    }) => UniversalListColumn<_PendingApprovalRow>(
      label: label,
      flex: flex,
      textAlign: align,
      headerAlign: align == TextAlign.center
          ? TextAlign.center
          : TextAlign.left,
      filterKey: key,
      headerStyle: headerStyle,
      valueOf: value,
      cellBuilder: cell ?? (context, row) => plain(value(row), align: align),
    );

    void _openDetails(_PendingApprovalRow row) {
      context.go(
        '/dev/pending-approvals/details?event=${row.eventId}&no=${row.bidId}',
      );
    }

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<_PendingApprovalRow>(
        pageKey: _pageKey,
        rows: const [],
        server: _source,
        serverParams: _params,
        serverSearch: _search,
        serverPageSize: _pageSize,
        serverReloadToken: _reload,
        exportName: 'Pending Approvals',
        onClearAllFilters: () => setState(() {
          _search = '';
          _factory = null;
          _searchController.clear();
        }),
        pinHeader: true,
        onRowTap: _openDetails,
        columns: [
          // The table numbers the rows: across pages, and from 01 for a
          // filtered result.
          UniversalListColumn<_PendingApprovalRow>.serial(
            flex: 4,
            headerStyle: headerStyle,
            cell: (context, text) => plain(text, align: TextAlign.center),
          ),
          column(
            'Bid ID',
            8,
            (row) => row.bidId,
            cell: (context, row) =>
                link(row.bidId, onTap: () => _openDetails(row)),
            key: 'eventCode',
          ),
          column(
            'Type',
            9,
            (row) => row.type,
            cell: (context, row) => link(row.type),
            key: 'groupLabel',
          ),
          column(
            'Source Type',
            10,
            (row) => row.sourceType,
            cell: (context, row) =>
                row.isNominated ? link(row.sourceType) : plain(row.sourceType),
            key: 'source',
          ),
          column('Item Name', 12, (row) => row.itemName, key: 'item'),
          column(
            'Invited Suppliers',
            8,
            (row) => row.invitedSuppliers,
            align: TextAlign.center,
            key: 'inviteCount',
          ),
          column(
            'Total Responded',
            8,
            (row) => row.totalResponded,
            align: TextAlign.center,
            key: 'eventAttend',
          ),
          column('Launch By', 12, (row) => row.launchBy, key: 'launchedByName'),
          column(
            'Complete Date & Time',
            11,
            (row) => '${row.completeDate} ${row.completeTime}',
            cell: (context, row) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                plain(row.completeDate),
                Text(
                  row.completeTime,
                  style: cellStyle.copyWith(
                    fontSize: 11,
                    color: const Color(0xFF707070),
                  ),
                ),
              ],
            ),
            key: 'bidCompleteDate',
          ),
          column(
            'Due Since',
            8,
            (row) => row.dueSince,
            align: TextAlign.center,
            key: 'dueSince',
          ),
          column(
            'Action',
            6,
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
                    case _RowAction.sendForApproval:
                      _sendForApproval(row);
                      break;
                    case _RowAction.reBidNow:
                      _reBidNow(row);
                      break;
                  }
                },
                itemBuilder: (context) => [
                  if (row.hasBids)
                    _actionItem(
                      _RowAction.sendForApproval,
                      'Send for approval',
                      'assets/icons/send_for_approval.png',
                      color: AppColors.primary,
                    ),
                  _actionItem(
                    _RowAction.reBidNow,
                    'Re-Bid Now',
                    'assets/icons/re-bid_now.png',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
