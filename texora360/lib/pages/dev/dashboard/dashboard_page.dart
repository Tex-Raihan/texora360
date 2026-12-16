import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';

import '../../../model/buyer/buyer.dart';
import '../../../model/order_book/order_book_pending_breakdown_model.dart';
import '../../../model/merchant_dashboard/merchant_dashboard_model.dart';
import '../../../model/conversation/direct_conversation_model.dart';
import '../../../model/conversation/direct_message_model.dart';
import '../../../models/item_detail_comment_model.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/auth_storage.dart';
import '../../../services/fetchapi.dart';
import '../../../utility/responsive.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/clear_filters_button.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/calendar_widget.dart';
import '../../../widgets/dashboard_kpi_widgets.dart';
import '../../../widgets/dropdown_button_widget.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/item_detail_comments_widget.dart';
import '../../../widgets/open_task_widget.dart';
import '../../../widgets/order_track_list_widget.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/stat_card_widget.dart';
import '../../../widgets/live_refresh.dart';

/// Dashboard landing page. The content panels will be added in later tasks.
class DashboardPage extends StatefulWidget {
  /// The API the Recent Activity feed reads. Tests pass their own; in the
  /// app it defaults to a [FetchApi] the card owns.
  final FetchApi? api;

  const DashboardPage({super.key, this.api});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage>
    with LiveRefresh<DashboardPage> {
  bool _chatOpen = false;
  DirectConversation? _selectedConversation;
  late final FetchApi _api = widget.api ?? FetchApi();

  /// The header's Buyer filter (#1855): the buyer's id, null for all.
  /// Every section that reads the dashboard follows it.
  int? _buyerId;
  List<BuyerSummary> _buyers = const [];

  late Future<MerchantDashboard> _dashboard = _fetchDashboard();
  late Future<MerchantDashboardStats> _stats = _fetchStats();

  Future<MerchantDashboard> _fetchDashboard() =>
      _api.fetchMerchantDashboard(buyerId: _buyerId);

  Future<MerchantDashboardStats> _fetchStats() =>
      _api.fetchMerchantDashboardStats(buyerId: _buyerId);

  /// The buyer picked in the header, by name; '' for all buyers.
  String get _buyerName {
    for (final b in _buyers) {
      if (b.id == _buyerId) return b.buyerName;
    }
    return '';
  }

  Future<void> _loadBuyers() async {
    try {
      final buyers = await _api.fetchSummaries();
      if (!mounted) return;
      buyers.sort(
        (a, b) =>
            a.buyerName.toLowerCase().compareTo(b.buyerName.toLowerCase()),
      );
      setState(() => _buyers = buyers);
    } catch (_) {
      // The filter then offers "All buyers" only.
    }
  }

  void _selectBuyer(int? id) {
    if (id == _buyerId) return;
    setState(() {
      _buyerId = id;
      _dashboard = _fetchDashboard();
      _stats = _fetchStats();
    });
  }

  @override
  void initState() {
    super.initState();
    _loadBuyers();
    // Live (#1464): the stat cards and Order Track List refresh when
    // orders, cost sheets or verifications change, same as the Open Tasks
    // and Process Bottlenecks panels below them.
    listenLive(
      resources: const {'orderbook', 'costsheet', 'uns_verification'},
      onChange: () {
        if (!mounted) return;
        setState(() {
          _dashboard = _fetchDashboard();
          _stats = _fetchStats();
        });
      },
    );
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final pagePadding = isLaptop
        ? const EdgeInsets.all(12)
        : const EdgeInsets.all(16);
    final sectionGap = isLaptop ? 8.0 : 16.0;

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: pagePadding,
          child: Column(
            children: [
              _DashboardTopBar(
                onChat: () => setState(() => _chatOpen = true),
                buyers: _buyers,
                buyerId: _buyerId,
                onBuyerSelected: _selectBuyer,
              ),
              SizedBox(height: isLaptop ? 12 : 6),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      FutureBuilder<MerchantDashboard>(
                        future: _dashboard,
                        builder: (context, snapshot) => Column(
                          children: [
                            FutureBuilder<MerchantDashboardStats>(
                              future: _stats,
                              builder: (context, statsSnapshot) => Column(
                                children: [
                                  _DashboardStatCards(stats: statsSnapshot.data),
                                  if (statsSnapshot.hasError)
                                    TextButton.icon(
                                      onPressed: () => setState(() {
                                        _stats = _fetchStats();
                                      }),
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('Dashboard stats could not be loaded. Retry'),
                                    ),
                                ],
                              ),
                            ),
                            SizedBox(height: sectionGap),
                            _DashboardWorkRow(
                              api: widget.api,
                              buyerId: _buyerId,
                              buyerName: _buyerName,
                              showConversation: _chatOpen,
                              selectedConversation: _selectedConversation,
                              onOpenConversation: (conversation) => setState(() {
                                _selectedConversation = conversation;
                                _chatOpen = true;
                              }),
                              onCloseConversation: () => setState(() {
                                _selectedConversation = null;
                                _chatOpen = false;
                              }),
                            ),
                            SizedBox(height: sectionGap),
                            _DashboardKpiProcessRow(buyerId: _buyerId),
                            SizedBox(height: sectionGap),
                            OrderTrackListWidget(
                              items: _trackItems(snapshot.data),
                              onViewAll: () => context.go('/dev/order-book'),
                            ),
                            if (snapshot.hasError)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: TextButton.icon(
                                  onPressed: () => setState(() {
                                    _dashboard = _fetchDashboard();
                                    _stats = _fetchStats();
                                  }),
                                  icon: const Icon(Icons.refresh),
                                  label: const Text(
                                    'Dashboard data could not be loaded. Retry',
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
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

  List<OrderTrackItem> _trackItems(MerchantDashboard? dashboard) {
    if (dashboard == null) return const [];
    OrderTrackStatus status(String state) => switch (state) {
      'complete' => OrderTrackStatus.complete,
      'in_progress' || 'sent_back' => OrderTrackStatus.warning,
      _ => OrderTrackStatus.pending,
    };
    return [
      for (final row in dashboard.orderTrack)
        OrderTrackItem(
          orderNumber: row.orderNo,
          styleNumber: row.styleNum,
          stages: [
            OrderTrackStage(
              status: status(row.costing.state),
              // Not yet approved: show how far the chain's 4 steps it's
              // got (e.g. "50%") rather than the generic stage label.
              warningLabel:
                  row.costing.costingPercentLabel ?? row.costing.stageLabel,
            ),
            OrderTrackStage(
              status: status(row.priceApproval.state),
              // Not every USN approved yet: show how far it's got (e.g.
              // "33%") rather than the generic stage label.
              warningLabel:
                  row.priceApproval.percentLabel ??
                  row.priceApproval.stageLabel,
            ),
            for (var i = 0; i < 8; i++)
              const OrderTrackStage(status: OrderTrackStatus.pending),
          ],
        ),
    ];
  }
}

class _DashboardStatCards extends StatelessWidget {
  const _DashboardStatCards({this.stats});

  final MerchantDashboardStats? stats;

  String _number(num? value, {bool money = false}) {
    if (value == null) return '—';
    final text = value % 1 == 0
        ? value.toInt().toString()
        : value.toStringAsFixed(2);
    return money ? '\$$text' : text;
  }

  @override
  Widget build(BuildContext context) {
    final cards = [
      ('No. of Style', _number(stats?.styles)),
      ('Order Qty', _number(stats?.orderQty)),
      ('FOB value', _number(stats?.fobValue, money: true)),
      ('CM value', _number(stats?.cmValue, money: true)),
      ('Avg. SMV', _number(stats?.avgSmv)),
      ('Machine Earning', _number(stats?.mcEarningPerDay, money: true)),
    ];
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!isLaptop) {
          const gap = 16.0;
          final cardWidth = (constraints.maxWidth - (gap * 5)) / 6;
          return Row(
            children: [
              for (var index = 0; index < cards.length; index++) ...[
                SizedBox(
                  width: cardWidth,
                  child: StatCardWidget(
                    label: cards[index].$1,
                    value: cards[index].$2,
                    cardHeight: 99,
                    contentPadding: const EdgeInsets.all(24),
                  ),
                ),
                if (index != cards.length - 1) const SizedBox(width: gap),
              ],
            ],
          );
        }

        const gap = 8.0;
        final cardWidth = (constraints.maxWidth - (gap * 5)) / 6;

        return Row(
          children: [
            for (var index = 0; index < cards.length; index++) ...[
              SizedBox(
                width: cardWidth,
                child: StatCardWidget(
                  label: cards[index].$1,
                  value: cards[index].$2,
                  // Keep the common StatCardWidget laptop treatment used
                  // by the other pages; desktop follows this design spec.
                  cardHeight: isLaptop ? null : 99,
                  contentPadding: isLaptop ? null : const EdgeInsets.all(24),
                ),
              ),
              if (index != cards.length - 1) const SizedBox(width: gap),
            ],
          ],
        );
      },
    );
  }
}

class _DashboardWorkRow extends StatelessWidget {
  final FetchApi? api;
  final bool showConversation;
  final DirectConversation? selectedConversation;
  final ValueChanged<DirectConversation>? onOpenConversation;
  final VoidCallback? onCloseConversation;

  /// The header's Buyer filter (#1855); null for all buyers.
  final int? buyerId;
  final String buyerName;

  const _DashboardWorkRow({
    this.api,
    this.showConversation = false,
    this.selectedConversation,
    this.onOpenConversation,
    this.onCloseConversation,
    this.buyerId,
    this.buyerName = '',
  });

  @override
  Widget build(BuildContext context) {
    final gap = Responsive.getDeviceType(context) == DeviceType.laptop
        ? 8.0
        : 16.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final openTasks = _DashboardOpenTasks(
          buyerId: buyerId,
          buyerName: buyerName,
        );
        final activity = showConversation
            ? ConversationDetailCard(
                api: api,
                conversation: selectedConversation,
                onBack: onCloseConversation,
              )
            : RecentActivityCard(
                api: api,
                onConversationTap: onOpenConversation,
              );

        // Preserve the desktop two-panel composition on laptop screens;
        // only very narrow tablet/mobile widths stack the panels.
        if ((!Responsive.isLaptop(context) && constraints.maxWidth < 1200) ||
            (Responsive.isLaptop(context) && constraints.maxWidth < 760)) {
          return Column(
            children: [
              SizedBox(width: double.infinity, child: openTasks),
              SizedBox(height: gap),
              SizedBox(width: double.infinity, child: activity),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Align the panel gutter with the gutter between the fourth and
            // fifth stat cards above it.
            Expanded(flex: 203, child: openTasks),
            SizedBox(width: gap),
            Expanded(flex: 100, child: activity),
          ],
        );
      },
    );
  }
}

/// Open Tasks with its "Order Breakdown" tab fed by real data: orders booked
/// with "Add size later" that still need their size breakdown (GET
/// /orderbook/pending-breakdown). The other tabs are still placeholders.
/// Tapping a row opens that order in the New Order form to fill in sizes;
/// the list reloads on return, so a fulfilled order drops off.
class _DashboardOpenTasks extends StatefulWidget {
  const _DashboardOpenTasks({this.buyerId, this.buyerName = ''});

  /// The header's Buyer filter (#1855); null for all buyers. Cost Sheet
  /// Data, Price Approval and Conversation are read for it; Order
  /// Breakdown is narrowed by its rows' buyer id, USN Verification by
  /// their buyer name (all its rows carry).
  final int? buyerId;
  final String buyerName;

  @override
  State<_DashboardOpenTasks> createState() => _DashboardOpenTasksState();
}

class _DashboardOpenTasksState extends State<_DashboardOpenTasks>
    with LiveRefresh<_DashboardOpenTasks> {
  static const _orderBreakdownTab = 'Order Breakdown';

  /// The merchandiser's tab: USNs whose "Verify Request" was confirmed in the
  /// UNS Pool, read back from backend2 GET /uns-verifications. It is theirs
  /// to act on, so only [_merchantRoles] see it — not Admin, not Source.
  static const _unsVerifyTab = 'USN Verification';

  /// The roles the verification tab belongs to, lowercased.
  static const _merchantRoles = {'merchandiser', 'head of merchant'};

  /// Three more sections from the same GET /merchant/dashboard payload:
  /// Cost Sheet Data, Price Approval and Conversation. Order Breakdown
  /// keeps its own richer endpoint (PO numbers, colour, created-by) rather
  /// than the dashboard's lighter order summary. Cost Sheet Data has no tab
  /// of its own — it fills the existing "Cost Sheet" tab already in
  /// [OpenTaskWidget.defaultTabs].
  static const _costSheetTab = 'Cost Sheet';
  static const _conversationTab = 'Conversation';

  static const _costSheetColumns = [
    'CS Number',
    'Buyer',
    'Style',
    'Order Qty',
    'Item Name',
    'Create date',
    'Due Since',
    'Assigned To',
    'Costing Status',
  ];

  /// Drawn as the compact field table (see [OpenTaskTabData.simple]), the
  /// same look as Process Bottlenecks' Price Approvals tab.
  static const _priceApprovalColumns = [
    'USN Number',
    'CS Number',
    'Item',
    'Approved Date',
    'Status',
  ];

  static const _conversationColumns = [
    'Order No',
    'Buyer',
    'Style',
    'Messages',
    'Item Name',
    'Create date',
    'Due Since',
    'Assigned To',
    'Status',
  ];

  static const _unsVerifyColumns = [
    'USN',
    'CS Number',
    'Buyer',
    'QTY',
    'Item Name',
    'Sent On',
    'Due Since',
    'Nominated Supplier',
    'Status',
  ];

  static const _orderBreakdownColumns = [
    'CS number',
    'PO',
    'PCD Date',
    'Ship Date',
    'Sales Contract Number',
    'PO QTY',
    'Status',
  ];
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

  final _fetchApi = FetchApi();
  List<OrderBookPendingBreakdown> _pending = const [];
  bool _loading = true;
  String? _error;

  /// The USNs waiting on the merchandiser (GET /uns-verifications); only
  /// loaded, and only shown, for a merchant-side role.
  List<UnsVerifyTask> _verifyTasks = const [];
  bool _verifyLoading = true;
  String? _verifyError;
  bool _isMerchant = false;

  /// Cost Sheet Data, Price Approval and Conversation, all read in one
  /// GET /merchant/dashboard call.
  List<MerchantCostSheet> _costSheets = const [];
  List<MerchantPriceApproval> _priceApprovals = const [];
  List<MerchantConversation> _conversations = const [];
  bool _extrasLoading = true;
  String? _extrasError;

  @override
  void initState() {
    super.initState();
    _load();
    _loadVerifyTasks();
    _loadExtras();
    // Live (#1464): the Order Breakdown and USN Verification tabs (and their
    // counts) refresh when orders, cost sheets or verifications change.
    listenLive(
      resources: const {'orderbook', 'costsheet', 'uns_verification'},
      onChange: () => Future.wait([_load(), _loadVerifyTasks(), _loadExtras()]),
    );
  }

  @override
  void didUpdateWidget(_DashboardOpenTasks old) {
    super.didUpdateWidget(old);
    if (old.buyerId != widget.buyerId) _loadExtras();
  }

  /// The Order Breakdown rows of the header's buyer.
  List<OrderBookPendingBreakdown> get _pendingShown => widget.buyerId == null
      ? _pending
      : [
          for (final p in _pending)
            if (p.buyerId == widget.buyerId) p,
        ];

  /// The USN Verification rows of the header's buyer, by name.
  List<UnsVerifyTask> get _verifyShown {
    final name = widget.buyerName.trim().toLowerCase();
    if (widget.buyerId == null || name.isEmpty) return _verifyTasks;
    return [
      for (final t in _verifyTasks)
        if (t.line.buyer.trim().toLowerCase() == name) t,
    ];
  }

  Future<void> _loadExtras() async {
    final quiet =
        liveRefreshing &&
        _extrasError == null &&
        (_costSheets.isNotEmpty ||
            _priceApprovals.isNotEmpty ||
            _conversations.isNotEmpty);
    if (!quiet) {
      setState(() {
        _extrasLoading = true;
        _extrasError = null;
      });
    }
    try {
      // 50 (the max) rather than the 10 default: the Price Approval tab
      // then filters to CEO-approved items, which skews toward the older
      // end of the newest-first list.
      final buyerId = widget.buyerId;
      final dashboard = await _fetchApi.fetchMerchantDashboard(
        limit: 50,
        buyerId: buyerId,
      );
      // A newer buyer was picked meanwhile: its own load answers.
      if (!mounted || buyerId != widget.buyerId) return;
      setState(() {
        _costSheets = dashboard.costSheets;
        _priceApprovals = dashboard.priceApprovals;
        _conversations = dashboard.conversations;
        _extrasLoading = false;
      });
    } catch (_) {
      if (!mounted || quiet) return;
      setState(() {
        _extrasLoading = false;
        _extrasError = 'Failed to load dashboard data';
      });
    }
  }

  Future<bool> _merchantRole() async {
    final role = (await AuthStorage.role ?? '').trim().toLowerCase();
    return _merchantRoles.contains(role);
  }

  @override
  void dispose() {
    _fetchApi.close();
    super.dispose();
  }

  Future<void> _load() async {
    // A live refresh (#1464) happens behind the tab: no spinner, and a
    // failure keeps the rows (the next change retries).
    final quiet = liveRefreshing && _pending.isNotEmpty && _error == null;
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final pending = await _fetchApi.fetchOrderBookPendingBreakdown();
      if (!mounted) return;
      setState(() {
        _pending = pending;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || quiet) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load pending order breakdowns';
      });
    }
  }

  Future<void> _loadVerifyTasks() async {
    // A live refresh (#1464) happens behind the tab (see _load).
    final quiet =
        liveRefreshing && _verifyTasks.isNotEmpty && _verifyError == null;
    final merchant = await _merchantRole();
    if (!mounted) return;
    setState(() {
      _isMerchant = merchant;
      if (!quiet) {
        _verifyLoading = merchant;
        _verifyError = null;
      }
    });
    // Nobody else sees the tab, so nothing to fetch.
    if (!merchant) return;
    try {
      final page = await _fetchApi.fetchUnsVerifications(pageSize: 50);
      if (!mounted) return;
      setState(() {
        _verifyTasks = page.items;
        _verifyLoading = false;
      });
    } catch (_) {
      if (!mounted || quiet) return;
      setState(() {
        _verifyLoading = false;
        _verifyError = 'Failed to load the USNs waiting to be verified';
      });
    }
  }

  Future<void> _openOrder(int orderId) async {
    context.go('/dev/order-book/new-order?id=$orderId');
  }

  void _openCostSheet(int orderBookId, {String? usn}) {
    context.go(
      Uri(
        path: '/dev/cost-sheet/details',
        queryParameters: {
          'orderBookId': '$orderBookId',
          if (usn != null && usn.isNotEmpty) 'usn': usn,
        },
      ).toString(),
    );
  }

  OpenTaskItem _costSheetItem(MerchantCostSheet c) => OpenTaskItem(
    csNumber: c.csNumber.isNotEmpty ? c.csNumber : c.orderNo,
    buyer: c.buyer,
    style: c.style,
    orderQty: c.orderQty.isNotEmpty ? c.orderQty : (c.qty == 0 ? '' : '${c.qty}'),
    itemName: c.itemName,
    createDate: _dateOnly(c.createDate),
    dueSince: c.dueSince.isNotEmpty
        ? c.dueSince
        : (c.daysSinceUpdate == 0 ? '' : '${c.daysSinceUpdate}'),
    assignedTo: c.assignedTo,
    status: c.status,
    imageUrl: c.styleImage,
    onTap: () => _openCostSheet(c.orderBookId),
  );

  String _dateOnly(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return '';
    final local = parsed.toLocal();
    return '${local.day.toString().padLeft(2, '0')} '
        '${_months[local.month - 1]} ${local.year}';
  }

  OpenTaskItem _priceApprovalItem(MerchantPriceApproval p) => OpenTaskItem(
    csNumber: p.usn,
    buyer: p.csNumber,
    style: p.itemName.isEmpty ? '-' : p.itemName,
    orderQty: '',
    itemName: '',
    createDate: '',
    dueSince: p.status,
    assignedTo: _date(p.approvedDate),
    status: p.statusLabel,
    imageUrl: p.styleImage,
    onTap: () => _openCostSheet(p.orderBookId, usn: p.usn),
  );

  OpenTaskItem _conversationItem(MerchantConversation c) => OpenTaskItem(
    csNumber: c.orderNo,
    buyer: c.buyer,
    style: c.style,
    orderQty: '${c.messageCount}',
    itemName: '-',
    createDate: '-',
    dueSince: '-',
    assignedTo: '-',
    status: c.unreadCount > 0 ? '${c.unreadCount} unread' : 'Read',
    onTap: () => _openCostSheet(c.orderBookId),
  );

  String _date(DateTime? d) {
    if (d == null) return '-';
    final local = d.toLocal();
    return '${local.day.toString().padLeft(2, '0')} '
        '${_months[local.month - 1]} ${local.year}';
  }

  OpenTaskItem _item(OrderBookPendingBreakdown p) => OpenTaskItem(
    csNumber: p.csNumber,
    buyer: p.poNumbers.join(', '),
    style: p.pcd,
    orderQty: p.shipDate,
    itemName: p.salesContractNumber,
    createDate: p.orderQty == 0 ? '' : '${p.orderQty}',
    dueSince: p.status,
    assignedTo: '',
    status: p.status,
    onTap: () => _openOrder(p.orderBookId),
  );

  /// One USN waiting on the merchandiser, as an Open Tasks row. Its status
  /// is no longer "Pending": the request has been sent.
  OpenTaskItem _verifyItem(UnsVerifyTask t) => OpenTaskItem(
    csNumber: t.line.usn.isEmpty ? '-' : t.line.usn,
    buyer: t.line.csNumber.isEmpty ? '-' : t.line.csNumber,
    style: t.line.buyer.isEmpty ? '-' : t.line.buyer,
    orderQty: t.line.qtyLabel,
    itemName: t.line.itemName.isEmpty ? '-' : t.line.itemName,
    createDate: _date(t.requestedAt),
    dueSince: '${t.daysWaiting ?? '-'}',
    assignedTo: t.line.supplier.isEmpty ? '-' : t.line.supplier,
    status: t.statusLabel,
    onTap: () => _confirmVerify(t),
  );

  /// Tapping the row asks the merchandiser to confirm. On YES the USN is
  /// verified: its status goes back to "pending" and it returns to the UNS
  /// Pool, where Sourcing can group it and send it out to bid.
  Future<void> _confirmVerify(UnsVerifyTask t) async {
    final yes = await showConfirmationPopup(
      context,
      message:
          'Are you sure you want to verify '
          '${t.line.usn.isEmpty ? 'this USN' : t.line.usn}?',
    );
    if (yes != true || !mounted) return;
    try {
      await _fetchApi.confirmUnsVerify(t.line.itemId);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            '${t.line.usn} verified and sent back to the USN Pool.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text('Could not verify: $e')));
    }
    if (mounted) await _loadVerifyTasks();
  }

  @override
  Widget build(BuildContext context) => OpenTaskWidget(
    tabs: [
      ...OpenTaskWidget.defaultTabs,
      _conversationTab,
      if (_isMerchant) _unsVerifyTab,
    ],
    liveTabs: {
      _orderBreakdownTab: OpenTaskTabData(
        tasks: [for (final p in _pendingShown) _item(p)],
        columns: _orderBreakdownColumns,
        loading: _loading,
        emptyMessage: _error ?? 'No orders waiting for a size breakdown',
      ),
      _costSheetTab: OpenTaskTabData(
        tasks: [for (final c in _costSheets) _costSheetItem(c)],
        columns: _costSheetColumns,
        loading: _extrasLoading,
        emptyMessage: _extrasError ?? 'No cost sheets to show',
      ),
      _conversationTab: OpenTaskTabData(
        tasks: [for (final c in _conversations) _conversationItem(c)],
        columns: _conversationColumns,
        loading: _extrasLoading,
        emptyMessage: _extrasError ?? 'No conversations to show',
      ),
      if (_isMerchant)
        _unsVerifyTab: OpenTaskTabData(
          tasks: [for (final t in _verifyShown) _verifyItem(t)],
          columns: _unsVerifyColumns,
          loading: _verifyLoading,
          emptyMessage: _verifyError ?? 'No USNs waiting to be verified',
        ),
    },
  );
}

/// The second dashboard row: KPI summaries on the left and the process table
/// on the right. Both columns retain the design's 16px gutter and 412px row
/// height, while stacking cleanly on smaller laptop widths.
class _DashboardKpiProcessRow extends StatefulWidget {
  const _DashboardKpiProcessRow({this.buyerId});

  /// The header's Buyer filter (#1855); null for all buyers.
  final int? buyerId;

  @override
  State<_DashboardKpiProcessRow> createState() =>
      _DashboardKpiProcessRowState();
}

class _DashboardKpiProcessRowState extends State<_DashboardKpiProcessRow>
    with LiveRefresh<_DashboardKpiProcessRow> {
  static const _riskItems = [
    DashboardKpiLegendItem(
      label: 'Within Time',
      value: 25,
      displayValue: '25%',
      color: AppColors.kpiOnTime,
    ),
    DashboardKpiLegendItem(
      label: 'Late Pending',
      value: 15,
      displayValue: '15%',
      color: AppColors.kpiLatePending,
    ),
    DashboardKpiLegendItem(
      label: 'Due Soon',
      value: 15,
      displayValue: '15%',
      color: AppColors.kpiDueSoon,
    ),
    DashboardKpiLegendItem(
      label: 'Critical Pending',
      value: 60,
      displayValue: '60%',
      color: AppColors.kpiDelayed,
    ),
  ];

  final _fetchApi = FetchApi();
  List<MerchantCostSheet> _costSheets = const [];
  List<MerchantPriceApproval> _priceApprovals = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    listenLive(resources: const {'costsheet'}, onChange: _load);
  }

  @override
  void didUpdateWidget(_DashboardKpiProcessRow old) {
    super.didUpdateWidget(old);
    if (old.buyerId != widget.buyerId) _load();
  }

  @override
  void dispose() {
    _fetchApi.close();
    super.dispose();
  }

  Future<void> _load() async {
    final quiet =
        liveRefreshing &&
        (_costSheets.isNotEmpty || _priceApprovals.isNotEmpty) &&
        _error == null;
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      // 50 (the max): Price Approvals filters to CEO-approved items.
      final buyerId = widget.buyerId;
      final dashboard = await _fetchApi.fetchMerchantDashboard(
        limit: 50,
        buyerId: buyerId,
      );
      // A newer buyer was picked meanwhile: its own load answers.
      if (!mounted || buyerId != widget.buyerId) return;
      setState(() {
        _costSheets = dashboard.costSheets;
        _priceApprovals = dashboard.priceApprovals;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || quiet) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load cost sheets';
      });
    }
  }

