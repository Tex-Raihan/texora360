import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/pages/dev/ceo_dashboard/Price_Approvals/approve_bid_quotation.dart';
import 'package:texora360/pages/dev/ceo_dashboard/Price_Approvals/rebid_bid.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/confirmation_popup.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/model/list_query/list_query.dart';
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import '../../../../widgets/live_refresh.dart';
import 'price_approval_date_range_picker.dart';

// ═══════════════════════════════════════════════════════════════════
// Model
// ═══════════════════════════════════════════════════════════════════
class _PriceRow {
  final String bidId;
  final bool hasDot; // teal dot next to the Bid ID
  final String source;
  final DateTime? sourceSubmitDate;
  final String category;
  final String itemName;
  final double csPrice;
  final String lowestBidder;
  final double lowestBidPrice;
  final double pnl; // negative = saving (green), positive = loss (red)
  final int dueDays;
  final int eventId;
  final int quotationId; // 0 until the bid has a quotation

  const _PriceRow({
    required this.bidId,
    required this.hasDot,
    required this.source,
    this.sourceSubmitDate,
    required this.category,
    required this.itemName,
    required this.csPrice,
    required this.lowestBidder,
    required this.lowestBidPrice,
    required this.pnl,
    required this.dueDays,
    this.eventId = 0,
    this.quotationId = 0,
  });

  /// A row of GET /bid-quotations/price-approvals/list.
  factory _PriceRow.fromJson(Map<String, dynamic> json) {
    num n(String k) => json[k] is num ? json[k] as num : 0;
    String t(String k) => json[k]?.toString() ?? '';
    final code = t('eventCode');
    return _PriceRow(
      bidId: code.isEmpty ? t('quotationNo') : code,
      hasDot: json['hasUnreadComments'] == true,
      source: t('source'),
      sourceSubmitDate: DateTime.tryParse(t('sourceSubmitDate')),
      category: t('category'),
      itemName: t('item'),
      csPrice: n('csPrice').toDouble(),
      lowestBidder: t('lowestBidder'),
      lowestBidPrice: n('lowestBidPrice').toDouble(),
      pnl: n('pnl').toDouble(),
      dueDays: n('dueDays').toInt(),
      eventId: n('eventId').toInt(),
      quotationId: n('quotationId').toInt(),
    );
  }
}

String _money(double v) {
  final parts = v.abs().toStringAsFixed(6).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '\$$whole.${parts[1]}';
}

String _signedMoney(double v) => '${v < 0 ? '-' : '+'}${_money(v)}';

const Color _approveGreen = Color(0xFF22C55E);
const Color _rebidRed = Color(0xFFFF383C);
const Color _linkBlue = Color(0xFF2084FF);
const Color _dotTeal = Color(0xFF00897B);
const Color _pnlGreen = Color(0xFF22BB33);
const Color _pnlRed = Color(0xFFDC2626);

/// Same text style the table uses for its plain cells, so the selectable
/// text looks exactly like the default cell text.
TextStyle _cellStyle(BuildContext context) => Responsive.tableRowText(
  context,
  AppTextStyles.tableData.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0,
  ),
).copyWith(color: const Color(0xFF242424));

// ═══════════════════════════════════════════════════════════════════
// Page
// ═══════════════════════════════════════════════════════════════════
class CeoPriceApprovalPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const CeoPriceApprovalPage({super.key, this.api});

  @override
  State<CeoPriceApprovalPage> createState() => _CeoPriceApprovalPageState();
}

