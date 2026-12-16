import 'package:flutter/material.dart';

import '../../../data/mock_mat_inventory.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/clear_filters_button.dart';
import '../../../widgets/excel_date_filter.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../../../widgets/stat_card_widget.dart';
import '../../../widgets/universal_table_widget.dart';

/// Merchandiser → Mat. Inventory list page.
class MatInventoryPage extends StatefulWidget {
  const MatInventoryPage({super.key});

  @override
  State<MatInventoryPage> createState() => _MatInventoryPageState();
}

class _MatInventoryPageState extends State<MatInventoryPage> {
  static const int _pageSize = 20;

  static const List<BoxShadow> _cardShadow = [
    BoxShadow(
      color: Color(0x0D000000),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedBuyer;
  String? _selectedStyle;
  String? _selectedOrderNo;
  String? _selectedItem;
  String? _selectedSupplier;
  ExcelDateFilterValue? _dateFilter;
  String? _selectedStatus;
  int _currentPage = 1;

  late final List<String> _buyerOptions = _distinctOptions((r) => r.buyer);
  late final List<String> _styleOptions = _distinctOptions((r) => r.style);
  late final List<String> _orderNoOptions = _distinctOptions((r) => r.orderNo);
  late final List<String> _itemOptions = _distinctOptions((r) => r.itemName);
  late final List<String> _supplierOptions =
      _distinctOptions((r) => r.supplier);
  late final List<String> _statusOptions = _distinctOptions((r) => r.status);
  late final List<DateTime> _availableDates = MockMatInventoryData.rows
      .map((r) => dayOf(r.date))
      .toSet()
      .toList()
    ..sort();

  List<String> _distinctOptions(String Function(MatInventoryRow row) field) {
    final values = MockMatInventoryData.rows.map(field).toSet().toList()..sort();
    return ['All', ...values];
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<MatInventoryRow> get _filteredRows {
    final query = _searchQuery.trim().toLowerCase();
    final resolvedDates = _dateFilter?.resolve(_availableDates);

    return MockMatInventoryData.rows.where((row) {
      if (_selectedBuyer != null && row.buyer != _selectedBuyer) return false;
      if (_selectedStyle != null && row.style != _selectedStyle) return false;
      if (_selectedOrderNo != null && row.orderNo != _selectedOrderNo) {
        return false;
      }
      if (_selectedItem != null && row.itemName != _selectedItem) return false;
      if (_selectedSupplier != null && row.supplier != _selectedSupplier) {
        return false;
      }
      if (_selectedStatus != null && row.status != _selectedStatus) {
        return false;
      }
      if (resolvedDates != null &&
          !resolvedDates.days.contains(dayOf(row.date))) {
        return false;
      }
      if (query.isEmpty) return true;

      return row.usnCode.toLowerCase().contains(query) ||
          row.buyer.toLowerCase().contains(query) ||
          row.style.toLowerCase().contains(query) ||
          row.orderNo.toLowerCase().contains(query) ||
          row.itemCategory.toLowerCase().contains(query) ||
          row.itemName.toLowerCase().contains(query) ||
          row.supplier.toLowerCase().contains(query) ||
          row.uom.toLowerCase().contains(query) ||
          row.status.toLowerCase().contains(query);
    }).toList();
  }

  void _clearAllFilters() {
    setState(() {
      _searchController.clear();
      _searchQuery = '';
      _selectedBuyer = null;
      _selectedStyle = null;
      _selectedOrderNo = null;
      _selectedItem = null;
      _selectedSupplier = null;
      _dateFilter = null;
      _selectedStatus = null;
      _currentPage = 1;
    });
  }

  String? _normalizeSelection(String value) => value == 'All' ? null : value;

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
        ? 44.0
        : ((MediaQuery.sizeOf(context).height - 320) / _pageSize)
            .clamp(38.0, 48.0);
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
                  ),
                  SizedBox(height: isMobile ? 12 : 16),
                  _KpiCardsRow(cardShadow: _cardShadow),
                  SizedBox(height: isMobile ? 12 : 16),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                      boxShadow: _cardShadow,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _FilterBar(
                          buyer: _selectedBuyer,
                          style: _selectedStyle,
                          orderNo: _selectedOrderNo,
                          item: _selectedItem,
                          supplier: _selectedSupplier,
                          dateFilter: _dateFilter,
                          status: _selectedStatus,
                          buyerOptions: _buyerOptions,
                          styleOptions: _styleOptions,
                          orderNoOptions: _orderNoOptions,
                          itemOptions: _itemOptions,
                          supplierOptions: _supplierOptions,
                          statusOptions: _statusOptions,
                          availableDates: _availableDates,
                          onBuyerChanged: (v) => setState(() {
                            _selectedBuyer = _normalizeSelection(v);
                            _currentPage = 1;
                          }),
                          onStyleChanged: (v) => setState(() {
                            _selectedStyle = _normalizeSelection(v);
                            _currentPage = 1;
                          }),
                          onOrderNoChanged: (v) => setState(() {
                            _selectedOrderNo = _normalizeSelection(v);
                            _currentPage = 1;
                          }),
                          onItemChanged: (v) => setState(() {
                            _selectedItem = _normalizeSelection(v);
                            _currentPage = 1;
                          }),
                          onSupplierChanged: (v) => setState(() {
                            _selectedSupplier = _normalizeSelection(v);
                            _currentPage = 1;
                          }),
                          onDateChanged: (v) => setState(() {
                            _dateFilter = v;
                            _currentPage = 1;
                          }),
                          onStatusChanged: (v) => setState(() {
                            _selectedStatus = _normalizeSelection(v);
                            _currentPage = 1;
                          }),
                          onClearFilters: _clearAllFilters,
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        _MatInventoryTable(
                          rows: pageRows,
                          allRows: filtered,
                          rowHeight: rowHeight,
                          headerHeight: headerHeight,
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

  const _TopBar({
    required this.searchController,
    required this.onSearchChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final isDesktop = Responsive.isDesktop(context);

    const title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HeaderTitle(title: 'Mat. Inventory', selectable: true),
        Breadcrumb(
          crumbs: ['Dashboard', 'Mat. Inventory'],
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
          searchWidth = (constraints.maxWidth * 0.48).clamp(200.0, 320.0);
        } else if (isDesktop) {
          searchWidth = 400.0;
        } else if (constraints.maxWidth < 1100) {
          searchWidth = 240.0;
        } else {
          searchWidth = 320.0;
        }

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

class _KpiCardsRow extends StatelessWidget {
  final List<BoxShadow> cardShadow;

  const _KpiCardsRow({required this.cardShadow});

  @override
  Widget build(BuildContext context) {
    const summary = MockMatInventoryData.summary;
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final spacing = isLaptop ? 10.0 : 16.0;
    final columns = switch (Responsive.getDeviceType(context)) {
      DeviceType.mobile => 2,
      DeviceType.tablet => 2,
      _ => 4,
    };

    final cards = [
      StatCardWidget(
        label: 'Total Stock Item',
        value: summary.totalStockItem,
        boxShadow: cardShadow,
      ),
      StatCardWidget(
        label: 'Low Stock Item',
        value: summary.lowStockItem,
        boxShadow: cardShadow,
      ),
      StatCardWidget(
        label: 'Total Inventory Value',
        value: summary.totalInventoryValue,
        boxShadow: cardShadow,
      ),
      StatCardWidget(
        label: 'Leftover Stock Value',
        value: summary.leftoverStockValue,
        boxShadow: cardShadow,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final card in cards) SizedBox(width: w, child: card)],
        );
      },
    );
  }
}

class _FilterBar extends StatelessWidget {
  final String? buyer;
  final String? style;
  final String? orderNo;
  final String? item;
  final String? supplier;
  final ExcelDateFilterValue? dateFilter;
  final String? status;

  final List<String> buyerOptions;
  final List<String> styleOptions;
  final List<String> orderNoOptions;
  final List<String> itemOptions;
  final List<String> supplierOptions;
  final List<String> statusOptions;
  final List<DateTime> availableDates;

  final ValueChanged<String> onBuyerChanged;
  final ValueChanged<String> onStyleChanged;
  final ValueChanged<String> onOrderNoChanged;
  final ValueChanged<String> onItemChanged;
  final ValueChanged<String> onSupplierChanged;
  final ValueChanged<ExcelDateFilterValue?> onDateChanged;
  final ValueChanged<String> onStatusChanged;
  final VoidCallback onClearFilters;

  const _FilterBar({
    required this.buyer,
    required this.style,
    required this.orderNo,
    required this.item,
    required this.supplier,
    required this.dateFilter,
    required this.status,
    required this.buyerOptions,
    required this.styleOptions,
    required this.orderNoOptions,
    required this.itemOptions,
    required this.supplierOptions,
    required this.statusOptions,
    required this.availableDates,
    required this.onBuyerChanged,
    required this.onStyleChanged,
    required this.onOrderNoChanged,
    required this.onItemChanged,
    required this.onSupplierChanged,
    required this.onDateChanged,
    required this.onStatusChanged,
    required this.onClearFilters,
  });

  @override
  Widget build(BuildContext context) {
    final isDesktop = Responsive.isDesktop(context);
    final double height = isDesktop ? 36.0 : 32.0;
    final double radius = isDesktop ? 6.0 : 4.0;
    final TextStyle labelStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isDesktop ? 13 : 12,
      color: AppColors.textPrimary,
    );

    Widget dropdown({
      required String hint,
      required String? value,
      required List<String> options,
      required ValueChanged<String> onSelected,
      bool searchable = true,
    }) {
      return FilterDropdownWidget(
        label: value ?? hint,
        options: options,
        onSelected: onSelected,
        searchable: searchable,
        height: height,
        borderRadius: radius,
        backgroundColor: const Color(0xFFF3F4F6),
        borderColor: const Color(0xFFE5E7EB),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        labelStyle: labelStyle,
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 16 : 12,
        vertical: isDesktop ? 12 : 10,
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          dropdown(
            hint: 'Buyer',
            value: buyer,
            options: buyerOptions,
            onSelected: onBuyerChanged,
          ),
          dropdown(
            hint: 'Style',
            value: style,
            options: styleOptions,
            onSelected: onStyleChanged,
          ),
          dropdown(
            hint: 'Order No',
            value: orderNo,
            options: orderNoOptions,
            onSelected: onOrderNoChanged,
          ),
          dropdown(
            hint: 'Item',
            value: item,
            options: itemOptions,
            onSelected: onItemChanged,
          ),
          dropdown(
            hint: 'Supplier',
            value: supplier,
            options: supplierOptions,
            onSelected: onSupplierChanged,
          ),
          ExcelDateFilterButton(
            available: availableDates,
            hasBlanks: false,
            value: dateFilter,
            placeholder: 'Date',
            onChanged: onDateChanged,
            builder: (context, label, active, onPressed) => SecondaryButton(
              label: label,
              icon: Icons.calendar_today_outlined,
              iconLeading: false,
              iconSize: 14,
              height: height,
              borderRadius: radius,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              fontSize: isDesktop ? 13 : 12,
              fontWeight: FontWeight.w500,
              backgroundColor: active
                  ? AppColors.primary.withValues(alpha: 0.08)
                  : const Color(0xFFF3F4F6),
              borderColor:
                  active ? AppColors.primary : const Color(0xFFE5E7EB),
              textColor: active ? AppColors.primary : AppColors.textPrimary,
              outlined: true,
              onPressed: onPressed,
            ),
          ),
          dropdown(
            hint: 'status',
            value: status,
            options: statusOptions,
            onSelected: onStatusChanged,
            searchable: false,
          ),
          ClearFiltersButton(
            onPressed: onClearFilters,
            height: height,
            fontSize: isDesktop ? 13 : 12,
          ),
        ],
      ),
    );
  }
}

class _MatInventoryTable extends StatelessWidget {
  final List<MatInventoryRow> rows;
  final List<MatInventoryRow> allRows;
  final double rowHeight;
  final double headerHeight;
  final TablePager pager;

  const _MatInventoryTable({
    required this.rows,
    required this.allRows,
    required this.rowHeight,
    required this.headerHeight,
    required this.pager,
  });

  static const double _minTableWidth = 1220;

  UniversalListColumn<MatInventoryRow> _textColumn(
    BuildContext context,
    String label,
    int flex,
    String Function(MatInventoryRow row) value, {
    bool hasFilter = true,
  }) {
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);
    return UniversalListColumn<MatInventoryRow>(
      label: label,
      flex: flex,
      hasFilter: hasFilter,
      textCursor: true,
      valueOf: value,
      cellBuilder: (context, row) => Text(
        value(row),
        style: cellStyle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);
    final linkStyle = cellStyle.copyWith(
      color: const Color(0xFF2084FF),
      decoration: TextDecoration.underline,
      decorationColor: const Color(0xFF2084FF),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final tableWidth = constraints.maxWidth > _minTableWidth
            ? constraints.maxWidth
            : _minTableWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: UniversalTableWidget<MatInventoryRow>(
              pageKey: 'mat_inventory',
              rows: rows,
              allRows: allRows,
              pager: pager,
              rowHeight: rowHeight,
              headerHeight: headerHeight,
              columns: [
                UniversalListColumn<MatInventoryRow>.serial(
                  flex: 4,
                  cell: (context, text) => Center(
                    child: Text(
                      text,
                      style: cellStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                UniversalListColumn<MatInventoryRow>(
                  label: 'USN Code',
                  flex: 10,
                  hasFilter: true,
                  textCursor: true,
                  valueOf: (r) => r.usnCode,
                  cellBuilder: (context, row) => Text(
                    row.usnCode,
                    style: linkStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _textColumn(context, 'Buyer', 11, (r) => r.buyer),
                _textColumn(context, 'Style', 10, (r) => r.style),
                _textColumn(
                    context, 'Item category', 9, (r) => r.itemCategory),
                _textColumn(context, 'Item Name', 12, (r) => r.itemName),
                _textColumn(context, 'Supplier', 14, (r) => r.supplier),
                _textColumn(context, 'UOM', 5, (r) => r.uom),
                _textColumn(context, 'Required Qty', 9, (r) => r.requiredQty),
                _textColumn(context, 'Received Qty', 9, (r) => r.receivedQty),
                _textColumn(context, 'Issued Qty', 8, (r) => r.issuedQty),
              ],
            ),
          ),
        );
      },
    );
  }
}
