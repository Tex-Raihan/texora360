import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../../data/mock_active_bid_summary.dart';
import '../../../../data/mock_active_bid_suppliers.dart';
import '../../../../data/mock_live_bids.dart';
import '../../../../model/permission/permission_codes.dart';
import '../../../../model/sourcing/sourcing_models.dart';
import '../../../../models/active_bid_summary_model.dart';
import '../../../../models/active_bid_supplier_model.dart';
import '../../../../models/fabric_short_info_model.dart';
import '../../../../models/price_trend_series_model.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/multi_series_price_trend.dart';
import '../../role permission/permission_labels.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../services/auth_storage.dart';
import '../../../../services/permission_service.dart';
import '../../../../widgets/stat_card_widget.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../../uns_pool/usn_link.dart';

// ── Display formatting ────────────────────────────────────────────────
// backend2 sends every figure raw (GET /bidding-events/:id/details), so
// the page does all the formatting.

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

String _two(int value) => value.toString().padLeft(2, '0');

String _thousands(String whole) =>
    whole.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

String _currencySymbol(String code) => switch (code.toUpperCase()) {
  '' || 'USD' => r'$',
  'EUR' => '€',
  'GBP' => '£',
  'BDT' => '৳',
  'INR' => '₹',
  _ => '$code ',
};

/// r"$103,425.70" — [value] with its currency symbol, negatives signed.
/// Shared with the multi bid page's price matrix so both tables read the
/// same way.
String formatBidMoney(
  double value, {
  String currency = 'USD',
  int decimals = 2,
}) {
  final parts = value.abs().toStringAsFixed(decimals).split('.');
  final sign = value < 0 ? '-' : '';
  final fraction = parts.length > 1 ? '.${parts[1]}' : '';
  return '$sign${_currencySymbol(currency)}${_thousands(parts[0])}$fraction';
}

String _money(double value, {String currency = 'USD', int decimals = 2}) =>
    formatBidMoney(value, currency: currency, decimals: decimals);

/// Bid unit prices can be fractions of a cent. Keep enough precision for
/// those values while retaining the familiar two decimals for normal prices.
int _priceDecimals(double value) {
  final magnitude = value.abs();
  if (magnitude == 0 || magnitude >= 1) return 2;
  if (magnitude >= 0.01) return 3;
  return 4;
}

String _priceMoney(double value, {String currency = 'USD'}) => _money(
  value,
  currency: currency,
  decimals: _priceDecimals(value),
);

/// "48,402.5" — a quantity, with trailing zeros of its decimals dropped.
String _qty(double value) {
  var text = value.abs().toStringAsFixed(2);
  if (text.contains('.')) {
    text = text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
  final parts = text.split('.');
  final fraction = parts.length > 1 ? '.${parts[1]}' : '';
  return '${value < 0 ? '-' : ''}${_thousands(parts[0])}$fraction';
}

/// "02 Aug, 2026".
String _dateLabel(DateTime value) =>
    '${_two(value.day)} ${_months[value.month - 1]}, ${value.year}';

/// "11:45 AM".
String _timeLabel(DateTime value) {
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  return '${_two(hour)}:${_two(value.minute)} ${value.hour < 12 ? 'AM' : 'PM'}';
}

/// "06 Aug, 2026 11:45 AM".
String _dateTimeLabel(DateTime value) =>
    '${_dateLabel(value)} ${_timeLabel(value)}';

/// The trend chart's line colours, reused in order and cycled when an
/// event has more suppliers than the palette has entries.
const _trendColors = [
  Color(0xFF8B7CFF),
  Color(0xFFFF8484),
  Color(0xFF4FD7F8),
  Color(0xFFFFA15B),
  Color(0xFF6680FF),
  Color(0xFF22BB33),
  Color(0xFFBC6FF1),
  Color(0xFF00B3A4),
];

/// The y axis bounds for [values] and the target line: the data's range
/// padded a little and rounded out to a clean step, so the plot never
/// clips a point and the axis labels stay readable.
({double min, double max}) _chartRange(Iterable<double> values, double target) {
  final readings = [...values, if (target > 0) target];
  if (readings.isEmpty) return (min: 0, max: 1);
  var low = readings.reduce(math.min);
  var high = readings.reduce(math.max);
  if (high == low) {
    final padding = math.max(high.abs() * 0.2, 0.0001);
    low -= padding;
    high += padding;
  } else {
    final padding = (high - low) * 0.15;
    low -= padding;
    high += padding;
  }
  if (low < 0) low = 0;
  // Round out to a step that divides the five axis gridlines evenly.
  final rawStep = (high - low) / 5;
  final magnitude = math.pow(10, (math.log(rawStep) / math.ln10).floor());
  final normalized = rawStep / magnitude;
  final niceNormalized = normalized <= 1
      ? 1
      : normalized <= 2
      ? 2
      : normalized <= 5
      ? 5
      : 10;
  final step = niceNormalized * magnitude;
  low = (low / step).floorToDouble() * step;
  high = (high / step).ceilToDouble() * step;
  return (min: low, max: high);
}

/// The Active Bidding details page: the stat cards, the bid's information
/// panel, the price trend with its Summary Insights, and the supplier
/// ranking (or, for a multi bid, the price matrix passed as
/// [supplierTable]).
///
/// Two callers, two sources of data:
/// - Active Bidding (`active_bid/single_group_bid_page.dart`,
///   `active_bid/multi_bid_page.dart`) passes [details], everything
///   backend2's `GET /bidding-events/:id/details` answers.
/// - The Live Bid list's details route passes [quotationNumber] and still
///   renders the preview mocks, until that page is wired too.
class ActiveBidPage extends StatelessWidget {
  const ActiveBidPage({
    super.key,
    this.quotationNumber,
    this.details,
    this.multi = false,
    this.multiRoute = false,
    this.supplierTable,
    this.onAddSupplier,
    this.onToggleBid,
    this.onOpenComments,
    this.onEditSupplier,
    this.onDeleteSupplier,
    this.offerChangesBlocked,
    this.refreshing = false,
    this.fabricInfo,
  });

  /// The fabric spec for the Fabric Short Information card (single bids).
  /// Real category specification loaded for this bid's item lines.
  final FabricShortInfo? fabricInfo;

  /// Edit / delete a manually added (Offline) supplier's offer; null when
  /// offers can't change now, with [offerChangesBlocked] saying why.
  final Future<void> Function(SupplierBid supplier)? onEditSupplier;
  final Future<void> Function(SupplierBid supplier)? onDeleteSupplier;
  final String? offerChangesBlocked;

  /// Live Bid list path: the quotation the page is about. Mutually
  /// exclusive with [details].
  final String? quotationNumber;

  /// Active Bidding path: the event's details as backend2 computed them.
  final BiddingDetails? details;

  /// The multi bid page, which names groups rather than one item and
  /// supplies its own price matrix as [supplierTable].
  final bool multi;

  /// Keeps the correct deep link for a multi-item bid even when it uses the
  /// standard details presentation rather than the compact price matrix.
  final bool multiRoute;

  final Widget? supplierTable;
  final VoidCallback? onAddSupplier;

  /// Bid On / Bid Off: resumes (true) or pauses (false) the event.
  final Future<void> Function(bool on)? onToggleBid;

  /// Opens a supplier's comment thread.
  final void Function(SupplierBid supplier)? onOpenComments;

  /// A reload is in flight behind the page that is already on screen.
  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    final details = this.details;
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ActiveBidTopBar(
                details: details,
                title: multiRoute ? 'Active Bids Details' : null,
                onAddSupplier: onAddSupplier,
                onToggleBid: onToggleBid,
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: 2,
                child: refreshing
                    ? const LinearProgressIndicator(minHeight: 2)
                    : null,
              ),
              const SizedBox(height: 14),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ActiveBidStatCards(details: details, multi: multi),
                      SizedBox(height: Responsive.isLaptop(context) ? 12 : 16),
                      if (details != null)
                        _BidInformation(
                          details: details,
                          multi: multi || multiRoute,
                          multiSummary: multi,
                        )
                      else
                        _ActiveBidInformation(quotationNumber: quotationNumber),
                      const SizedBox(height: 16),
                      _RoleScopedActiveBidTrendRow(
                        details: details,
                        showBestBid: !multi,
                        // A single bid shows the fabric spec beside the
                        // chart; a multi bid keeps the Summary Insights.
                        fabric: details != null && !multi
                            ? (fabricInfo ?? const FabricShortInfo())
                            : null,
                      ),
                      const SizedBox(height: 16),
                      supplierTable ??
                          (details != null
                              ? _RoleScopedBidSupplierTable(
                                  details: details,
                                  onOpenComments: onOpenComments,
                                  onEdit: onEditSupplier,
                                  onDelete: onDeleteSupplier,
                                  blockedReason: offerChangesBlocked,
                                )
                              : const _ActiveBidSupplierTable(
                                  suppliers: mockActiveBidSuppliers,
                                )),
                      // The bid's lines by group: CS number, USN, buyer,
                      // quantity and price.
                      if (details != null && !multi) ...[
                        const SizedBox(height: 16),
                        _BidGroupDetailsTable(details: details),
                      ],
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

class _ActiveBidStatCards extends StatelessWidget {
  const _ActiveBidStatCards({this.details, this.multi = false});

  final BiddingDetails? details;
  final bool multi;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF2F2F2F);
    final summary = details?.summary;

    // The last card names what is being bid on: the item for a single
    // bid, the group / USN count for a multi one.
    final String lastLabel;
    final String lastValue;
    if (multi) {
      lastLabel = summary != null && summary.groupCount > 0
          ? 'Total Group/Name'
          : 'Total Selected USN';
      lastValue = summary == null
          ? '–'
          : _two(
              summary.groupCount > 0 ? summary.groupCount : summary.lineCount,
            );
    } else if (summary != null) {
      lastLabel = 'Item Name';
      final itemName = details!.itemNameLabel;
      lastValue = itemName.isEmpty ? '–' : itemName;
    } else {
      lastLabel = 'Total Selected USN';
      lastValue = '${mockActiveBidSummary.selectedUsnCount}';
    }

    final allCards = [
      StatCardWidget(
        label: 'Total Gross CS Price',
        value: summary == null
            ? mockActiveBidSummary.totalBudgetedValue
            : _money(summary.totalBudgetedValue, currency: summary.currency, decimals: 4),
        labelColor: color,
        valueColor: color,
      ),
      StatCardWidget(
        label: 'Total Required Qty',
        value: summary == null
            ? mockActiveBidSummary.totalRequiredQuantity
            : _qty(summary.totalRequiredQty),
        unit: summary == null
            ? 'MTR'
            : (summary.unit.isEmpty ? '' : summary.unit),
        labelColor: color,
        valueColor: color,
      ),
      StatCardWidget(
        label: 'Avg. Budgeted price',
        value: summary == null
            ? mockActiveBidSummary.averageBudgetedPrice
            : _money(
                summary.avgBudgetedPrice,
                currency: summary.currency,
                decimals: 4,
              ),
        labelColor: color,
        valueColor: color,
      ),
      StatCardWidget(
        label: lastLabel,
        value: lastValue,
        labelColor: color,
        valueColor: color,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = Responsive.isLaptop(context) ? 12.0 : 16.0;
        final columns = constraints.maxWidth >= 800
            ? 4
            : constraints.maxWidth >= 460
            ? 2
            : 1;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in allCards)
              SizedBox(
                width: (constraints.maxWidth - gap * (columns - 1)) / columns,
                child: card,
              ),
          ],
        );
      },
    );
  }
}