  static const _costSheetBottleneckColumns = [
    'CS number',
    'CS Submit date',
    'Style',
    'Status',
  ];
  static const _priceApprovalBottleneckColumns = [
    'CS Number',
    'USN',
    'Item Name',
    'Item Description',
    'Status',
  ];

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

  static String _date(DateTime? d) {
    if (d == null) return '-';
    final local = d.toLocal();
    return '${local.day.toString().padLeft(2, '0')} '
        '${_months[local.month - 1]} ${local.year}';
  }

  ProcessBottleneckItem _costSheetBottleneckItem(MerchantCostSheet c) =>
      ProcessBottleneckItem(
        csNumber: c.csNumber.isNotEmpty ? c.csNumber : c.orderNo,
        submitDate: _dateOnly(c.createDate),
        style: c.style,
        imageUrl: c.styleImage,
        status: c.status,
      );

  static String _dateOnly(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return '';
    final local = parsed.toLocal();
    return '${local.day.toString().padLeft(2, '0')} '
        '${_months[local.month - 1]} ${local.year}';
  }

  ProcessBottleneckItem _priceApprovalBottleneckItem(MerchantPriceApproval p) =>
      ProcessBottleneckItem(
        csNumber: p.csNumber,
        submitDate: p.usn,
        style: p.itemName,
        imageUrl: p.styleImage,
        status: p.statusLabel,
        extra: '',
      );

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    const kpiColumn = _DashboardKpiColumn();
    final processBottlenecks = ProcessBottlenecksWidget(
      height: isLaptop ? 349 : 412,
      onViewAll: () => context.go('/dev/cost-sheet'),
      liveTabs: {
        'Cost Sheet': ProcessBottleneckTabData(
          items: [for (final c in _costSheets) _costSheetBottleneckItem(c)],
          columns: _costSheetBottleneckColumns,
          loading: _loading,
          emptyMessage: _error ?? 'No cost sheets to show',
        ),
        'Price Approvals': ProcessBottleneckTabData(
          items: [
            for (final p in _priceApprovals)
              if (p.status == 'approved') _priceApprovalBottleneckItem(p),
          ],
          columns: _priceApprovalBottleneckColumns,
          loading: _loading,
          emptyMessage: _error ?? 'No price-approved items yet',
        ),
      },
    );
    final rowHeight = isLaptop ? 349.0 : 412.0;

