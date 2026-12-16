import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/search_widget.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora_supplier/portal/models/approved_price_model.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/supplier_paths.dart';

/// Supplier portal "Approved Price List" page (Figma: title, breadcrumb,
/// search, bell + chat icons, filterable table, pagination).
/// Reads approved allocations from the supplier-scoped backend list.
/// Clicking any row opens that bid's details.
class ApprovePriceList extends StatefulWidget {
  const ApprovePriceList({super.key});

  @override
  State<ApprovePriceList> createState() => _ApprovePriceListState();
}

class _PriceRow {
  const _PriceRow({
    required this.awardId,
    required this.eventId,
    required this.bidId,
    required this.buyer,
    required this.category,
    required this.itemName,
    required this.factory,
    required this.unit,
    required this.unitPrice,
    required this.totalQty,
    required this.approvedAt,
    required this.status,
  });

  final int awardId;
  final int eventId;
  final String bidId;
  final String buyer;
  final String category;
  final String itemName;
  final String factory;
  final String unit;
  final double unitPrice;
  final double totalQty;
  final DateTime approvedAt;
  final ApprovedPriceStatus status;

  factory _PriceRow.fromJson(Map<String, dynamic> json) {
    final approvedAt = DateTime.tryParse(json['approvedAt'] as String? ?? '');
    if (approvedAt == null) {
      throw const FormatException('Approved price row has no valid approvedAt');
    }
    return _PriceRow(
      awardId: (json['awardId'] as num).toInt(),
      eventId: (json['eventId'] as num).toInt(),
      bidId: json['bidId'] as String? ?? '',
      buyer: json['buyer'] as String? ?? '',
      category: json['category'] as String? ?? '',
      itemName: json['itemName'] as String? ?? '',
      factory: json['factory'] as String? ?? '',
      unit: json['unit'] as String? ?? '',
      unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? 0,
      totalQty: (json['totalQty'] as num?)?.toDouble() ?? 0,
      approvedAt: approvedAt,
      status: switch ((json['status'] as String? ?? '').toLowerCase()) {
        'booked' => ApprovedPriceStatus.booked,
        'awaiting booking' => ApprovedPriceStatus.awaitingBooking,
        final value => throw FormatException('Unknown award status: $value'),
      },
    );
  }
}

// ── Formatting helpers ──────────────────────────────────────────────────────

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

/// 11 Nov 2026
String _formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

/// 06:09 PM
String _formatTime(DateTime d) {
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '${hour.toString().padLeft(2, '0')}:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
}

String _formatQty(double qty) {
  final raw = qty == qty.roundToDouble()
      ? qty.toInt().toString()
      : qty.toString();
  return raw.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}

// ── Page ────────────────────────────────────────────────────────────────────

class _ApprovePriceListState extends State<ApprovePriceList> {
  static const int _pageSize = 20;

  final FetchApi _api = FetchApi();
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  late final ServerListSource<_PriceRow> _source = ServerListSource.fetchApi(
    _api,
    '/supplier-portal/approved-prices/list',
    _PriceRow.fromJson,
  );

  @override
  void dispose() {
    _searchController.dispose();
    _api.close();
    super.dispose();
  }

  /// Opens the details of the clicked row's bid.
  /// Opens the details page of the clicked row, passing its bid id and price.
  void _openDetails(_PriceRow row) {
    context.go(
      Uri(
        path: SupplierPaths.approvePriceListDetails,
        queryParameters: {
          'id': row.eventId.toString(),
          'bookingId': 'BKN-${row.awardId}',
        },
      ).toString(),
    );
  }