/// The information panel under the stat cards, from the details response.
class _BidInformation extends StatelessWidget {
  const _BidInformation({
    required this.details,
    this.multi = false,
    this.multiSummary = false,
  });

  final BiddingDetails details;
  final bool multi;
  final bool multiSummary;

  /// The page's own deep link for this bid — there is no supplier-facing
  /// bidding page to point at, so the link is the route that opens it.
  String get _link {
    final route = multi ? 'multi' : 'single-group';
    return '/dev/active-bids-list/$route/${details.event.id}';
  }

  Future<void> _copyLink(BuildContext context) async {
    final absolute = Uri.base.replace(fragment: _link).toString();
    await Clipboard.setData(ClipboardData(text: absolute));
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(const SnackBar(content: Text('Bidding link copied')));
  }

  @override
  Widget build(BuildContext context) {
    final summary = details.summary;
    final isLaptop = Responsive.isLaptop(context);
    final labelStyle = AppTextStyles.sectionTitle.copyWith(
      fontSize: isLaptop ? 10 : 14,
      fontWeight: FontWeight.w400,
      color: const Color(0xFF666666),
      height: 1.2,
    );
    final valueStyle = AppTextStyles.tableData.copyWith(
      fontSize: isLaptop ? 12 : 16,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF3E3E3E),
      height: 1.2,
    );
    Widget field(String label, String value) => Text.rich(
      TextSpan(
        text: '$label ',
        style: labelStyle,
        children: [TextSpan(text: value, style: valueStyle)],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );

    final deadline = summary.deadline;
    final delivery = summary.deliveryDate;
    final top = [
      field(
        multiSummary ? 'Total Group/Name:' : 'Category:',
        multiSummary
            ? _two(
                summary.groupCount > 0 ? summary.groupCount : summary.lineCount,
              )
            : (summary.categoryLabel.isEmpty ? '–' : summary.categoryLabel),
      ),
      field('Source:', summary.source.isEmpty ? '–' : summary.source),
      field('System Invited Supplier:', '${details.totalInviteCount}'),
      field(
        'Target Price:',
        _money(summary.targetPrice, currency: summary.currency, decimals: 4),
      ),
      field('Bidding Timeline:', '${_two(summary.biddingDays)} Days'),
    ];
    final bottom = [
      field('Bids Received:', '${summary.bidsReceived}'),
      field('Bidding Deadline:', deadline == null ? '–' : _dateLabel(deadline)),
      field('Delivery Date:', delivery == null ? '–' : _dateLabel(delivery)),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        runSpacing: 4,
        children: [
          Text('Bidding Status:', style: labelStyle),
          _StatusPill(summary: summary, isLaptop: isLaptop),
        ],
      ),
      Text.rich(
        TextSpan(
          text: 'Bidding Link: ',
          style: labelStyle,
          children: [
            TextSpan(
              text: _link,
              style: valueStyle.copyWith(
                color: const Color(0xFF2084FF),
                decoration: TextDecoration.underline,
                decorationColor: const Color(0xFF2084FF),
              ),
            ),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ];

    // The CEO's re-bid note, in full (it can be several lines).
    final ceoComment = details.event.ceoComment.trim();
    Widget commentField() => Text.rich(
      TextSpan(
        text: 'CEO Comment: ',
        style: labelStyle,
        children: [TextSpan(text: ceoComment, style: valueStyle)],
      ),
    );

    Widget row(
      List<Widget> fields,
      double columnWidth, {
      bool bottomRow = false,
    }) => Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var index = 0; index < fields.length; index++) ...[
          if (index > 0) const SizedBox(width: 16),
          SizedBox(
            width: columnWidth,
            // The bottom row ends with the bidding link.
            child: bottomRow && index == fields.length - 1
                ? Tooltip(
                    message: 'Copy the link to this bid',
                    child: InkWell(
                      onTap: () => _copyLink(context),
                      child: fields[index],
                    ),
                  )
                : fields[index],
          ),
        ],
      ],
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _ActiveBidTrendRow._shadow,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 1000) {
            final columnWidth = (constraints.maxWidth - 4 * 16) / 5;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                row(top, columnWidth),
                const SizedBox(height: 12),
                row(bottom, columnWidth, bottomRow: true),
                // The note the CEO wrote when re-bidding this bid.
                if (ceoComment.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  commentField(),
                ],
              ],
            );
          }
          final count = constraints.maxWidth < 500 ? 1 : 2;
          return Wrap(
            spacing: 16,
            runSpacing: 12,
            children: [
              for (final item in [...top, ...bottom])
                SizedBox(
                  width: (constraints.maxWidth - (count - 1) * 16) / count,
                  child: item,
                ),
              if (ceoComment.isNotEmpty)
                SizedBox(width: constraints.maxWidth, child: commentField()),
            ],
          );
        },
      ),
    );
  }
}