    final gap = isLaptop ? 8.0 : 16.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep the desktop KPI/process row at laptop width. The columns use
        // the same 42/58 proportion as the 664px desktop KPI column.
        if ((!isLaptop && constraints.maxWidth < 1200) ||
            (isLaptop && constraints.maxWidth < 760)) {
          return Column(
            children: [
              SizedBox(
                width: double.infinity,
                height: rowHeight,
                child: kpiColumn,
              ),
              SizedBox(height: gap),
              SizedBox(
                width: double.infinity,
                height: rowHeight,
                child: processBottlenecks,
              ),
            ],
          );
        }

        if (!isLaptop) {
          return SizedBox(
            height: 412,
            child: Row(
              children: [
                SizedBox(width: 664, child: kpiColumn),
                SizedBox(width: 16),
                Expanded(child: processBottlenecks),
              ],
            ),
          );
        }

        return SizedBox(
          height: rowHeight,
          child: Row(
            children: [
              Expanded(flex: 42, child: kpiColumn),
              SizedBox(width: gap),
              Expanded(flex: 58, child: processBottlenecks),
            ],
          ),
        );
      },
    );
  }
}

class _DashboardKpiColumn extends StatelessWidget {
  const _DashboardKpiColumn();

  @override
  Widget build(BuildContext context) {
    final gap = Responsive.getDeviceType(context) == DeviceType.laptop
        ? 8.0
        : 16.0;
    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: DashboardKpiDonutCard(
                  title: 'KPI - PCD',
                  percentage: 35,
                  primaryLabel: 'On-Time',
                  primaryValue: '34 Total',
                  secondaryLabel: 'Delayed',
                  secondaryValue: '14 Total',
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: DashboardKpiDonutCard(
                  title: 'KPI - Shipment',
                  percentage: 65,
                  primaryLabel: 'On-Time',
                  primaryValue: '34 Total',
                  secondaryLabel: 'Delayed',
                  secondaryValue: '14 Total',
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: gap),
        const Expanded(
          child: DashboardRiskBreakdownCard(
            items: _DashboardKpiProcessRowState._riskItems,
          ),
        ),
      ],
    );
  }
}

