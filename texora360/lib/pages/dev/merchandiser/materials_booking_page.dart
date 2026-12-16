import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../data/mock_materials_booking.dart';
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
import '../../../widgets/universal_table_widget.dart';

/// Materials Booking list page.
class MaterialsBookingPage extends StatefulWidget {
  const MaterialsBookingPage({super.key});

  @override
  State<MaterialsBookingPage> createState() => _MaterialsBookingPageState();
}

class _MaterialsBookingPageState extends State<MaterialsBookingPage> {
  static const int _pageSize = 20;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _currentPage = 1;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<MaterialsBookingRow> get _filteredRows {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return MockMaterialsBookingData.rows;
    return MockMaterialsBookingData.rows.where((row) {
      return row.bookingId.toLowerCase().contains(query) ||
          row.buyer.toLowerCase().contains(query) ||
          row.style.toLowerCase().contains(query) ||
          row.csNumber.toLowerCase().contains(query) ||
          row.usnNumber.toLowerCase().contains(query) ||
          row.itemName.toLowerCase().contains(query) ||
          row.source.toLowerCase().contains(query) ||
          row.approvedSupplier.toLowerCase().contains(query) ||
          row.statusLabel.toLowerCase().contains(query);
    }).toList();
  }

  void _onCreateBulkBooking() {
    context.go('/dev/materials-booking/bulk-create');
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final isTablet = Responsive.isTablet(context);
    final isDesktop = Responsive.isDesktop(context);

    final filtered = _filteredRows;
    final pageCount =
        filtered.isEmpty ? 1 : (filtered.length / _pageSize).ceil();
    final safePage = _currentPage.clamp(1, pageCount);
    final pageRows = filtered
        .skip((safePage - 1) * _pageSize)
        .take(_pageSize)
        .toList();

    final rowHeight = (isMobile || isTablet)
        ? 48.0
        : ((MediaQuery.sizeOf(context).height - 240) / _pageSize)
            .clamp(46.0, 56.0);
    final headerHeight = isDesktop ? 44.0 : 38.0;

    return PageLayout(
      content: AppSelectionArea(
        child: SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: Responsive.pagePadding(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TopBar(
                    searchController: _searchController,
                    onSearchChanged: (value) => setState(() {
                      _searchQuery = value;
                      _currentPage = 1;
                    }),
                    onCreateBulkBooking: _onCreateBulkBooking,
                  ),
                  SizedBox(height: isMobile ? 12 : 16),
                  _MaterialsBookingTable(
                    rows: pageRows,
                    allRows: filtered,
                    rowHeight: rowHeight,
                    headerHeight: headerHeight,
                    onBooked04Tap: (row) => showDialog<void>(
                      context: context,
                      builder: (_) => _BookedInfoDialog(
                        itemName: row.itemName,
                        onBookingIdTap: (bookingId) {
                          Navigator.of(context).pop();
                          context.go(
                            '/dev/materials-booking/create'
                            '?cs=${Uri.encodeComponent(row.csNumber)}'
                            '&usn=${Uri.encodeComponent(row.usnNumber)}',
                          );
                        },
                      ),
                    ),
                    onRowTap: (row) => context.go(
                      '/dev/materials-booking/create'
                      '?cs=${Uri.encodeComponent(row.csNumber)}'
                      '&usn=${Uri.encodeComponent(row.usnNumber)}',
                    ),
                    pager: TablePager(
                      page: safePage,
                      pageCount: pageCount,
                      pageSize: _pageSize,
                      onPageChanged: (page) =>
                          setState(() => _currentPage = page),
                    ),
                  ),
                ],
              ),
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

class _MaterialsBookingTable extends StatelessWidget {
  final List<MaterialsBookingRow> rows;
  final List<MaterialsBookingRow> allRows;
  final double rowHeight;
  final double headerHeight;
  final ValueChanged<MaterialsBookingRow> onBooked04Tap;
  final ValueChanged<MaterialsBookingRow> onRowTap;
  final TablePager pager;

  const _MaterialsBookingTable({
    required this.rows,
    required this.allRows,
    required this.rowHeight,
    required this.headerHeight,
    required this.onBooked04Tap,
    required this.onRowTap,
    required this.pager,
  });

  static const double _minTableWidth = 1520;
  static const Color _greenLink = Color(0xFF0F9D8A);
  static const Color _redLink = Color(0xFFDC2626);

  UniversalListColumn<MaterialsBookingRow> _textColumn(
    BuildContext context,
    String label,
    int flex,
    String Function(MaterialsBookingRow row) value, {
    int maxLines = 1,
  }) {
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);
    return UniversalListColumn<MaterialsBookingRow>(
      label: label,
      flex: flex,
      hasFilter: true,
      textCursor: true,
      valueOf: value,
      cellBuilder: (context, row) => Text(
        value(row),
        style: cellStyle,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  UniversalListColumn<MaterialsBookingRow> _linkColumn(
    BuildContext context,
    String label,
    int flex,
    String Function(MaterialsBookingRow row) value, {
    required Color? Function(MaterialsBookingRow row) linkColor,
    void Function(MaterialsBookingRow row)? onCellTap,
  }) {
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);
    return UniversalListColumn<MaterialsBookingRow>(
      label: label,
      flex: flex,
      hasFilter: true,
      textCursor: true,
      valueOf: value,
      cellBuilder: (context, row) {
        final text = value(row);
        final color = linkColor(row);
        if (color == null || text == '-') {
          return Text(
            text,
            style: cellStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );
        }
        final textWidget = Text(
          text,
          style: cellStyle.copyWith(
            color: color,
            decoration: TextDecoration.underline,
            decorationColor: color,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
        if (onCellTap != null && row.bookingId == 'Booked-04') {
          return InkWell(
            onTap: () => onCellTap(row),
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: textWidget,
            ),
          );
        }
        return textWidget;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tableWidth = constraints.maxWidth > _minTableWidth
              ? constraints.maxWidth
              : _minTableWidth;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: tableWidth,
              child: UniversalTableWidget<MaterialsBookingRow>(
                pageKey: 'materials_booking',
                rows: rows,
                allRows: allRows,
                pager: pager,
                rowHeight: rowHeight,
                headerHeight: headerHeight,
                autoRowHeight: true,
                onRowTap: onRowTap,
                columns: [
                  UniversalListColumn<MaterialsBookingRow>.serial(
                    flex: 3,
                    cell: (context, text) => Center(
                      child: Text(
                        text,
                        style: cellStyle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  _linkColumn(
                    context,
                    'Booking ID',
                    8,
                    (r) => r.bookingId,
                    onCellTap: onBooked04Tap,
                    linkColor: (r) {
                      if (r.bookingId == '-') return null;
                      if (r.status ==
                          MaterialsBookingStatus.supplierRejected) {
                        return _redLink;
                      }
                      return r.bookingIdIsGreen
                          ? _greenLink
                          : AppColors.primary;
                    },
                  ),
                  _textColumn(context, 'Buyer', 8, (r) => r.buyer),
                  _textColumn(context, 'Style', 6, (r) => r.style),
                  _linkColumn(
                    context,
                    'CS Number',
                    7,
                    (r) => r.csNumber,
                    linkColor: (r) {
                      if (r.csPlainText) return null;
                      if (r.status ==
                          MaterialsBookingStatus.supplierRejected) {
                        return _redLink;
                      }
                      return AppColors.primary;
                    },
                  ),
                  _linkColumn(
                    context,
                    'USN Number',
                    8,
                    (r) => r.usnNumber,
                    linkColor: (r) {
                      if (r.usnPlainText) return null;
                      if (r.status ==
                          MaterialsBookingStatus.supplierRejected) {
                        return _redLink;
                      }
                      return AppColors.primary;
                    },
                  ),
                  _linkColumn(
                    context,
                    'Item Name',
                    9,
                    (r) => r.itemName,
                    linkColor: (r) =>
                        r.itemName == '10' ? AppColors.primary : null,
                  ),
                  _textColumn(context, 'Source', 8, (r) => r.source),
                  _linkColumn(
                    context,
                    'Approved Supplier',
                    10,
                    (r) => r.approvedSupplier,
                    linkColor: (r) =>
                        r.approvedSupplier == '02' ? AppColors.primary : null,
                  ),
                  _textColumn(
                    context,
                    'Approved Price',
                    6,
                    (r) => r.approvedPrice,
                  ),
                  _textColumn(
                    context,
                    'Required QTY',
                    7,
                    (r) => r.requiredQty,
                  ),
                  UniversalListColumn<MaterialsBookingRow>(
                    label: 'Balance QTY',
                    flex: 8,
                    hasFilter: true,
                    textCursor: true,
                    valueOf: (r) => r.balanceDisplay,
                    cellBuilder: (context, row) => _BalanceQtyCell(row: row),
                  ),
                  UniversalListColumn<MaterialsBookingRow>(
                    label: 'Status',
                    flex: 12,
                    hasFilter: true,
                    valueOf: (r) => r.statusLabel,
                    cellBuilder: (context, row) => _StatusCell(row: row),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BalanceQtyCell extends StatelessWidget {
  final MaterialsBookingRow row;

  const _BalanceQtyCell({required this.row});

  @override
  Widget build(BuildContext context) {
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);
    return Row(
      children: [
        Expanded(
          child: Text(
            row.balanceQty,
            style: cellStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Container(
          width: 1,
          height: 14,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          color: AppColors.border,
        ),
        Text(
          row.balancePercent,
          style: cellStyle,
          maxLines: 1,
        ),
      ],
    );
  }
}

class _StatusCell extends StatelessWidget {
  final MaterialsBookingRow row;

  const _StatusCell({required this.row});

  Color get _statusColor {
    switch (row.status) {
      case MaterialsBookingStatus.waitingForBooking:
        return const Color(0xFFD97706);
      case MaterialsBookingStatus.booked:
      case MaterialsBookingStatus.partiallyBooked:
        return const Color(0xFF0F766E);
      case MaterialsBookingStatus.waitingSupplier:
        return const Color(0xFF6B7280);
      case MaterialsBookingStatus.supplierRejected:
        return const Color(0xFFDC2626);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);
    final color = _statusColor;

    return Align(
      alignment: Alignment.centerRight,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  row.statusLabel,
                  style: cellStyle.copyWith(
                    color: color,
                    fontWeight: FontWeight.w500,
                    height: 1.15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (row.statusDate != null) ...[
            const SizedBox(height: 2),
            Text(
              row.statusDate!,
              style: cellStyle.copyWith(
                fontSize: (cellStyle.fontSize ?? 12) - 1,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w400,
                height: 1.15,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

class _BookedInfoDialog extends StatefulWidget {
  final String itemName;
  final ValueChanged<String> onBookingIdTap;

  const _BookedInfoDialog({
    required this.itemName,
    required this.onBookingIdTap,
  });

  @override
  State<_BookedInfoDialog> createState() => _BookedInfoDialogState();
}

class _BookedInfoDialogState extends State<_BookedInfoDialog> {
  final ScrollController _hScrollController = ScrollController();

  @override
  void dispose() {
    _hScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final dialogWidth = (screenWidth * 0.78).clamp(320.0, 960.0);
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);
    final boldStyle = cellStyle.copyWith(fontWeight: FontWeight.w600);

    const flexes = <int>[3, 8, 12, 7, 7, 8, 8, 7];
    const minTableWidth = 760.0;

    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: SizedBox(
        width: dialogWidth,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${widget.itemName} Booking Info.',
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
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final tableWidth = constraints.maxWidth > minTableWidth
                        ? constraints.maxWidth
                        : minTableWidth;
                    return Scrollbar(
                      controller: _hScrollController,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _hScrollController,
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: tableWidth,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              UniversalTableWidget<BookedSubBookingItem>(
                                pageKey: 'booked_04_info_dialog',
                                rows: MockMaterialsBookingData.booked04Items,
                                allRows: MockMaterialsBookingData.booked04Items,
                                rowHeight: 42,
                                headerHeight: 40,
                                columns: [
                                  UniversalListColumn<BookedSubBookingItem>
                                      .serial(
                                    flex: flexes[0],
                                    cell: (context, text) => Center(
                                      child: Text(text, style: cellStyle),
                                    ),
                                  ),
                                  UniversalListColumn<BookedSubBookingItem>(
                                    label: 'Booking ID',
                                    flex: flexes[1],
                                    hasFilter: false,
                                    valueOf: (r) => r.bookingId,
                                    cellBuilder: (context, row) => InkWell(
                                      onTap: () =>
                                          widget.onBookingIdTap(row.bookingId),
                                      child: Text(
                                        row.bookingId,
                                        style: cellStyle.copyWith(
                                          color: AppColors.primary,
                                          decoration: TextDecoration.underline,
                                          decorationColor: AppColors.primary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  UniversalListColumn<BookedSubBookingItem>(
                                    label: 'Supplier Name',
                                    flex: flexes[2],
                                    hasFilter: false,
                                    valueOf: (r) => r.supplierName,
                                    cellBuilder: (context, row) => Text(
                                      row.supplierName,
                                      style: cellStyle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  UniversalListColumn<BookedSubBookingItem>(
                                    label: 'Booking QTY',
                                    flex: flexes[3],
                                    hasFilter: false,
                                    valueOf: (r) => r.bookingQty,
                                    cellBuilder: (context, row) => Text(
                                      row.bookingQty,
                                      style: cellStyle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  UniversalListColumn<BookedSubBookingItem>(
                                    label: 'Unit Price',
                                    flex: flexes[4],
                                    hasFilter: false,
                                    valueOf: (r) => r.unitPrice,
                                    cellBuilder: (context, row) => Text(
                                      row.unitPrice,
                                      style: cellStyle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  UniversalListColumn<BookedSubBookingItem>(
                                    label: 'Total Value',
                                    flex: flexes[5],
                                    hasFilter: false,
                                    valueOf: (r) => r.totalValue,
                                    cellBuilder: (context, row) => Text(
                                      row.totalValue,
                                      style: cellStyle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  UniversalListColumn<BookedSubBookingItem>(
                                    label: 'Delivery Date',
                                    flex: flexes[6],
                                    hasFilter: false,
                                    valueOf: (r) => r.deliveryDate,
                                    cellBuilder: (context, row) => Text(
                                      row.deliveryDate,
                                      style: cellStyle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  UniversalListColumn<BookedSubBookingItem>(
                                    label: 'Delivery Location',
                                    flex: flexes[7],
                                    hasFilter: false,
                                    valueOf: (r) => r.deliveryLocation,
                                    cellBuilder: (context, row) => Text(
                                      row.deliveryLocation,
                                      style: cellStyle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                height: 40,
                                color: const Color(0xFFF3F4F6),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: flexes[0] + flexes[1] + flexes[2],
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: Text('Total', style: boldStyle),
                                      ),
                                    ),
                                    Expanded(
                                      flex: flexes[3],
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        child: Text(
                                          MockMaterialsBookingData
                                              .booked04TotalQty,
                                          style: boldStyle,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: flexes[4],
                                      child: const SizedBox.shrink(),
                                    ),
                                    Expanded(
                                      flex: flexes[5],
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        child: Text(
                                          MockMaterialsBookingData
                                              .booked04TotalValue,
                                          style: boldStyle,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: flexes[6] + flexes[7],
                                      child: const SizedBox.shrink(),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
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
}
