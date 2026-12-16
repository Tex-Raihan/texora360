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
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora_supplier/portal/models/supplier_booking_model.dart';
import 'package:texora_supplier/portal/pages/booking_list/supplier_booking_widgets.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/supplier_paths.dart';

/// Order List: the bookings the merchandiser made with the signed-in supplier.
class BookingListPage extends StatefulWidget {
  const BookingListPage({super.key, this.api});

  final FetchApi? api;

  @override
  State<BookingListPage> createState() => _BookingListPageState();
}

class _BookingListPageState extends State<BookingListPage> {
  static const _pageSize = 20;

  late final FetchApi _api = widget.api ?? FetchApi();
  final _searchController = TextEditingController();
  late final _source = ServerListSource<SupplierBooking>.fetchApi(
    _api,
    '${FetchApi.myMaterialBookingsPath}/list',
    SupplierBooking.fromJson,
  );
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  void _openBooking(SupplierBooking row) =>
      context.go('${SupplierPaths.bookingDetails}?id=${row.id}');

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
                          child: UniversalTableWidget<SupplierBooking>(
                            pageKey: 'supplier_booking_list',
                            rows: const [],
                            rowHeight: 44,
                            headerHeight: 44,
                            autoRowHeight: true,
                            pinHeader: true,
                            onRowTap: _openBooking,
                            columns: _columns(),
                            server: _source,
                            serverSearch: _query,
                            serverPageSize: _pageSize,
                            emptyText: 'No bookings yet',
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

  List<UniversalListColumn<SupplierBooking>> _columns() {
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
      UniversalListColumn<SupplierBooking>.serial(flex: 50),
      UniversalListColumn<SupplierBooking>(
        label: 'Booking ID',
        flex: 130,
        filterKey: 'bookingNo',
        valueOf: (r) => r.bookingNo,
        cellBuilder: (context, r) => link(context, r.bookingNo),
      ),
      UniversalListColumn<SupplierBooking>(
        label: 'Reference Bid ID',
        flex: 140,
        filterKey: 'bidId',
        valueOf: (r) => r.bidId,
      ),
      UniversalListColumn<SupplierBooking>(
        label: 'Buyer',
        flex: 140,
        filterKey: 'buyer',
        textCursor: true,
        valueOf: (r) => r.buyer,
      ),
      UniversalListColumn<SupplierBooking>(
        label: 'Item Name',
        flex: 180,
        filterKey: 'itemName',
        textCursor: true,
        valueOf: (r) => r.itemName,
      ),
      UniversalListColumn<SupplierBooking>(
        label: 'Factory',
        flex: 120,
        filterKey: 'factory',
        textCursor: true,
        valueOf: (r) => r.factory,
      ),
      UniversalListColumn<SupplierBooking>(
        label: 'Booking Date',
        flex: 130,
        filterKey: 'bookedAt',
        textCursor: true,
        valueOf: (r) => SupplierBooking.formatDate(r.bookedAt),
      ),
      UniversalListColumn<SupplierBooking>(
        label: 'Booking QTY',
        flex: 130,
        filterKey: 'qty',
        textCursor: true,
        valueOf: (r) => r.qtyText,
      ),
      UniversalListColumn<SupplierBooking>(
        label: 'Delivery Date',
        flex: 130,
        filterKey: 'deliveryDate',
        textCursor: true,
        valueOf: (r) => SupplierBooking.formatDate(r.deliveryDate),
      ),
      UniversalListColumn<SupplierBooking>(
        label: 'Status',
        flex: 170,
        filterKey: 'status',
        valueOf: (r) => r.status,
        cellBuilder: (context, r) => Text(
          r.status,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Responsive.tableRowText(context, AppTextStyles.tableData)
              .copyWith(
                color: supplierBookingStatusColor(r.status),
                fontWeight: FontWeight.w500,
              ),
        ),
      ),
    ];
  }
}