class _DashboardPanel extends StatelessWidget {
  const _DashboardPanel({
    required this.child,
    this.height = 419,
    this.verticalPadding = 16,
  });

  final Widget child;
  final double height;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: EdgeInsets.symmetric(vertical: verticalPadding),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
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
}

/// Recent Activity: the newest rows of the activity log the caller can
/// see — edits, comments and replies across cost sheets and their item
/// lines. A row opens its cost sheet (and item line), Reply opens the
/// thread it belongs to, and View All the whole feed with every thread.
/// Refreshed every 30s and whenever a comments dialog closes.
///
/// This is where a merchandiser learns a USN Pool query was raised on
/// their cost sheet: the row is stamped with the sheet's owner, so it
/// reaches them, and it reads "query on `<field>`." rather than as a plain
/// comment — see `_rowAction`.
///
/// Public, rather than private to this page, so it can be rendered on its
/// own in a widget test — the whole dashboard is too heavy for one.
class RecentActivityCard extends StatefulWidget {
  /// The API the feed reads; the card makes (and closes) its own when
  /// none is given.
  final FetchApi? api;
  final ValueChanged<DirectConversation>? onConversationTap;

  const RecentActivityCard({super.key, this.api, this.onConversationTap});

  @override
  State<RecentActivityCard> createState() => _RecentActivityCardState();
}

