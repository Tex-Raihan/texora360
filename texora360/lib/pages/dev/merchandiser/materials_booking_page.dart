import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../model/materials_booking/materials_booking_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../../../widgets/server_table/server_list.dart';
import '../../../widgets/universal_table_widget.dart';
import 'booking_workflow_widgets.dart';

/// Materials Booking (backend2 GET /materials-bookings/items/list): the cost
/// sheet lines with a CEO-approved supplier price and CAD-approved
/// consumption, and what has been booked against each.
class MaterialsBookingPage extends StatefulWidget {
  final FetchApi? api;

  const MaterialsBookingPage({super.key, this.api});

  @override
  State<MaterialsBookingPage> createState() => _MaterialsBookingPageState();
}

class _MaterialsBookingPageState extends State<MaterialsBookingPage> {
  static const _pageKey = 'materials_booking_items';
  static const _pageSize = 20;
  static const double _minTableWidth = 1240;

  late final FetchApi _api = widget.api ?? FetchApi();
  late final _source = ServerListSource<MaterialsBookingItem>.fetchApi(
    _api,
    FetchApi.materialsBookingItemsPath,
    MaterialsBookingItem.fromJson,
  );

  /// Kept when the user opens a row and comes Back.
  late String _search = ServerListStore.savedSearch(_pageKey);
  late final _searchController = TextEditingController(text: _search);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openItem(MaterialsBookingItem row) =>
      context.go('/dev/materials-booking/create?item=${row.itemId}');

  void _showBookings(MaterialsBookingItem row) => showDialog<void>(
    context: context,
    builder: (_) => _BookedInfoDialog(api: _api, item: row),
  );

  static String _dash(String text) => text.trim().isEmpty ? '-' : text;

