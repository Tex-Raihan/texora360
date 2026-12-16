import 'package:flutter/material.dart';
import 'package:texora360/data/mock_awarded_bids.dart' show formatMoney;
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/stat_card_widget.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora360/widgets/comments_panel.dart';
import 'package:texora360/widgets/supplier_detail_popup.dart';
import 'package:url_launcher/url_launcher.dart';

// ── Row models (page-only, so private) ──

class _SupplierRow {
  final int rank;
  final bool isApproved; // OAS: true = blue check, false = red cross
  final String supplier;
  final double bidPrice;
  final double negotiatedPrice;
  final double? approvedPrice;
  final double? approvedValue;
  final double? pnl;
  final double? pnlPercent;
  final String offerDate;

  /// No supplier rating is recorded yet, so this is 0 and shows "-".
  double get rating => 0;
  final bool hasComments;
  final String deliveryDate;
  final String collectedBy;
  final String comment;

  const _SupplierRow({
    required this.rank,
    required this.isApproved,
    required this.supplier,
    required this.bidPrice,
    required this.negotiatedPrice,
    this.approvedPrice,
    this.approvedValue,
    this.pnl,
    this.pnlPercent,
    required this.offerDate,
    this.hasComments = true,
    this.deliveryDate = '-',
    this.collectedBy = '-',
    this.comment = '',
  });

  factory _SupplierRow.from(AwardedDetailSupplier s) => _SupplierRow(
    rank: s.rank,
    isApproved: s.isApproved,
    supplier: s.supplier,
    bidPrice: s.bidPrice,
    negotiatedPrice: s.negotiatedPrice,
    approvedPrice: s.approvedPrice,
    approvedValue: s.approvedValue,
    pnl: s.pnl,
    pnlPercent: s.pnlPercent,
    offerDate: _date(s.offerDate),
    hasComments: s.hasComments,
    deliveryDate: _date(s.deliveryDate),
    collectedBy: s.collectedBy.isEmpty ? '-' : s.collectedBy,
    comment: s.comment,
  );
}

class _TimelineStage {
  final String title;
  final String dateTime;
  final String actor;
  final IconData icon;
  final bool done;

  const _TimelineStage({
    required this.title,
    required this.dateTime,
    required this.actor,
    required this.icon,
    required this.done,
  });
}

/// 0.01968 -> "$0.01968"
String _price(double value) => '\$${value.toStringAsFixed(4)}';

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

/// 2026-10-15 -> "15 Oct 2026"; "-" when there is no date.
String _date(DateTime? value) {
  if (value == null) return '-';
  final d = value.toLocal();
  return '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';
}

/// "15 Oct 2026, 03:38 PM"; "-" when there is no date.
String _dateTime(DateTime? value) {
  if (value == null) return '-';
  final d = value.toLocal();
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '${_date(d)}, ${hour.toString().padLeft(2, '0')}:$minute '
      '${d.hour < 12 ? 'AM' : 'PM'}';
}

/// Cost sheet numbers use `G<yy>-<order book id>`; the details page loads a
/// sheet by that order-book id.
int? _orderBookIdFromCsNumber(String csNumber) {
  final separator = csNumber.lastIndexOf('-');
  if (separator < 0 || separator == csNumber.length - 1) return null;
  return int.tryParse(csNumber.substring(separator + 1));
}

/// The Awarded Details page of one CEO-approved bid (backend2
/// GET /awarded-bids/:id). [eventId] is the bid's id, [awardId] its code for
/// the breadcrumb while it loads.
class AwardedListDetailsPage extends StatefulWidget {
  final String awardId;
  final int eventId;

  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const AwardedListDetailsPage({
    super.key,
    required this.awardId,
    required this.eventId,
    this.api,
  });

  @override
  State<AwardedListDetailsPage> createState() => _AwardedListDetailsPageState();
}