  List<UniversalListColumn<_PriceRow>> _columns(bool compact) {
    final dataStyle = AppTextStyles.dashboardTableData.copyWith(
      fontSize: compact ? 10 : 12,
    );
    final timeStyle = AppTextStyles.subText.copyWith(
      fontSize: compact ? 8 : 10,
      color: AppColors.textMuted,
    );

    return [
      // The table numbers the rows: across pages, and from 01 for a
      // filtered result.
      UniversalListColumn<_PriceRow>.serial(flex: 4),
      UniversalListColumn<_PriceRow>(
        label: 'Bid ID',
        flex: 9,
        filterKey: 'bidId',
        valueOf: (r) => r.bidId,
        // Only styled like a link: the click is handled by the whole row.
        cellBuilder: (context, r) => Text(
          r.bidId,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: dataStyle.copyWith(
            color: AppColors.primary,
            decoration: TextDecoration.underline,
            decorationColor: AppColors.primary,
          ),
        ),
      ),
      UniversalListColumn<_PriceRow>(
        label: 'Buyer',
        flex: 12,
        filterKey: 'buyer',
        valueOf: (r) => r.buyer,
      ),
      UniversalListColumn<_PriceRow>(
        label: 'Category',
        flex: 10,
        filterKey: 'category',
        valueOf: (r) => r.category,
      ),
      UniversalListColumn<_PriceRow>(
        label: 'Item Name',
        flex: 18,
        filterKey: 'itemName',
        valueOf: (r) => r.itemName,
      ),
      UniversalListColumn<_PriceRow>(
        label: 'Factory',
        flex: 8,
        filterKey: 'factory',
        valueOf: (r) => r.factory,
      ),
      UniversalListColumn<_PriceRow>(
        label: 'Per Unit Price',
        flex: 10,
        filterKey: 'unitPrice',
        valueOf: (r) => '\$${r.unitPrice.toStringAsFixed(6)}',
      ),
      UniversalListColumn<_PriceRow>(
        label: 'Total QTY',
        flex: 10,
        filterKey: 'totalQty',
        valueOf: (r) => '${_formatQty(r.totalQty)} ${r.unit}',
      ),
      UniversalListColumn<_PriceRow>(
        label: 'Approved Date',
        flex: 11,
        filterKey: 'approvedAt',
        valueOf: (r) => _formatDate(r.approvedAt),
        cellBuilder: (context, r) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _formatDate(r.approvedAt),
              maxLines: 1,
              style: dataStyle.copyWith(height: 1.0),
            ),
            Text(
              _formatTime(r.approvedAt),
              maxLines: 1,
              style: timeStyle.copyWith(height: 1.0),
            ),
          ],
        ),
      ),
      UniversalListColumn<_PriceRow>(
        label: 'Status',
        flex: 11,
        filterKey: 'status',
        textAlign: TextAlign.right,
        valueOf: (r) => r.status.label,
        cellBuilder: (context, r) =>
            _StatusPill(status: r.status, compact: compact),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final compact = Responsive.isLaptop(context);

    return SupplierPortalLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  clipBehavior: Clip.antiAlias,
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
                  child: Column(
                    children: [
                      Expanded(
                        child: UniversalTableWidget<_PriceRow>(
                          pageKey: 'supplier_approved_price_list',
                          rows: const [],
                          columns: _columns(compact),
                          onRowTap: _openDetails,
                          pinHeader: true,
                          rowHeight: 44,
                          headerHeight: 44,
                          server: _source,
                          serverSearch: _query,
                          serverPageSize: _pageSize,
                          exportName: 'Approved Prices',
                          onClearAllFilters: () => setState(() {
                            _query = '';
                            _searchController.clear();
                          }),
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

  Widget _buildHeader(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Approved Price List',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Breadcrumb(
                crumbs: const ['Dashboard', 'Approved Price List'],
                onCrumbTap: (_) => context.go(SupplierPaths.dashboard),
              ),
            ],
          ),
        ),
        SearchWidget(
          hintText: 'Search now',
          controller: _searchController,
          onChanged: (value) => setState(() {
            _query = value;
          }),
        ),
        const SizedBox(width: 16),
        // hasUnread + onTap are passed so it doesn't need the staff app's
        // NotificationsProvider.
        NotificationIconButton(hasUnread: true, onTap: () {}),
        const ChatIconButton(hasUnread: true),
      ],
    );
  }
}

// ── Status pill ─────────────────────────────────────────────────────────────

/// Rounded status chip: green "Booked", amber "Awaiting booking".
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, required this.compact});

  final ApprovedPriceStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      ApprovedPriceStatus.booked => (
        AppColors.statusGoodBg,
        AppColors.statusGoodText,
      ),
      ApprovedPriceStatus.awaitingBooking => (
        AppColors.statusCriticalBg,
        AppColors.statusCriticalText,
      ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        maxLines: 1,
        style: AppTextStyles.statusPillText.copyWith(
          fontSize: compact ? 9 : null,
          color: fg,
        ),
      ),
    );
  }
}
