import 'package:texora_supplier/portal/supplier_bid_updates.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:texora_supplier/portal/widgets/supplier_notification_button.dart';
import 'package:go_router/go_router.dart';

// ── Shared widgets: reused from the texora360 package ──────────────
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

// ── Supplier-app widgets (same imports as waiting_for_bidding_page) ─
import 'package:texora_supplier/portal/models/active_bid_model.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora_supplier/portal/widgets/bid_countdown_widget.dart';
import 'package:texora_supplier/portal/widgets/bid_action_dialogs.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora360/widgets/search_widget.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String _formatQty(ActiveBid b) =>
    '${b.quantity.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',')} ${b.unit}';

String _price(double p) => '\$${p.toStringAsFixed(6)}';

/// The two choices in the three-dot Action menu.
enum _BidAction { revise, withdraw }

class ActiveBiddingPage extends StatefulWidget {
  const ActiveBiddingPage({super.key, this.api});

  final FetchApi? api;

  @override
  State<ActiveBiddingPage> createState() => _ActiveBiddingPageState();
}

class _ActiveBiddingPageState extends State<ActiveBiddingPage> {
  static const _pageSize = 20;

  final TextEditingController _search = TextEditingController();
  late final FetchApi _api = widget.api ?? FetchApi();
  late final _source = ServerListSource<ActiveBid>.fetchApi(
    _api,
    '/supplier-portal/bids/active/list',
    ActiveBid.fromJson,
  );

  /// Bumped to make the table refetch its page.
  int _reload = 0;
  final SupplierBidUpdates _live = SupplierBidUpdates();
  Timer? _refresh;
  final Set<int> _pendingActions = <int>{};