class _AwardedListDetailsPageState extends State<AwardedListDetailsPage> {
  late final FetchApi _api = widget.api ?? FetchApi();

  AwardedBidDetail? _detail;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _api.fetchAwardedBid(widget.eventId);
      if (!mounted) return;
      setState(() => _detail = detail);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static const _teal = Color(0xFF0E9384);
  static const _green = Color(0xFF22BB33);
  static const _blue = Color(0xFF5B3FE0);
  static const _red = Color(0xFFE5192B);
  static const _star = Color(0xFFF5A623);
  static const _mutedText = Color(0xFF707070);
  static const _darkText = Color(0xFF2F2F2F);

  static const _cardDecoration = BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.all(Radius.circular(8)),
    boxShadow: [
      BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final bid = _detail;

    if (bid == null) {
      return PageLayout(
        content: Center(
          child: _loading
              ? const CircularProgressIndicator()
              : Text(
                  _error != null
                      ? 'Could not load awarded bid "${widget.awardId}": $_error'
                      : 'Awarded bid "${widget.awardId}" not found',
                ),
        ),
      );
    }

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: isLaptop
              ? Responsive.pagePadding(context)
              : const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(bid, isLaptop),
              const SizedBox(height: 20),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildStatCards(bid),
                      const SizedBox(height: 16),
                      _buildInfoCard(bid, isLaptop),
                      const SizedBox(height: 16),
                      _buildSupplierTable(bid, isLaptop),
                      const SizedBox(height: 16),
                      _buildActivityCard(bid, isLaptop),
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

  Widget _buildHeader(AwardedBidDetail bid, bool isLaptop) {
    final crumbs = ['Dashboard', 'Awarded List', bid.bidId, 'Details'];
    // Only the "Awarded List" crumb is tappable.
    // TODO: confirm this route matches your router config.
    final routes = <String?>[null, '/dev/awarded-list', null, null];

    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Awarded Details',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Breadcrumb(crumbs: crumbs, routes: routes),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const HeaderTitle(title: 'Awarded Details'),
              Breadcrumb(crumbs: crumbs, routes: routes),
            ],
          );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        title,
        const Spacer(),
        NotificationIconButton(onTap: () {}),
        ChatIconButton(onTap: () {}),
      ],
    );
  }

  // ── Stat cards ──

  Widget _buildStatCards(AwardedBidDetail bid) {
    String money(double v) => '${v < 0 ? '-' : ''}\$${formatMoney(v, 4)}';
    String signedMoney(double v) =>
        '${v < 0 ? '-' : '+'}\$${formatMoney(v, 4)}';
    return Row(
      children: [
        Expanded(
          child: StatCardWidget(
            label: 'Budgeted Value',
            value: money(bid.budgetedValue),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: StatCardWidget(
            label: 'Approved Value',
            value: money(bid.approvedValue),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: StatCardWidget(
            label: 'P&L',
            value: signedMoney(bid.pnl),
            valueColor: bid.pnl < 0 ? _green : _red,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: StatCardWidget(
            label: 'P&L %',
            value: '${bid.pnlPercent.toStringAsFixed(2)}%',
          ),
        ),
      ],
    );
  }

  // ── Info card ──

  Widget _buildInfoCard(AwardedBidDetail bid, bool isLaptop) {
    final labelStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w400,
      color: _mutedText,
    );
    final valueStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontSize: isLaptop ? 11 : 13,
      fontWeight: FontWeight.w500,
      color: _darkText,
    );

    Widget field(String label, Widget value, {int flex = 1}) => Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.only(right: 12),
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

    Widget text(String t) => Text(t, style: valueStyle);

    final statusPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      decoration: BoxDecoration(
        color: _teal,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        bid.statusLabel,
        style: valueStyle.copyWith(
          fontSize: isLaptop ? 10 : 12,
          color: Colors.white,
        ),
      ),
    );

    final csLinkStyle = valueStyle.copyWith(
      color: AppColors.primary,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.primary,
    );
    final csLinks = bid.csNumbers.isEmpty
        ? Text('-', style: valueStyle)
        : Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final csNumber in bid.csNumbers)
                InkWell(
                  onTap: () {
                    final orderBookId = _orderBookIdFromCsNumber(csNumber);
                    if (orderBookId != null) {
                      // Same app address, but pointing at the cost-sheet route, opened in a
                      // new browser tab.
                      final url = Uri.base.replace(
                        fragment:
                            '/dev/cost-sheet/details?orderBookId=$orderBookId',
                      );
                      launchUrl(url, webOnlyWindowName: '_blank');
                    }
                  },
                  child: Text(csNumber, style: csLinkStyle),
                ),
            ],
          );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Item Name: ',
                  style: valueStyle.copyWith(
                    fontWeight: FontWeight.w400,
                    color: _mutedText,
                  ),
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
              field('Item Category:', text(bid.itemCategory)),
              field('Description:', text(bid.description), flex: 3),
              field('Source:', text(bid.source)),
              field(
                'Total required quantity:',
                text(
                  '${formatMoney(bid.requiredQty, 4)}'
                  '${bid.unit.isEmpty ? '' : ' ${bid.unit}'}',
                ),
                flex: 2,
              ),
              field(
                'Approved Price:',
                text('\$${bid.approvedPrice.toStringAsFixed(4)}'),
                flex: 2,
              ),
              field('CS Number Covered:', csLinks, flex: 2),
              field('Status:', statusPill),
            ],
          ),
        ],
      ),
    );
  }

  // ── Supplier table ──

  Widget _buildSupplierTable(AwardedBidDetail bid, bool isLaptop) {
    final supplierRows = [for (final s in bid.suppliers) _SupplierRow.from(s)];
    const headerHeight = 44.0;
    // Tall enough for the two-line P&L cell ("-$2,500.00" + "(-20.00 %)").
    const rowHeight = 56.0;

    final cellStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontWeight: FontWeight.w500,
      fontSize: isLaptop ? 11 : 12,
      height: 1.2,
      letterSpacing: 0,
      color: _darkText,
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);

    Widget plain(
      String text, {
      TextAlign align = TextAlign.center,
      Color? color,
      double? fontSize,
    }) => Text(
      text,
      style: cellStyle.copyWith(color: color, fontSize: fontSize),
      textAlign: align,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    Widget dash() => plain('-');

    UniversalListColumn<_SupplierRow> column(
      String label,
      int flex,
      String Function(_SupplierRow row) value, {
      TextAlign align = TextAlign.center,
      Widget Function(BuildContext context, _SupplierRow row)? cell,
    }) => UniversalListColumn<_SupplierRow>(
      label: label,
      flex: flex,
      textAlign: align,
      headerAlign: align,
      headerStyle: headerStyle,
      valueOf: value,
      cellBuilder: cell ?? (context, row) => plain(value(row), align: align),
    );

    return Container(
      height: headerHeight + rowHeight * supplierRows.length,
      decoration: _cardDecoration,
      clipBehavior: Clip.antiAlias,
      child: UniversalTableWidget<_SupplierRow>(
        pageKey: 'awarded_details_suppliers',
        rows: supplierRows,
        headerHeight: headerHeight,
        rowHeight: rowHeight,
        columns: [
          column('Rank', 5, (r) => '${r.rank}'),
          column(
            'OAS',
            5,
            (r) => r.isApproved ? 'Yes' : 'No',
            cell: (context, row) => Center(child: _oasBox(row.isApproved)),
          ),
          column(
            'Supplier Name',
            17,
            (r) => r.supplier,
            align: TextAlign.left,
            cell: (context, row) => MouseRegion(
              cursor: SystemMouseCursors.click,
              child: InkWell(
                onTap: () =>
                    showSupplierDetailPopup(context, _detailFor(bid, row)),
                child: plain(row.supplier, align: TextAlign.left),
              ),
            ),
          ),
          column('Bid Price', 9, (r) => _price(r.bidPrice)),
          column('Negotiated Price', 10, (r) => _price(r.negotiatedPrice)),
          column(
            'Approved Price',
            10,
            (r) => r.approvedPrice == null ? '-' : _price(r.approvedPrice!),
            cell: (context, row) => row.approvedPrice == null
                ? dash()
                : plain(_price(row.approvedPrice!), color: _green),
          ),
          column(
            'Approved Value',
            10,
            (r) => r.approvedValue == null
                ? '-'
                : '\$${formatMoney(r.approvedValue!, 4)}',
            cell: (context, row) => row.approvedValue == null
                ? dash()
                : plain(
                    '\$${formatMoney(row.approvedValue!, 4)}',
                    color: _green,
                  ),
          ),
          column(
            'P&L',
            11,
            (r) => r.pnl == null ? '-' : formatMoney(r.pnl!, 4),
            // Below budget (negative) is a saving, so it shows green.
            cell: (context, row) {
              final pnl = row.pnl;
              if (pnl == null) return dash();
              final sign = pnl < 0 ? '-' : '+';
              final color = pnl < 0 ? _green : _red;
              return Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  plain('$sign\$${formatMoney(pnl, 4)}', color: color),
                  if (row.pnlPercent != null)
                    plain(
                      '($sign${row.pnlPercent!.abs().toStringAsFixed(2)} %)',
                      color: color,
                      fontSize: isLaptop ? 9 : 10,
                    ),
                ],
              );
            },
          ),
          column('Offer Date', 9, (r) => r.offerDate),
          column(
            'Rating',
            7,
            (r) => r.rating > 0 ? r.rating.toStringAsFixed(1) : '-',
            // No rating is recorded for suppliers yet: "-".
            cell: (context, row) => row.rating <= 0
                ? dash()
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star, size: 14, color: _star),
                      const SizedBox(width: 2),
                      Text(row.rating.toStringAsFixed(1), style: cellStyle),
                    ],
                  ),
          ),
          column(
            'Comments',
            8,
            (r) => '',
            cell: (context, row) => row.hasComments
                ? Center(child: FeedbackDotIcon(size: 20, onTap: () {}))
                : dash(),
          ),
        ],
      ),
    );
  }

  Widget _oasBox(bool approved) => Container(
    width: 14,
    height: 14,
    decoration: BoxDecoration(
      color: approved ? _blue : _red,
      borderRadius: BorderRadius.circular(3),
    ),
    child: Icon(
      approved ? Icons.check : Icons.close,
      size: 10,
      color: Colors.white,
    ),
  );

  // ── Price Approval Activity ──

  Widget _buildActivityCard(AwardedBidDetail bid, bool isLaptop) {
    // A stage is done once its date is known.
    final stages = [
      _TimelineStage(
        title: 'Costing Approved',
        actor: bid.costingApprovedBy,
        dateTime: _dateTime(bid.costingApprovedAt),
        icon: Icons.description_outlined,
        done: bid.costingApprovedAt != null,
      ),
      _TimelineStage(
        title: 'Bid Start',
        actor: bid.bidStartedBy,
        dateTime: _dateTime(bid.bidStartAt),
        icon: Icons.gavel_outlined,
        done: bid.bidStartAt != null,
      ),
      _TimelineStage(
        title: 'Bid End',
        actor: bid.bidEndedBy,
        dateTime: _dateTime(bid.bidEndAt),
        icon: Icons.timer_off_outlined,
        done: bid.bidEndAt != null,
      ),
      _TimelineStage(
        title: 'Price Approved',
        actor: bid.priceApprovedBy,
        dateTime: _dateTime(bid.priceApprovedAt),
        icon: Icons.verified_outlined,
        done: bid.priceApprovedAt != null,
      ),
    ];
    final titleStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontSize: isLaptop ? 12 : 14,
      fontWeight: FontWeight.w600,
      color: _darkText,
    );
    final stageStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w500,
      color: _darkText,
    );
    final dateStyle = stageStyle.copyWith(
      fontWeight: FontWeight.w400,
      color: _mutedText,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Price Approval Activity', style: titleStyle),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              const circle = 44.0;
              const labelWidth = 150.0;
              final width = constraints.maxWidth;
              final lastDone = stages.lastIndexWhere((s) => s.done);
              double xOf(int i) => stages.length == 1
                  ? 0
                  : (width - labelWidth) * i / (stages.length - 1) +
                        labelWidth / 2;

              return SizedBox(
                height: circle + 104,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Base line.
                    Positioned(
                      left: 0,
                      right: 0,
                      top: circle / 2 - 1,
                      child: Container(height: 2, color: AppColors.border),
                    ),
                    // Progress line up to the last completed stage.
                    if (lastDone >= 0)
                      Positioned(
                        left: 0,
                        width: xOf(lastDone),
                        top: circle / 2 - 1,
                        child: Container(height: 2, color: _teal),
                      ),
                    for (var i = 0; i < stages.length; i++)
                      Positioned(
                        left: xOf(i) - labelWidth / 2,
                        top: 0,
                        width: labelWidth,
                        child: Column(
                          children: [
                            Container(
                              width: circle,
                              height: circle,
                              decoration: BoxDecoration(
                                color: stages[i].done
                                    ? _teal
                                    : AppColors.surface,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: stages[i].done
                                      ? _teal
                                      : AppColors.border,
                                ),
                              ),
                              child: Icon(
                                stages[i].icon,
                                size: 20,
                                color: stages[i].done
                                    ? Colors.white
                                    : AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(stages[i].title, style: stageStyle),
                            const SizedBox(height: 4),
                            Text(stages[i].dateTime, style: dateStyle),
                            const SizedBox(height: 4),
                            Tooltip(
                              message: stages[i].actor.trim().isEmpty
                                  ? 'Name not recorded'
                                  : stages[i].actor.trim(),
                              child: Text(
                                stages[i].actor.trim().isEmpty
                                    ? 'By: Not recorded'
                                    : 'By: ${stages[i].actor.trim()}',
                                style: stageStyle,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  SupplierDetail _detailFor(AwardedBidDetail bid, _SupplierRow row) {
    final pnl = row.pnl;
    final sign = (pnl ?? 0) < 0 ? '-' : '+';

    // TODO: the offer's attached files and a per-supplier rating are not in the
    // awarded-details response yet; the popup shows none.
    return SupplierDetail(
      supplierName: row.supplier,
      isApproved: row.isApproved,
      source: bid.source,
      budgetPrice: _price(row.negotiatedPrice),
      bidPrice: _price(row.bidPrice),
      approvedPrice: row.approvedPrice == null
          ? null
          : _price(row.approvedPrice!),
      approvedValue: row.approvedValue == null
          ? null
          : '\$${formatMoney(row.approvedValue!, 4)}',
      variance: pnl == null
          ? null
          : '$sign\$${formatMoney(pnl, 4)}'
                '${row.pnlPercent == null ? '' : ' ($sign${row.pnlPercent!.abs().toStringAsFixed(2)}%)'}',
      varianceIsSaving: (pnl ?? 0) < 0,
      bidDate: row.offerDate,
      deliveryDate: row.deliveryDate,
      collectedBy: row.collectedBy,
      rating: row.rating,
      attachments: const [],
      comments: [
        if (row.comment.isNotEmpty)
          CommentItem(
            author: row.collectedBy,
            tag: '#${bid.bidId}',
            text: row.comment,
            timeAgo: row.offerDate,
          ),
      ],
    );
  }
}