  UniversalListColumn<MaterialsBookingItem> _col(
    TextStyle style,
    String label,
    String key,
    int flex,
    String Function(MaterialsBookingItem row) value,
  ) => UniversalListColumn<MaterialsBookingItem>(
    label: label,
    flex: flex,
    filterKey: key,
    textCursor: true,
    valueOf: value,
    cellBuilder: (context, row) => Text(
      _dash(value(row)),
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );

  List<UniversalListColumn<MaterialsBookingItem>> _columns(TextStyle style) => [
    UniversalListColumn<MaterialsBookingItem>.serial(flex: 4),
    UniversalListColumn<MaterialsBookingItem>(
      label: 'Booking ID',
      flex: 8,
      filterKey: 'bookingId',
      valueOf: (r) => r.bookingId,
      cellBuilder: (context, row) {
        if (row.bookingCount == 0) return Text('-', style: style);
        final color = row.status == MaterialsBookingStatus.supplierRejected
            ? const Color(0xFFDC2626)
            : AppColors.primary;
        return InkWell(
          onTap: () => _showBookings(row),
          child: Text(
            row.bookingId,
            style: style.copyWith(
              color: color,
              decoration: TextDecoration.underline,
              decorationColor: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        );
      },
    ),
    _col(style, 'Buyer', 'buyer', 8, (r) => r.buyer),
    _col(style, 'Style', 'style', 7, (r) => r.style),
    _col(style, 'CS Number', 'csNumber', 7, (r) => r.csNumber),
    _col(style, 'USN Number', 'usn', 8, (r) => r.usn),
    _col(style, 'Item Name', 'itemName', 10, (r) => r.itemName),
    _col(style, 'Source', 'source', 8, (r) => r.source),
    _col(
      style,
      'Approved Supplier',
      'approvedSupplier',
      10,
      (r) => r.approvedSupplier,
    ),
    _col(
      style,
      'Approved Price',
      'approvedPriceLabel',
      8,
      (r) => r.approvedPriceLabel,
    ),
    _col(
      style,
      'Required QTY',
      'requiredQty',
      9,
      (r) => '${formatBookingQty(r.requiredQty)} ${r.unit}'.trim(),
    ),
    _col(
      style,
      'Balance QTY',
      'balanceQty',
      10,
      (r) =>
          '${formatBookingQty(r.balanceQty)} | ${r.balancePercent.round()}%',
    ),
    UniversalListColumn<MaterialsBookingItem>(
      label: 'Status',
      flex: 11,
      filterKey: 'status',
      valueOf: (r) => r.status,
      cellBuilder: (context, row) => BookingStatusCell(
        status: row.status,
        date: formatBookingApiDate(row.statusDate),
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);

    return PageLayout(
      content: AppSelectionArea(
        child: SafeArea(
          child: Padding(
            padding: Responsive.pagePadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TopBar(
                  searchController: _searchController,
                  onSearchChanged: (value) => setState(() => _search = value),
                  onCreateBulkBooking: () =>
                      context.go('/dev/materials-booking/bulk-create'),
                ),
                SizedBox(height: isMobile ? 12 : 16),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: constraints.maxWidth > _minTableWidth
                              ? constraints.maxWidth
                              : _minTableWidth,
                          height: constraints.maxHeight,
                          child: UniversalTableWidget<MaterialsBookingItem>(
                            pageKey: _pageKey,
                            rows: const [],
                            pinHeader: true,
                            server: _source,
                            serverSearch: _search,
                            serverPageSize: _pageSize,
                            exportName: 'Materials Booking',
                            emptyText:
                                'Nothing to book yet. A line appears here once '
                                'the CEO approves its supplier price and CAD '
                                'approves its consumption.',
                            onClearAllFilters: () {
                              _searchController.clear();
                              setState(() => _search = '');
                            },
                            onRowTap: _openItem,
                            columns: _columns(cellStyle),
                          ),
                        ),
                      ),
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
}

class _TopBar extends StatelessWidget {
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onCreateBulkBooking;

  const _TopBar({
    required this.searchController,
    required this.onSearchChanged,
    required this.onCreateBulkBooking,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final isDesktop = Responsive.isDesktop(context);

    const title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HeaderTitle(title: 'Materials Booking', selectable: true),
        Breadcrumb(
          crumbs: ['Dashboard', 'Materials Booking'],
          routes: ['/dev/dashboard'],
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final double searchWidth;
        if (isMobile) {
          searchWidth = constraints.maxWidth;
        } else if (constraints.maxWidth < 900) {
          searchWidth = (constraints.maxWidth * 0.45).clamp(200.0, 320.0);
        } else if (isDesktop) {
          searchWidth = 400.0;
        } else if (constraints.maxWidth < 1140) {
          searchWidth = 210.0;
        } else {
          searchWidth = 300.0;
        }
        final controlHeight = !isDesktop ? 37.0 : 46.0;

        final actions = Wrap(
          alignment: isMobile ? WrapAlignment.start : WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: isMobile ? 8 : 10,
          runSpacing: isMobile ? 8 : 10,
          children: [
            SearchWidget(
              width: searchWidth,
              hintText: 'Search now',
              controller: searchController,
              onChanged: onSearchChanged,
            ),
            PrimaryButton(
              label: 'Create Bulk Booking',
              backgroundColor: AppColors.textPrimary,
              height: controlHeight,
              borderRadius: !isDesktop ? 4 : 6,
              padding: EdgeInsets.symmetric(
                horizontal: !isDesktop ? 14 : 18,
              ),
              fontSize: !isDesktop ? 12 : 14,
              fontWeight: FontWeight.w500,
              expandForText: true,
              onPressed: onCreateBulkBooking,
            ),
            NotificationIconButton(onTap: () {}),
            ChatIconButton(onTap: () {}),
          ],
        );

        if (constraints.maxWidth < 900) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 12), actions],
          );
        }

        return Row(
          children: [
            title,
            const SizedBox(width: 16),
            Expanded(
              child: Align(alignment: Alignment.centerRight, child: actions),
            ),
          ],
        );
      },
    );
  }
}

/// `<item> Booking Info.`: every booking made against a line.
class _BookedInfoDialog extends StatefulWidget {
  final FetchApi api;
  final MaterialsBookingItem item;

  const _BookedInfoDialog({required this.api, required this.item});

  @override
  State<_BookedInfoDialog> createState() => _BookedInfoDialogState();
}

class _BookedInfoDialogState extends State<_BookedInfoDialog> {
  late final Future<MaterialsBookingItem> _load = widget.api
      .fetchMaterialsBookingItem(widget.item.itemId);

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: SizedBox(
        width: (MediaQuery.sizeOf(context).width * 0.78).clamp(320.0, 1040.0),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${widget.item.itemName} Booking Info.',
                      style: AppTextStyles.sectionTitle.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 20),
                    splashRadius: 18,
                    tooltip: 'Close',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FutureBuilder<MaterialsBookingItem>(
                future: _load,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(bookingErrorText(snapshot.error!)),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  return BookingEntriesTable(item: snapshot.data!);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
