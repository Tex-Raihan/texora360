import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/pages/dev/items_groups/launch_bidding_form.dart'
    show formatBiddingDate;
import 'package:texora360/pages/dev/pending_approvals/send_bid_for_approval.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/pages/dev/uns_pool/usn_link.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:texora360/widgets/confirmation_popup.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/stat_card_widget.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:texora360/pages/dev/bidding/active_bid/bid_supplier_comments_dialog.dart';

String _money(double value, [int decimals = 2]) {
  final parts = value.abs().toStringAsFixed(decimals).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => ',',
  );
  return '$whole.${parts[1]}';
}

/// 1200 -> "1,200"; 1200.5 -> "1,200.50".
String _qty(double value) {
  if (value == value.roundToDouble()) {
    return _money(value).replaceAll(RegExp(r'\.00$'), '');
  }
  return _money(value);
}

/// Pending Approvals details: one closed bid, loaded from backend2
/// (`GET /bidding-events/:id/details`) — its totals, bid information, the
/// items it was launched with and the suppliers ranked on it.
class PendingApprovalsDetailsPage extends StatefulWidget {
  /// The bid's id. When it is 0 the bid is found by [bidId], its code.
  final int eventId;

  /// The bid's code ("BE-0037"), for the breadcrumb until it has loaded.
  final String bidId;

  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const PendingApprovalsDetailsPage({
    super.key,
    this.eventId = 0,
    this.bidId = '',
    this.api,
  });

  @override
  State<PendingApprovalsDetailsPage> createState() =>
      _PendingApprovalsDetailsPageState();
}