class _RecentActivityCardState extends State<RecentActivityCard> {
  /// The card is laid out for six rows; fewer keep the same spacing.
  static const _rowSlots = 6;
  static const _refreshEvery = Duration(seconds: 30);

  late final FetchApi _api = widget.api ?? FetchApi();

  /// True for the one the card made itself: only that one is its to close.
  late final bool _ownsApi = widget.api == null;

  List<CommentEntry> _entries = const [];
  List<DirectConversation> _conversations = const [];
  bool _loaded = false;
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    _load();
    _refresh = Timer.periodic(_refreshEvery, (_) => _load());
  }

  @override
  void dispose() {
    _refresh?.cancel();
    if (_ownsApi) _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.fetchRecentActivities(pageSize: _rowSlots),
        _api.fetchConversationPeople(),
      ]);
      final entries = results[0] as List<CommentEntry>;
      final conversations = results[1] as List<DirectConversation>;
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _conversations = conversations;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  /// Only cost sheets and their item lines take comments.
  static bool _canReply(CommentEntry e) =>
      e.id != null &&
      e.entityId != null &&
      (e.entityType == 'costsheet' || e.entityType == 'item');

  /// "Esrat Jahan (Audit)" — the row's name part.
  static String _rowName(CommentEntry e) =>
      e.authorRole.isEmpty ? e.authorName : '${e.authorName} (${e.authorRole})';

  /// "comment. #G26-585" / "update cost sheet. #G26-585" — the row's
  /// action part, in the shape [_ActivityRow] colours by its first word.
  ///
  /// A comment carrying a title is a USN Pool query, and it is named as
  /// one ("query on Dye Type.") rather than as a plain comment: on the
  /// merchandiser's dashboard this row is how they learn a question was
  /// asked about their cost sheet, so it has to say what was asked about
  /// and read as something to answer.
  static String _rowAction(CommentEntry e) {
    final noun = switch (e.entityType) {
      'costsheet' => 'cost sheet',
      'item' => 'item',
      final other? => other,
      null => '',
    };
    final verb = switch (e.action) {
      'comment' when e.commentTitle.isNotEmpty => 'query on ${e.commentTitle}.',
      'comment' => 'comment.',
      'patch' || 'update' => 'update $noun.',
      'create' => 'created $noun.',
      'delete' => 'deleted $noun.',
      final other => '$other $noun.',
    };
    return e.ticketRef.isEmpty ? verb : '$verb ${e.ticketRef}';
  }

  void _open(CommentEntry e) {
    final orderBookId = e.orderBookId;
    if (orderBookId == null) return;
    context.go(
      Uri(
        path: '/dev/cost-sheet/details',
        queryParameters: {
          'orderBookId': '$orderBookId',
          if (e.entityType == 'item' && e.itemUsn != null) 'usn': e.itemUsn!,
        },
      ).toString(),
    );
  }

  Future<void> _reply(CommentEntry e) async {
    if (!_canReply(e)) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Replies can be added on cost sheets and items.'),
        ),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => CommentsPaneDialog(
        initialReplyTo: e,
        source: CommentThreadSource(
          load: () => _api.fetchActivityThread(e),
          // A reply answers the comment its Reply was tapped on; the bottom
          // box adds a new comment on this row's record.
          send: (text, replyTo) => _api.postActivityComment(
            replyTo?.entityType ?? e.entityType!,
            replyTo?.entityId ?? e.entityId!,
            text,
            parentId: replyTo?.id,
          ),
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _viewAll() async {
    await showDialog<void>(
      context: context,
      builder: (_) => CommentsPaneDialog(
        source: CommentThreadSource(
          load: () => _api.fetchRecentActivities(
            pageSize: 50,
            topLevel: true,
            withReplies: true,
          ),
          // Spans many records, so there is no one record for a new
          // comment: only replies, through each comment's Reply.
          canComment: false,
          send: (text, replyTo) async {
            if (replyTo == null || !_canReply(replyTo)) {
              throw StateError(
                'Replies can be added on cost sheets and items.',
              );
            }
            await _api.postActivityComment(
              replyTo.entityType!,
              replyTo.entityId!,
              text,
              parentId: replyTo.id,
            );
          },
        ),
      ),
    );
    if (mounted) _load();
  }

  Widget _emptyState() => Center(
    child: _loaded
        ? const Text(
            'No recent activity',
            style: TextStyle(fontSize: 12, color: Color(0xFF707070)),
          )
        : const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
  );

  Widget _viewAllButton(Widget label) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(onTap: _viewAll, child: label),
  );

  _ActivityRow _row(int index, {bool compact = false}) {
    final e = _entries[index];
    return _ActivityRow(
      name: _rowName(e),
      action: _rowAction(e),
      timeAgo: e.timeAgo,
      index: index,
      compact: compact,
      onOpen: e.orderBookId == null ? null : () => _open(e),
      onReply: () => _reply(e),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The dashboard's first panel is intentionally a dummy conversation
    // preview for now. Keep the activity implementation below available for
    // the eventual API-backed version, but present the design requested by
    // the dashboard mockup here.
    return _ConversationCard(
      onTap: widget.onConversationTap,
      conversations: _conversations,
    );

    /*
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    if (!isLaptop) return _desktopCard();

    final padding = isLaptop ? 12.0 : 16.0;
    final gap = isLaptop ? 8.0 : 16.0;
    final rowHeight = isLaptop ? 32.0 : 40.0;
    final rowGap = isLaptop ? 8.0 : 16.0;
    return _DashboardPanel(
      // Match the laptop Open Tasks panel's content-height scale.
      height: isLaptop ? 349 : 419,
      verticalPadding: padding,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: padding),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Recent Activity',
                    style: TextStyle(
                      fontSize: isLaptop ? 14 : 18,
                      height: 1.2,
                      fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                _viewAllButton(
                  Text(
                    'View All',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isLaptop ? 12 : 14,
                      height: 1.2,
                      fontWeight: FontWeight.w500,
                      color: AppColors.buttonBg,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: gap),
            Expanded(
              child: _entries.isEmpty
                  ? _emptyState()
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        // Spaced as for a full card, so fewer rows keep the
                        // same rhythm instead of spreading out.
                        final slots = _entries.length > _rowSlots
                            ? _entries.length
                            : _rowSlots;
                        final naturalHeight = rowHeight * slots;
                        final availableGap =
                            (constraints.maxHeight - naturalHeight) /
                            (slots - 1);
                        final hasRoom = availableGap >= rowGap;

                        return ListView.separated(
                          // The initial six activities fill the card. Once more are
                          // supplied, retain the compact row gap and allow scrolling.
                          physics: hasRoom
                              ? const NeverScrollableScrollPhysics()
                              : const AlwaysScrollableScrollPhysics(),
                          itemCount: _entries.length,
                          separatorBuilder: (_, _) =>
                              SizedBox(height: hasRoom ? availableGap : rowGap),
                          itemBuilder: (context, index) =>
                              _row(index, compact: isLaptop),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _desktopCard() => _DashboardPanel(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Recent Activity',
                  style: TextStyle(
                    fontSize: 18,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              _viewAllButton(
                const Text(
                  'View All',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                    color: AppColors.buttonBg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _entries.isEmpty
                ? _emptyState()
                : LayoutBuilder(
                    builder: (context, constraints) {
                      const rowHeight = 40.0;
                      final rowGap =
                          ((constraints.maxHeight - (rowHeight * _rowSlots)) /
                                  (_rowSlots - 1))
                              .clamp(0.0, double.infinity);
                      return ListView.separated(
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _entries.length.clamp(0, _rowSlots),
                        separatorBuilder: (_, _) => SizedBox(height: rowGap),
                        itemBuilder: (context, index) => _row(index),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );*/
  }
}

class _ConversationCard extends StatefulWidget {
  const _ConversationCard({this.onTap, this.conversations = const []});
  final ValueChanged<DirectConversation>? onTap;
  final List<DirectConversation> conversations;

  @override
  State<_ConversationCard> createState() => _ConversationCardState();
}

class _ConversationCardState extends State<_ConversationCard> {
  final _searchController = TextEditingController();

  String _timeAgo(String value) {
    final date = DateTime.tryParse(value)?.toLocal();
    if (date == null) return '';
    final difference = DateTime.now().difference(date);
    if (difference.inSeconds < 60) return 'now';
    if (difference.inMinutes < 60) return '${difference.inMinutes} m';
    if (difference.inHours < 24) return '${difference.inHours} h';
    if (difference.inDays == 1) return 'Yesterday';
    if (difference.inDays < 7) return '${difference.inDays} d';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final horizontal = isLaptop ? 12.0 : 16.0;
    final conversations = widget.conversations
        .where((item) => item.name.toLowerCase().contains(_searchController.text.toLowerCase()))
        .toList();

    return _DashboardPanel(
      height: isLaptop ? 349 : 419,
      child: Padding(
        padding: EdgeInsets.fromLTRB(horizontal, isLaptop ? 12 : 16, horizontal, 0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Conversation', style: TextStyle(fontSize: isLaptop ? 16 : 22, fontWeight: FontWeight.w500)),
                ),
                SizedBox(
                  width: isLaptop ? 168 : 256,
                  height: isLaptop ? 34 : 36,
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(fontSize: 12),
                    decoration: InputDecoration(
                      hintText: 'Search here...',
                      hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF999999)),
                      prefixIcon: const Icon(Icons.search, size: 16),
                      prefixIconConstraints: const BoxConstraints(minWidth: 32),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFE0E0E0))),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFE0E0E0))),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                padding: EdgeInsets.zero,
                itemCount: conversations.length,
                itemBuilder: (context, index) {
                  final item = conversations[index];
                  return GestureDetector(
                    onTap: widget.onTap == null ? null : () => widget.onTap!(item),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Stack(
                          children: [
                            CircleAvatar(radius: isLaptop ? 14 : 16, backgroundImage: item.imageUrl.isEmpty ? const AssetImage('assets/images/profile .png') : NetworkImage(item.imageUrl)),
                            Positioned(right: 0, bottom: 0, child: Container(width: 7, height: 7, decoration: BoxDecoration(color: const Color(0xFF27AE60), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1)))),
                          ],
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [Expanded(child: Text('${item.name} (${item.role})', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500))), Text(_timeAgo(item.createdAt), style: const TextStyle(fontSize: 11, color: Color(0xFF707070)))]),
                          const SizedBox(height: 2),
                          Text(item.preview, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0xFF777777))),
                        ])),
                      ],
                    ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The one-to-one chat panel opened from the dashboard Conversation list;