  @override
  void initState() {
    super.initState();
    if (widget.api == null)
      _live.start((_) => _fetchActiveBids(), onOpen: _fetchActiveBids);
    _fetchActiveBids();
    _refresh = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _fetchActiveBids(),
    );
  }

  @override
  void dispose() {
    _live.close();
    _refresh?.cancel();
    _search.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  /// Makes the table refetch its page from the server.
  void _fetchActiveBids() {
    if (mounted) setState(() => _reload++);
  }

  Future<void> _onAction(ActiveBid bid, _BidAction action) async {
    if (bid.paused) return;
    if (_pendingActions.contains(bid.eventId)) return;

    if (bid.eventId <= 0) {
      _snack('${bid.bidId}: invalid bidding event ID.');
      return;
    }

    if (action == _BidAction.revise) {
      final price = await showReviseBidDialog(
        context,
        currentBid: bid.myLastBidPrice,
        currency: bid.currency,
      );
      if (price == null || !mounted) return;

      setState(() => _pendingActions.add(bid.eventId));
      try {
        await _api.putMyBidOffer(
          bid.eventId,
          price: price,
          currency: bid.currency,
        );
        if (!mounted) return;
        // The server has the new rank and lowest price: refetch the page.
        setState(() => _reload++);
        _snack(
          '${bid.bidId}: revised to ${bid.currency} ${price.toStringAsFixed(4)}',
        );
      } catch (error) {
        if (mounted) _snack('Could not revise ${bid.bidId}: $error');
      } finally {
        if (mounted) setState(() => _pendingActions.remove(bid.eventId));
      }
      return;
    }

    final confirmed = await showWithdrawBidDialog(context);
    if (!confirmed || !mounted) return;

    setState(() => _pendingActions.add(bid.eventId));
    try {
      await _api.withdrawMyBidOffer(bid.eventId);
      if (!mounted) return;
      setState(() => _reload++);
      _snack('${bid.bidId}: bid withdrawn.');
    } catch (error) {
      if (mounted) _snack('Could not withdraw ${bid.bidId}: $error');
    } finally {
      if (mounted) setState(() => _pendingActions.remove(bid.eventId));
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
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
    const crumbs = ['Dashboard', 'Active Bidding'];

    final title = const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HeaderTitle(title: 'Active Bidding'),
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

  /// The three-dot button with "Revised Bid" and "Withdraw Bid".
  Widget _actionMenu(ActiveBid bid) {
    const itemStyle = TextStyle(fontSize: 13, color: Color(0xFF2F2F2F));

    // [iconPath] is the png file from the assets folder.
    PopupMenuItem<_BidAction> item(
      _BidAction value,
      String iconPath,
      String label,
    ) => PopupMenuItem<_BidAction>(
      value: value,
      child: Row(
        children: [
          Image.asset(
            iconPath,
            width: 16,
            height: 16,
            // If the file is not found, show a plain icon instead of a red error.
            errorBuilder: (context, error, stack) => const Icon(
              Icons.help_outline,
              size: 16,
              color: Color(0xFF707070),
            ),
          ),
          const SizedBox(width: 10),
          Text(label, style: itemStyle),
        ],
      ),
    );

    return PopupMenuButton<_BidAction>(
      enabled: !bid.paused && !_pendingActions.contains(bid.eventId),
      tooltip: bid.paused ? 'Bidding paused by buyer' : 'Actions',
      padding: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      icon: const Icon(Icons.more_vert, size: 18, color: Color(0xFF2F2F2F)),
      onSelected: (action) => _onAction(bid, action),
      itemBuilder: (context) => [
        item(_BidAction.revise, 'assets/icons/revised_bid.png', 'Revised Bid'),
        item(
          _BidAction.withdraw,
          'assets/icons/withdraw_bid.png',
          'Withdraw Bid',
        ),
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
    // Blue underlined text: used for Bid ID and My Last Bid Price.
    final linkStyle = cellStyle.copyWith(
      color: AppColors.primary,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.primary,
    );

    UniversalListColumn<ActiveBid> column(
      String label,
      int flex,
      String Function(ActiveBid row) value, {
      String? key,
      TextAlign align = TextAlign.left,
      int maxLines = 1,
      Widget Function(BuildContext context, ActiveBid row)? cell,
    }) => UniversalListColumn<ActiveBid>(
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
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
          ),
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<ActiveBid>(
        pageKey: 'active_bidding',
        rows: const [],
        server: _source,
        serverSearch: _search.text,
        serverPageSize: _pageSize,
        serverReloadToken: _reload,
        exportName: 'Active Bidding',
        onClearAllFilters: () => setState(_search.clear),
        pinHeader: true,
        // TODO: point this at the active-bid details page when it exists.
        onRowTap: (row) =>
            context.go('${SupplierPaths.activeBiddingDetails}?id=${row.bidId}'),
        columns: [
          // The table numbers the rows: across pages, and from 01 for a
          // filtered result.
          UniversalListColumn<ActiveBid>.serial(
            flex: 4,
            headerStyle: headerStyle,
            cell: (context, text) =>
                Text(text, style: cellStyle, textAlign: TextAlign.center),
          ),
          column(
            'Bid ID',
            8,
            (row) => row.bidId,
            cell: (context, row) => Text(row.bidId, style: linkStyle),
            key: 'bidId',
          ),
          column('Buyer', 10, (row) => row.buyer, key: 'buyer'),
          column('Category', 9, (row) => row.category, key: 'category'),
          column(
            'Item Name',
            14,
            (row) => row.itemName,
            maxLines: 2,
            key: 'itemName',
          ),
          column('Total Qty', 9, _formatQty, key: 'quantity'),
          column(
            'My Rank',
            7,
            (row) => _two(row.myRank),
            cell: (context, row) =>
                Text(_two(row.myRank), style: cellStyle.copyWith(fontSize: 15)),
            key: 'myRank',
          ),
          column(
            'My Last\nBid Price',
            9,
            (row) => _price(row.myLastBidPrice),
            cell: (context, row) =>
                Text(_price(row.myLastBidPrice), style: linkStyle),
            key: 'myLastBidPrice',
          ),
          column(
            'Lowest\nPrice',
            8,
            (row) => _price(row.lowestPrice),
            key: 'lowestPrice',
          ),
          column(
            'Total Response\nSuppliers',
            10,
            (row) => _two(row.responseSuppliers),
            key: 'responseSuppliers',
          ),
          column(
            'Duration',
            14,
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
            'Action',
            6,
            (row) => '',
            align: TextAlign.center,
            cell: (context, row) => Center(child: _actionMenu(row)),
          ),
        ],
      ),
    );
  }
}