class _PendingApprovalsDetailsPageState
    extends State<PendingApprovalsDetailsPage> {
  static const _teal = Color(0xFF0E9384);
  static const _green = Color(0xFF22BB33);
  static const _red = Color(0xFFDC2626);
  static const _mutedText = Color(0xFF707070);
  static const _darkText = Color(0xFF2F2F2F);

  static const _tableDecoration = BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.all(Radius.circular(8)),
    boxShadow: [
      BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
    ],
  );

  late final FetchApi _api = widget.api ?? FetchApi();

  BiddingDetails? _details;
  String? _error;
  bool _sending = false;

  bool get _hasBids => (_details?.summary.bidsReceived ?? 0) > 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _snack(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  /// "Send for approval", the same as the list's Action menu: after a
  /// confirmation the bid goes straight to the CEO (Price Approvals) and this
  /// page returns to the Pending Approvals list, which no longer holds it.
  Future<void> _sendForApproval() async {
    final details = _details;
    if (details == null) return;
    final code = details.event.code;
    final singleBid = details.summary.bidsReceived == 1;
    final confirmed = await showConfirmationPopup(
      context,
      message: singleBid
          ? 'Only one supplier bid was received. Send $code for approval as a single bid?'
          : 'Send $code for approval?',
    );
    if (confirmed != true || !mounted) return;
    setState(() => _sending = true);
    try {
      await sendBidToCeo(_api, details.event.id);
      if (!mounted) return;
      _snack('$code is sent to the CEO for approval.');
      context.go('/dev/pending-approvals');
    } catch (e) {
      if (mounted) _snack('Could not send $code for approval: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openRecovery({required String message}) async {
    final details = _details;
    if (details == null) return;
    try {
      final next = await _api.relaunchBiddingEvent(details.event.id);
      if (!mounted) return;
      _snack(message);
      context.go('/dev/launch-bidding?source=${next.source}&event=${next.id}');
    } catch (e) {
      if (mounted) _snack('Could not reopen ${details.event.code}: $e');
    }
  }

  Future<void> _returnToPool() async {
    final details = _details;
    if (details == null) return;
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Return the USNs in ${details.event.code} to the USN Pool?',
    );
    if (confirmed != true || !mounted) return;
    try {
      final draft = await _api.relaunchBiddingEvent(details.event.id);
      await _api.cancelBiddingEvent(draft.id);
      if (!mounted) return;
      _snack(
        '${details.event.code} was kept in history and its USNs returned.',
      );
      context.go('/dev/uns-pool');
    } catch (e) {
      if (mounted) _snack('Could not return these USNs: $e');
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      var id = widget.eventId;
      if (id == 0) {
        // Opened by code only (an old link): find the bid it names.
        final found = await _api.fetchBiddingEvents(
          statuses: const [biddingStatusClosed],
          search: widget.bidId,
          pageSize: 50,
        );
        final match = found.items.where((e) => e.code == widget.bidId);
        if (match.isEmpty) throw 'Bid ${widget.bidId} was not found.';
        id = match.first.id;
      }
      final details = await _api.fetchBiddingDetails(id);
      if (mounted) setState(() => _details = details);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final details = _details;

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: isLaptop
              ? Responsive.pagePadding(context)
              : const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context, isLaptop, details),
              const SizedBox(height: 20),
              Expanded(
                child: details == null
                    ? _buildPlaceholder()
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildStatCards(details),
                            const SizedBox(height: 16),
                            _buildInfoCard(isLaptop, details),
                            const SizedBox(height: 16),
                            _buildCsTable(details),
                            const SizedBox(height: 16),
                            _buildSupplierTable(details),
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

  Widget _buildPlaceholder() {
    if (_error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Failed to load this bid', style: AppTextStyles.pageTitle),
          const SizedBox(height: 8),
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          SecondaryButton(label: 'Retry', onPressed: _load),
        ],
      ),
    );
  }

  // ── Header ──

  Widget _buildHeader(
    BuildContext context,
    bool isLaptop,
    BiddingDetails? details,
  ) {
    final code = details?.event.code ?? widget.bidId;
    final crumbs = ['Dashboard', 'Pending Approvals', code, 'Details'];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _sel(
                'Pending Approvals',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Breadcrumb(
                crumbs: crumbs,
                routes: const ['/dev/dashboard', '/dev/pending-approvals'],
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const HeaderTitle(title: 'Pending Approvals'),
              Breadcrumb(
                crumbs: crumbs,
                routes: const ['/dev/dashboard', '/dev/pending-approvals'],
              ),
            ],
          );

    final button = Responsive.actionButtonSpec(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        title,
        const Spacer(),
        if (details != null && !_hasBids)
          PopupMenuButton<String>(
            tooltip: 'Recovery actions',
            onSelected: (action) {
              switch (action) {
                case 'rebid':
                  _openRecovery(
                    message: 'Set the new timeline, suppliers, then relaunch.',
                  );
                  break;
                case 'extend':
                  _openRecovery(
                    message:
                        'Set the additional bidding days, then launch again.',
                  );
                  break;
                case 'supplier':
                  _openRecovery(
                    message:
                        'Add manual or suggested suppliers before relaunching.',
                  );
                  break;
                case 'offline':
                  _openRecovery(
                    message:
                        'Use Add Supplier to record the offline quotation and proof.',
                  );
                  break;
                case 'pool':
                  _returnToPool();
                  break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rebid', child: Text('Re-bid')),
              PopupMenuItem(value: 'extend', child: Text('Extend deadline')),
              PopupMenuItem(value: 'supplier', child: Text('Add supplier')),
              PopupMenuItem(
                value: 'offline',
                child: Text('Add offline quotation'),
              ),
              PopupMenuItem(
                value: 'pool',
                child: Text("Return to Item's Groups / USN Pool"),
              ),
            ],
            child: Container(
              height: button.height,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _teal,
                borderRadius: BorderRadius.circular(button.borderRadius),
              ),
              child: const Text(
                'Resolve no-bid',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          )
        else
          SizedBox(
            height: button.height,
            child: ElevatedButton.icon(
              onPressed: details == null || _sending || !_hasBids
                  ? null
                  : _sendForApproval,
              icon: Icon(Icons.check, size: button.fontSize + 2),
              label: Text(
                'Send for approval',
                style: TextStyle(
                  fontSize: button.fontSize,
                  fontWeight: button.fontWeight,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(button.borderRadius),
                ),
              ),
            ),
          ),
        const SizedBox(width: 10),
        NotificationIconButton(onTap: () {}),
        ChatIconButton(onTap: () {}),
      ],
    );
  }

  // ── Summary cards ──

  Widget _buildStatCards(BiddingDetails details) {
    final s = details.summary;
    // One selection group per card: a drag selects the label and value of
    // that card only, never the neighbouring cards.
    Widget card(StatCardWidget c) =>
        Expanded(child: SelectableTextGroup(child: c));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        card(
          StatCardWidget(
            label: 'Total Gross CS Price',
            value: '\$${_money(s.totalBudgetedValue, 4)}',
          ),
        ),
        const SizedBox(width: 16),
        card(
          StatCardWidget(
            label: 'Total Required Qty',
            value: _qty(s.totalRequiredQty),
            unit: s.unit.isEmpty ? null : s.unit,
          ),
        ),
        const SizedBox(width: 16),
        card(
          StatCardWidget(
            label: 'Avg. Budgeted price',
            value: '\$${s.avgBudgetedPrice.toStringAsFixed(4)}',
          ),
        ),
        const SizedBox(width: 16),
        card(
          StatCardWidget(
            label: 'Item Name',
            value: s.itemName.isNotEmpty ? s.itemName : _itemNameOf(details),
            compactValue: true,
          ),
        ),
      ],
    );
  }

  // ── Bid information card ──

  /// The item's name, or "N items" when the bid's lines differ.
  static String _itemNameOf(BiddingDetails details) {
    final names = {
      for (final l in details.event.items)
        if (l.line.itemName.isNotEmpty) l.line.itemName,
    };
    if (names.isEmpty) return '-';
    return names.length == 1 ? names.first : '${names.length} items';
  }

  /// The lines' category, or "Mixed" when they differ.
  static String _categoryOf(BiddingDetails details) {
    final categories = {
      for (final l in details.event.items)
        if (l.line.category.isNotEmpty) l.line.categoryLabel,
    };
    if (categories.isEmpty) return '-';
    if (categories.length > 1) return 'Mixed';
    return categories.first;
  }

  /// "Nominated" / "Non-Nominated" / "Mixed", from the bid's lines.
  static String _sourceOf(BiddingDetails details) {
    final lines = details.event.items;
    if (lines.isEmpty) return '-';
    final nominated = lines.where((l) => l.line.nominated).length;
    if (nominated == 0) return 'Non-Nominated';
    return nominated == lines.length ? 'Nominated' : 'Mixed';
  }

  Widget _buildInfoCard(bool isLaptop, BiddingDetails details) {
    final s = details.summary;
    final labelStyle = AppTextStyles.tableData.copyWith(
      fontSize: isLaptop ? 12 : 14,
      fontWeight: FontWeight.w500,
      color: _mutedText,
    );
    final valueStyle = labelStyle.copyWith(
      fontSize: isLaptop ? 14 : 16,
      color: _darkText,
    );

    // One selection group per field: a drag selects the label and its value
    // together, never the neighbouring fields.
    Widget field(String label, Widget value) => Expanded(
      child: SelectableTextGroup(
        child: Row(
          children: [
            Flexible(
              flex: 3,
              child: Text(
                '$label: ',
                style: labelStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Flexible(flex: 2, child: value),
          ],
        ),
      ),
    );

    Widget text(String v) => _sel(v, style: valueStyle);

    final statusPill = Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: s.status == biddingStatusClosed && s.bidsReceived == 0
              ? _red
              : _green,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          s.status == biddingStatusClosed && s.bidsReceived == 0
              ? 'Closed – No Bids'
              : s.status == biddingStatusClosed
              ? 'Complete'
              : biddingStatusLabel(s.status),
          style: labelStyle.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
      ),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: _tableDecoration,
      child: Column(
        children: [
          Row(
            children: [
              field(
                'Category',
                text(
                  s.categoryLabel.isNotEmpty
                      ? s.categoryLabel
                      : _categoryOf(details),
                ),
              ),
              field('Source', text(_sourceOf(details))),
              field(
                'System Invited Supplier',
                text('${s.invitedSupplierCount}'),
              ),
              field(
                'Target Price',
                text(s.targetPrice == 0 ? '-' : '\$${_money(s.targetPrice)}'),
              ),
              field(
                'Bidding Timeline',
                text(
                  '${s.biddingDays.toString().padLeft(2, '0')} '
                  '${s.biddingDays == 1 ? 'Day' : 'Days'}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              field('Bids Received', text('${s.bidsReceived}')),
              field(
                'Bidding Deadline',
                text(
                  s.deadline == null
                      ? '-'
                      : formatBiddingDate(s.deadline!.toLocal()),
                ),
              ),
              field('Bidding Status', statusPill),
              // No bidding link is stored for a bid yet.
              field('Bidding Link', text('-')),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),
          // The note the CEO wrote when re-bidding this bid.
          if (details.event.ceoComment.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                field('CEO Comment', text(details.event.ceoComment.trim())),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// The line's cost sheet, in a new browser tab.
  void _openCostSheet(UnsLine line) {
    // Same app address, pointing at the cost sheet route.
    final url = Uri.base.replace(
      fragment: '/dev/cost-sheet/details?orderBookId=${line.orderBookId}',
    );
    launchUrl(url, webOnlyWindowName: '_blank');
  }

  // ── CS table (one row per USN) ──

  Widget _buildCsTable(BiddingDetails details) {
    const headerHeight = 44.0;
    const rowHeight = 48.0;
    final lines = [for (final l in details.event.items) l.line];

    final cellStyle = AppTextStyles.tableData.copyWith(
      fontWeight: FontWeight.w500,
      fontSize: 12,
      height: 1.2,
      letterSpacing: 0,
      color: _darkText,
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);

    // Link-styled but selectable: these links have no action yet, and the
    // selection area of a selectable text would take a click anyway.
    Widget link(String text) => Align(
      alignment: Alignment.centerLeft,
      child: _linkCursor(
        SelectableOverflowText(
          text,
          style: cellStyle.copyWith(
            color: AppColors.primary,
            decoration: TextDecoration.underline,
            decorationColor: AppColors.primary,
          ),
        ),
      ),
    );

    UniversalListColumn<UnsLine> column(
      String label,
      int flex,
      String Function(UnsLine row) value, {
      TextAlign align = TextAlign.left,
      bool isLink = false,
      bool usn = false,
      ValueChanged<UnsLine>? onTap,
    }) => UniversalListColumn<UnsLine>(
      label: label,
      flex: flex,
      textAlign: align,
      headerAlign: TextAlign.left,
      hasFilter: true,
      headerStyle: headerStyle,
      valueOf: value,
      cellBuilder: (context, row) => usn
          ? UsnLink(
              itemId: row.itemId,
              csNumber: row.csNumber,
              usn: row.usn,
              api: _api,
              child: link(value(row)),
            )
          // A link that opens something: plain Text, as the selectable one in
          // link() would take the click itself.
          : onTap != null && row.orderBookId > 0
          ? Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: () => onTap(row),
                child: Text(
                  value(row),
                  style: cellStyle.copyWith(
                    color: AppColors.primary,
                    decoration: TextDecoration.underline,
                    decorationColor: AppColors.primary,
                  ),
                ),
              ),
            )
          : isLink
          ? link(value(row))
          : Align(
              alignment: align == TextAlign.center
                  ? Alignment.center
                  : Alignment.centerLeft,
              child: _sel(value(row), style: cellStyle, textAlign: align),
            ),
    );

    String orDash(String v) => v.isEmpty ? '-' : v;

    return Container(
      height: headerHeight + rowHeight * (lines.isEmpty ? 1 : lines.length),
      decoration: _tableDecoration,
      clipBehavior: Clip.antiAlias,
      child: lines.isEmpty
          ? const Center(child: Text('No items on this bid'))
          : UniversalTableWidget<UnsLine>(
              pageKey: 'pending_approval_details_cs',
              rows: lines,
              headerHeight: headerHeight,
              rowHeight: rowHeight,
              columns: [
                column(
                  'CS Number',
                  10,
                  (r) => orDash(r.csNumber),
                  isLink: true,
                  onTap: _openCostSheet,
                ),
                column('Buyer', 10, (r) => orDash(r.buyer)),
                column('Category', 9, (r) => orDash(r.categoryLabel)),
                column(
                  'USN',
                  10,
                  (r) => orDash(r.usn),
                  isLink: true,
                  usn: true,
                ),
                column('Item Name', 11, (r) => orDash(r.itemName)),
                column('Item Description', 14, (r) => orDash(r.description)),
                column(
                  'QTY',
                  8,
                  (r) => '${_qty(r.qty)} ${r.unit}'.trim(),
                  align: TextAlign.center,
                ),
                column(
                  'CS Price/pc',
                  9,
                  (r) => '\$${r.price.toStringAsFixed(4)}',
                  align: TextAlign.center,
                ),
                column(
                  'Total CS Value',
                  10,
                  (r) => '\$${_money(r.totalValue, 4)}',
                  align: TextAlign.center,
                ),
                column(
                  'Due Day',
                  7,
                  (r) => r.dueDays == null ? '-' : '${r.dueDays}',
                  align: TextAlign.center,
                ),
              ],
            ),
    );
  }

  // ── Supplier ranking table ──
  /// Opens the supplier's comment thread. The thread lives on their invite.
  Future<void> _openComments(SupplierBid supplier) async {
    if (supplier.inviteId == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${supplier.supplierName} has no comment thread on this bid',
          ),
        ),
      );
      return;
    }
    await showBidSupplierCommentsDialog(
      context,
      api: _api,
      inviteId: supplier.inviteId,
      supplierName: supplier.supplierName,
    );
    // The popup marks the thread read and may add comments: read again.
    if (mounted) await _load();
  }

  Widget _buildSupplierTable(BiddingDetails details) {
    const headerHeight = 44.0;
    const rowHeight = 56.0;
    // A supplier has not submitted a bid when both rank and price are absent.
    bool noBid(SupplierBid r) => r.rank == 0 && r.bidPrice <= 0;

    // Pending approval compares submitted quotations only. Invited suppliers
    // that did not bid must not appear in this table.
    final suppliers = details.suppliers
        .where((supplier) => !noBid(supplier))
        .toList();
    final invitesBySupplier = {
      for (final invite in details.invites) invite.supplierId: invite,
    };

    final cellStyle = AppTextStyles.tableData.copyWith(
      fontWeight: FontWeight.w500,
      fontSize: 14,
      height: 1.2,
      letterSpacing: 0,
      color: _darkText,
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);

    Widget plain(
      String text, {
      TextAlign align = TextAlign.center,
      TextStyle? style,
    }) => Align(
      alignment: align == TextAlign.center
          ? Alignment.center
          : Alignment.centerLeft,
      child: _sel(text, style: style ?? cellStyle, textAlign: align),
    );

    // Below budget (negative) is a saving, so it shows green.
    String pnl(SupplierBid r) => noBid(r)
        ? '-'
        : '${r.budgetDifference < 0 ? '-' : '+'}\$${_money(r.budgetDifference, 4)}';

    UniversalListColumn<SupplierBid> column(
      String label,
      int flex,
      String Function(SupplierBid row) value, {
      TextAlign align = TextAlign.center,
      Widget Function(BuildContext context, SupplierBid row)? cell,
    }) => UniversalListColumn<SupplierBid>(
      label: label,
      flex: flex,
      textAlign: align,
      headerAlign: align,
      headerStyle: headerStyle,
      valueOf: value,
      cellBuilder: cell ?? (context, row) => plain(value(row), align: align),
    );

    return Container(
      height:
          headerHeight + rowHeight * (suppliers.isEmpty ? 1 : suppliers.length),
      decoration: _tableDecoration,
      clipBehavior: Clip.antiAlias,
      child: suppliers.isEmpty
          ? const Center(child: Text('No supplier bids on this bid'))
          : UniversalTableWidget<SupplierBid>(
              pageKey: 'pending_approval_details_suppliers',
              rows: suppliers,
              headerHeight: headerHeight,
              rowHeight: rowHeight,
              columns: [
                column(
                  'Rank',
                  6,
                  (r) => noBid(r) ? '-' : '${r.rank}'.padLeft(2, '0'),
                ),
                column(
                  'Supplier Name',
                  22,
                  (r) => r.supplierName,
                  align: TextAlign.left,
                ),
                column(
                  'Response',
                  14,
                  (r) => noBid(r)
                      ? (invitesBySupplier[r.supplierId]?.responseStatus ??
                            'No response')
                      : details.isOffline(r.supplierId)
                      ? 'Offline'
                      : 'Live Bid',
                  align: TextAlign.left,
                  cell: (context, row) => noBid(row)
                      ? plain(
                          invitesBySupplier[row.supplierId]?.responseStatus ??
                              'No response',
                          align: TextAlign.left,
                          style: cellStyle.copyWith(
                            fontSize: 12,
                            color: _mutedText,
                          ),
                        )
                      : _quoteTypeCell(
                          !details.isOffline(row.supplierId),
                          cellStyle,
                          // "Name [Role]"; the name alone without a role.
                          row.addedByName.isEmpty || row.addedByRole.isEmpty
                              ? row.addedByName
                              : '${row.addedByName} [${row.addedByRole}]',
                        ),
                ),
                column(
                  'Supplier Bid Price',
                  13,
                  (r) => noBid(r) ? '-' : '\$${_money(r.bidPrice, 4)}',
                  // Link-styled but selectable (it has no action yet).
                  cell: (context, row) => noBid(row)
                      ? plain('-')
                      : Align(
                          alignment: Alignment.center,
                          child: _linkCursor(
                            SelectableOverflowText(
                              '\$${_money(row.bidPrice, 4)}',
                              style: cellStyle.copyWith(
                                color: AppColors.primary,
                                decoration: TextDecoration.underline,
                                decorationColor: AppColors.primary,
                              ),
                            ),
                          ),
                        ),
                ),
                column(
                  'Total Bid Value',
                  13,
                  (r) => noBid(r) ? '-' : '\$${_money(r.totalBidValue, 4)}',
                ),
                column(
                  'P&L',
                  13,
                  pnl,
                  cell: (context, row) => plain(
                    pnl(row),
                    style: cellStyle.copyWith(
                      color: noBid(row)
                          ? _mutedText
                          : row.budgetDifference < 0
                          ? _green
                          : _red,
                    ),
                  ),
                ),
                column(
                  'Comments',
                  10,
                  (r) => '',
                  cell: (context, row) => Center(
                    child: FeedbackDotIcon(
                      size: 20,
                      onTap: () => _openComments(row),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  /// A selectable text with the text cursor over the text itself (not the
  /// whole cell or field): the cursor is there from the first hover, before
  /// the text has been armed for selection.
  Widget _sel(
    String text, {
    TextStyle? style,
    TextAlign textAlign = TextAlign.left,
  }) => MouseRegion(
    cursor: SystemMouseCursors.text,
    // The selection area inside the text takes its cursor from here.
    child: DefaultSelectionStyle(
      mouseCursor: SystemMouseCursors.text,
      child: SelectableOverflowText(text, style: style, textAlign: textAlign),
    ),
  );

  /// Hand cursor over a link-styled text; every other text keeps the text
  /// cursor. The selection area inside takes its cursor from
  /// [DefaultSelectionStyle], so that is set too (the region covers the text
  /// before the selection area has been built).
  Widget _linkCursor(Widget child) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: DefaultSelectionStyle(
      mouseCursor: SystemMouseCursors.click,
      child: child,
    ),
  );

  /// "• Live Bid" / "• Offline", and under it who entered the offer
  /// ([addedBy], '' when unknown).
  Widget _quoteTypeCell(bool isLive, TextStyle cellStyle, String addedBy) {
    final color = isLive ? _teal : _mutedText;
    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: _sel(
            isLive ? 'Live Bid' : 'Offline',
            style: cellStyle.copyWith(fontSize: 12, color: color),
          ),
        ),
      ],
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        status,
        if (addedBy.isNotEmpty)
          _sel(
            'Add by $addedBy',
            style: cellStyle.copyWith(
              fontWeight: FontWeight.w500,
              fontSize: 10,
              height: 1.2,
              letterSpacing: 0,
              color: const Color(0xFF666666),
            ),
          ),
      ],
    );
  }
}