/// public so the CAD Dashboard can reuse it.
class ConversationDetailCard extends StatefulWidget {
  const ConversationDetailCard({super.key, this.api, required this.conversation, this.onBack});
  final FetchApi? api;
  final DirectConversation? conversation;
  final VoidCallback? onBack;

  @override
  State<ConversationDetailCard> createState() => _ConversationDetailCardState();
}

class _ConversationDetailCardState extends State<ConversationDetailCard> {
  final _messageController = TextEditingController();
  late final FetchApi _api = widget.api ?? FetchApi();
  List<DirectMessage> _messages = const [];
  String? _attachmentName;
  Uint8List? _attachmentBytes;
  String? _attachmentUrl;
  bool _uploadingAttachment = false;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _loadCurrentUser();
  }

  Future<void> _loadMessages() async {
    final userId = widget.conversation?.id;
    if (userId == null || userId == 0) return;
    try {
      final messages = await _api.fetchConversationMessages(userId);
      if (mounted) setState(() => _messages = messages);
    } catch (_) {}
  }

  Future<void> _pickAttachment() async {
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() {
      _attachmentName = picked.name;
      _attachmentBytes = bytes;
      _uploadingAttachment = true;
    });
    try {
      final url = await _api.uploadFile(bytes, picked.name);
      if (!mounted) return;
      setState(() {
        _attachmentUrl = url;
        _uploadingAttachment = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _attachmentName = null;
        _attachmentBytes = null;
        _attachmentUrl = null;
        _uploadingAttachment = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('File upload failed: $error')),
      );
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    final userId = widget.conversation?.id;
    if ((text.isEmpty && _attachmentUrl == null) ||
        userId == null ||
        _uploadingAttachment) return;
    _messageController.clear();
    try {
      final attachments = <Map<String, dynamic>>[];
      final fileName = _attachmentName;
      final url = _attachmentUrl;
      if (url != null && fileName != null) {
        attachments.add({
          'url': url,
          'name': fileName,
          'size': _attachmentBytes?.length ?? 0,
        });
      }
      final sent = await _api.sendConversationMessage(
        userId,
        text,
        attachments: attachments,
      );
      if (!mounted) return;
      setState(() {
        _attachmentName = null;
        _attachmentBytes = null;
        _attachmentUrl = null;
        _messages = [..._messages, sent];
      });
    } catch (_) {}
  }
  String _userName = 'User';
  String _userRole = '';

  Future<void> _loadCurrentUser() async {
    final name = await AuthStorage.name;
    final role = await AuthStorage.role;
    if (!mounted) return;
    setState(() {
      if (name != null && name.trim().isNotEmpty) _userName = name.trim();
      if (role != null && role.trim().isNotEmpty) _userRole = role.trim();
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    return _DashboardPanel(
      height: isLaptop ? 349 : 419,
      child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 8), child: Row(children: [
          IconButton(onPressed: widget.onBack, icon: const Icon(Icons.arrow_back_ios_new, size: 18), padding: EdgeInsets.zero, constraints: const BoxConstraints.tightFor(width: 28, height: 28)),
          const CircleAvatar(radius: 16, backgroundImage: AssetImage('assets/images/profile .png')),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.conversation?.name ?? _userName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            Text(widget.conversation?.role ?? (_userRole.isEmpty ? 'Authenticated user' : _userRole), style: const TextStyle(fontSize: 11, color: Color(0xFF777777))),
          ])),
          SizedBox(width: isLaptop ? 150 : 185, height: 34, child: TextField(decoration: InputDecoration(hintText: 'Search conversation...', hintStyle: const TextStyle(fontSize: 11), prefixIcon: const Icon(Icons.search, size: 15), prefixIconConstraints: const BoxConstraints(minWidth: 30), contentPadding: const EdgeInsets.symmetric(horizontal: 6), border: OutlineInputBorder(borderRadius: BorderRadius.circular(6))))),
        ])),
        const Divider(height: 1),
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 8), children: [
          for (final message in _messages) ...[
            _messageBubble(message),
          ],
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: Row(children: [
          GestureDetector(onTap: _pickAttachment, child: Container(width: 34, height: 34, decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle), child: const Icon(Icons.add, color: Colors.white))),
          const SizedBox(width: 8),
          Expanded(child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(border: Border.all(color: const Color(0xFFD5D5D5)), borderRadius: BorderRadius.circular(22)),
            child: Row(children: [
              if (_attachmentBytes != null)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Stack(children: [
                    ClipRRect(borderRadius: BorderRadius.circular(5), child: Image.memory(_attachmentBytes!, width: 42, height: 32, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.insert_drive_file, size: 24))),
                    if (_uploadingAttachment) const Positioned.fill(child: ColoredBox(color: Color(0x88FFFFFF), child: Center(child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))))),
                  ]),
                ),
              Expanded(child: TextField(controller: _messageController, onSubmitted: (_) => _sendMessage(), decoration: const InputDecoration(hintText: 'Add your perspective...', hintStyle: TextStyle(fontSize: 11), border: InputBorder.none, isDense: true))),
              const Icon(Icons.sentiment_satisfied_alt, size: 18),
            ]),
          )),
          IconButton(onPressed: _sendMessage, icon: const Icon(Icons.send, color: AppColors.primary)),
        ])),
      ]),
    );
  }

  Widget _bubble(String text, bool outgoing) => Padding(
    padding: EdgeInsets.only(left: outgoing ? 38 : 0, right: outgoing ? 0 : 38, bottom: 10),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!outgoing) const Padding(padding: EdgeInsets.only(right: 8), child: CircleAvatar(radius: 16, backgroundImage: AssetImage('assets/images/profile .png'))),
      Expanded(child: Align(alignment: outgoing ? Alignment.centerRight : Alignment.centerLeft, child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), decoration: BoxDecoration(color: outgoing ? AppColors.primary : Colors.white, border: outgoing ? null : Border.all(color: const Color(0xFFE0E0E0)), borderRadius: BorderRadius.circular(14)), child: Text(text, style: TextStyle(fontSize: 12, color: outgoing ? Colors.white : AppColors.textPrimary))))),
    ]),
  );

  Widget _messageBubble(DirectMessage message) => Padding(
    padding: EdgeInsets.only(left: message.mine ? 38 : 0, right: message.mine ? 0 : 38, bottom: 10),
    child: Align(
      alignment: message.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        padding: message.message.isEmpty && message.attachments.isNotEmpty
            ? EdgeInsets.zero
            : const EdgeInsets.all(8),
        decoration: message.message.isEmpty && message.attachments.isNotEmpty
            ? null
            : BoxDecoration(
                color: message.mine ? AppColors.primary : Colors.white,
                border: message.mine ? null : Border.all(color: const Color(0xFFE0E0E0)),
                borderRadius: BorderRadius.circular(14),
              ),
        child: Column(
          crossAxisAlignment: message.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (message.message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(message.message, style: TextStyle(fontSize: 12, color: message.mine ? Colors.white : AppColors.textPrimary)),
              ),
            for (final url in message.attachments)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 155,
                    height: 145,
                    color: const Color(0xFFE0E0E0),
                    padding: const EdgeInsets.all(8),
                    child: Image.network(url, fit: BoxFit.contain, errorBuilder: (_, _, _) => const Icon(Icons.insert_drive_file, size: 32)),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.name,
    required this.action,
    required this.timeAgo,
    required this.index,
    this.compact = false,
    this.onOpen,
    this.onReply,
  });

  final String name;
  final String action;
  final String timeAgo;
  final int index;
  final bool compact;

  /// Opens the row's cost sheet (and item line); null when it has none.
  final VoidCallback? onOpen;
  final VoidCallback? onReply;

  /// [child] tappable without any ink, so the row looks exactly as it did.
  static Widget _tappable(VoidCallback? onTap, Widget child) => onTap == null
      ? child
      : MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: child,
          ),
        );

  Color get _actionColor {
    // A query is a question waiting on this user, so it is the primary
    // colour rather than a comment's amber.
    if (action.startsWith('query')) return AppColors.primary;
    if (action.startsWith('comment')) return AppColors.activityComment;
    if (action.startsWith('update') || action.startsWith('Update')) {
      return AppColors.activityUpdate;
    }
    return AppColors.activityApproved;
  }

  String get _actionLabel {
    final referenceStart = action.indexOf('#');
    return referenceStart == -1 ? action : action.substring(0, referenceStart);
  }

  String get _reference {
    final referenceStart = action.indexOf('#');
    return referenceStart == -1 ? '' : action.substring(referenceStart);
  }

  @override
  Widget build(BuildContext context) {
    if (!compact) {
      return _DesktopActivityRow(
        name: name,
        action: action,
        timeAgo: timeAgo,
        index: index,
        onOpen: onOpen,
        onReply: onReply,
      );
    }
    return _tappable(
      onOpen,
      SizedBox(
        height: compact ? 32 : 40,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: compact ? 12 : 15,
              backgroundColor: AppColors.imagePlaceholder,
              backgroundImage: const AssetImage('assets/images/profile .png'),
            ),
            SizedBox(width: compact ? 8 : 10),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: compact ? 1 : 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          // Scale the complete text-and-reply group together
                          // at laptop widths. This retains the desktop order
                          // and prevents Reply from being pushed away from its
                          // CS reference.
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '$name ',
                                        style: AppTextStyles.activityText
                                            .copyWith(
                                              fontSize: compact ? 12 : null,
                                            ),
                                      ),
                                      TextSpan(
                                        text: _actionLabel,
                                        style: AppTextStyles.activityText
                                            .copyWith(
                                              fontSize: compact ? 12 : null,
                                              color: _actionColor,
                                            ),
                                      ),
                                      TextSpan(
                                        text: _reference,
                                        style: AppTextStyles.activityText
                                            .copyWith(
                                              fontSize: compact ? 12 : null,
                                              color: AppColors.primary,
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                      ),
                                    ],
                                  ),
                                  maxLines: 1,
                                  softWrap: false,
                                ),
                                SizedBox(width: compact ? 6 : 8),
                                _tappable(
                                  onReply,
                                  SizedBox(
                                    width: compact ? 38 : 50,
                                    height: compact ? 16 : 18,
                                    child: Center(
                                      child: Text(
                                        'Reply',
                                        style: TextStyle(
                                          fontSize: compact ? 12 : 14,
                                          height: 1.2,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.buttonBg,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: compact ? 1 : 2),
                    Text(
                      timeAgo,
                      style: TextStyle(
                        fontSize: compact ? 9 : 10,
                        color: const Color(0xFF707070),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: compact ? 12 : 16,
              height: compact ? 32 : 40,
              child: Center(
                child: Transform.translate(
                  offset: Offset(0, compact ? -3 : 0),
                  child: Image.asset(
                    'assets/icons/arrow.png',
                    width: compact ? 12 : 8,
                    height: compact ? 24 : 16,
                    color: AppColors.textMuted,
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

class _DesktopActivityRow extends _ActivityRow {
  const _DesktopActivityRow({
    required super.name,
    required super.action,
    required super.timeAgo,
    required super.index,
    super.onOpen,
    super.onReply,
  }) : super(compact: true);

  @override
  Widget build(BuildContext context) => _ActivityRow._tappable(
    onOpen,
    SizedBox(
      height: 40,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CircleAvatar(
            radius: 15,
            backgroundColor: AppColors.imagePlaceholder,
            backgroundImage: AssetImage('assets/images/profile .png'),
          ),
          const SizedBox(width: 10),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SizedBox(
              width: 365,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 365,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '$name ',
                                  style: AppTextStyles.activityText,
                                ),
                                TextSpan(
                                  text: _actionLabel,
                                  style: AppTextStyles.activityText.copyWith(
                                    color: _actionColor,
                                  ),
                                ),
                                TextSpan(
                                  text: _reference,
                                  style: AppTextStyles.activityText.copyWith(
                                    color: AppColors.primary,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            softWrap: false,
                          ),
                          const SizedBox(width: 8),
                          _ActivityRow._tappable(
                            onReply,
                            const SizedBox(
                              width: 50,
                              height: 18,
                              child: Center(
                                child: Text(
                                  'Reply',
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1.2,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.buttonBg,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    timeAgo,
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF707070),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          SizedBox(
            width: 16,
            height: 40,
            child: Center(
              child: Transform.translate(
                offset: const Offset(0, -4),
                child: Image.asset(
                  'assets/icons/arrow.png',
                  width: 16,
                  height: 32,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Dashboard header follows the same mobile/laptop/desktop layout contract as
/// the Order Book [_TopBar], using Dashboard-specific filters and copy.
class _DashboardTopBar extends StatelessWidget {
  const _DashboardTopBar({
    this.onChat,
    this.buyers = const [],
    this.buyerId,
    this.onBuyerSelected,
  });
  final VoidCallback? onChat;

  /// The Buyer filter's choices, the buyer picked (null: all) and what a
  /// pick calls (#1855).
  final List<BuyerSummary> buyers;
  final int? buyerId;
  final ValueChanged<int?>? onBuyerSelected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 900;
        // Use the same breakpoint source as FactoryDropdownButton. This keeps
        // every dashboard control on the same laptop/desktop visual mode.
        final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

        // At narrow laptop widths the whole filter row cannot fit next to the
        // title. Use the same stacked top-bar pattern used by other pages.
        if (isMobile || (isLaptop && constraints.maxWidth < 1120)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(child: _DashboardIdentity()),
                  const SizedBox(width: 10),
                  const NotificationIconButton(),
                  const SizedBox(width: 8),
                  ChatIconButton(onTap: onChat),
                ],
              ),
              SizedBox(height: isLaptop ? 12 : 16),
              _DashboardFilters(
                compact: isLaptop,
                buyers: buyers,
                buyerId: buyerId,
                onBuyerSelected: onBuyerSelected,
              ),
            ],
          );
        }

        if (isLaptop) {
          return SizedBox(
            width: double.infinity,
            height: 64,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const _DashboardIdentity(compact: true),
                const Spacer(),
                _DashboardFilters(
                  compact: true,
                  buyers: buyers,
                  buyerId: buyerId,
                  onBuyerSelected: onBuyerSelected,
                ),
                const SizedBox(width: 8),
                const NotificationIconButton(),
                const SizedBox(width: 8),
                ChatIconButton(onTap: onChat),
              ],
            ),
          );
        }

        // Full desktop layout from the dashboard design: the filter/action
        // group is exactly 1184 x 46 with 16px gaps.
        if (constraints.maxWidth >= 1450) {
          return SizedBox(
            width: double.infinity,
            height: 64,
            child: Row(
              children: [
                _DashboardIdentity(),
                Spacer(),
                _DashboardFilters(
                  includeGlobalActions: true,
                  onChat: onChat,
                  buyers: buyers,
                  buyerId: buyerId,
                  onBuyerSelected: onBuyerSelected,
                ),
              ],
            ),
          );
        }

        return SizedBox(
          width: double.infinity,
          height: 64,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _DashboardIdentity(),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _DashboardFilters(
                    buyers: buyers,
                    buyerId: buyerId,
                    onBuyerSelected: onBuyerSelected,
                  ),
                  NotificationIconButton(),
                  ChatIconButton(onTap: onChat),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DashboardIdentity extends StatelessWidget {
  const _DashboardIdentity({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      compact
          ? Text(
              'Merchandising Dashboard',
              style: AppTextStyles.pageTitle.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            )
          : const HeaderTitle(title: 'Merchandising Dashboard'),
      const SizedBox(height: 2),
      Text(
        'Joybordan Sarkar. Merchant',
        style: AppTextStyles.breadcrumb.copyWith(
          color: AppColors.textSecondary,
          fontSize: compact ? 10 : 11,
        ),
      ),
    ],
  );
}

class _DashboardFilters extends StatelessWidget {
  const _DashboardFilters({
    this.compact = false,
    this.includeGlobalActions = false,
    this.onChat,
    this.buyers = const [],
    this.buyerId,
    this.onBuyerSelected,
  });

  final bool compact;
  final bool includeGlobalActions;
  final VoidCallback? onChat;
  final List<BuyerSummary> buyers;
  final int? buyerId;
  final ValueChanged<int?>? onBuyerSelected;

  /// The Buyer filter's "all buyers" choice; the others are buyer ids.
  static const _allBuyers = 'all';

  @override
  Widget build(BuildContext context) {
    final height = compact ? 37.0 : 46.0;
    final fontSize = compact ? 12.0 : 14.0;
    final radius = compact ? 4.0 : 6.0;
    final gap = compact ? 8.0 : 16.0;

    FilterDropdownWidget filter(
      String label,
      double width, {
      bool calendar = false,
      List<String> options = const ['All'],
      ValueChanged<String>? onSelected,
      String Function(String option)? optionLabel,
      bool searchable = false,
      Key? key,
    }) => FilterDropdownWidget(
      key: key,
      label: label,
      width: includeGlobalActions
          ? double.infinity
          : (compact ? width * .80 : width),
      height: height,
      borderRadius: radius,
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
          : const EdgeInsets.fromLTRB(20, 13.5, 20, 13.5),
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
              offset: Offset(0, compact ? -4 : -6),
              child: SizedBox(
                width: compact ? 14 : 18,
                height: compact ? 14 : 18,
                child: Icon(
                  Icons.arrow_drop_down,
                  size: compact ? 24 : 30,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
      trailingIconSize: compact ? 12 : 18,
      trailingGap: compact ? null : 8,
      trailingIconColor: AppColors.textPrimary,
      options: calendar ? const [] : options,
      onSelected: onSelected ?? (_) {},
      optionLabel: optionLabel,
      searchable: searchable,
      onTap: calendar ? () {} : null,
    );

    // #1855: the Buyer filter, by buyer id (names may repeat).
    final names = {for (final b in buyers) '${b.id}': b.buyerName};
    final buyerFilter = filter(
      buyerId == null ? 'Buyer' : (names['$buyerId'] ?? 'Buyer'),
      111,
      key: const ValueKey('dashboard-buyer-filter'),
      options: [_allBuyers, for (final b in buyers) '${b.id}'],
      optionLabel: (o) => o == _allBuyers ? 'All buyers' : (names[o] ?? o),
      // Searchable: only that menu shows optionLabel (names, not ids).
      searchable: true,
      onSelected: (o) => onBuyerSelected?.call(int.tryParse(o)),
    );

    final filters = <Widget>[
      filter('Team', 112),
      FactoryDropdownButton(
        label: 'Factory',
        options: const ['All factories'],
        onSelected: (_) {},
        buttonWidth: 120,
        laptopButtonWidth: 92,
      ),
      filter('Order Number', 176),
      buyerFilter,
      filter('Style', 109),
      filter('PO', 89),
      _DashboardDateFilter(compact: compact),
      ClearFiltersButton(onPressed: () => onBuyerSelected?.call(null)),
    ];

    if (includeGlobalActions) {
      // Exact 1184px design row: fixed control widths keep each label and
      // icon visible instead of letting Expanded squeeze them unpredictably.
      const widths = [112.0, 120.0, 176.0, 111.0, 109.0, 89.0, 153.0, 100.0];
      const controlGap = 14.0;
      return SizedBox(
        width: 1184,
        height: 46,
        child: Row(
          children: [
            for (var index = 0; index < filters.length; index++) ...[
              SizedBox(width: widths[index], child: filters[index]),
              const SizedBox(width: controlGap),
            ],
            const NotificationIconButton(),
            const SizedBox(width: controlGap),
            ChatIconButton(onTap: onChat),
          ],
        ),
      );
    }

    return Wrap(
      spacing: gap,
      runSpacing: gap,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: filters,
    );
  }
}

/// Dashboard version of the Order Projection calendar control. Keeping this
/// state local prevents a date interaction from rebuilding the full page.
class _DashboardDateFilter extends StatefulWidget {
  const _DashboardDateFilter({required this.compact});

  final bool compact;

  @override
  State<_DashboardDateFilter> createState() => _DashboardDateFilterState();
}

class _DashboardDateFilterState extends State<_DashboardDateFilter> {
  final GlobalKey _buttonKey = GlobalKey();
  OverlayEntry? _popup;
  DateTime? _selectedDate;

  void _closePopup() {
    _popup?.remove();
    _popup = null;
  }

  void _openPopup() {
    _closePopup();

    final buttonContext = _buttonKey.currentContext;
    if (buttonContext == null) return;
    final buttonBox = buttonContext.findRenderObject() as RenderBox;
    final buttonPosition = buttonBox.localToGlobal(Offset.zero);
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox;

    const screenMargin = 16.0;
    final popupWidth = (overlayBox.size.width - screenMargin * 2)
        .clamp(280.0, 406.0)
        .toDouble();
    final left = (overlayBox.size.width - popupWidth - screenMargin)
        .clamp(screenMargin, double.infinity)
        .toDouble();

    _popup = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _closePopup,
            ),
          ),
          Positioned(
            left: left,
            top: buttonPosition.dy + buttonBox.size.height + 8,
            child: Material(
              color: Colors.white,
              elevation: 8,
              borderRadius: BorderRadius.circular(8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: popupWidth,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: CalendarWidget(
                    initialDate: _selectedDate ?? DateTime.now(),
                    width: popupWidth,
                    height: 330,
                    onDateChanged: (date) {
                      setState(() => _selectedDate = date);
                      _closePopup();
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    Overlay.of(context).insert(_popup!);
  }

  @override
  void dispose() {
    _closePopup();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    return KeyedSubtree(
      key: _buttonKey,
      child: FilterDropdownWidget(
        label: _selectedDate == null
            ? 'Date & Year'
            : MaterialLocalizations.of(
                context,
              ).formatCompactDate(_selectedDate!),
        width: compact ? 153 * .80 : 153,
        height: compact ? 37 : 46,
        borderRadius: compact ? 4 : 6,
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : const EdgeInsets.fromLTRB(20, 13.5, 20, 13.5),
        labelStyle: AppTextStyles.buttonSecondary.copyWith(
          fontSize: compact ? 12 : 14,
          height: 1.2,
        ),
        backgroundColor: const Color(0xFFEEEEEE),
        borderColor: const Color(0x1A191919),
        centerContent: true,
        trailingAsset: 'assets/icons/calender_plus.png',
        // Keep the calendar aligned with the compact 12px laptop label.
        trailingIconWidth: compact ? 12 : 20,
        trailingIconHeight: compact ? 12 : 20,
        trailingGap: compact ? 4 : 8,
        trailingIconColor: const Color(0xFF666666),
        onTap: _openPopup,
      ),
    );
  }
}
