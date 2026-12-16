import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
// import 'package:texora360/model/list_query/list_query.dart';   // backend (disabled)
// import 'package:texora360/services/fetchapi.dart';             // backend (disabled)
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora_supplier/portal/data/mock_bookings.dart'; // dummy data + findBooking()
import 'package:texora_supplier/portal/pages/booking_list/booking_list_page.dart';
import 'package:texora_supplier/portal/pages/booking_list/supplier_booking_widgets.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/supplier_paths.dart';

// The PO / PI pages open the popup through this library.
export 'package:texora_supplier/portal/pages/booking_list/booking_item_bidding_dialog.dart'
    show showBookingItemBiddingDialog;

// Stepper icons
const _iconDir =
    'assets/icons'; // use 'packages/texora_supplier/assets/icons' if needed
const _iconPriceApproved = '$_iconDir/price_approved.png';
const _iconOrderReceived = '$_iconDir/order_received.png';
const _iconPiSubmission = '$_iconDir/PI_submission.png';
const _iconPoReceived = '$_iconDir/PO_received.png';
const _iconDeliveryDate = '$_iconDir/delivery-date.png';

enum _OrderStatus { pending, accepted, rejected }

class BookingListDetailsPage extends StatefulWidget {
  const BookingListDetailsPage({super.key, this.bookingId});

  final String? bookingId;

  @override
  State<BookingListDetailsPage> createState() => _BookingListDetailsPageState();
}

class _BookingListDetailsPageState extends State<BookingListDetailsPage> {
  // final FetchApi _api = FetchApi();   // backend (disabled)
  late Future<BookingRow?> _booking = _loadBooking();
  _OrderStatus _status = _OrderStatus.pending; // dummy local state

  // ── DUMMY DATA (active) ──
  Future<BookingRow?> _loadBooking() async {
    final bookingId = widget.bookingId?.trim();
    if (bookingId == null || bookingId.isEmpty) return null;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return findBooking(bookingId);
  }

  // ── BACKEND FETCH (disabled) ──
  // Future<BookingRow?> _loadBooking() async {
  //   final bookingId = widget.bookingId?.trim();
  //   if (bookingId == null || bookingId.isEmpty) return null;
  //   final page = await _api.fetchListPage(
  //     '/supplier-portal/bookings/list',
  //     ListQuery(
  //       pageSize: 1,
  //       filters: {
  //         'bookingId': ListFilter.values('bookingId', [bookingId]),
  //       },
  //     ),
  //     BookingRow.fromJson,
  //   );
  //   for (final booking in page.items) {
  //     if (booking.bookingId == bookingId) return booking;
  //   }
  //   return null;
  // }

  @override
  void dispose() {
    // _api.close();   // backend (disabled)
    super.dispose();
  }

  void _issuePi(BookingRow b) {
    // TODO: navigate to the PI page once its path exists in SupplierPaths.
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Issue PI for ${b.bookingId}')));
  }

