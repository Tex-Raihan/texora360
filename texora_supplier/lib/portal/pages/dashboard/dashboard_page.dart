import 'dart:async';
import 'package:texora_supplier/portal/supplier_bid_updates.dart';
import 'package:texora_supplier/portal/supplier_notifications_provider.dart';
import 'package:flutter/material.dart';
import 'package:texora_supplier/portal/models/active_bid_model.dart';
import 'package:texora_supplier/portal/models/approved_price_model.dart';
import 'package:texora_supplier/portal/models/notification_item_model.dart';
import 'package:texora_supplier/portal/models/price_bidding_item_model.dart';
import 'package:texora_supplier/portal/models/supplier_kpi_model.dart';
import 'package:texora_supplier/portal/models/waiting_bid_model.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora_supplier/portal/widgets/approved_prices_list_widget.dart';
import 'package:texora_supplier/portal/widgets/dashboard_header.dart';
import 'package:texora_supplier/portal/widgets/notifications_panel_widget.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/portal/widgets/price_bidding_items_widget.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/widgets/stat_card_widget.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final FetchApi _api = FetchApi();
  final SupplierBidUpdates _live = SupplierBidUpdates();
  Timer? _refresh;
  bool _loadingBids = false;
  final Set<int> _responding = <int>{};
  List<PriceBiddingItem> _biddingItems = const [];
  List<ActiveBid> _activeBids = const [];
  List<WaitingBid> _optedOutBids = const [];
  List<NotificationItem> get _notifications => supplierNotifications.items;

  void _notificationsChanged() {
    if (mounted) setState(() {});
  }

  String _supplierName = '';
  @override
  void initState() {
    super.initState();
    supplierNotifications.addListener(_notificationsChanged);
    supplierNotifications.refresh();
    _loadSupplierName();
    _loadBiddingItems();
    _live.start((_) => _loadBiddingItems(), onOpen: _loadBiddingItems);
    _refresh = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _loadBiddingItems(),
    );
  }

  @override
  void dispose() {
    supplierNotifications.removeListener(_notificationsChanged);
    _live.close();
    _refresh?.cancel();
    _api.close();
    super.dispose();
  }

  Future<void> _loadSupplierName() async {
    try {
      final supplier = await _api.fetchMySupplier();
      if (!mounted) return;
      setState(() => _supplierName = supplier.supplierName);
    } catch (_) {
      // The dashboard still works without the name.
    }
  }

  Future<void> _loadBiddingItems() async {
    if (_loadingBids) return;
    _loadingBids = true;
    try {
      final result = await Future.wait([
        _api.fetchMyWaitingBids(),
        _api.fetchMyActiveBids(),
        _api.fetchMyOptedOutBids(),
      ]);
      if (!mounted) return;
      setState(() {
        final waiting = result[0].map(WaitingBid.fromJson).toList();
        _activeBids = result[1].map(ActiveBid.fromJson).toList();
        _optedOutBids = result[2].map(WaitingBid.fromJson).toList();
        _biddingItems = waiting.map((bid) {
          return PriceBiddingItem(
            bidId: bid.bidId,
            eventId: bid.eventId,
            accepted: bid.accepted,
            buyer: bid.buyer,
            category: bid.category,
            itemName: bid.itemName,
            deadline: bid.deadline,
            paused: bid.paused,
            remainingSeconds: bid.remainingSeconds,
            pausedAt: bid.pausedAt,
          );
        }).toList();
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load bidding items: $error')),
      );
    } finally {
      _loadingBids = false;
    }
  }

  Future<void> _respond(PriceBiddingItem item, {required bool accepted}) async {
    if (item.eventId <= 0 ||
        item.accepted ||
        _responding.contains(item.eventId)) {
      return;
    }
    _responding.add(item.eventId);
    try {
      if (accepted) {
        await _api.joinMyBid(item.eventId);
      } else {
        await _api.optOutOfMyBid(item.eventId);
      }
      if (!mounted) return;
      await _loadBiddingItems();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              accepted
                  ? '${item.bidId}: joined successfully'
                  : '${item.bidId} moved to the opted-out list',
            ),
          ),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              accepted
                  ? 'Could not join bid: $error'
                  : 'Could not opt out: $error',
            ),
          ),
        );
    } finally {
      _responding.remove(item.eventId);
    }
  }

  List<SupplierKpi> get _kpis {
    final now = DateTime.now();
    final tomorrow = now.add(const Duration(hours: 24));
    final closingSoon = [
      ..._biddingItems.map((bid) => bid.deadline),
      ..._activeBids.map((bid) => bid.deadline),
    ].where((date) => date.isAfter(now) && date.isBefore(tomorrow)).length;
    return [
      SupplierKpi(
        label: 'Bidding invitations',
        value: '${_biddingItems.length}',
      ),
      SupplierKpi(label: 'Active bids', value: '${_activeBids.length}'),
      SupplierKpi(
        label: 'Leading bids',
        value: '${_activeBids.where((bid) => bid.myRank == 1).length}',
      ),
      SupplierKpi(label: 'Closing in 24 hours', value: '$closingSoon'),
      SupplierKpi(label: 'Opted-out bids', value: '${_optedOutBids.length}'),
      SupplierKpi(
        label: 'Total bidding items',
        value:
            '${_biddingItems.length + _activeBids.length + _optedOutBids.length}',
      ),
    ];
  }

  void _markAllNotificationsRead() {
    supplierNotifications.markAllRead();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final sectionGap = isLaptop ? 8.0 : 16.0;

    return SupplierPortalLayout(
      content: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(isLaptop ? 12 : 16),
          child: Column(
            children: [
              DashboardHeader(
                title: _supplierName,
                subtitle: 'Welcome back!',
                hasUnreadChat: true,
                hasUnreadNotifications: _notifications.any(
                  (item) => !item.isRead,
                ),
              ),
              SizedBox(height: isLaptop ? 12 : 16),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      _DashboardStatCards(cards: _kpis),
                      SizedBox(height: sectionGap),
                      _DashboardTopRow(
                        items: _biddingItems,
                        onAccept: (item) => _respond(item, accepted: true),
                        onDecline: (item) => _respond(item, accepted: false),
                        notifications: _notifications,
                        onMarkAllRead: _markAllNotificationsRead,
                      ),
                      SizedBox(height: sectionGap),
                      const _DashboardApprovedPrices(items: []),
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

class _DashboardStatCards extends StatelessWidget {
  const _DashboardStatCards({required this.cards});

  final List<SupplierKpi> cards;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final isDesktop = Responsive.isDesktop(context);
    final columns = Responsive.isMobile(context)
        ? 2
        : Responsive.isTablet(context)
        ? 3
        : 6;
    final gap = isLaptop ? 8.0 : 16.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth =
            ((constraints.maxWidth - (gap * (columns - 1))) / columns)
                .floorToDouble();
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards)
              SizedBox(
                width: cardWidth,
                child: StatCardWidget(
                  label: card.label,
                  value: card.value,
                  cardHeight: isDesktop ? 99 : null,
                  contentPadding: isDesktop ? const EdgeInsets.all(24) : null,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DashboardTopRow extends StatelessWidget {
  const _DashboardTopRow({
    required this.onAccept,
    required this.onDecline,
    required this.items,
    required this.notifications,
    required this.onMarkAllRead,
  });

  final ValueChanged<PriceBiddingItem> onAccept;
  final ValueChanged<PriceBiddingItem> onDecline;
  final List<PriceBiddingItem> items;
  final List<NotificationItem> notifications;
  final VoidCallback onMarkAllRead;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final stacked =
        Responsive.isMobile(context) || Responsive.isTablet(context);
    final gap = isLaptop ? 8.0 : 16.0;
    final panelHeight = isLaptop ? 300.0 : 340.0;

    if (stacked) {
      return Column(
        children: [
          PriceBiddingItemsWidget(
            items: items,
            onAccept: onAccept,
            onDecline: onDecline,
          ),
          SizedBox(height: gap),
          _DashboardNotifications(
            items: notifications,
            height: 300,
            onMarkAllRead: onMarkAllRead,
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: PriceBiddingItemsWidget(
            items: items,
            height: panelHeight,
            onAccept: onAccept,
            onDecline: onDecline,
          ),
        ),
        SizedBox(width: gap),
        Expanded(
          flex: 1,
          child: _DashboardNotifications(
            items: notifications,
            height: panelHeight,
            onMarkAllRead: onMarkAllRead,
          ),
        ),
      ],
    );
  }
}

class _DashboardNotifications extends StatelessWidget {
  const _DashboardNotifications({
    required this.items,
    required this.onMarkAllRead,
    this.height,
  });

  final List<NotificationItem> items;
  final VoidCallback onMarkAllRead;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return NotificationsPanelWidget(
      items: items,
      height: height,
      onMarkAllRead: onMarkAllRead,
    );
  }
}

class _DashboardApprovedPrices extends StatelessWidget {
  const _DashboardApprovedPrices({required this.items});

  final List<ApprovedPrice> items;

  @override
  Widget build(BuildContext context) {
    return ApprovedPricesListWidget(
      items: items,
      onOpenQuotation: (item) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Open ${item.quotationId}')));
      },
    );
  }
}