/// The Bidding Status pill: the event's status, or "Paused" while it is
/// switched Bid Off.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.summary, required this.isLaptop});

  final BidSummary summary;
  final bool isLaptop;

  @override
  Widget build(BuildContext context) {
    final paused = summary.paused;
    final color = paused
        ? const Color(0xFFE59A2F)
        : switch (summary.status) {
            biddingStatusLive => const Color(0xFFFF0000),
            biddingStatusScheduled => const Color(0xFF2084FF),
            biddingStatusClosed => const Color(0xFF666666),
            biddingStatusCancelled => const Color(0xFFA7A7A7),
            _ => const Color(0xFF666666),
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        paused ? 'Paused' : biddingStatusLabel(summary.status),
        style: AppTextStyles.badgeText.copyWith(
          fontSize: isLaptop ? 10 : 12,
          fontWeight: FontWeight.w400,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// The Live Bid list's information panel — still the preview mocks.
class _ActiveBidInformation extends StatelessWidget {
  const _ActiveBidInformation({this.quotationNumber});

  final String? quotationNumber;

  @override
  Widget build(BuildContext context) {
    const summary = mockActiveBidSummary;
    final selected = mockLiveBids.where(
      (bid) => bid.quotationNumber == quotationNumber,
    );
    final bid = selected.isEmpty ? null : selected.first;
    final isLaptop = Responsive.isLaptop(context);
    final labelStyle = AppTextStyles.sectionTitle.copyWith(
      fontSize: isLaptop ? 10 : 14,
      fontWeight: FontWeight.w400,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF666666),
    );
    final valueStyle = labelStyle.copyWith(
      fontSize: isLaptop ? 12 : 16,
      fontWeight: FontWeight.w600,
      color: const Color(0xFF3E3E3E),
    );

    Widget field(String label, String value) => Text.rich(
      TextSpan(
        text: '$label ',
        style: labelStyle,
        children: [TextSpan(text: value, style: valueStyle)],
      ),
    );

    final number = (quotationNumber ?? 'PQ-1548879').replaceFirst(
      RegExp(r'^PQ-'),
      '',
    );
    final columns = [
      [
        // One line only: a long name ends in "..." and shows in full on hover,
        // so it can't grow past the fixed-height block below.
        _EllipsisField(
          label: 'Item Name:',
          value: bid?.item ?? 'Woven Interlining',
          labelStyle: labelStyle,
          valueStyle: valueStyle,
        ),
        field('System Invited Supplier:', '${summary.invitedSupplierCount}'),
      ],
      [
        field('Category:', bid?.category ?? 'Fabric'),
        field('Bids Received:', '${summary.bidsReceived}'),
      ],
      [
        field('Source:', summary.source),
        field('Bidding Deadline:', summary.deadline),
      ],
      [
        field('Target Price:', summary.targetPrice),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 4,
          children: [
            Text('Bidding Status:', style: labelStyle),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isLaptop ? 8 : 12,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFFFF0000),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Live',
                style: labelStyle.copyWith(
                  fontSize: isLaptop ? 10 : 12,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ],
      [
        field(
          'Bidding Timeline:',
          '${summary.timelineDays.toString().padLeft(2, '0')} Days',
        ),
        Text.rich(
          TextSpan(
            text: 'Bidding Link: ',
            style: labelStyle,
            children: [
              TextSpan(
                text: 'bids=id=pq$number.texora360.com',
                style: valueStyle.copyWith(
                  fontSize: isLaptop ? 12 : 16,
                  color: const Color(0xFF2084FF),
                  decoration: TextDecoration.underline,
                  decorationColor: const Color(0xFF2084FF),
                ),
              ),
            ],
          ),
        ),
      ],
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = 16.0;
          final count = constraints.maxWidth >= 1000
              ? 5
              : constraints.maxWidth >= 650
              ? 3
              : constraints.maxWidth >= 400
              ? 2
              : 1;
          final width = (constraints.maxWidth - gap * (count - 1)) / count;
          if (count == 5) {
            const flexes = [115, 96, 96, 96, 150];
            return SizedBox(
              height: 54,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < columns.length; index++) ...[
                    if (index > 0) const SizedBox(width: gap),
                    Expanded(
                      flex: flexes[index],
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: columns[index],
                      ),
                    ),
                  ],
                ],
              ),
            );
          }
          return Wrap(
            spacing: gap,
            runSpacing: 16,
            children: [
              for (final fields in columns)
                SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      fields[0],
                      SizedBox(height: isLaptop ? 12 : 16),
                      fields[1],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// "Label value" on a single line. A value that does not fit ends in "..."
/// and shows in full in a tooltip when the mouse hovers over it.
class _EllipsisField extends StatelessWidget {
  const _EllipsisField({
    required this.label,
    required this.value,
    required this.labelStyle,
    required this.valueStyle,
  });

  final String label;
  final String value;
  final TextStyle labelStyle;
  final TextStyle valueStyle;

  @override
  Widget build(BuildContext context) {
    final span = TextSpan(
      text: '$label ',
      style: labelStyle,
      children: [TextSpan(text: value, style: valueStyle)],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: span,
          maxLines: 1,
          textDirection: Directionality.of(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        painter.dispose();

        final text = Text.rich(
          span,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
        if (!overflows) return text;

        return Tooltip(
          message: value,
          waitDuration: const Duration(milliseconds: 300),
          constraints: const BoxConstraints(maxWidth: 360),
          child: text,
        );
      },
    );
  }
}

class _ActiveBidTrendRow extends StatelessWidget { //here
  const _ActiveBidTrendRow({
    this.details,
    this.showBestBid = true,
    this.fabric,
    this.trend,
  });

  final BiddingDetails? details;
  final bool showBestBid;
  final BidTrend? trend;

  /// When set, the panel beside the chart is the Fabric Short Information
  /// card instead of the Summary Insights.
  final FabricShortInfo? fabric;

  static const _shadow = [
    BoxShadow(color: Color(0x14000000), offset: Offset(0, 1), blurRadius: 4),
  ];

  /// The trend as the chart takes it: one line per supplier, in the
  /// ranking order the API answers.
  ///
  /// The x axis is time, a date at each midnight. Each supplier's line has
  /// a point only where their price changed (their first bid, then each
  /// rebid at a new price), at the time it happened, and steps between them;
  /// the last price runs on to now or the deadline. Hovering a point shows
  /// its price and time.
  Widget _chart(BidTrend trend, BidSummary summary) {
    final start = trend.start;
    final end = trend.end;
    if (trend.hasPoints && start != null && end != null) {
      final series = [
        for (var index = 0; index < trend.series.length; index++)
          PriceTrendSeries(
            label: trend.series[index].supplierName,
            color: _trendColors[index % _trendColors.length],
            points: [
              for (final p in trend.series[index].points)
                PriceTrendPoint(
                  at: p.at,
                  value: p.price,
                  tooltip:
                      '${trend.series[index].supplierName}\n'
                      '${_priceMoney(p.price, currency: summary.currency)}\n'
                      '${_dateTimeLabel(p.at)}',
                ),
            ],
          ),
      ];
      final range = _chartRange([
        for (final line in trend.series)
          for (final p in line.points) p.price,
      ], summary.targetPrice);
      return MultiSeriesPriceTrendChart(
        series:series, // the supplier lines, each built from real price-change points
        timelineStart: start, // left edge of the x axis (bidding start)
        timelineEnd:end, // right edge of the x axis, so the axis still spans the timeline// tailEnd: end,// REMOVE this line: it is what draws the flat line out to "now"
        minValue: range.min, // bottom of the y axis
        maxValue: range.max, // top of the y axis
        targetValue: summary.targetPrice, // the dotted blue target line
      );
    }
    // An API without per-rebid points: one reading per day, a gap for each
    // day before the supplier's first bid.
    // Keep the empty graph and its target-price line visible even when this
    // user cannot see any supplier series. They may still add a supplier;
    // only the other suppliers' bidding data is private.
    if (trend.labels.isEmpty) {
      return const Center(child: Text('No bids yet'));
    }
    final series = [
      for (var index = 0; index < trend.series.length; index++)
        PriceTrendSeries(
          label: trend.series[index].supplierName,
          color: _trendColors[index % _trendColors.length],
          values: trend.series[index].values,
        ),
    ];
    final range = _chartRange([
      for (final line in trend.series)
        for (final value in line.values) ?value,
    ], summary.targetPrice);
    return MultiSeriesPriceTrendChart(
      series: series,
      // "2026-08-03" reads as "03 Aug" on the axis.
      labels: [
        for (final label in trend.labels)
          switch (DateTime.tryParse(label)) {
            final day? => '${_two(day.day)} ${_months[day.month - 1]}',
            _ => label,
          },
      ],
      minValue: range.min,
      maxValue: range.max,
      targetValue: summary.targetPrice,
    );
  }

  @override
  Widget build(BuildContext context) {
    final details = this.details;
    final chart = Container(
      height: 456,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _shadow,
      ),
      child: details == null
          ? const MultiSeriesPriceTrendChart(
              series: mockActiveBidTrends,
              labels: mockActiveBidTrendLabels,
            )
          : _chart(trend ?? details.trend, details.summary),
    );
    final fabric = this.fabric;
    final Widget insights = fabric != null
        ? _FabricShortInfoCard(info: fabric)
        : _ActiveBidInsights(details: details, showBestBid: showBestBid);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 900) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [chart, const SizedBox(height: 16), insights],
          );
        }
        // At the design width: 1219px chart + 16px gap + 353px insights.
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 1219, child: chart),
            const SizedBox(width: 16),
            SizedBox(width: 360, child: insights),
          ],
        );
      },
    );
  }
}

/// Applies the supplier-value ownership rule to the graph. Until identity
/// loading completes, no supplier series is exposed.
class _RoleScopedActiveBidTrendRow extends StatefulWidget {
  const _RoleScopedActiveBidTrendRow({
    this.details,
    this.showBestBid = true,
    this.fabric,
  });

  final BiddingDetails? details;
  final bool showBestBid;
  final FabricShortInfo? fabric;

  @override
  State<_RoleScopedActiveBidTrendRow> createState() =>
      _RoleScopedActiveBidTrendRowState();
}

