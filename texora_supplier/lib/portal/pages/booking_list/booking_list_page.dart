import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/search_widget.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora360/services/fetchapi.dart';
// import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/supplier_paths.dart';

// Mock rows still used by the PO List / PI pages.
import 'package:texora_supplier/portal/data/mock_bookings.dart';

/// Booking List: the signed-in supplier's approved bid allocations.
class BookingListPage extends StatefulWidget {
  const BookingListPage({super.key});

  @override
  State<BookingListPage> createState() => _BookingListPageState();
}

class _BookingListPageState extends State<BookingListPage> {
  static const _pageSize = 20;

  final FetchApi _api = FetchApi();
  final _searchController = TextEditingController();
  // late final ServerListSource<BookingRow> _source = ServerListSource.fetchApi(
  //   _api,
  //   '/supplier-portal/bookings/list',
  //   BookingRow.fromJson,
  // );
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    _api.close();
    super.dispose();
  }

  void _openBooking(BookingRow row) {
    context.go(
      '${SupplierPaths.bookingDetails}'
      '?id=${Uri.encodeQueryComponent(row.bookingId)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    // Figma desktop uses 16px page padding (content = 1588px at 1920).
    final padding = Responsive.isDesktop(context)
        ? const EdgeInsets.all(16)
        : Responsive.pagePadding(context);

    // No `title`: the header below carries title, breadcrumb, search and icons.
    return SupplierPortalLayout(
      content: AppSelectionArea(
        child: SafeArea(
          child: Padding(padding: padding, child: _buildContent(context)),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(context),
        const SizedBox(height: 16),
        Expanded(
          child: Container(
            // Rounds the table's corners to the card's 8px radius.
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0x1A000000)),
            ),
            child: Column(
              children: [
                // Table: 44px header + 20 rows x 44px = 924px at full size.
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      // Scrolls sideways only below these widths.
                      final minWidth = Responsive.isLaptop(context)
                          ? 1250.0
                          : 1400.0;
                      final tableWidth = constraints.maxWidth < minWidth
                          ? minWidth
                          : constraints.maxWidth;
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: tableWidth,
                          height: constraints.maxHeight,
                          child: UniversalTableWidget<BookingRow>(
                            pageKey: 'supplier_booking_list',
                            rows: bookingMockData,
                            rowHeight: 44,
                            headerHeight: 44,
                            autoRowHeight: true,
                            pinHeader: true,
                            onRowTap: _openBooking,
                            columns: _columns(),
                            // server: _source,
                            // serverSearch: _query,
                            // serverPageSize: _pageSize,
                            exportName: 'Bookings',
                            onClearAllFilters: () => setState(() {
                              _query = '';
                              _searchController.clear();
                            }),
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
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Order List', style: Responsive.pageTitleStyle(context)),
        const SizedBox(height: 4),
        const Breadcrumb(crumbs: ['Dashboard', 'Order List']),
      ],
    );

    final search = SearchWidget(
      hintText: 'Search now',
      controller: _searchController,
      onChanged: (v) => setState(() {
        _query = v;
      }),
    );

    // Explicit hasUnread keeps these from reading the staff app's providers.
    final icons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NotificationIconButton(hasUnread: true, onTap: () {}),
        ChatIconButton(hasUnread: true, onTap: () {}),
      ],
    );

    if (Responsive.isMobile(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          titleBlock,
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SearchWidget(
                  hintText: 'Search now',
                  width: double.infinity,
                  controller: _searchController,
                  onChanged: (v) => setState(() {
                    _query = v;
                  }),
                ),
              ),
              icons,
            ],
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: titleBlock),
        search,
        const SizedBox(width: 12),
        icons,
      ],
    );
  }

  List<UniversalListColumn<BookingRow>> _columns() {
    Widget link(BuildContext context, String text) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Responsive.tableRowText(context, AppTextStyles.tableLink).copyWith(
        decoration: TextDecoration.underline,
        decorationColor: AppColors.primary,
      ),
    );

    return [
      UniversalListColumn<BookingRow>.serial(flex: 50),
      UniversalListColumn<BookingRow>(
        label: 'Booking ID',
        flex: 130,
        filterKey: 'bookingId',
        valueOf: (r) => r.bookingId,
        cellBuilder: (context, r) => link(context, r.bookingId),
      ),
      UniversalListColumn<BookingRow>(
        label: 'Reference Bid ID',
        flex: 140,
        filterKey: 'bidId',
        valueOf: (r) => r.bidId,
        cellBuilder: (context, r) => link(context, r.bidId),
      ),
      UniversalListColumn<BookingRow>(
        label: 'Buyer',
        flex: 140,
        filterKey: 'buyer',
        textCursor: true,
        valueOf: (r) => r.buyer,
      ),
      UniversalListColumn<BookingRow>(
        label: 'Factory',
        flex: 120,
        filterKey: 'factory',
        textCursor: true,
        valueOf: (r) => r.factory,
      ),
      UniversalListColumn<BookingRow>(
        label: 'Booking Date',
        flex: 130,
        filterKey: 'bookingDate',
        textCursor: true,
        valueOf: (r) => _formatDate(r.bookingDate),
        cellBuilder: (context, r) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _formatDate(r.bookingDate),
              style: Responsive.tableRowText(
                context,
                AppTextStyles.tableData,
              ).copyWith(height: 1.0),
            ),
            const SizedBox(height: 2),
            Text(
              _formatTime(r.bookingDate),
              style: AppTextStyles.subText.copyWith(
                fontSize: 9,
                height: 1.0,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
      UniversalListColumn<BookingRow>(
        label: 'Booking QTY',
        flex: 130,
        filterKey: 'quantity',
        textCursor: true,
        valueOf: (r) => '${_commas(r.quantity)} PCs',
      ),
      UniversalListColumn<BookingRow>(
        label: 'Delivery Date',
        flex: 130,
        filterKey: 'requiredDate',
        textCursor: true,
        valueOf: (r) => _formatDate(r.requiredDate),
      ),
      UniversalListColumn<BookingRow>(
        label: 'Action',
        flex: 100,
        filterKey: 'status',
        textAlign: TextAlign.center,
        headerAlign: TextAlign.left,
        valueOf: (r) => r.approved ? 'Approved' : '-',
        cellBuilder: (context, r) => r.approved
            ? Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(
                  color: AppColors.statusGoodText,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check, size: 16, color: Colors.white),
              )
            : Text(
                '-',
                style: Responsive.tableRowText(
                  context,
                  AppTextStyles.tableData,
                ),
              ),
      ),
    ];
  }
}