class _CeoPriceApprovalPageState extends State<CeoPriceApprovalPage>
    with LiveRefresh<CeoPriceApprovalPage> {
  static const int _pageSize = 25;
  static const double _minTableWidth = 1250;

  late final FetchApi _api = widget.api ?? FetchApi();

  static const _pageKey = 'ceo_price_approval';
  static const _path = '/bid-quotations/price-approvals/list';

  /// The bids sent for approval, each with its lowest bidder, from the
  /// server (which also filters, sorts, pages and exports them).
  late final _source = ServerListSource<_PriceRow>(
    fetchPage: (q) async {
      final rawPage = await _api.fetchListPage(_path, q, (json) => json);
      // Match the details page's CS Price using the quotation summary.
      final rows = await Future.wait(
        rawPage.items.map((json) async {
          final eventId = (json['eventId'] as num?)?.toInt() ?? 0;
          if (eventId == 0) return _PriceRow.fromJson(json);
          final quotation = await _api.fetchBidQuotation(eventId);
          final details = BiddingDetails.fromJson(quotation);
          return _PriceRow.fromJson({
            ...json,
            'csPrice': details.summary.avgBudgetedPrice,
          });
        }),
      );
      final page = ListPage<_PriceRow>(
        items: rows,
        page: rawPage.page,
        pageSize: rawPage.pageSize,
        totalCount: rawPage.totalCount,
        unfilteredCount: rawPage.unfilteredCount,
        filtered: rawPage.filtered,
      );
      if (mounted) {
        setState(() {
          _shown = page.items;
          for (final r in page.items) {
            _known[r.bidId] = r;
          }
        });
      }
      return page;
    },
    fetchValues: (q, column, {valueSearch = ''}) =>
        _api.fetchListValues(_path, q, column, valueSearch: valueSearch),
    downloadExcel: (q, columns) =>
        _api.downloadListExcel(_path, q, columns: columns),
  );

  /// The rows on screen, for the header checkbox, and every row seen, for
  /// the ticked ones on other pages.
  List<_PriceRow> _shown = const [];
  final Map<String, _PriceRow> _known = {};
  final Set<String> _selected = {};
  DateTimeRange? _range;
  final _dateButtonKey = GlobalKey();

  /// Bumped to make the table refetch its page.
  int _reload = 0;
  bool _approving = false;

  Map<String, String> get _params => {
    'status': biddingQuotationSentStatuses.join(','),
    if (_range != null) 'submittedFrom': formatListDate(_range!.start),
    if (_range != null) 'submittedTo': formatListDate(_range!.end),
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
  }

  /// Ticked rows, kept in list order.
  List<_PriceRow> get _selectedRows => [
    for (final id in _selected) ?_known[id],
  ];

  // ───────────────────────── navigation ─────────────────────────
  /// Opens the price quotation details page of one bid.
  /// [action]: 'view' | 'approve' | 'rebid'
  void _openDetails(_PriceRow r, {required String action}) {
    context.go(
      '/dev/price-approval/details'
      '?bidId=${Uri.encodeQueryComponent(r.bidId)}&action=$action',
    );
  }

  // ───────────────────────── bulk actions ─────────────────────────
  void _snack(String message) => ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(message)));

  /// The green tick: after a confirmation it approves the bid at the stage the
  /// signed-in user may: Audit passes it on to the CEO, and the CEO's approval
  /// moves it to the Approved Quotation List.
  Future<void> _approve(_PriceRow r) async {
    if (_approving) return;
    if (r.quotationId == 0) {
      _snack('${r.bidId} has no quotation to approve yet.');
      return;
    }
    final confirmed = await showConfirmationPopup(
      context,
      message: 'Approve ${r.bidId} at the lowest price for each item?',
    );
    if (confirmed != true || !mounted) return;
    setState(() => _approving = true);
    try {
      final result = await approveBidAtMyStage(_api, r.eventId);
      if (!mounted) return;
      _snack(
        result == BidApprovalResult.approved
            ? '${r.bidId} is approved.'
            : '${r.bidId} passed Audit and is now with the CEO.',
      );
      _selected.remove(r.bidId);
      setState(() => _reload++);
    } catch (e) {
      if (mounted) _snack('Could not approve ${r.bidId}: $e');
    } finally {
      if (mounted) setState(() => _approving = false);
    }
  }

  /// Approves every selected bid, retaining failed rows for retry.
  Future<void> _bulkApprove() async {
    if (_approving) return;
    final rows = _selectedRows;
    if (rows.isEmpty) return;
    final confirmed = await showConfirmationPopup(
      context,
      message:
          'Approve ${rows.length} selected bids at the lowest price for each item?',
    );
    if (confirmed != true || !mounted) return;
    setState(() => _approving = true);
    var approved = 0;
    var passedAudit = 0;
    final failures = <String>[];
    try {
      for (final row in rows) {
        try {
          if (row.quotationId == 0) throw 'No quotation to approve yet.';
          final result = await approveBidAtMyStage(_api, row.eventId);
          if (result == BidApprovalResult.approved) {
            approved++;
          } else {
            passedAudit++;
          }
          _selected.remove(row.bidId);
        } catch (e) {
          failures.add('${row.bidId}: $e');
        }
        if (!mounted) return;
      }
      _snack(
        '$approved approved.'
        '${passedAudit > 0 ? ' $passedAudit passed to CEO.' : ''}'
        '${failures.isEmpty ? '' : ' Failed: ${failures.join('; ')}'}',
      );
    } finally {
      if (mounted) {
        setState(() {
          _approving = false;
          _reload++;
        });
      }
    }
  }

  /// "Re-Bid" (caret menu) → details page of the first ticked bid.
  void _bulkRebid() {
    final rows = _selectedRows;
    if (rows.isEmpty) return;
    _openDetails(rows.first, action: 'rebid');
  }

  Future<void> _pickDate() async {
    final button =
        _dateButtonKey.currentContext!.findRenderObject()! as RenderBox;
    final anchor = button.localToGlobal(Offset.zero);
    final picked = await showDialog<DateTimeRange>(
      context: context,
      barrierColor: Colors.transparent,
      builder: (context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = math.min(406.0, constraints.maxWidth - 24);
          final left = (anchor.dx + button.size.width - width)
              .clamp(12.0, constraints.maxWidth - width - 12)
              .toDouble();
          final top = (anchor.dy + button.size.height + 8)
              .clamp(12.0, math.max(12.0, constraints.maxHeight - 380))
              .toDouble();
          return Stack(
            children: [
              Positioned(
                left: left,
                top: top,
                width: width,
                child: Material(
                  color: Colors.white,
                  elevation: 8,
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior: Clip.antiAlias,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: math.max(
                        0.0,
                        constraints.maxHeight - top - 12,
                      ),
                    ),
                    child: SingleChildScrollView( 
                      child: PriceApprovalDateRangePicker(initialRange: _range),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    // The range is sent to the server with every request.
    if (picked != null && mounted) setState(() => _range = picked);
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  // ───────────────────────── build ─────────────────────────
  @override
  Widget build(BuildContext context) {
    final deviceType = Responsive.getDeviceType(context);
    final isCompact = deviceType != DeviceType.desktop;
    final isMobile = deviceType == DeviceType.mobile;
    final pagePadding = switch (deviceType) {
      DeviceType.mobile => 12.0,
      DeviceType.tablet => 16.0,
      DeviceType.laptop || DeviceType.desktop => 24.0,
    };
    final pageRows = _shown;
    final allSelected =
        pageRows.isNotEmpty &&
        pageRows.every((r) => _selected.contains(r.bidId));

    return PageLayout(
      content: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(pagePadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopBar(isCompact, isMobile: isMobile),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(4),
                ),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final tableWidth = math.max(
                      constraints.maxWidth,
                      _minTableWidth,
                    );
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: tableWidth,
                        child: UniversalTableWidget<_PriceRow>(
                          pageKey: _pageKey,
                          rows: const [],
                          server: _source,
                          serverParams: _params,
                          serverPageSize: _pageSize,
                          serverReloadToken: _reload,
                          exportName: 'Price Approvals',
                          onClearAllFilters: () =>
                              setState(() => _range = null),
                          rowHeight: isCompact ? 40 : 44,
                          headerHeight: 44,
                          autoRowHeight: true,
                          columns: _columns(allSelected, pageRows, isCompact),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────── top bar ─────────────────────────
  Widget _buildTopBar(bool isCompact, {required bool isMobile}) {
    final hasSelection = _selected.isNotEmpty && !_approving;
    const titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // selectable: the title can be selected and copied.
        HeaderTitle(title: 'Price Approvals', selectable: true),
        SizedBox(height: 4),
        Breadcrumb(
          crumbs: ['Dashboard', 'Price Approvals'],
          routes: ['/dev/dashboard', null],
        ),
      ],
    );

    final actionsWrap = Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: isMobile ? WrapAlignment.start : WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _TopButton(
          key: _dateButtonKey,
          label: _range == null
              ? 'Select Date'
              : DateUtils.isSameDay(_range!.start, _range!.end)
              ? _fmt(_range!.start)
              : '${_fmt(_range!.start)} - ${_fmt(_range!.end)}',
          icon: Icons.calendar_month_outlined,
          trailingIcon: true,
          isLaptop: isCompact,
          onTap: _pickDate,
        ),
        _SplitButton(
          label: _approving ? 'Approving...' : 'Approve All',
          icon: Icons.check,
          color: AppColors.primary,
          enabled: hasSelection,
          isLaptop: isCompact,
          onTap: _bulkApprove,
          menuLabel: 'Re-Bid',
          menuIcon: Icons.reply,
          menuColor: _rebidRed,
          onMenuTap: _bulkRebid,
        ),
        const NotificationIconButton(),
        const ChatIconButton(),
      ],
    );

    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [titleBlock, const SizedBox(height: 12), actionsWrap],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        titleBlock,
        const SizedBox(width: 16),
        Expanded(child: actionsWrap),
      ],
    );
  }

  // ───────────────────────── columns ─────────────────────────
  List<UniversalListColumn<_PriceRow>> _columns(
    bool allSelected,
    List<_PriceRow> pageRows,
    bool isLaptop,
  ) {
    final fs = isLaptop ? 12.0 : 13.0;

    Widget checkbox(bool value, ValueChanged<bool?>? onChanged) => SizedBox(
      width: 20,
      height: 20,
      child: Checkbox(
        value: value,
        onChanged: onChanged,
        activeColor: AppColors.primary,
        side: const BorderSide(color: AppColors.textSecondary, width: 1.2),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );

    // Links stay plain Text inside an InkWell: a selectable text would
    // swallow the tap (see selecting_and_copying_text.dart).
    Widget link(String text, VoidCallback onTap, {bool wrap = false}) =>
        InkWell(
          onTap: onTap,
          child: Text(
            text,
            maxLines: wrap ? null : 1,
            overflow: wrap ? null : TextOverflow.ellipsis,
            style: TextStyle(
              color: _linkBlue,
              fontSize: fs,
              decoration: TextDecoration.underline,
              decorationColor: _linkBlue,
            ),
          ),
        );

    // Plain text column: the value can be selected and copied in full
    // (SelectableOverflowText never cuts it off with "…").
    UniversalListColumn<_PriceRow> col(
      String label,
      int flex,
      String Function(_PriceRow r) valueOf, {
      String? key,
    }) => UniversalListColumn<_PriceRow>(
      label: label,
      flex: flex,
      filterKey: key,
      valueOf: valueOf,
      cellBuilder: (context, r) =>
          SelectableOverflowText(valueOf(r), style: _cellStyle(context)),
    );

    return [
      // Checkbox column
      UniversalListColumn<_PriceRow>(
        label: '',
        flex: 1,
        valueOf: (r) => '',
        headerBuilder: (_) => checkbox(
          allSelected,
          (v) => setState(() {
            final ids = pageRows.map((r) => r.bidId);
            v == true ? _selected.addAll(ids) : _selected.removeAll(ids);
          }),
        ),
        cellBuilder: (_, r) => checkbox(
          _selected.contains(r.bidId),
          (v) => setState(() {
            v == true ? _selected.add(r.bidId) : _selected.remove(r.bidId);
          }),
        ),
      ),

      // Bid ID (blue link + optional teal dot) - link stays plain
      UniversalListColumn<_PriceRow>(
        label: 'Bid ID',
        flex: 3,
        filterKey: 'eventCode',
        valueOf: (r) => r.bidId,
        cellBuilder: (_, r) => Row(
          children: [
            Flexible(
              child: link(
                r.bidId,
                () => _openDetails(r, action: 'view'),
                wrap: true,
              ),
            ),
            if (r.hasDot) ...[
              const SizedBox(width: 6),
              const Spacer(),
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: _dotTeal,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
      ),

      col('Source', 2, (r) => r.source, key: 'source'),
      col(
        'Source Submit\nDate',
        3,
        (r) => r.sourceSubmitDate == null ? '-' : _fmt(r.sourceSubmitDate!),
        key: 'sourceSubmitDate',
      ),
      col('Category', 2, (r) => r.category, key: 'category'),
      col('Item Name', 3, (r) => r.itemName, key: 'item'),
      col('CS Price', 2, (r) => _money(r.csPrice), key: 'csPrice'),
      col('Lowest\nBidder Name', 3, (r) => r.lowestBidder, key: 'lowestBidder'),

      // Lowest Bid Price (blue link) - link stays plain
      UniversalListColumn<_PriceRow>(
        label: 'Lowest\nBid Price',
        flex: 2,
        filterKey: 'lowestBidPrice',
        valueOf: (r) => _money(r.lowestBidPrice),
        cellBuilder: (_, r) => link(
          _money(r.lowestBidPrice),
          () => _openDetails(r, action: 'view'),
        ),
      ),

      // P&L (negative = green, positive = red) - selectable
      UniversalListColumn<_PriceRow>(
        label: 'P&L',
        flex: 2,
        filterKey: 'pnl',
        valueOf: (r) => _signedMoney(r.pnl),
        cellBuilder: (_, r) => SelectableOverflowText(
          _signedMoney(r.pnl),
          style: TextStyle(
            color: r.pnl < 0 ? _pnlGreen : _pnlRed,
            fontSize: fs,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),

      col('Due\nSince', 2, (r) => '${r.dueDays} Days', key: 'dueDays'),

      // Action: green (approve) / red (re-bid) → both open the details page
      UniversalListColumn<_PriceRow>(
        label: 'Action',
        flex: 2,
        textAlign: TextAlign.center,
        valueOf: (r) => '',
        cellBuilder: (_, r) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ActionCircle(
              color: _approveGreen,
              icon: Icons.check,
              tooltip: 'Approve',
              onTap: () => _approve(r),
            ),
            const SizedBox(width: 8),
            _ActionCircle(
              color: _rebidRed,
              tooltip: 'Re-Bid',
              onTap: () => startRebid(context, _api, r.bidId),
              child: Image.asset(
                'assets/icons/ceo_d_sent_back.png',
                width: 14,
                height: 14,
                fit: BoxFit.contain,
              ),
            ),
          ],
        ),
      ),
    ];
  }
}

// ═══════════════════════════════════════════════════════════════════
// Small widgets
// ═══════════════════════════════════════════════════════════════════
class _ActionCircle extends StatelessWidget {
  final Color color;
  final IconData? icon;
  final Widget? child;
  final String tooltip;
  final VoidCallback onTap;

  const _ActionCircle({
    required this.color,
    this.icon,
    this.child,
    required this.tooltip,
    required this.onTap,
  }) : assert(icon != null || child != null);

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: child ?? Icon(icon, size: 14, color: Colors.white),
        ),
      ),
    );
  }
}

/// Top-bar pill (grey outline).
class _TopButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool trailingIcon;
  final bool isLaptop;
  final VoidCallback onTap;

  const _TopButton({
    super.key,
    required this.label,
    required this.icon,
    required this.isLaptop,
    required this.onTap,
    this.trailingIcon = false,
  });

  @override
  Widget build(BuildContext context) {
    const fg = AppColors.textPrimary;
    final text = Text(
      label,
      style: TextStyle(
        color: fg,
        fontSize: isLaptop ? 12 : 14,
        fontWeight: FontWeight.w500,
      ),
    );
    final ic = Icon(icon, size: isLaptop ? 14 : 18, color: fg);

    return Material(
      color: const Color(0xFFF2F2F2),
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Container(
          height: isLaptop ? 32 : 42,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: trailingIcon
                ? [text, const SizedBox(width: 8), ic]
                : [ic, const SizedBox(width: 8), text],
          ),
        ),
      ),
    );
  }
}