class _RoleScopedActiveBidTrendRowState
    extends State<_RoleScopedActiveBidTrendRow> {
  String? _role;
  String? _userName;

  @override
  void initState() {
    super.initState();
    _loadIdentity();
  }

  Future<void> _loadIdentity() async {
    final values = await Future.wait([AuthStorage.role, AuthStorage.name]);
    if (!mounted) return;
    setState(() {
      _role = values[0]?.trim().toLowerCase();
      _userName = values[1]?.trim().toLowerCase();
    });
  }

  @override
  Widget build(BuildContext context) {
    final details = widget.details;
    if (details == null) {
      return _ActiveBidTrendRow(
        showBestBid: widget.showBestBid,
        fabric: widget.fabric,
      );
    }

    final identityLoaded = _role != null || _userName != null;
    // "Can see supplier bid price?" on the role: every supplier's price
    // line. Read defensively so the Live Bid preview route still renders
    // without a PermissionService.
    final canViewAll =
        context.watch<PermissionService?>()?.can(
          PermissionCodes.srcViewBidPrice,
        ) ??
        false;
    final userName = _userName ?? '';
    final visibleSupplierIds = <int>{
      for (final supplier in details.suppliers)
        if (_canViewSupplierValues(
          supplier,
          identityLoaded: identityLoaded,
          canViewAll: canViewAll,
          userName: userName,
        ))
          supplier.supplierId,
    };
    final scopedTrend = BidTrend(
      labels: details.trend.labels,
      start: details.trend.start,
      end: details.trend.end,
      series: [
        for (final series in details.trend.series)
          if (visibleSupplierIds.contains(series.supplierId)) series,
      ],
    );

    return _ActiveBidTrendRow(
      details: details,
      trend: scopedTrend,
      showBestBid: widget.showBestBid,
      fabric: widget.fabric,
    );
  }
}

class _ActiveBidInsights extends StatelessWidget {
  const _ActiveBidInsights({this.details, this.showBestBid = true});

  final BiddingDetails? details;
  final bool showBestBid;

