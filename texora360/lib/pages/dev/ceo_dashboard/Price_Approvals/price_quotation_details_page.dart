import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/models/price_quotation_detail_model.dart';
import 'package:texora360/pages/dev/ceo_dashboard/Price_Approvals/approve_bid_quotation.dart';
import 'package:texora360/pages/dev/ceo_dashboard/Price_Approvals/rebid_bid.dart';
import 'package:texora360/services/fetchapi.dart';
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
import 'package:texora360/pages/dev/uns_pool/uns_status_popup.dart';
// ═══════════════════════════════════════════════════════════════════
// Helpers + colours
// ═══════════════════════════════════════════════════════════════════
String _money(double v) {
  final parts = v.abs().toStringAsFixed(6).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '\$$whole.${parts[1]}';
}

String _signedMoney(double v) => '${v < 0 ? '-' : '+'}${_money(v)}';

String _fmtDate(DateTime d) {
  const months = [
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
  return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]}, ${d.year}';
}

const Color _linkBlue = Color(0xFF2084FF);
const Color _rebidRed = Color(0xFFFF0000);
const Color _approveBlue = Color(0xFF2084FF);
const Color _pnlGreen = Color(0xFF22BB33);
const Color _pnlRed = Color(0xFFDC2626);
const Color _liveTeal = Color(0xFF00897B);
const Color _labelGrey = Color(0xFF666666);
const Color _badgeRed = Color(0xFFFF383C);
const Color _launchBlack = Color(0xFF1A1A1A);

/// Same text style the table uses for its plain cells (used by the
/// "CS Number Covered" popup, whose cells have no custom style).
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
class PriceQuotationDetailsPage extends StatefulWidget {
  final String bidId;

  /// 'view' | 'approve' | 'rebid'. 'rebid' opens the Re-Bid popup as soon
  /// as the page is shown (red icon on the Price Approvals list).
  final String action;

  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const PriceQuotationDetailsPage({
    super.key,
    required this.bidId,
    this.action = 'view',
    this.api,
  });

  @override
  State<PriceQuotationDetailsPage> createState() =>
      _PriceQuotationDetailsPageState();
}

class _PriceQuotationDetailsPageState extends State<PriceQuotationDetailsPage> {
  static const String _listRoute = '/dev/ceo-price-approvals';

  /// The bid, loaded from backend2 (GET /bidding-events/:id/details). Empty
  /// until [_loaded].
  late QuotationBid _bid = _emptyBid(widget.bidId);
  QuotationCsGroup? _csGroup;
  bool _loaded = false;
  String? _error;

  static QuotationBid _emptyBid(String id) => QuotationBid(
    bidId: id,
    csPrice: 0,
    totalCsValue: 0,
    pnl: 0,
    pnlPercent: 0,
    startDate: '-',
    endDate: '-',
    itemName: '-',
    itemCategory: '-',
    description: '-',
    source: '-',
    totalQty: '-',
    csNumberCovered: '0',
    quotes: const [],
  );

  late final FetchApi _api = widget.api ?? FetchApi();
  bool _approving = false;

