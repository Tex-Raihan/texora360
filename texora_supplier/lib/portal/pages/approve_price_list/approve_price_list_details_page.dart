import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/list_query/list_query.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora_supplier/portal/pages/booking_list/booking_list_page.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/supplier_paths.dart';

/// Approved allocation details are loaded from the signed-in supplier's
/// booking list; no display data is accepted from the URL.
class ApprovePriceDetailsPage extends StatefulWidget {
  const ApprovePriceDetailsPage({
    super.key,
    this.bidId,
    required this.bookingId,
  });

  final String? bidId;
  final String bookingId;

  @override
  State<ApprovePriceDetailsPage> createState() =>
      _ApprovePriceDetailsPageState();
}

class _ApprovePriceDetailsPageState extends State<ApprovePriceDetailsPage> {
  final FetchApi _api = FetchApi();
  late Future<BookingRow?> _booking = _loadBooking();

  Future<BookingRow?> _loadBooking() async {
    final page = await _api.fetchListPage(
      '/supplier-portal/bookings/list',
      ListQuery(
        pageSize: 1,
        filters: {
          'bookingId': ListFilter.values('bookingId', [widget.bookingId]),
        },
      ),
      BookingRow.fromJson,
    );
    for (final booking in page.items) {
      if (booking.bookingId == widget.bookingId) return booking;
    }
    return null;
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  /// Opens the Active Bidding details page of this bid.
  void _openBid(BuildContext context) {
    final id = widget.bidId;
    if (id == null || id.isEmpty) return;
    context.go(
      Uri(
        path: SupplierPaths.activeBiddingDetails,
        queryParameters: {'id': id},
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SupplierPortalLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context),
              const SizedBox(height: 16),
              Expanded(child: _buildDetails()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetails() => FutureBuilder<BookingRow?>(
    future: _booking,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Could not load approved price details: ${snapshot.error}'),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => setState(() => _booking = _loadBooking()),
                child: const Text('Retry'),
              ),
            ],
          ),
        );
      }
      final booking = snapshot.data;
      if (booking == null) {
        return Center(
          child: Text(
            'Approved allocation ${widget.bookingId} was not found.',
            style: const TextStyle(color: AppColors.textPrimary),
          ),
        );
      }
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Approved Allocation',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 20),
                  _TileGrid(
                    items: [
                      (
                        _InfoTile(
                          icon: Icons.tag,
                          label: 'Booking ID',
                          value: booking.bookingId,
                          link: true,
                        ),
                        1,
                      ),
                      (
                        _InfoTile(
                          icon: Icons.gavel_outlined,
                          label: 'Bid ID',
                          value: booking.bidId,
                          link: true,
                          onTap: () => _openBid(context),
                        ),
                        1,
                      ),
                      (
                        _InfoTile(
                          icon: Icons.person_outline,
                          label: 'Buyer',
                          value: booking.buyer,
                        ),
                        1,
                      ),
                      (
                        _InfoTile(
                          icon: Icons.factory_outlined,
                          label: 'Factory',
                          value: booking.factory,
                        ),
                        1,
                      ),
                      (
                        _InfoTile(
                          icon: Icons.category_outlined,
                          label: 'Category',
                          value: booking.category,
                        ),
                        1,
                      ),
                      (
                        _InfoTile(
                          icon: Icons.inventory_2_outlined,
                          label: 'Item Name',
                          value: booking.itemName,
                        ),
                        2,
                      ),
                      (
                        _InfoTile(
                          icon: Icons.straighten,
                          label: 'Allocated Quantity',
                          value: '${booking.quantity} ${booking.unit}',
                        ),
                        1,
                      ),
                      (
                        _InfoTile(
                          icon: Icons.payments_outlined,
                          label: 'Approved Unit Price',
                          value: booking.unitPrice.toStringAsFixed(4),
                        ),
                        1,
                      ),
                      (
                        _InfoTile(
                          icon: Icons.calculate_outlined,
                          label: 'Allocation Value',
                          value: (booking.quantity * booking.unitPrice)
                              .toStringAsFixed(4),
                        ),
                        1,
                      ),
                      (
                        _InfoTile(
                          icon: Icons.event_outlined,
                          label: 'Approved Date',
                          value: _formatDate(booking.bookingDate),
                        ),
                        1,
                      ),
                      (
                        _InfoTile(
                          icon: Icons.local_shipping_outlined,
                          label: 'Required Date',
                          value: booking.requiredDate == null
                              ? '—'
                              : _formatDate(booking.requiredDate!),
                        ),
                        1,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  // ── Top bar: title, breadcrumb, search, bell, chat ────────────────────────

  Widget _buildHeader(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Approved Price Details',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Breadcrumb(
                crumbs: const [
                  'Dashboard',
                  'Approved Price List',
                  'Approved Price Details',
                ],
                onCrumbTap: (i) => context.go(
                  i == 0
                      ? SupplierPaths.dashboard
                      : SupplierPaths.approvePriceList,
                ),
              ),
            ],
          ),
        ),
        NotificationIconButton(hasUnread: true, onTap: () {}),
        const ChatIconButton(hasUnread: true),
      ],
    );
  }
}

// ── Building blocks ──────────────────────────────────────────────────────────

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

/// White rounded card with the soft shadow from the design.
class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000), // black 8%
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Lays tiles out in equal columns: 7 on a wide screen, fewer on narrow
/// ones. Each item is (tile, how many columns it spans).
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.items});

  final List<(Widget, int)> items;

  static const double _gap = 16;
  static const double _rowGap = 32;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 1100 ? 7 : (w >= 800 ? 4 : (w >= 520 ? 2 : 1));
        // floor() so rounding never pushes the last tile to a new line.
        final colW = ((w - _gap * (cols - 1)) / cols).floorToDouble();

        return Wrap(
          spacing: _gap,
          runSpacing: _rowGap,
          children: [
            for (final (tile, span) in items)
              SizedBox(
                width: () {
                  final s = span > cols ? cols : span;
                  return colW * s + _gap * (s - 1);
                }(),
                child: tile,
              ),
          ],
        );
      },
    );
  }
}

/// Grey icon box + small grey label + value (text, link or chips).
class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.label,
    this.value,
    this.chips,
    this.valueColor,
    this.link = false,
    this.singleLine = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String? value;
  final List<String>? chips;
  final Color? valueColor;
  final bool link;
  final bool singleLine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final compact = Responsive.isLaptop(context);
    final valueSize = compact ? 12.0 : 14.0;

    Widget content;
    if (chips != null) {
      content = Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [for (final c in chips!) _Chip(c)],
      );
    } else {
      final color =
          valueColor ?? (link ? AppColors.primary : AppColors.textPrimary);
      content = Text(
        value ?? '—',
        maxLines: (link || singleLine) ? 1 : null,
        overflow: (link || singleLine) ? TextOverflow.ellipsis : null,
        style: TextStyle(
          fontSize: valueSize,
          fontWeight: FontWeight.w500,
          height: 1.3,
          color: color,
          decoration: link ? TextDecoration.underline : null,
          decorationColor: color,
        ),
      );
      if (link) {
        content = InkWell(onTap: onTap, child: content);
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: const Color(0xFFEDEDED),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, size: 18, color: AppColors.textSecondary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 10 : 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              content,
            ],
          ),
        ),
      ],
    );
  }
}

/// Small grey tag, e.g. "OEKO-TEX".
class _Chip extends StatelessWidget {
  const _Chip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFEDEDED),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}