  /// The Summary Insights rows for a loaded bid. "Best Bid" names the
  /// rank-1 supplier and is left out of a multi bid, which has no single
  /// winning price.
  List<ActiveBidInsight> _insights(BiddingDetails details) {
    final summary = details.summary;
    final currency = summary.currency;
    final best = details.suppliers.isEmpty ? null : details.suppliers.first;
    final averageLatest = details.trend.averageLatest;
    final deadline = summary.deadline;
    final lastUpdated = details.trend.lastUpdated;
    return [
      ActiveBidInsight(
        label: 'Target Price',
        iconAsset: 'assets/icons/Target Price.png',
        value: _priceMoney(summary.targetPrice, currency: currency),
        valueColor: 0xFF2084FF,
      ),
      if (showBestBid)
        ActiveBidInsight(
          label: 'Best Bid',
          detail: best?.supplierName ?? 'No bids yet',
          iconAsset: 'assets/icons/Best Bid.png',
          value: best == null
              ? '–'
              : _priceMoney(summary.bestBidPrice, currency: currency),
          valueColor: 0xFF22BB33,
        ),
      ActiveBidInsight(
        label: 'Average Bid (Latest)',
        iconAsset: 'assets/icons/Average Bid (Latest).png',
        value: averageLatest == null
            ? '–'
            : _priceMoney(averageLatest, currency: currency),
      ),
      ActiveBidInsight(
        label: 'Total Bids Received',
        iconAsset: 'assets/icons/Total Bids Received.png',
        value:
            '${summary.bidsReceived} '
            '${summary.bidsReceived == 1 ? 'Supplier' : 'Suppliers'}',
      ),
      ActiveBidInsight(
        label: 'Manual Added',
        iconAsset: 'assets/icons/Total Bids Received.png',
        value:
            '${details.manualInviteCount} '
            '${details.manualInviteCount == 1 ? 'Supplier' : 'Suppliers'}',
      ),
      ActiveBidInsight(
        label: 'Bidding Deadline',
        detail: deadline == null ? '–' : _dateTimeLabel(deadline),
        iconAsset: 'assets/icons/Bidding Deadline.png',
      ),
      ActiveBidInsight(
        label: 'Last Updated',
        // The trend is one point per day, so the newest price move is
        // dated, not timed.
        detail: lastUpdated == null
            ? 'No bids yet'
            // The per-rebid points carry the time; the per-day values don't.
            : details.trend.hasPoints
            ? _dateTimeLabel(lastUpdated)
            : _dateLabel(lastUpdated),
        iconAsset: 'assets/icons/Last Updated.png',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final details = this.details;
    final insights = details != null
        ? _insights(details)
        : mockActiveBidInsights
              .where((insight) => showBestBid || insight.label != 'Best Bid')
              .toList();
    final labelStyle = AppTextStyles.sectionTitle.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF505050),
    );
    final secondaryLabelStyle = labelStyle.copyWith(
      fontSize: 12,
      color: const Color(0xFF666666),
    );
    final valueStyle = AppTextStyles.tableData.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF3E3E3E),
    );
    return Container(
      height: 456,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _ActiveBidTrendRow._shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 22,
            child: Text(
              'Summary Insights',
              style: AppTextStyles.sectionTitle.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF3E3E3E),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Column(
              children: [
                for (final insight in insights)
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        border: insight == insights.last
                            ? null
                            : const Border(
                                bottom: BorderSide(color: Color(0x1A000000)),
                              ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            padding: const EdgeInsets.all(7),
                            decoration: const BoxDecoration(
                              color: Color(0xFFE5E5E5),
                              shape: BoxShape.circle,
                            ),
                            child: Image.asset(
                              insight.iconAsset,
                              fit: BoxFit.contain,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  insight.label,
                                  style: insight.detail == null
                                      ? labelStyle
                                      : secondaryLabelStyle,
                                ),
                                if (insight.detail != null) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    insight.detail!,
                                    style: labelStyle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (insight.value != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              insight.value!,
                              style: valueStyle.copyWith(
                                color: Color(insight.valueColor),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The supplier ranking of a loaded bid: one row per supplier with an
/// offer, cheapest first, as backend2 ranked them.
bool _canViewSupplierValues(
  SupplierBid supplier, {
  required bool identityLoaded,
  required bool canViewAll,
  required String userName,
}) =>
    canViewAll ||
    (identityLoaded &&
        (userName.isNotEmpty &&
            supplier.addedByName.trim().toLowerCase() == userName));

class _RoleScopedBidSupplierTable extends StatefulWidget {
  const _RoleScopedBidSupplierTable({
    required this.details,
    this.onOpenComments,
    this.onEdit,
    this.onDelete,
    this.blockedReason,
  });

  final BiddingDetails details;
  final void Function(SupplierBid supplier)? onOpenComments;
  final Future<void> Function(SupplierBid supplier)? onEdit;
  final Future<void> Function(SupplierBid supplier)? onDelete;
  final String? blockedReason;

  @override
  State<_RoleScopedBidSupplierTable> createState() =>
      _RoleScopedBidSupplierTableState();
}

class _RoleScopedBidSupplierTableState
    extends State<_RoleScopedBidSupplierTable> {
  String? _role;
  String? _userName;

  @override
  void initState() {
    super.initState();
    _loadIdentity();
  }

  Future<void> _loadIdentity() async {
    final values = await Future.wait([AuthStorage.role, AuthStorage.name]);
    if (!mounted) return;
    setState(() {
      _role = values[0]?.trim().toLowerCase();
      _userName = values[1]?.trim().toLowerCase();
    });
  }

  @override
  Widget build(BuildContext context) {
    final identityLoaded = _role != null || _userName != null;
    // Each of "Can see supplier bid price?", "Can see total bid value?"
    // and "Can see bid P&L?" on the role unblurs its own column for every
    // supplier. Read defensively so the Live Bid preview route still
    // renders without a PermissionService.
    final permissions = context.watch<PermissionService?>();
    final userName = _userName ?? '';

    return _BidSupplierTable(
      details: widget.details,
      canViewBidValue: (supplier, code) => _canViewSupplierValues(
        supplier,
        identityLoaded: identityLoaded,
        canViewAll: permissions?.can(code) ?? false,
        userName: userName,
      ),
      onOpenComments: widget.onOpenComments,
      onEdit: widget.onEdit,
      onDelete: widget.onDelete,
      blockedReason: widget.blockedReason,
    );
  }
}

class _BidSupplierTable extends StatelessWidget {
  const _BidSupplierTable({
    required this.details,
    required this.canViewBidValue,
    this.onOpenComments,
    this.onEdit,
    this.onDelete,
    this.blockedReason,
  });

  final BiddingDetails details;
  /// Whether [supplier]'s value under permission [code] shows unblurred.
  final bool Function(SupplierBid supplier, String code) canViewBidValue;
  final void Function(SupplierBid supplier)? onOpenComments;
  final Future<void> Function(SupplierBid supplier)? onEdit;
  final Future<void> Function(SupplierBid supplier)? onDelete;
  final String? blockedReason;

  /// "Raihan Mia · 15 Nov, 2026 09:30 PM": who keyed the offer in, when.
  static String? _addedBy(SupplierBid s) {
    final parts = [
      if (s.addedByName.isNotEmpty) s.addedByName,
      if (s.addedAt case final at?) _dateTimeLabel(at),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// The added line in full, plus the latest edit when there was one.
  static String? _authorship(SupplierBid s) {
    final added = _addedBy(s);
    if (added == null) return null;
    final edited = [
      if (s.updatedByName.isNotEmpty) s.updatedByName,
      if (s.updatedAt case final at?) _dateTimeLabel(at),
    ];
    return edited.isEmpty
        ? 'Added by $added'
        : 'Added by $added\nLast edited by ${edited.join(' · ')}';
  }

  @override
  Widget build(BuildContext context) {
    final currency = details.summary.currency;
    final latestBidAtBySupplier = {
      for (final series in details.trend.series)
        if (series.latestAt case final latestAt?) series.supplierId: latestAt,
    };
    return _SupplierRankingTable(
      actions: true,
      blockedReason: blockedReason,
      rows: [
        for (final supplier in details.suppliers)
          _SupplierRow(
            rank: supplier.rank,
            name: supplier.supplierName,
            offline: details.isOffline(supplier.supplierId),
            addedBy: _addedBy(supplier),
            latestBidAt: latestBidAtBySupplier[supplier.supplierId],
            authorship: _authorship(supplier),
            onEdit: details.isOffline(supplier.supplierId) && onEdit != null
                ? () => onEdit!(supplier)
                : null,
            onDelete: details.isOffline(supplier.supplierId) && onDelete != null
                ? () => onDelete!(supplier)
                : null,
            bidPrice: _money(supplier.bidPrice, currency: currency, decimals: 4),
            totalBidValue: _money(supplier.totalBidValue, currency: currency, decimals: 4),
            canViewBidPrice: canViewBidValue(
              supplier,
              PermissionCodes.srcViewBidPrice,
            ),
            canViewTotalBidValue: canViewBidValue(
              supplier,
              PermissionCodes.srcViewBidTotal,
            ),
            canViewProfitAndLoss: canViewBidValue(
              supplier,
              PermissionCodes.srcViewBidPnl,
            ),
            profitAndLoss: supplier.budgetDifference,
            profitAndLossLabel:
                '${supplier.budgetDifference < 0 ? '-' : '+'}'
                '${_money(supplier.budgetDifference.abs(), currency: currency, decimals: 4)}',
            hasUnreadComments: supplier.hasUnreadComments,
            onComments: onOpenComments == null
                ? null
                : () => onOpenComments!(supplier),
          ),
      ],
      emptyMessage: 'No supplier has bid on this event yet',
      singleGroup: true,
    );
  }
}

/// The Live Bid list's ranking table — still the preview mocks.
class _ActiveBidSupplierTable extends StatelessWidget {
  const _ActiveBidSupplierTable({required this.suppliers});

  final List<ActiveBidSupplier> suppliers;

  @override
  Widget build(BuildContext context) => _SupplierRankingTable(
    rows: [
      for (final supplier in suppliers)
        _SupplierRow(
          rank: supplier.rank,
          name: supplier.supplierName,
          offline: supplier.offline,
          addedBy: supplier.addedBy,
          bidPrice: supplier.bidPriceLabel,
          totalBidValue: supplier.totalBidValueLabel,
          profitAndLoss: supplier.budgetDifference,
          profitAndLossLabel: supplier.budgetDifferenceLabel,
          hasUnreadComments: supplier.hasUnreadComments,
        ),
    ],
    emptyMessage: 'No suppliers',
    singleGroup: false,
  );
}

/// One row of the supplier ranking, already formatted for display.
class _SupplierRow {
  const _SupplierRow({
    required this.rank,
    required this.name,
    required this.offline,
    this.addedBy,
    this.latestBidAt,
    required this.bidPrice,
    required this.totalBidValue,
    this.canViewBidPrice = true,
    this.canViewTotalBidValue = true,
    this.canViewProfitAndLoss = true,
    required this.profitAndLoss,
    required this.profitAndLossLabel,
    required this.hasUnreadComments,
    this.onComments,
    this.authorship,
    this.onEdit,
    this.onDelete,
  });

  final int rank;
  final String name;

  /// The buyer keyed the offer in rather than the supplier bidding on the
  /// portal; [addedBy] is who keyed it in (and when) where that is known,
  /// [authorship] the same in full with the latest edit, for a tooltip.
  final bool offline;
  final String? addedBy;
  final DateTime? latestBidAt;
  final String? authorship;

  /// Edit / delete the offer — offline rows only; null when not offered.
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final String bidPrice;
  final String totalBidValue;

  /// Each value column shows unblurred only when its own permission allows.
  final bool canViewBidPrice;
  final bool canViewTotalBidValue;
  final bool canViewProfitAndLoss;

  /// Bid value minus budgeted value: negative is a saving, so it reads
  /// green.
  final double profitAndLoss;
  final String profitAndLossLabel;
  final bool hasUnreadComments;
  final VoidCallback? onComments;

  String get quoteTypeLabel => offline ? 'Offline' : 'Live Bid';
  String? get quoteTypeDetail {
    if (offline) return addedBy == null ? null : 'Added by $addedBy';
    return latestBidAt == null
        ? null
        : 'Latest bid: ${_dateTimeLabel(latestBidAt!)}';
  }
}

class _SupplierRankingTable extends StatelessWidget {
  const _SupplierRankingTable({
    required this.rows,
    required this.emptyMessage,
    this.singleGroup = false,
    this.actions = false,
    this.blockedReason,
  });

  final List<_SupplierRow> rows;
  final String emptyMessage;

  /// The Active Bidding layout: a Quote Type column, a P&L heading and a
  /// linked bid price.
  final bool singleGroup;

  /// An Action column with Edit / Delete for the offline rows (a loaded
  /// bid's ranking).
  final bool actions;

  /// Why the offline rows' Edit / Delete are disabled, when they are.
  final String? blockedReason;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final style = AppTextStyles.tableData.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF3E3E3E),
      height: 1.2,
      letterSpacing: 0,
    );
    Widget cell(
      String text, {
      Color? color,
      double? fontSize,
      bool underline = false,
      TextAlign align = TextAlign.center,
    }) => Text(
      text,
      style: style.copyWith(
        color: color,
        fontSize: fontSize,
        decoration: underline ? TextDecoration.underline : TextDecoration.none,
        decorationColor: color,
      ),
      textAlign: align,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    Widget bidValueCell(
      bool visible,
      String value, {
      Color? color,
      bool underline = false,
    }) {
      if (visible) {
        return cell(value, color: color, underline: underline);
      }

      return ExcludeSemantics(
        child: ClipRect(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
            child: cell(r'$00,000.00', color: const Color(0xFF777777)),
          ),
        ),
      );
    }

    // "Live Bid" the supplier placed on the portal, or an offline offer
    // the buyer keyed in through Add Supplier.
    Widget quoteType(_SupplierRow supplier) => Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: isLaptop ? 4 : 5),
          child: Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: supplier.offline
                  ? const Color(0xFF666666)
                  : const Color(0xFF2084FF),
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                supplier.quoteTypeLabel,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (supplier.quoteTypeDetail case final detail?) ...[
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: style.copyWith(
                    fontSize: isLaptop ? 8 : 10,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF666666),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ],
    );

    Widget comments(_SupplierRow supplier) {
      final icon = SizedBox(
        width: isLaptop ? 18 : 22,
        height: isLaptop ? 18 : 22,
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Image.asset(
                  'assets/icons/message.png',
                  fit: BoxFit.contain,
                ),
              ),
            ),
            if (supplier.hasUnreadComments)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF0000),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
      );
      return Tooltip(
        message: 'Comments — ${supplier.name}',
        child: supplier.onComments == null
            ? icon
            : InkWell(onTap: supplier.onComments, child: icon),
      );
    }

    // Edit / Delete on an offline row (an offer keyed in by hand); a portal
    // bid stays the supplier's own. Disabled, saying why, while the bid
    // can't take offer changes.
    Widget actionsCell(_SupplierRow supplier) {
      if (!supplier.offline) {
        return cell('—', color: const Color(0xFFA7A7A7));
      }
      final size = isLaptop ? 16.0 : 18.0;
      Widget action(
        String tooltip,
        IconData icon,
        Color color,
        VoidCallback? onTap,
      ) => Tooltip(
        message: onTap == null ? (blockedReason ?? tooltip) : tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(
              icon,
              size: size,
              color: onTap == null ? const Color(0xFFC4C4C4) : color,
            ),
          ),
        ),
      );
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          action(
            'Edit ${supplier.name}',
            Icons.edit_outlined,
            const Color(0xFF2084FF),
            supplier.onEdit,
          ),
          const SizedBox(width: 4),
          action(
            'Delete ${supplier.name}',
            Icons.delete_outline,
            const Color(0xFFE53935),
            supplier.onDelete,
          ),
        ],
      );
    }

    final table = ForecastTableWidget(
      columns: [
        const ForecastTableColumn(label: 'Rank', flex: 4, minWidth: 44),
        ForecastTableColumn(
          label: 'Supplier Name',
          headerAlign: singleGroup ? TextAlign.left : TextAlign.center,
          flex: singleGroup ? 26 : 36,
          minWidth: singleGroup ? 180 : 220,
        ),
        if (singleGroup)
          const ForecastTableColumn(
            label: 'Quote Type',
            headerAlign: TextAlign.left,
            flex: 14,
            minWidth: 120,
          ),
        const ForecastTableColumn(
          label: 'Supplier Bid Price',
          flex: 16,
          minWidth: 150,
        ),
        const ForecastTableColumn(
          label: 'Total Bid Value',
          flex: 16,
          minWidth: 150,
        ),
        ForecastTableColumn(
          label: singleGroup ? 'P&L' : 'Budgeted vs Bid Value',
          flex: 19,
          minWidth: 180,
        ),
        const ForecastTableColumn(label: 'Comments', flex: 9, minWidth: 88),
        if (actions)
          const ForecastTableColumn(label: 'Action', flex: 9, minWidth: 88),
      ],
      rows: [
        for (final supplier in rows)
          [
            cell(
              singleGroup ? _two(supplier.rank) : '${supplier.rank}',
              fontSize: singleGroup ? 14 : null,
            ),
            cell(
              supplier.name,
              align: singleGroup ? TextAlign.left : TextAlign.center,
            ),
            if (singleGroup)
              Align(
                alignment: Alignment.centerLeft,
                child: supplier.authorship == null
                    ? quoteType(supplier)
                    : Tooltip(
                        message: supplier.authorship!,
                        child: quoteType(supplier),
                      ),
              ),
            bidValueCell(
              supplier.canViewBidPrice,
              supplier.bidPrice,
              color: singleGroup ? const Color(0xFF2084FF) : null,
              underline: singleGroup,
            ),
            bidValueCell(supplier.canViewTotalBidValue, supplier.totalBidValue),
            bidValueCell(
              supplier.canViewProfitAndLoss,
              supplier.profitAndLossLabel,
              color: const Color(0xFF22BB33),
            ),
            comments(supplier),
            if (actions) actionsCell(supplier),
          ],
      ],
      headerTextStyle: AppTextStyles.tableHeader.copyWith(
        fontSize: isLaptop ? 10 : 12,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF3E3E3E),
      ),
      // The Quote Type cell can run to two lines ("Offline" / "Add by …"),
      // so a single-group row is a little taller.
      dataRowHeight: isLaptop
          ? (singleGroup ? 38.0 : 34.0)
          : (singleGroup ? 52.0 : 44.0),
      dataCellPadding: EdgeInsets.symmetric(
        horizontal: 8,
        vertical: isLaptop ? 5 : 10,
      ),
      borderColor: const Color(0x0A000000),
      rowDividerColor: const Color(0x0A000000),
      showOuterBorder: false,
      showLeftBorder: false,
      showBottomBorder: false,
      expandToAvailableWidth: true,
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x0A000000)),
        boxShadow: _ActiveBidTrendRow._shadow,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final minWidth = (singleGroup ? 1020.0 : 900.0) + (actions ? 88 : 0);
          final content = rows.isEmpty
              ? Column(
                  children: [
                    table,
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text(
                          emptyMessage,
                          style: style.copyWith(color: const Color(0xFF666666)),
                        ),
                      ),
                    ),
                  ],
                )
              : table;
          if (constraints.maxWidth >= minWidth) return content;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: minWidth, child: content),
          );
        },
      ),
    );
  }
}


