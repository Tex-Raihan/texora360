import 'package:texora_supplier/portal/supplier_bid_updates.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:texora_supplier/portal/widgets/supplier_notification_button.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/services/fetchapi.dart';

// ── Shared widgets: reused from the texora360 package ──────────────
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

// ── Supplier-app widgets (these differ per app: sidebar, providers) ─
import 'package:texora_supplier/portal/models/waiting_bid_model.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora_supplier/portal/widgets/bid_countdown_widget.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/portal/widgets/price_bidding_items_widget.dart'
    show ResponseButton;
import 'package:texora360/widgets/search_widget.dart';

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

String _two(int n) => n.toString().padLeft(2, '0');
String _formatDate(DateTime d) =>
    '${_two(d.day)} ${_months[d.month - 1]}, ${d.year}';
String _formatTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${_two(h)}:${_two(d.minute)} ${d.hour < 12 ? 'AM' : 'PM'}';
}

String _formatQty(WaitingBid b) =>
    '${b.quantity.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')} ${b.unit}';

class WaitingForBiddingPage extends StatefulWidget {
  const WaitingForBiddingPage({super.key});

  @override
  State<WaitingForBiddingPage> createState() => _WaitingForBiddingPageState();
}

class _WaitingForBiddingPageState extends State<WaitingForBiddingPage>
    with WidgetsBindingObserver {
  static const _pageSize = 20;
  static const _refreshInterval = Duration(seconds: 30);

  final TextEditingController _search = TextEditingController();
  final FetchApi _api = FetchApi();
  late final _source = ServerListSource<WaitingBid>.fetchApi(
    _api,
    '/supplier-portal/bids/waiting/list',
    (row) => WaitingBid.fromJson({
      ...row,
      // Waiting-bid rows always provide the deadline. Keep the table's date
      // columns when the compact row does not repeat start/end or invited
      // suppliers.
      'startAt': row['startAt'] ?? DateTime.now().toIso8601String(),
      'endAt': row['endAt'] ?? row['deadline'],
      'invitedSuppliers': row['invitedSuppliers'] ?? row['responseSuppliers'],
    }),
  );

  /// Bumped to make the table refetch its page.
  int _reload = 0;
  final SupplierBidUpdates _live = SupplierBidUpdates();
  Timer? _refreshTimer;
  final Set<int> _optingOut = <int>{};
  final Set<int> _joining = <int>{};
  final Set<int> _joined = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _live.start(
      (_) => _fetchWaitingBids(showError: false),
      onOpen: () => _fetchWaitingBids(showError: false),
    );
    _fetchWaitingBids();
    _refreshTimer = Timer.periodic(
      _refreshInterval,
      (_) => _fetchWaitingBids(showError: false),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _live.close();
    _refreshTimer?.cancel();
    _search.dispose();
    _api.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _fetchWaitingBids(showError: false);
    }
  }

  /// Makes the table refetch its page from the server (the 30-second
  /// timer, app resume and the row actions call it).
  Future<void> _fetchWaitingBids({bool showError = true}) async {
    if (mounted) setState(() => _reload++);
  }

  Future<void> _optOut(WaitingBid bid) async {
    if (bid.eventId <= 0 || _optingOut.contains(bid.eventId)) return;

    setState(() => _optingOut.add(bid.eventId));
    try {
      await _api.optOutOfMyBid(bid.eventId);
      if (!mounted) return;
      setState(() {
        _optingOut.remove(bid.eventId);
        _reload++;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${bid.bidId} moved to the opted-out list')),
        );
    } catch (e) {
      if (!mounted) return;
      setState(() => _optingOut.remove(bid.eventId));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Could not opt out: $e')));
    }
  }

  Future<void> _joinBid(WaitingBid bid) async {
    if (bid.eventId <= 0 || bid.accepted || _joining.contains(bid.eventId)) {
      return;
    }
    setState(() => _joining.add(bid.eventId));
    try {
      await _api.joinMyBid(bid.eventId);
      if (!mounted) return;
      setState(() {
        _joining.remove(bid.eventId);
        _joined.add(bid.eventId);
      });
      await _fetchWaitingBids(showError: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('${bid.bidId}: joined successfully')),
        );
    } catch (e) {
      if (!mounted) return;
      setState(() => _joining.remove(bid.eventId));
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Could not join bid: $e')));
    }
  }

  void _openBidDetails(WaitingBid bid) {
    context.go(
      Uri(
        path: SupplierPaths.bidDetails,
        queryParameters: {'id': bid.eventId.toString()},
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);

    return SupplierPortalLayout(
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
                      Expanded(child: _buildTable(isLaptop)),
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
    const crumbs = ['Dashboard', 'Waiting for Bidding'];
    final controlHeight = isLaptop ? 37.0 : 45.0;

    final title = const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HeaderTitle(title: 'Waiting for Bidding'),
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
          hintText: 'Search now',
          controller: _search,
          width: isLaptop ? 250 : 320,
          onChanged: (_) => setState(() {}),
        ),
        SizedBox(
          height: controlHeight,
          child: ElevatedButton(
            onPressed: () => context.go(SupplierPaths.optedOutList),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.buttonBg,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: EdgeInsets.symmetric(horizontal: isLaptop ? 16 : 24),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(isLaptop ? 4 : 6),
              ),
            ),
            child: Text(
              'Opted-out list',
              style: AppTextStyles.buttonPrimary.copyWith(
                fontSize: isLaptop ? 12 : 14,
              ),
            ),
          ),
        ),
        const SupplierNotificationButton(),
        const ChatIconButton(),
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

  Widget _buildTable(bool isLaptop) {
    final cellStyle = AppTextStyles.tableData.copyWith(
      fontWeight: FontWeight.w500,
      fontSize: 14,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF2F2F2F),
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);
    final subStyle = cellStyle.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w400,
      color: const Color(0xFF707070),
    );

    UniversalListColumn<WaitingBid> column(
      String label,
      int flex,
      String Function(WaitingBid row) value, {
      String? key,
      TextAlign align = TextAlign.left,
      Widget Function(BuildContext context, WaitingBid row)? cell,
    }) => UniversalListColumn<WaitingBid>(
      label: label,
      flex: flex,
      textAlign: align,
      headerAlign: align,
      filterKey: key,
      headerStyle: headerStyle,
      valueOf: value,
      cellBuilder:
          cell ??
          (context, row) => Text(
            value(row),
            style: cellStyle,
            textAlign: align,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
    );

    Widget dateCell(DateTime d) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _formatDate(d),
          style: cellStyle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(_formatTime(d), style: subStyle),
      ],
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<WaitingBid>(
        pageKey: 'waiting_for_bidding',
        rows: const [],
        server: _source,
        serverSearch: _search.text,
        serverPageSize: _pageSize,
        serverReloadToken: _reload,
        exportName: 'Waiting for Bidding',
        onClearAllFilters: () => setState(_search.clear),
        pinHeader: true,
        onRowTap: _openBidDetails,
        columns: [
          // The table numbers the rows: across pages, and from 01 for a
          // filtered result.
          UniversalListColumn<WaitingBid>.serial(
            flex: 4,
            headerStyle: headerStyle,
            cell: (context, text) =>
                Text(text, style: cellStyle, textAlign: TextAlign.center),
          ),
          column(
            'Bid ID',
            8,
            (row) => row.bidId,
            cell: (context, row) => Text(
              row.bidId,
              style: cellStyle.copyWith(
                color: AppColors.primary,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.primary,
              ),
            ),
            key: 'bidId',
          ),
          column('Buyer', 11, (row) => row.buyer, key: 'buyer'),
          column('Category', 9, (row) => row.category, key: 'category'),
          column('Item Name', 15, (row) => row.itemName, key: 'itemName'),
          column('Total Qty', 10, _formatQty, key: 'quantity'),
          column(
            'Bid Start Date',
            11,
            (row) => '${_formatDate(row.startAt)} ${_formatTime(row.startAt)}',
            cell: (context, row) => dateCell(row.startAt),
            key: 'startAt',
          ),
          column(
            'Bid End Date',
            11,
            (row) => '${_formatDate(row.endAt)} ${_formatTime(row.endAt)}',
            cell: (context, row) => dateCell(row.endAt),
            key: 'endAt',
          ),
          column(
            'Duration',
            15,
            (row) => row.deadline.toIso8601String(),
            cell: (context, row) => BidCountdownWidget(
              deadline: row.deadline,
              paused: row.paused,
              remainingSeconds: row.remainingSeconds,
              pausedAt: row.pausedAt,
            ),
            key: 'deadline',
          ),
          column(
            'Invited\nSuppliers',
            8,
            (row) => _two(row.invitedSuppliers),
            key: 'invitedSuppliers',
          ),
          column(
            'Bid\nResponse',
            9,
            (row) => row.accepted || _joined.contains(row.eventId)
                ? 'Joined'
                : 'Pending',
            align: TextAlign.center,
            cell: (context, row) =>
                (row.accepted || _joined.contains(row.eventId))
                ? Text(
                    'Joined',
                    style: cellStyle.copyWith(
                      color: AppColors.statusGoodText,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ResponseButton(
                        icon: Icons.check,
                        color: AppColors.statusGoodText,
                        tooltip: _joining.contains(row.eventId)
                            ? 'Joining...'
                            : 'Join bid',
                        compact: isLaptop,
                        onTap: _joining.contains(row.eventId)
                            ? null
                            : () => _joinBid(row),
                      ),
                      SizedBox(width: isLaptop ? 6 : 8),
                      ResponseButton(
                        icon: Icons.close,
                        color: AppColors.statusAtRiskText,
                        tooltip: _optingOut.contains(row.eventId)
                            ? 'Opting out...'
                            : 'Opt out',
                        compact: isLaptop,
                        onTap: _optingOut.contains(row.eventId)
                            ? null
                            : () => _optOut(row),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