  /// Suppliers selected by the CEO in the OAS column. Their awarded quantity
  /// is persisted by backend2 when the quotation is approved.
  final Set<int> _oasSupplierIds = {};

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.action == 'rebid') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _rebid();
      });
    }
  }

  @override
  void didUpdateWidget(covariant PriceQuotationDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bidId != widget.bidId) {
      _bid = _emptyBid(widget.bidId);
      _csGroup = null;
      _loaded = false;
      _oasSupplierIds.clear();
      _load();
    }
  }

  /// Finds the closed bid by its code and loads its details.
  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final eventId = await eventIdOfCode(_api, widget.bidId);
      final quotation = await _api.fetchBidQuotation(eventId);
      final details = BiddingDetails.fromJson(quotation);
      // final storedAwards =
      //     (quotation['quotation'] as Map?)?['awards'] as List? ?? const [];
      // final selectedSupplierIds = {
      //   for (final award in storedAwards)
      //     if (award is Map && award['supplierId'] is num)
      //       (award['supplierId'] as num).toInt(),
      // };
      if (!mounted) return;
      setState(() {
        _bid = quotationBidFromDetails(details);
        _csGroup = csGroupFromDetails(details);
        _oasSupplierIds.clear();

        // ..addAll(selectedSupplierIds);
        _loaded = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// Spinner, or the error with Retry.  
  /// change this
  Widget _buildStatus() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 80),
    child: Center(
      child: _error == null
          ? const CircularProgressIndicator()
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Failed to load this bid', style: AppTextStyles.pageTitle),
                const SizedBox(height: 8),
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                SecondaryButton(label: 'Retry', onPressed: _load),
              ],
            ),
    ),
  );

  void _toast(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // ───────────────────────── actions ─────────────────────────
  /// Both Approve buttons: after a confirmation the bid is approved at the
  /// stage the signed-in user may, then returns to the CEO approval list.
  Future<void> _approve() async {
    if (_approving) return;
    if (_oasSupplierIds.isEmpty) {
      _toast('Select at least one supplier in OAS before approving.');
      return;
    }
    final code = widget.bidId;
    final confirmed = await showConfirmationPopup(
      context,
      message:
          'Approve $code with ${_oasSupplierIds.length} selected '
          'supplier${_oasSupplierIds.length == 1 ? '' : 's'}?',
    );
    if (confirmed != true || !mounted) return;
    setState(() => _approving = true);
    try {
      final eventId = await eventIdOfCode(_api, code);
      final result = await approveBidAtMyStage(
        _api,
        eventId,
        supplierIds: _oasSupplierIds.toList(),
      );
      if (!mounted) return;
      if (result == BidApprovalResult.approved) {
        _toast('$code is approved.');
        context.go(_listRoute);
      } else {
        _toast('$code passed Audit and is now with the CEO.');
        context.go(_listRoute);
      }
    } catch (e) {
      if (mounted) _toast('Could not approve $code: $e');
    } finally {
      if (mounted) setState(() => _approving = false);
    }
  }

  /// Re-Bid button → the Re-Bid popup with the bid's real data. "Launch Re-bid"
  /// re-bids it and schedules it, so it shows on the Schedule Bid List.
  Future<void> _rebid() => startRebid(context, _api, widget.bidId);

  /// "CS Number Covered" link → group item popup.
  void _openCsList() {
    final group = _csGroup;
    if (group == null) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _CsCoveredDialog(group: group, api: _api),
    );
  }

  // ───────────────────────── build ─────────────────────────
  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return PageLayout(
      content: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopBar(isLaptop),
              const SizedBox(height: 16),
              if (!_loaded)
                _buildStatus()
              else ...[
                // if (_bid.quotes.length == 1) ...[
                //   Container(
                //     padding: const EdgeInsets.symmetric(
                //       horizontal: 16,
                //       vertical: 12,
                //     ),
                //     decoration: BoxDecoration(
                //       color: const Color(0xFFFFF7E6),
                //       border: Border.all(color: const Color(0xFFF59E0B)),
                //       borderRadius: BorderRadius.circular(6),
                //     ),
                //   ),
                //   const SizedBox(height: 16),
                // ],
                _buildStatCards(),
                const SizedBox(height: 16),
                _ItemInfoCard(bid: _bid, onCsTap: _openCsList),
                const SizedBox(height: 16),
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: UniversalTableWidget<QuotationSupplierQuote>(
                    pageKey: 'price_quotation_details',
                    rows: _bid.quotes,
                    rowHeight: isLaptop ? 40 : 44,
                    headerHeight: 44,
                    autoRowHeight: true,
                    columns: _columns(isLaptop),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _ActionButton(
                      label: 'Re-Bid',
                      color: _rebidRed,
                      isLaptop: isLaptop,
                      leading: Image.asset(
                        'assets/icons/ceo_d_sent_back.png',
                        width: isLaptop ? 14 : 16,
                        height: isLaptop ? 14 : 16,
                        color: Colors.white,
                      ),
                      onTap: _rebid,
                    ),
                    const SizedBox(width: 12),
                    _ActionButton(
                      label: 'Approve',
                      color: _approveBlue,
                      isLaptop: isLaptop,
                      leading: Icon(
                        Icons.check,
                        size: isLaptop ? 14 : 16,
                        color: Colors.white,
                      ),
                      onTap: _approve,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────── top bar ─────────────────────────
  Widget _buildTopBar(bool isLaptop) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // selectable: the title can be selected and copied.
            const HeaderTitle(
              title: 'Price Quotation Details',
              selectable: true,
            ),
            const SizedBox(height: 4),
            Breadcrumb(
              crumbs: [
                'Dashboard',
                'Price Approvals',
                _bid.bidId,
                'Price Quotation Details',
              ],
              routes: const ['/dev/dashboard', _listRoute, null, null],
            ),
          ],
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _ActionButton(
                label: 'Re-Bid',
                color: _rebidRed,
                isLaptop: isLaptop,
                leading: Image.asset(
                  'assets/icons/ceo_d_sent_back.png',
                  width: isLaptop ? 14 : 16,
                  height: isLaptop ? 14 : 16,
                  color: Colors.white,
                ),
                onTap: _rebid,
              ),
              _ActionButton(
                label: 'Approve',
                color: _approveBlue,
                isLaptop: isLaptop,
                leading: Icon(
                  Icons.check,
                  size: isLaptop ? 14 : 16,
                  color: Colors.white,
                ),
                onTap: _approve,
              ),
              const NotificationIconButton(),
              const ChatIconButton(),
            ],
          ),
        ),
      ],
    );
  }

  // ───────────────────────── stat cards ─────────────────────────
  // StatCardWidget already wraps its content in a SelectionArea.
  Widget _buildStatCards() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: StatCardWidget(
            label: 'CS Price',
            value: _money(_bid.csPrice),
            compactValue: true,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: StatCardWidget(
            label: 'Total CS Value',
            value: _money(_bid.totalCsValue),
            compactValue: true,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: StatCardWidget(
            label: 'P&L',
            value: _signedMoney(_bid.pnl),
            compactValue: true,
            valueColor: _bid.pnl < 0 ? _pnlGreen : _pnlRed,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: StatCardWidget(
            label: 'P&L %',
            value: '${_bid.pnlPercent.toStringAsFixed(4)}%',
            compactValue: true,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: _BidTimelineCard(bid: _bid)),
      ],
    );
  }

  // ───────────────────────── columns ─────────────────────────
  List<UniversalListColumn<QuotationSupplierQuote>> _columns(bool isLaptop) {
    final fs = isLaptop ? 12.0 : 14.0;
    final base = TextStyle(color: AppColors.textPrimary, fontSize: fs);

    Widget oasBox(QuotationSupplierQuote r) => SizedBox(
      width: 20,
      height: 20,
      child: Checkbox(
        value: _oasSupplierIds.contains(r.supplierId),
        onChanged: (v) => setState(() {
          if (v == true) {
            _oasSupplierIds.add(r.supplierId);
          } else {
            _oasSupplierIds.remove(r.supplierId);
          }
        }),
        activeColor: AppColors.primary,
        side: const BorderSide(color: AppColors.textSecondary, width: 1.2),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );

    Widget commentIcon(QuotationSupplierQuote r) => InkWell(
      onTap: () {}, // TODO: open the supplier comments popup.
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Image.asset(
            'assets/icons/message.png',
            width: 20,
            height: 20,
            color: AppColors.textPrimary,
          ),
          Positioned(
            top: -6,
            right: -10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
              decoration: BoxDecoration(
                color: _badgeRed,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${r.comments}+',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return [
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'Rank',
        flex: 1,
        textAlign: TextAlign.center,
        valueOf: (r) => r.rank.toString().padLeft(2, '0'),
        cellBuilder: (_, r) => SelectableOverflowText(
          r.rank.toString().padLeft(2, '0'),
          style: base,
        ),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'OAS',
        flex: 1,
        textAlign: TextAlign.center,
        valueOf: (r) => '',
        cellBuilder: (_, r) => oasBox(r),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'Supplier Name',
        flex: 4,
        valueOf: (r) => r.supplier,
        cellBuilder: (_, r) => SelectableOverflowText(
          r.supplier,
          style: base.copyWith(fontSize: fs - 1),
        ),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'Quote Type',
        flex: 3,
        valueOf: (r) => r.isLive ? 'Live Bid' : 'Offline',
        cellBuilder: (_, r) => _QuoteTypeCell(quote: r),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'Price',
        flex: 3,
        valueOf: (r) => _money(r.price),
        cellBuilder: (_, r) => SelectableOverflowText(
          _money(r.price),
          style: base.copyWith(fontSize: fs - 1),
        ),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'P&L',
        flex: 3,
        valueOf: (r) => _signedMoney(r.pnl),
        cellBuilder: (_, r) => _PnlText(text: _signedMoney(r.pnl), pnl: r.pnl),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'P&L %',
        flex: 2,
        valueOf: (r) => '${r.pnlPercent}%',
        cellBuilder: (_, r) => _PnlText(text: '${r.pnlPercent}%', pnl: r.pnl),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'Rating',
        flex: 2,
        valueOf: (r) => r.rating.toStringAsFixed(1),
        cellBuilder: (_, r) => _RatingCell(rating: r.rating),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'Comments',
        flex: 2,
        textAlign: TextAlign.center,
        valueOf: (r) => '',
        cellBuilder: (_, r) => commentIcon(r),
      ),
    ];
  }
}

// ═══════════════════════════════════════════════════════════════════
// Shared cells (all text is selectable / copyable)
// ═══════════════════════════════════════════════════════════════════
class _QuoteTypeCell extends StatelessWidget {
  final QuotationSupplierQuote quote;

  const _QuoteTypeCell({required this.quote});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final fs = isLaptop ? 12.0 : 14.0;
    final base = TextStyle(color: AppColors.textPrimary, fontSize: fs);

    Widget dot(Color c) => Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
    );

    if (quote.isLive) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          dot(_liveTeal),
          const SizedBox(width: 4),
          Flexible(
            child: SelectableOverflowText(
              'Live Bid',
              style: base.copyWith(
                color: _liveTeal,
                fontSize: fs - 1,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            dot(_labelGrey),
            const SizedBox(width: 4),
            Flexible(
              child: SelectableOverflowText(
                'Offline',
                style: base.copyWith(color: _labelGrey, fontSize: fs - 1),
              ),
            ),
          ],
        ),
        SelectableOverflowText(
          'Add by ${quote.addedBy ?? '-'}',
          style: base.copyWith(color: _labelGrey, fontSize: fs - 3),
        ),
      ],
    );
  }
}