class ActiveBidTopBar extends StatelessWidget {
  const ActiveBidTopBar({
    super.key,
    this.details,
    this.title,
    this.onAddSupplier,
    this.onToggleBid,
  });

  /// The loaded bid, on the Active Bidding paths; null on the Live Bid
  /// list's details route.
  final BiddingDetails? details;
  final String? title;

  /// Opens the Add Supplier popup. Without one the button only says it is
  /// not connected on this page.
  final VoidCallback? onAddSupplier;

  final Future<void> Function(bool on)? onToggleBid;

  @override
  Widget build(BuildContext context) {
    final details = this.details;
    final code = details?.event.code ?? '';
    final identity = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HeaderTitle(
          title: title ?? (details == null ? 'Active Bid' : 'Active Bids List'),
        ),
        const SizedBox(height: 2),
        Breadcrumb(
          crumbs: details == null
              ? ['Dashboard', 'LIVE Bid List', 'Active Bid']
              : [
                  'Dashboard',
                  'Active Bids List',
                  code.isEmpty ? '…' : code,
                  'Live bidding',
                ],
          routes: details == null
              ? ['/dev/dashboard', '/dev/live-bid-list', null]
              : ['/dev/dashboard', '/dev/active-bids-list', null, null],
        ),
      ],
    );
    final isLaptop = Responsive.isLaptop(context);
    final controlsWidth = isLaptop ? 333.0 : 504.0;
    // On a loaded bid the button is only there when the user may key an
    // offer in and the bid still takes one; on the Live Bid preview route
    // it stays and says it is not connected.
    final showAddSupplier = details == null || onAddSupplier != null;
    final addSupplier = TextButton.icon(
      onPressed:
          onAddSupplier ??
          () => ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('Add Supplier is not connected on this page yet.'),
            ),
          ),
      icon: Icon(Icons.add, size: isLaptop ? 16 : 18),
      label: Text(
        'Add Supplier',
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: isLaptop ? 12 : 16,
          fontWeight: FontWeight.w500,
          decoration: TextDecoration.underline,
          decorationColor: const Color(0xFF2084FF),
        ),
      ),
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xFF2084FF),
        padding: EdgeInsets.symmetric(horizontal: isLaptop ? 8 : 12),
        visualDensity: VisualDensity.compact,
      ),
    );
    // Pausing and resuming a bid is a bid write, the same permission the
    // offer actions need. Read defensively so the Live Bid preview route
    // still renders where no PermissionService is in the tree.
    final canManageBid =
        context.read<PermissionService?>()?.can(PermissionCodes.srcManageBid) ??
        false;
    final controls = _ActiveBidControls(
      summary: details?.summary,
      onToggle: canManageBid ? onToggleBid : null,
    );
    // CHANGED: the history button sits after Add Supplier, before the bell
    // and chat icons. It opens the Bidding Activity popup.
    final logButton = details == null
        ? null
        : _BidLogButton(details: details, size: isLaptop ? 20 : 24);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < controlsWidth + 460) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: identity),
                  const NotificationIconButton(),
                  const SizedBox(width: 8),
                  const ChatIconButton(),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: controlsWidth),
                      child: controls,
                    ),
                  ),
                  if (showAddSupplier) ...[
                    const SizedBox(width: 8),
                    Flexible(child: addSupplier),
                  ],
                  if (logButton != null) ...[
                    const SizedBox(width: 8),
                    logButton,
                  ],
                ],
              ),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: identity),
            SizedBox(width: controlsWidth, child: controls),
            if (showAddSupplier) ...[const SizedBox(width: 12), addSupplier],
            if (logButton != null) ...[const SizedBox(width: 12), logButton],
            const SizedBox(width: 8),
            const NotificationIconButton(),
            const SizedBox(width: 8),
            const ChatIconButton(),
          ],
        );
      },
    );
  }
}

/// The history button in the top bar: opens the Bidding Activity popup.
class _BidLogButton extends StatelessWidget {
  const _BidLogButton({required this.details, required this.size});

  final BiddingDetails details;
  final double size;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Bidding activity',
    visualDensity: VisualDensity.compact,
    icon: Image.asset(
      'assets/icons/history.png',
      width: size,
      height: size,
      // Until the asset is added, the built-in history icon stands in.
      errorBuilder: (_, _, _) =>
          Icon(Icons.history, size: size, color: const Color(0xFF3E3E3E)),
    ),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (_) => _BidLogDialog(details: details),
    ),
  );
}

/// One step of the bid's activity: its title, when it happened and who did
/// it.
typedef _BidActivity = ({String title, DateTime at, String by});

/// The Bidding Activity popup: the bid's on/off log, one collapsible card
/// per step (Bid Start, Bid Off, Bid On, Bid End), each showing its date,
/// time and person. While the bid runs, its deadline is the last card.
///
/// Design: grey #F5F5F5 body, radius 8, padding 16, gap 16, 733 wide; white
/// cards with radius 8; the open card holds a #0000000D box with radius 6,
/// padding 12 and a 1px border.
class _BidLogDialog extends StatelessWidget {
  const _BidLogDialog({required this.details});

  final BiddingDetails details;

  /// "Raihan Mia (Admin)", "System", or "—" when nobody was recorded.
  static String _by(BidLogEntry entry) {
    if (entry.byName.isEmpty) return '—';
    final role = entry.byRole.trim();
    return role.isEmpty
        ? entry.byName
        : '${entry.byName} (${permissionLabel(role)})';
  }