// ─── Model ───

class BookingRow {
  const BookingRow({
    required this.sl,
    required this.bookingId,
    required this.bidId,
    required this.buyer,
    required this.category,
    required this.itemName,
    required this.factory,
    required this.bookingDate,
    required this.quantity,
    this.unit = '',
    required this.requiredDate,
    required this.approved,
    required this.style,
    required this.garmentPo,
    required this.unitPrice,
    this.paymentTerm = 'LC 90 days',
    this.partialDelivery = 'Not allowed',
    this.transportMode = 'By Sea',
  });

  final int sl;
  final String bookingId;
  final String bidId;
  final String buyer;
  final String category;
  final String itemName;
  final String factory;
  final DateTime bookingDate;
  final double quantity;
  final String unit;
  final DateTime? requiredDate;
  final bool approved;
  final String style;
  final String garmentPo;
  final double unitPrice;
  final String paymentTerm;
  final String partialDelivery;
  final String transportMode;

  factory BookingRow.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(Object? value, String field) {
      final date = value is String ? DateTime.tryParse(value) : null;
      if (date == null) throw FormatException('Booking has invalid $field');
      return date;
    }

    DateTime? parseOptionalDate(Object? value) =>
        value is String ? DateTime.tryParse(value) : null;

    return BookingRow(
      sl: 0,
      bookingId: json['bookingId'] as String,
      bidId: json['bidId'] as String? ?? '',
      buyer: json['buyer'] as String? ?? '',
      category: json['category'] as String? ?? '',
      itemName: json['itemName'] as String? ?? '',
      factory: json['factory'] as String? ?? '',
      bookingDate: parseDate(json['bookingDate'], 'bookingDate'),
      quantity: (json['quantity'] as num).toDouble(),
      unit: json['unit'] as String? ?? '',
      requiredDate: parseOptionalDate(json['requiredDate']),
      approved: json['approved'] as bool? ?? false,
      style: json['style'] as String? ?? '',
      garmentPo: json['garmentPo'] as String? ?? '',
      unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? 0,
    );
  }
}

// ─── Formatting (no intl dependency) ───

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

String _formatDate(DateTime? d) => d == null
    ? '—'
    : '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

String _formatTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '${h.toString().padLeft(2, '0')}:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

String _commas(double n) {
  final raw = n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  return raw.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
}