/// "Approve All" split button: white outlined main button joined to a caret
/// that opens a one-item menu ("Re-Bid"). Faded and inert until a row is ticked.
class _SplitButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool enabled;
  final bool isLaptop;
  final VoidCallback onTap;

  final String menuLabel;
  final IconData menuIcon;
  final Color menuColor;
  final VoidCallback onMenuTap;

  const _SplitButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.enabled,
    required this.isLaptop,
    required this.onTap,
    required this.menuLabel,
    required this.menuIcon,
    required this.menuColor,
    required this.onMenuTap,
  });

  @override
  Widget build(BuildContext context) {
    final h = isLaptop ? 32.0 : 42.0;
    final fg = enabled ? color : color.withValues(alpha: 0.4);
    const side = BorderSide(color: AppColors.border);
    const leftRadius = BorderRadius.horizontal(left: Radius.circular(4));
    const rightRadius = BorderRadius.horizontal(right: Radius.circular(4));

    final main = Material(
      color: Colors.white,
      borderRadius: leftRadius,
      child: InkWell(
        borderRadius: leftRadius,
        onTap: enabled ? onTap : null,
        child: Container(
          height: h,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(
            border: Border.fromBorderSide(side),
            borderRadius: leftRadius,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: isLaptop ? 14 : 16, color: fg),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: isLaptop ? 12 : 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final caret = PopupMenuButton<int>(
      enabled: enabled,
      tooltip: '',
      offset: Offset(0, h + 4),
      onSelected: (_) => onMenuTap(),
      itemBuilder: (_) => [
        PopupMenuItem<int>(
          value: 0,
          height: 40,
          child: Row(
            children: [
              Icon(menuIcon, size: 16, color: menuColor),
              const SizedBox(width: 8),
              Text(
                menuLabel,
                style: TextStyle(
                  color: menuColor,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        width: isLaptop ? 28 : 34,
        height: h,
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: side, right: side, bottom: side),
          borderRadius: rightRadius,
        ),
        child: Icon(
          Icons.arrow_drop_down,
          size: isLaptop ? 18 : 22,
          color: enabled ? AppColors.textSecondary : AppColors.border,
        ),
      ),
    );

    return Row(mainAxisSize: MainAxisSize.min, children: [main, caret]);
  }
}