  @override
  Widget build(BuildContext context) {
    final log = details.log;
    final ended = log.any(
      (e) => e.action == bidLogClosed || e.action == bidLogCancelled,
    );
    final deadline = details.summary.deadline;
    final activities = <_BidActivity>[
      for (final entry in log)
        (title: entry.label, at: entry.at, by: _by(entry)),
      // Still running: the end is the deadline (it moves out by the time
      // the bid is off).
      if (!ended && deadline != null)
        (title: 'Bid End (deadline)', at: deadline, by: '—'),
    ];

    return Dialog(
      backgroundColor: const Color(0xFFF5F5F5),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 733),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top bar: white card, radius 8, padding 16.
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Bidding Activity',
                      style: AppTextStyles.sectionTitle.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF3E3E3E),
                      ),
                    ),
                    InkWell(
                      key: const ValueKey('bid-activity-close'),
                      onTap: () => Navigator.of(context).pop(),
                      child: const Icon(
                        Icons.close,
                        size: 22,
                        color: Color(0xFF2F2F2F),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16), // gap: 16
              Flexible(
                child: activities.isEmpty
                    ? Container(
                        padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'This bid has not started yet.',
                          style: AppTextStyles.tableData.copyWith(
                            fontSize: 14,
                            color: const Color(0xFF3E3E3E),
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < activities.length; i++) ...[
                              if (i > 0) const SizedBox(height: 16),
                              // The first card opens, as in the design.
                              _BidActivityCard(
                                activity: activities[i],
                                initiallyOpen: i == 0,
                              ),
                            ],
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

/// One collapsible card of the Bidding Activity popup.
class _BidActivityCard extends StatefulWidget {
  const _BidActivityCard({required this.activity, this.initiallyOpen = false});

  final _BidActivity activity;
  final bool initiallyOpen;

  @override
  State<_BidActivityCard> createState() => _BidActivityCardState();
}

class _BidActivityCardState extends State<_BidActivityCard> {
  late bool _open = widget.initiallyOpen;

  /// "10:25:52 AM".
  static String _clock(DateTime value) {
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    return '${_two(hour)}:${_two(value.minute)}:${_two(value.second)} '
        '${value.hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  Widget build(BuildContext context) {
    final activity = widget.activity;
    final titleStyle = AppTextStyles.tableData.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF2F2F2F),
    );
    final labelStyle = AppTextStyles.tableData.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      color: const Color(0xFF555555),
    );
    final valueStyle = AppTextStyles.tableData.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF2F2F2F),
    );

    Widget line(String label, String value) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 56, child: Text(label, style: labelStyle)),
        Expanded(child: Text(value, style: valueStyle)),
      ],
    );

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // "Bid Off:" while open, "Bid On" while closed.
                  Expanded(
                    child: Text(
                      _open ? '${activity.title}:' : activity.title,
                      style: titleStyle,
                    ),
                  ),
                  Icon(
                    _open ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                    size: 24,
                    color: const Color(0xFF191919),
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              // Detail box: #0000000D, radius 6, padding 12, 1px border.
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0x0D000000),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0x1A000000), width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    line('Date:', _dateLabel(activity.at)),
                    const SizedBox(height: 10), // gap: 10
                    line('Time:', _clock(activity.at)),
                    const SizedBox(height: 10),
                    line('Person:', activity.by),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}





/// The countdown to the bid's deadline and its Bid On / Bid Off switch.
///
/// With a [summary] the countdown starts at the server's
/// `remainingSeconds` and ticks locally; it stands still while the bid is
/// paused, because the deadline moves out by the paused time when it
/// resumes. Without one (the Live Bid list route) it runs a preview
/// countdown the switch stops and starts.
class _ActiveBidControls extends StatefulWidget {
  const _ActiveBidControls({this.summary, this.onToggle});

  final BidSummary? summary;

  /// Null when the user may not pause or resume the bid: the switch then
  /// shows the state without taking taps.
  final Future<void> Function(bool on)? onToggle;

  @override
  State<_ActiveBidControls> createState() => _ActiveBidControlsState();
}

class _ActiveBidControlsState extends State<_ActiveBidControls> {
  static const _blue = Color(0xFF2084FF);
  static const _barColor = Color(0xFF2D3F50);
  static const _preview = Duration(
    days: 6,
    hours: 12,
    minutes: 35,
    seconds: 17,
  );

  Duration _remaining = _preview;
  late DateTime _deadline;
  late final Timer _timer;

  /// The bid is running (Bid On). Mirrors `!summary.paused` once loaded.
  bool _enabled = true;

  /// A pause or resume is in flight, so the switch does not take another
  /// tap until the server has answered.
  bool _toggling = false;