  List<SupplierWorkflowStep> _steps(BookingRow b) {
    final accepted = _status == _OrderStatus.accepted;
    return [
      SupplierWorkflowStep(
        title: 'Price approved',
        subtitle: _formatDate(b.bookingDate),
        iconAsset: _iconPriceApproved,
        reached: true,
      ),
      SupplierWorkflowStep(
        title: 'Order Received',
        subtitle: _formatDate(b.bookingDate),
        iconAsset: _iconOrderReceived,
        reached: true,
      ),
      SupplierWorkflowStep(
        title: 'PI Submission',
        subtitle: accepted ? 'Due in 3 days' : '-',
        iconAsset: _iconPiSubmission,
      ),
      const SupplierWorkflowStep(
        title: 'PO received',
        subtitle: '-',
        iconAsset: _iconPoReceived,
      ),
      SupplierWorkflowStep(
        title: 'Delivery Date',
        subtitle: b.requiredDate == null ? '-' : _formatDate(b.requiredDate!),
         iconAsset: _iconDeliveryDate,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) => SupplierPortalLayout(
    content: AppSelectionArea(
      child: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: FutureBuilder<BookingRow?>(
            future: _booking,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _LoadError(
                  error: snapshot.error!,
                  onRetry: () => setState(() => _booking = _loadBooking()),
                );
              }
              final b = snapshot.data;
              if (b == null) return _NotFound(bookingId: widget.bookingId);

              final unit = b.unit.isEmpty ? 'PCs' : b.unit;
              final total = b.quantity * b.unitPrice;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TopBar(
                    bookingId: b.bookingId,
                    status: _status,
                    onReject: () =>
                        setState(() => _status = _OrderStatus.rejected),
                    onAccept: () =>
                        setState(() => _status = _OrderStatus.accepted),
                    onIssuePi: () => _issuePi(b),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SupplierWorkflowStepperCard(steps: _steps(b)),
                          const SizedBox(height: 16),
                          _OrderInfoCard(
                            fields: [
                              _F('Item name', b.itemName),
                              _F('Item Description', b.category),
                              _F('Buyer', b.buyer),
                              _F('Style', b.style),
                              _F('Factory', b.factory),
                              _F(
                                'Booking qty',
                                '${_formatQuantity(b.quantity)} ${unit.toUpperCase()}',
                              ),
                              _F(
                                'Approved unit price',
                                '\$${b.unitPrice.toStringAsFixed(2)}',
                                isLink: true,
                                onTap: () {
                                  // TODO: open price / bid details
                                },
                              ),
                              _F('Booking value', '\$${_money(total)}'),
                              _F('Payment Term', b.paymentTerm),
                              _F('Partial Delivery', b.partialDelivery),
                              _F('Transport Mode', b.transportMode),
                              _F(
                                'Ref. Bid ID',
                                b.bidId,
                                isLink: true,
                                onTap: () => context.go(
                                  Uri(
                                    path: SupplierPaths.activeBiddingDetails,
                                    queryParameters: {'id': b.bidId},
                                  ).toString(),
                                ),
                              ),
                              _F(
                                'Required Date',
                                b.requiredDate == null
                                    ? '—'
                                    : _formatDate(b.requiredDate!),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _BreakdownCard(booking: b, unit: unit),
                        ],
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

// ─── Top bar (Figma: 62 high, padding 6/16, space-between) ───

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.bookingId,
    required this.status,
    required this.onReject,
    required this.onAccept,
    required this.onIssuePi,
  });

  final String bookingId;
  final _OrderStatus status;
  final VoidCallback onReject;
  final VoidCallback onAccept;
  final VoidCallback onIssuePi;

  static const Color _red = Color(0xFFFF0000);
  static const Color _dark = Color(0xFF191919);

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final pending = status == _OrderStatus.pending;

    final titleBlock = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Order Details', style: Responsive.pageTitleStyle(context)),
        const SizedBox(height: 4),
        Breadcrumb(
          crumbs: ['Dashboard', 'Order List', 'Order Details', bookingId],
          onCrumbTap: (i) {
            if (i == 0) context.go(SupplierPaths.dashboard);
            if (i == 1) context.go(SupplierPaths.bookingList);
          },
        ),
      ],
    );

    // All three buttons are always visible (Figma).
    // Reject / Accept are dimmed once a decision has been made.
    final actions = Wrap(
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _ActionButton(
          label: 'Reject',
          icon: Icons.close,
          width: 116,
          hPad: 24,
          color: _red,
          enabled: pending,
          onPressed: onReject,
        ),
        _ActionButton(
          label: 'Accept',
          icon: Icons.check,
          width: 117,
          hPad: 21,
          color: _dark,
          enabled: pending,
          onPressed: onAccept,
        ),
        _ActionButton(
          label: 'Issue PI for this booking',
          width: 226,
          hPad: 21,
          color: _dark,
          onPressed: onIssuePi,
        ),
        const NotificationIconButton(hasUnread: true),
        const ChatIconButton(hasUnread: true),
      ],
    );

    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [titleBlock, const SizedBox(height: 12), actions],
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 62),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: titleBlock),
            actions,
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.width,
    required this.hPad,
    required this.color,
    required this.onPressed,
    this.icon,
    this.enabled = true,
  });

  final String label;
  final IconData? icon;
  final double width;
  final double hPad;
  final Color color;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !enabled,
    child: Opacity(
      opacity: enabled ? 1 : 0.4,
      child: SizedBox(
        width: width,
        height: 46,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 13.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: Colors.white),
                const SizedBox(width: 4), // Figma gap: 4
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// ─── Order Information (Figma: padding 16, gap 12, radius 8) ───

class _F {
  const _F(this.label, this.value, {this.isLink = false, this.onTap});
  final String label;
  final String value;
  final bool isLink;
  final VoidCallback? onTap;
}

class _OrderInfoCard extends StatelessWidget {
  const _OrderInfoCard({required this.fields});

  final List<_F> fields;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 6,
          offset: Offset(0, 1),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Order Information',
          style: AppTextStyles.sectionTitle.copyWith(
            fontWeight: FontWeight.w400,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) => SupplierFormGrid(
            columns: SupplierFormGrid.columnsForWidth(constraints.maxWidth),
            children: [
              for (final f in fields)
                SupplierInfoField(
                  label: f.label,
                  value: f.value,
                  isLink: f.isLink,
                  onTap: f.onTap,
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

// ─── Booking Breakdown (Figma: 1588 x 608, padding 16, gap 16) ───
// 44 header + 10 rows x 44 + 44 total = 528 table height.

class _Line {
  const _Line(
    this.sl,
    this.usn,
    this.color,
    this.size,
    this.qty,
    this.unitPrice,
  );
  final int sl;
  final String usn;
  final String color;
  final String size;
  final int qty;
  final double unitPrice;
  double get total => qty * unitPrice;
}

List<_Line> _buildLines(BookingRow b) {
  const colors = [
    'Red',
    'Blue',
    'Green',
    'Yellow',
    'Black',
    'White',
    'Orange',
    'Purple',
    'Pink',
    'Cyan',
  ];
  const sizes = [
    'All',
    'M',
    'L',
    'All',
    'All',
    'All',
    'All',
    'All',
    'All',
    'All',
  ];
  const weights = [0.14, 0.13, 0.12, 0.11, 0.10, 0.09, 0.08, 0.07, 0.06];

  final suffix = b.bookingId.length >= 5
      ? b.bookingId.substring(b.bookingId.length - 5)
      : b.bookingId;
  final usn = 'F591-$suffix';

  var remaining = b.quantity.toInt();
  final lines = <_Line>[];
  for (var i = 0; i < colors.length; i++) {
    final isLast = i == colors.length - 1;
    final qty = isLast
        ? remaining
        : math.min(remaining, (b.quantity * weights[i]).round());
    remaining -= qty;
    lines.add(_Line(i + 1, usn, colors[i], sizes[i], qty, b.unitPrice));
  }
  return lines;
}

// Column flex (int, shared by the table and the total row so they align).
const int _flexSl = 50;
const int _flexCol = 200;

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({required this.booking, required this.unit});

  final BookingRow booking;
  final String unit;

  static const double _rowH = 44;
  static const Color _headerBg = Color(0xFFF8F9FA);
  static const Color _border = Color(0x1A000000);

  void _toast(BuildContext context, String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  List<UniversalListColumn<_Line>> _columns(BuildContext context) {
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);

    Widget plain(String t) =>
        Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: cellStyle);

    return [
      UniversalListColumn<_Line>(
        label: 'SL',
        flex: _flexSl,
        textAlign: TextAlign.center,
        headerAlign: TextAlign.center,
        valueOf: (r) => r.sl.toString().padLeft(2, '0'),
        cellBuilder: (context, r) =>
            Center(child: plain(r.sl.toString().padLeft(2, '0'))),
      ),
      UniversalListColumn<_Line>(
        label: 'USN Number',
        flex: _flexCol,
        hasFilter: true,
        valueOf: (r) => r.usn,
      ),
      UniversalListColumn<_Line>(
        label: 'Color',
        flex: _flexCol,
        hasFilter: true,
        valueOf: (r) => r.color,
      ),
      UniversalListColumn<_Line>(
        label: 'Size',
        flex: _flexCol,
        hasFilter: true,
        valueOf: (r) => r.size,
      ),
      UniversalListColumn<_Line>(
        label: 'Booking Qty',
        flex: _flexCol,
        hasFilter: true,
        valueOf: (r) => '${_formatQuantity(r.qty.toDouble())} $unit',
      ),
      UniversalListColumn<_Line>(
        label: 'Unit Price',
        flex: _flexCol,
        hasFilter: true,
        valueOf: (r) => r.unitPrice.toStringAsFixed(5),
      ),
      UniversalListColumn<_Line>(
        label: 'Total Value',
        flex: _flexCol,
        hasFilter: true,
        valueOf: (r) => r.total.toStringAsFixed(4),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final lines = _buildLines(booking);
    final totalQty = lines.fold<int>(0, (s, l) => s + l.qty);
    final totalValue = lines.fold<double>(0, (s, l) => s + l.total);

    return Container(
      padding: EdgeInsets.all(isMobile ? 12 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 6,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // top: 32 high, space-between
          SizedBox(
            height: 32,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'Booking Breakdown',
                  style: AppTextStyles.sectionTitle.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _HeaderButton(
                      icon: Icons.file_download_outlined,
                      label: 'Export',
                      onPressed: () => _toast(context, 'Export'),
                    ),
                    const SizedBox(width: 16),
                    _HeaderButton(
                      icon: Icons.print_outlined,
                      label: 'Print',
                      onPressed: () => _toast(context, 'Print'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: _headerBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _border),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                const minW = 900.0;
                final w = constraints.maxWidth < minW
                    ? minW
                    : constraints.maxWidth;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: w,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        UniversalTableWidget<_Line>(
                          pageKey: 'supplier_booking_breakdown',
                          rows: lines,
                          allRows: lines,
                          rowHeight: _rowH,
                          headerHeight: _rowH,
                          columns: _columns(context),
                        ),
                        _BreakdownTotalRow(
                          height: _rowH,
                          totalQty: totalQty,
                          totalValue: totalValue,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Total row: 44 high, grey, "Total" centered across SL + USN,
/// qty under Booking Qty, blue value under Total Value.
class _BreakdownTotalRow extends StatelessWidget {
  const _BreakdownTotalRow({
    required this.height,
    required this.totalQty,
    required this.totalValue,
  });

  final double height;
  final int totalQty;
  final double totalValue;

  static const Color _bg = Color(0xFFEEEEEE);
  static const Color _blue = Color(0xFF1A73E8);

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.tableData.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );

    Widget cell(int flex, Widget child) => Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Align(alignment: Alignment.centerLeft, child: child),
      ),
    );

    final valueText = totalValue
        .toStringAsFixed(4)
        .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d)(?=\.))'), (m) => ',');

    return Container(
      height: height,
      decoration: const BoxDecoration(
        color: _bg,
        border: Border(top: BorderSide(color: Color(0x1A000000))),
      ),
      child: Row(
        children: [
          Expanded(
            flex: _flexSl + _flexCol,
            child: Center(child: Text('Total', style: style)),
          ),
          cell(_flexCol, const SizedBox.shrink()), // Color
          cell(_flexCol, const SizedBox.shrink()), // Size
          cell(
            _flexCol,
            Text(_formatQuantity(totalQty.toDouble()), style: style),
          ),
          cell(_flexCol, const SizedBox.shrink()), // Unit price
          cell(_flexCol, Text(valueText, style: style.copyWith(color: _blue))),
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFFEEEEEE),
    borderRadius: BorderRadius.circular(4),
    child: InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onPressed,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0x1A000000)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppColors.textPrimary),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTextStyles.tableData.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ─── States ───

class _LoadError extends StatelessWidget {
  const _LoadError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Could not load booking details: $error'),
        const SizedBox(height: 8),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

class _NotFound extends StatelessWidget {
  const _NotFound({this.bookingId});

  final String? bookingId;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Order Details', style: Responsive.pageTitleStyle(context)),
      const SizedBox(height: 16),
      Text(
        bookingId == null || bookingId!.isEmpty
            ? 'No order selected. Open one from the Order List.'
            : 'Order $bookingId was not found.',
        style: AppTextStyles.sectionTitle,
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: () => context.go(SupplierPaths.bookingList),
        child: const Text('Back to Order List'),
      ),
    ],
  );
}

// ─── Formatting ───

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

String _formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')} ${_months[date.month - 1]} ${date.year}';

String _formatTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '${h.toString().padLeft(2, '0')}:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

String _formatQuantity(double quantity) {
  final raw = quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString();
  return raw.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => ',');
}

String _money(double v) {
  final parts = v.toStringAsFixed(2).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => ',',
  );
  return '$whole.${parts[1]}';
}