class _PnlText extends StatelessWidget {
  final String text;
  final double pnl;

  const _PnlText({required this.text, required this.pnl});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    return SelectableOverflowText(
      text,
      style: TextStyle(
        color: pnl < 0 ? _pnlGreen : _pnlRed,
        fontSize: (isLaptop ? 12.0 : 14.0) - 1,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

class _RatingCell extends StatelessWidget {
  final double rating;

  const _RatingCell({required this.rating});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    // Suppliers are not rated yet: no rating to show.
    if (rating <= 0) {
      return SelectableOverflowText(
        '-',
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: (isLaptop ? 12.0 : 14.0) - 1,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star, size: 14, color: Color(0xFFFFA000)),
        const SizedBox(width: 4),
        Flexible(
          child: SelectableOverflowText(
            rating.toStringAsFixed(1),
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: (isLaptop ? 12.0 : 14.0) - 1,
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Item info card (used on the page and in the Re-Bid popup)
// ═══════════════════════════════════════════════════════════════════
class _ItemInfoCard extends StatelessWidget {
  final QuotationBid bid;
  final VoidCallback onCsTap;
  final bool elevated;

  const _ItemInfoCard({
    required this.bid,
    required this.onCsTap,
    this.elevated = true,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final labelStyle = TextStyle(
      color: _labelGrey,
      fontSize: isLaptop ? 11 : 13,
      fontWeight: FontWeight.w500,
    );
    final valueStyle = TextStyle(
      color: AppColors.textPrimary,
      fontSize: isLaptop ? 12 : 14,
      fontWeight: FontWeight.w500,
    );

    Widget field(String label, Widget value, int flex) => Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.only(right: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: labelStyle),
            const SizedBox(height: 4),
            value,
          ],
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(elevated ? 8 : 6),
        boxShadow: elevated
            ? const [
                BoxShadow(
                  color: Color(0x14000000),
                  offset: Offset(0, 1),
                  blurRadius: 4,
                ),
              ]
            : null,
      ),
      // One selection group: a drag runs from label to value to the next
      // field, and Ctrl+C copies all of it. Plain Text inside a group is
      // selectable too (and keeps wrapping, e.g. the Description). The CS
      // Number link still takes its tap.
      child: SelectableTextGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Item Name:  ',
                    style: labelStyle.copyWith(fontSize: isLaptop ? 12 : 14),
                  ),
                  TextSpan(
                    text: bid.itemName,
                    style: valueStyle.copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                field(
                  'Item Category:',
                  Text(bid.itemCategory, style: valueStyle),
                  2,
                ),
                field(
                  'Description:',
                  Text(bid.description, style: valueStyle),
                  4,
                ),
                field('Source:', Text(bid.source, style: valueStyle), 2),
                field(
                  'Total required quantity:',
                  Text(bid.totalQty, style: valueStyle),
                  2,
                ),
                field(
                  'CS Number Covered:',
                  InkWell(
                    onTap: onCsTap,
                    child: Text(
                      bid.csNumberCovered,
                      style: valueStyle.copyWith(
                        color: _linkBlue,
                        decoration: TextDecoration.underline,
                        decorationColor: _linkBlue,
                      ),
                    ),
                  ),
                  2,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Re-Bid popup
// ═══════════════════════════════════════════════════════════════════
/// Opens the Re-Bid popup for [bid]. "Launch Re-bid" inside it returns a
/// [QuotationRebidRequest]; closing with X returns null. Shared by this page
/// and the Price Approvals list.
Future<QuotationRebidRequest?> showQuotationRebidDialog(
  BuildContext context, {
  required QuotationBid bid,
  required QuotationRebidInfo info,
  required QuotationCsGroup csGroup,
}) => showDialog<QuotationRebidRequest>(
  context: context,
  barrierColor: Colors.black54,
  builder: (_) => _RebidDialog(
    bid: bid,
    info: info,
    onCsTap: () => showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _CsCoveredDialog(group: csGroup),
    ),
  ),
);

class _RebidDialog extends StatefulWidget {
  final QuotationBid bid;
  final QuotationRebidInfo info;
  final VoidCallback onCsTap;

  const _RebidDialog({
    required this.bid,
    required this.info,
    required this.onCsTap,
  });

  @override
  State<_RebidDialog> createState() => _RebidDialogState();
}

class _RebidDialogState extends State<_RebidDialog> {
  static const List<String> _currencies = ['USD', 'EUR', 'BDT'];

  late final TextEditingController _target = TextEditingController(
    text: widget.info.targetPrice == null
        ? ''
        : widget.info.targetPrice!.toStringAsFixed(2),
  );
  final TextEditingController _note = TextEditingController();

  late String _currency = widget.info.currency;
  late int _days = widget.info.biddingDays;
  late final List<QuotationSupplierQuote> _suppliers = List.of(
    widget.info.invitedSuppliers,
  );
  String? _error;

  DateTime get _deadline => DateTime.now().add(Duration(days: _days));

  @override
  void dispose() {
    _target.dispose();
    _note.dispose();
    super.dispose();
  }

  void _launch() {
    if (_suppliers.isEmpty) {
      setState(
        () => _error = 'Keep at least one supplier to launch the re-bid.',
      );
      return;
    }
    final raw = _target.text.trim();
    double? target;
    if (raw.isNotEmpty) {
      target = double.tryParse(raw);
      if (target == null) {
        setState(() => _error = 'Enter a valid target price.');
        return;
      }
    }
    Navigator.of(context).pop(
      QuotationRebidRequest(
        bidId: widget.bid.bidId,
        targetPrice: target,
        currency: _currency,
        biddingDays: _days,
        deadline: _deadline,
        supplierNames: _suppliers.map((s) => s.supplier).toList(),
        note: _note.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return Dialog(
      backgroundColor: const Color(0xFFF2F2F2),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1320),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(),
                const SizedBox(height: 12),
                _ItemInfoCard(
                  bid: widget.bid,
                  onCsTap: widget.onCsTap,
                  elevated: false,
                ),
                const SizedBox(height: 12),
                _overviewCard(isLaptop),
                const SizedBox(height: 12),
                _suppliersTable(isLaptop),
                const SizedBox(height: 12),
                _noteCard(isLaptop),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _pnlRed,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Center(
                  child: Material(
                    color: _launchBlack,
                    borderRadius: BorderRadius.circular(4),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: _launch,
                      child: Container(
                        height: isLaptop ? 36 : 42,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/icons/ceo_d_sent_back.png',
                              width: 16,
                              height: 16,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Launch Re-bid',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: isLaptop ? 12 : 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Title card: "Re-Bid" + X ──
  Widget _header() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Re-Bid',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, size: 22),
            color: AppColors.textPrimary,
            tooltip: 'Close',
          ),
        ],
      ),
    );
  }

  // ── Quotation Overview card ──
  Widget _overviewCard(bool isLaptop) {
    final labelStyle = TextStyle(
      color: _labelGrey,
      fontSize: isLaptop ? 11 : 13,
      fontWeight: FontWeight.w500,
    );
    final valueStyle = TextStyle(
      color: AppColors.textPrimary,
      fontSize: isLaptop ? 12 : 14,
      fontWeight: FontWeight.w500,
    );

    Widget field(String label, Widget value, int flex) => Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.only(right: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: labelStyle),
            const SizedBox(height: 6),
            value,
          ],
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
      ),
      // One selection group: labels and values (deadline, link …) can be
      // dragged across and copied. The input, stepper and links keep working.
      child: SelectableTextGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quotation Overview',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: isLaptop ? 14 : 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                field(
                  'Target Price:',
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 240,
                      child: _targetPriceField(isLaptop),
                    ),
                  ),
                  2,
                ),
                field(
                  'Invited Supplier:',
                  Text(
                    _suppliers.length.toString().padLeft(2, '0'),
                    style: valueStyle.copyWith(
                      color: _linkBlue,
                      decoration: TextDecoration.underline,
                      decorationColor: _linkBlue,
                    ),
                  ),
                  2,
                ),
                field(
                  'Bidding Timeline :',
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _daysStepper(isLaptop),
                  ),
                  2,
                ),
                field(
                  'Bidding Deadline:',
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_fmtDate(_deadline), style: valueStyle),
                  ),
                  2,
                ),
                field(
                  'Bidding Link:',
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: InkWell(
                      onTap: () {}, // TODO: open / copy the bidding link.
                      child: Text(
                        widget.info.biddingLink,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: valueStyle.copyWith(
                          color: _linkBlue,
                          decoration: TextDecoration.underline,
                          decorationColor: _linkBlue,
                        ),
                      ),
                    ),
                  ),
                  3,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Grey input: "add target price" + currency chip.
  Widget _targetPriceField(bool isLaptop) {
    return Container(
      height: isLaptop ? 36 : 42,
      padding: const EdgeInsets.only(left: 10, right: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFE6E6E6),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _target,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: isLaptop ? 12 : 13,
              ),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                hintText: 'add target price',
                hintStyle: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: isLaptop ? 11 : 12,
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: '',
            onSelected: (v) => setState(() => _currency = v),
            itemBuilder: (_) => [
              for (final c in _currencies)
                PopupMenuItem<String>(value: c, height: 36, child: Text(c)),
            ],
            child: Container(
              padding: const EdgeInsets.only(left: 8, right: 2),
              height: 26,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _currency,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // "−  03 Days  +"
  Widget _daysStepper(bool isLaptop) {
    Widget step(IconData icon, VoidCallback? onTap) => Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: SizedBox(
          width: isLaptop ? 28 : 32,
          height: isLaptop ? 28 : 32,
          child: Icon(
            icon,
            size: 18,
            color: onTap == null ? AppColors.border : AppColors.textPrimary,
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFE6E6E6),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          step(Icons.remove, _days > 1 ? () => setState(() => _days--) : null),
          SizedBox(
            width: 84,
            child: Text(
              '${_days.toString().padLeft(2, '0')} Days',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: isLaptop ? 12 : 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          step(Icons.add, _days < 60 ? () => setState(() => _days++) : null),
        ],
      ),
    );
  }

  // ── Invited suppliers table (red minus removes a supplier) ──
  Widget _suppliersTable(bool isLaptop) {
    final base = TextStyle(
      color: AppColors.textPrimary,
      fontSize: isLaptop ? 12 : 14,
    );

    final columns = <UniversalListColumn<QuotationSupplierQuote>>[
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'SL',
        flex: 1,
        textAlign: TextAlign.center,
        valueOf: (r) => '',
        cellBuilder: (_, r) => SelectableOverflowText(
          '${_suppliers.indexOf(r) + 1}'.padLeft(2, '0'),
          style: base,
        ),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'Supplier Name',
        flex: 5,
        valueOf: (r) => r.supplier,
        cellBuilder: (_, r) => SelectableOverflowText(
          r.supplier,
          style: base.copyWith(fontSize: base.fontSize! - 1),
        ),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'Quote Type',
        flex: 3,
        valueOf: (r) => r.isLive ? 'Live Bid' : 'Offline',
        cellBuilder: (_, r) => _QuoteTypeCell(quote: r),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'Price',
        flex: 2,
        valueOf: (r) => _money(r.price),
        cellBuilder: (_, r) => SelectableOverflowText(
          _money(r.price),
          style: base.copyWith(fontSize: base.fontSize! - 1),
        ),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'P&L',
        flex: 2,
        valueOf: (r) => _signedMoney(r.pnl),
        cellBuilder: (_, r) => _PnlText(text: _signedMoney(r.pnl), pnl: r.pnl),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'P&L %',
        flex: 2,
        valueOf: (r) => '${r.pnlPercent}%',
        cellBuilder: (_, r) => _PnlText(text: '${r.pnlPercent}%', pnl: r.pnl),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'Rating',
        flex: 2,
        valueOf: (r) => r.rating.toStringAsFixed(1),
        cellBuilder: (_, r) => _RatingCell(rating: r.rating),
      ),
      UniversalListColumn<QuotationSupplierQuote>(
        label: 'Action',
        flex: 2,
        textAlign: TextAlign.center,
        valueOf: (r) => '',
        cellBuilder: (_, r) => Tooltip(
          message: 'Remove supplier',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => setState(() {
              _suppliers.remove(r);
              _error = null;
            }),
            child: Container(
              width: 24,
              height: 24,
              decoration: const BoxDecoration(
                color: _rebidRed,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.remove, size: 16, color: Colors.white),
            ),
          ),
        ),
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(6),
      ),
      clipBehavior: Clip.antiAlias,
      child: _suppliers.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No suppliers invited')),
            )
          : UniversalTableWidget<QuotationSupplierQuote>(
              pageKey: 'price_quotation_rebid',
              rows: _suppliers,
              rowHeight: isLaptop ? 40 : 44,
              headerHeight: 44,
              autoRowHeight: true,
              columns: columns,
            ),
    );
  }

  // ── "Add a note (optional)" card ──
  Widget _noteCard(bool isLaptop) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Add a note ',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: isLaptop ? 14 : 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const TextSpan(
                  text: '(optional)',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 4,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Your text here...',
              hintStyle: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
              filled: true,
              fillColor: const Color(0xFFF7F8FA),
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: const BorderSide(color: AppColors.primary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// "CS Number Covered" popup
// ═══════════════════════════════════════════════════════════════════
class _CsCoveredDialog extends StatelessWidget {
  final QuotationCsGroup group;
   final FetchApi? api;
  const _CsCoveredDialog({required this.group, this.api});

  /// Closes the popup, then opens [route].
  void _goTo(BuildContext context, String route) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.go(route);
  }
  // Get OrderBook ID
  String _orderBookIdOf(String s) {
  final i = s.indexOf('-');
  return i == -1 ? s : s.substring(i + 1).trim();
}    
  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final fs = isLaptop ? 12.0 : 13.0;

    final headStyle = TextStyle(
      color: AppColors.textPrimary,
      fontSize: isLaptop ? 13 : 15,
      fontWeight: FontWeight.w500,
    );

    Widget sep() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Text('|', style: headStyle.copyWith(color: AppColors.border)),
    );

    Widget headPart(String label, String value) => Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$label: ', style: headStyle),
          TextSpan(
            text: value,
            style: headStyle.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );

    // Links stay plain Text inside an InkWell: a selectable text would
    // swallow the tap (see selecting_and_copying_text.dart).
    Widget link(String text, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: _linkBlue,
          fontSize: fs,
          decoration: TextDecoration.underline,
          decorationColor: _linkBlue,
        ),
      ),
    );

    // [cell] overrides the default selectable text (used for the links).
    UniversalListColumn<QuotationCsItem> col(
      String label,
      int flex,
      String Function(QuotationCsItem r) valueOf, {
      Widget Function(BuildContext context, QuotationCsItem r)? cell,
    }) => UniversalListColumn<QuotationCsItem>(
      label: label,
      flex: flex,
      hasFilter: true,
      valueOf: valueOf,
      cellBuilder:
          cell ??
          (context, r) =>
              SelectableOverflowText(valueOf(r), style: _cellStyle(context)),
    );


  // here
    final columns = <UniversalListColumn<QuotationCsItem>>[
      col(
        'CS Number',
        3,  
        (r) => r.csNumber,
        cell: (ctx, r) => link(
          r.csNumber,
          () => _goTo(ctx, '/dev/cost-sheet/details?orderBookId=${_orderBookIdOf(r.csNumber)}'),
        ),
      ),
            col(
        'USN',
        3,
        (r) => r.usn,
        cell: (ctx, r) => r.itemId == 0
            ? SelectableOverflowText(r.usn, style: _cellStyle(ctx))
            : link(
                r.usn,
                () => showUsnPopup(
                  ctx,
                  api: api ?? FetchApi(),
                  itemId: r.itemId,
                  csNumber: r.csNumber,
                  usn: r.usn,
                ),
              ),
      ),
      col('Item Name', 7, (r) => r.itemName),
      col('Buyer', 3, (r) => r.buyer),
      col('Required Qty', 3, (r) => r.requiredQty),
      col('CS Price/pc', 3, (r) => '\$${r.csPricePerPc.toStringAsFixed(3)}'),
      col('Total CS Value', 3, (r) => _money(r.totalCsValue)),
    ];

    return Dialog(
      backgroundColor: const Color(0xFFF2F2F2),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1160),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header card: group summary + close
              Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    Expanded(
                      // One selection group: the whole summary line can be
                      // dragged across and copied.
                      child: SelectableTextGroup(
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            headPart('Group ID', group.groupId),
                            sep(),
                            headPart('Gross', group.gross),
                            sep(),
                            headPart('Item Name', group.itemName),
                            sep(),
                            headPart('Source Type', group.sourceType),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, size: 22),
                      color: AppColors.textPrimary,
                      tooltip: 'Close',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Group Item Information card
              Flexible(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Group Item Information',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: isLaptop ? 14 : 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.border),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: UniversalTableWidget<QuotationCsItem>(
                              pageKey: 'price_quotation_cs_covered',
                              rows: group.items,
                              rowHeight: 40,
                              headerHeight: 40,
                              columns: columns,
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
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Small widgets
// ═══════════════════════════════════════════════════════════════════
class _BidTimelineCard extends StatelessWidget {
  final QuotationBid bid;

  const _BidTimelineCard({required this.bid});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final small = TextStyle(
      color: AppColors.textPrimary,
      fontSize: isLaptop ? 9 : 11,
      height: 1.4,
    );

    return Container(
      height: isLaptop ? 76 : 99,
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isLaptop ? 10 : 14,
        vertical: isLaptop ? 8 : 12,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(isLaptop ? 6 : 8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      // Selectable like the other stat cards (they use a SelectionArea).
      child: SelectableTextGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Bid Timeline',
              style: TextStyle(
                color: const Color(0xFF2F2F2F),
                fontSize: isLaptop ? 12 : 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 6),
            Text('Start Date: ${bid.startDate}', style: small),
            Text('End Date:   ${bid.endDate}', style: small),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final Color color;
  final bool isLaptop;
  final Widget leading;
  final VoidCallback onTap;

  const _ActionButton({
    required this.label,
    required this.color,
    required this.isLaptop,
    required this.leading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Container(
          height: isLaptop ? 32 : 42,
          constraints: BoxConstraints(minWidth: isLaptop ? 96 : 108),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              leading,
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: isLaptop ? 12 : 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