  @override
  void initState() {
    super.initState();
    _apply(widget.summary, initial: true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_enabled || !mounted) return;
      setState(() {
        final remaining = _deadline.difference(DateTime.now());
        _remaining = remaining.isNegative
            ? Duration.zero
            : Duration(seconds: (remaining.inMicroseconds / 1000000).ceil());
      });
    });
  }

  @override
  void didUpdateWidget(covariant _ActiveBidControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    final summary = widget.summary;
    if (_toggling || summary == null || identical(summary, oldWidget.summary)) {
      return;
    }
    // A fresh details response is the authority on both the countdown and
    // whether the bid is running.
    setState(() => _apply(summary));
  }

  /// Takes the countdown and the switch from [summary]; without one the
  /// preview countdown runs instead.
  void _apply(BidSummary? summary, {bool initial = false}) {
    if (summary == null) {
      if (initial) _deadline = DateTime.now().add(_remaining);
      return;
    }
    _enabled = !summary.paused;
    _remaining = Duration(seconds: math.max(0, summary.remainingSeconds));
    _deadline = DateTime.now().add(_remaining);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _toggle(bool enabled) async {
    if (enabled == _enabled || _toggling) return;
    final onToggle = widget.onToggle;
    if (widget.summary != null && onToggle == null) return; // not permitted
    if (onToggle == null) {
      // Live Bid preview: just stop and restart the local countdown.
      setState(() {
        if (enabled) _deadline = DateTime.now().add(_remaining);
        _enabled = enabled;
      });
      return;
    }
    setState(() {
      _toggling = true;
      // Show the new state at once; the reload that follows confirms it.
      if (enabled) _deadline = DateTime.now().add(_remaining);
      _enabled = enabled;
    });
    try {
      await onToggle(enabled);
    } catch (_) {
      // The page reports the failure; put the switch back where it was.
      if (mounted) setState(() => _enabled = !enabled);
    } finally {
      if (mounted) {
        setState(() {
          _toggling = false;
          _apply(widget.summary);
        });
      }
    }
  }

  Widget _colon() => SizedBox(
    width: 8,
    height: 48,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 2; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: _barColor,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ],
    ),
  );

  Widget _segment(String label, bool enabled) {
    final selected = enabled == _enabled;
    final interactive = widget.summary == null || widget.onToggle != null;
    return Semantics(
      button: interactive,
      selected: selected,
      label: 'Bid $label',
      child: GestureDetector(
        onTap: interactive ? () => _toggle(enabled) : null,
        child: MouseRegion(
          cursor: interactive
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(selected ? 6 : 999),
              boxShadow: selected
                  ? const [
                      BoxShadow(
                        color: Color(0x1A000000),
                        offset: Offset(0, 3),
                        blurRadius: 7,
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              style: AppTextStyles.buttonPrimary.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.2,
                color: selected
                    ? (_enabled ? _blue : const Color(0xFFA7A7A7))
                    : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parts = [
      _remaining.inDays,
      _remaining.inHours % 24,
      _remaining.inMinutes % 60,
      _remaining.inSeconds % 60,
    ];
    return AspectRatio(
      aspectRatio: 504 / 56,
      child: FittedBox(
        fit: BoxFit.contain,
        alignment: Alignment.centerRight,
        child: SizedBox(
          width: 504,
          height: 56,
          child: Row(
            children: [
              SizedBox(
                width: 344,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < parts.length; i++) ...[
                      if (i > 0) _colon(),
                      _BidFlipTile(
                        key: ValueKey(i),
                        value: parts[i],
                        unit: const ['Days', 'Hours', 'Minutes', 'Seconds'][i],
                        paused: !_enabled,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 40),
              Container(
                width: 120,
                height: 56,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _enabled ? _blue : const Color(0xFFA7A7A7),
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      offset: Offset(0, 4),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [_segment('OFF', false), _segment('ON', true)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BidFlipTile extends StatefulWidget {
  const _BidFlipTile({
    super.key,
    required this.value,
    required this.unit,
    required this.paused,
  });

  final int value;
  final String unit;
  final bool paused;

  @override
  State<_BidFlipTile> createState() => _BidFlipTileState();
}

class _BidFlipTileState extends State<_BidFlipTile>
    with SingleTickerProviderStateMixin {
  static const _blue = Color(0xFF2084FF);
  static const _bar = Color(0xFF2D3F50);
  Color get _tileColor => widget.paused ? const Color(0xFFA7A7A7) : _blue;
  late int _previous = widget.value;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
    value: 1,
  );

  @override
  void didUpdateWidget(covariant _BidFlipTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _previous = oldWidget.value;
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
    if (widget.paused) {
      _controller.stop();
    } else if (oldWidget.paused && _controller.value < 1) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _half(int value, bool top) => SizedBox(
    width: 56,
    height: 28,
    child: ClipRect(
      child: OverflowBox(
        alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
        minWidth: 56,
        maxWidth: 56,
        minHeight: 56,
        maxHeight: 56,
        child: ColoredBox(
          color: _tileColor,
          child: Center(
            child: Text(
              value.toString().padLeft(2, '0'),
              style: GoogleFonts.oswald(
                fontSize: 32,
                fontWeight: FontWeight.w500,
                height: 1.2,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${widget.value} ${widget.unit}',
      child: ExcludeSemantics(
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: _tileColor,
            borderRadius: BorderRadius.circular(6),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                offset: Offset(0, 4),
                blurRadius: 4,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final progress = Curves.easeInOutCubic.transform(
                  _controller.value,
                );
                final firstHalf = progress < 0.5;
                final angle = firstHalf
                    ? progress * math.pi
                    : (progress - 1) * math.pi;
                return Stack(
                  children: [
                    Positioned(
                      top: 0,
                      child: _half(
                        progress == 1 ? widget.value : _previous,
                        true,
                      ),
                    ),
                    Positioned(bottom: 0, child: _half(widget.value, false)),
                    if (progress < 1)
                      Positioned(
                        top: firstHalf ? 28 : 0,
                        child: Transform(
                          alignment: firstHalf
                              ? Alignment.topCenter
                              : Alignment.bottomCenter,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.002)
                            ..rotateX(angle),
                          child: _half(
                            firstHalf ? _previous : widget.value,
                            !firstHalf,
                          ),
                        ),
                      ),
                    const Positioned(
                      top: 27,
                      left: 4.2,
                      width: 47.6,
                      height: 2,
                      child: ColoredBox(color: _bar),
                    ),
                    for (final left in [0.0, 51.8])
                      Positioned(
                        top: 23,
                        left: left,
                        width: 4.2,
                        height: 10,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: _bar,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// The Fabric Short Information card beside the price trend: the fabric's
/// spec as label / value lines.
class _FabricShortInfoCard extends StatelessWidget {
  const _FabricShortInfoCard({required this.info});

  final FabricShortInfo info;

  // Figma sizes, used as the maximums.
  static const double _designValueWidth = 155;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);
    final fontSize = isLaptop ? 10.0 : 12.0;

    final labelStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF666666),
    );
    final valueStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontSize: fontSize,
      fontWeight: FontWeight.w600, // Semi Bold
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF3E3E3E),
    );
    final rows = info.rows;

    // The parent decides the width: 360 beside the chart, the full width
    // when the layout stacks. The height matches the chart (456).
    return Container(
      width: double.infinity,
      height: 456,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _ActiveBidTrendRow._shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 22,
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Text(
                info.title,
                style: AppTextStyles.sectionTitle.copyWith(
                  fontSize: isLaptop ? 16 : 18,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF3E3E3E),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10), // gap: 10

          // Inner table: fills the card (328 x 392 at the design size),
          // radius 4, border 1, padding 12 top/bottom, 16 left/right.
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0x1A000000), width: 1),
              ),
              child: Scrollbar(
                thumbVisibility: rows.length > 10,
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: rows.length,
                  itemBuilder: (context, i) => SizedBox(
                    height: 36.8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          border: i == rows.length - 1
                              ? null
                              : const Border(
                                  bottom: BorderSide(
                                    color: Color(0x1A000000),
                                    width: 1,
                                  ),
                                ),
                      ),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // The label gives way first on a narrow card.
                            Flexible(
                              child: Text(
                                rows[i].label,
                                style: labelStyle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            // The value takes up to 155, less when the card
                            // is narrow, and is cut with "…" past that.
                            Flexible(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: _designValueWidth,
                                ),
                                child: Tooltip(
                                  message: rows[i].value,
                                  waitDuration: const Duration(
                                    milliseconds: 400,
                                  ),
                                  child: Text(
                                    rows[i].value,
                                    style: valueStyle,
                                    textAlign: TextAlign.right,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                          ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
/// The bid's lines grouped by Group ID, under the supplier ranking. Group
/// ID, item names (with how complete the group's sourcing spec is) and
/// Source Type span the group's lines; each line has its own CS Number,
/// USN, buyer, quantity and price. Everything comes from the event's
/// lines in the details response.
class _BidGroupDetailsTable extends StatelessWidget {
  const _BidGroupDetailsTable({required this.details});

  final BiddingDetails details;

  // Group ID, Item Name (group), Source Type | CS Number, USN, Item Name,
  // Buyer, Required Qty, CS Price/pc, Total CS Value.
  static const _flex = [10, 16, 12, 12, 14, 16, 14, 12, 11, 13];
  static const _labels = [
    'Group ID',
    'Item Name',
    'Source Type',
    'CS Number',
    'USN',
    'Item Name',
    'Buyer',
    'Required Qty',
    'CS Price/pc',
    'Total CS Value',
  ];
  static const _linkColor = Color(0xFF2084FF);
  static const _divider = BorderSide(color: Color(0x0A000000));

  Map<String, List<BiddingLine>> _groups() {
    final groups = <String, List<BiddingLine>>{};
    for (final item in details.event.items) {
      groups.putIfAbsent(item.groupCode, () => []).add(item);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups();
    if (groups.isEmpty) return const SizedBox.shrink();
    final isLaptop = Responsive.isLaptop(context);
    final currency = details.summary.currency;
    final style = AppTextStyles.tableData.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w500,
      height: 1.2,
      color: const Color(0xFF3E3E3E),
    );
    final headerStyle = AppTextStyles.tableHeader.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF3E3E3E),
    );
    final rowHeight = isLaptop ? 38.0 : 44.0;
    const padding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);

    Widget cell(int column, Widget child) => Expanded(
      flex: _flex[column],
      child: Padding(padding: padding, child: child),
    );
    Widget text(String value, {Color? color, bool underline = false}) => Text(
      value.isEmpty ? '–' : value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style.copyWith(
        color: color,
        decoration: underline ? TextDecoration.underline : null,
        decorationColor: color,
      ),
    );
    Widget left(Widget child) => Align(
      alignment: Alignment.centerLeft,
      child: child,
    );

    final header = Container(
      height: rowHeight,
      decoration: const BoxDecoration(border: Border(bottom: _divider)),
      child: Row(
        children: [
          for (var i = 0; i < _labels.length; i++)
            cell(
              i,
              left(
                Text(
                  _labels[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: headerStyle,
                ),
              ),
            ),
        ],
      ),
    );

    Widget itemsCell(List<BiddingLine> lines) {
      final names = <String>{
        for (final l in lines)
          if (l.line.itemName.isNotEmpty) l.line.itemName,
      };
      var percent = 0;
      if (lines.isNotEmpty) {
        final total = lines.fold<int>(0, (sum, l) => sum + l.line.statusPercent);
        percent = (total / lines.length).round().clamp(0, 100);
      }
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: percent / 100,
              minHeight: 8,
              backgroundColor: const Color(0xFFE5E5E5),
              valueColor: const AlwaysStoppedAnimation(Color(0xFF22BB33)),
            ),
          ),
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '$percent%',
              style: style.copyWith(fontSize: isLaptop ? 8 : 10),
            ),
          ),
          const SizedBox(height: 8),
          for (final name in names) Text(name, style: style),
        ],
      );
    }

    Widget lineRow(BiddingLine item, {required bool first}) {
      final l = item.line;
      return Container(
        height: rowHeight,
        decoration: BoxDecoration(border: first ? null : const Border(top: _divider)),
        child: Row(
          children: [
            cell(3, left(text(l.csNumber))),
            cell(
              4,
              left(
                UsnLink(
                  itemId: l.itemId,
                  usn: l.usn,
                  child: text(l.usn, color: _linkColor, underline: true),
                ),
              ),
            ),
            cell(5, left(text(l.itemName))),
            cell(6, left(text(l.buyer))),
            cell(
              7,
              left(text(l.unit.isEmpty ? _qty(l.qty) : '${_qty(l.qty)} ${l.unit}')),
            ),
            cell(
              8,
              left(text(_money(l.price, currency: currency, decimals: 4))),
            ),
            cell(
              9,
              left(text(_money(l.totalValue, currency: currency, decimals: 4))),
            ),
          ],
        ),
      );
    }

    final blocks = <Widget>[];
    var index = 0;
    for (final entry in groups.entries) {
      final lines = entry.value;
      final nominated = lines.any((l) => l.line.nominated);
      final rightFlex = _flex.sublist(3).reduce((a, b) => a + b);
      blocks.add(
        Container(
          decoration: BoxDecoration(border: index == 0 ? null : const Border(top: _divider)),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                cell(0, left(text(entry.key))),
                cell(1, itemsCell(lines)),
                cell(2, left(text(nominated ? 'Nominated' : 'Non-nominated'))),
                Expanded(
                  flex: rightFlex,
                  child: Column(
                    children: [
                      for (var i = 0; i < lines.length; i++)
                        lineRow(lines[i], first: i == 0),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      index++;
    }

    final table = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _ActiveBidTrendRow._shadow,
      ),
      child: Column(children: [header, ...blocks]),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1100) return table;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: 1100, child: table),
        );
      },
    );
  }
}
