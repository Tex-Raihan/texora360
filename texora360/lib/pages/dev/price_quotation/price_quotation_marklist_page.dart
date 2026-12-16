import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/row_action_menu.dart';
import '../../../widgets/universal_table_widget.dart';

class _QuotationMakerRow {
  final String quotationNo;
  final int usnCount;
  final int csCount;
  final int itemCount;
  final int buyerCount;
  final int styleCount;

  const _QuotationMakerRow({
    required this.quotationNo,
    required this.usnCount,
    required this.csCount,
    required this.itemCount,
    required this.buyerCount,
    required this.styleCount,
  });
}

// Placeholder rows until the quotation-maker API is available.
final List<_QuotationMakerRow> _mockRows = List.generate(
  100,
  (i) => _QuotationMakerRow(
    quotationNo: 'PQ-${1548879 + i}',
    usnCount: 5 + (i * 7) % 26,
    csCount: 15 + (i * 5) % 36,
    itemCount: 10 + (i * 3) % 30,
    buyerCount: 2 + (i * 4) % 26,
    styleCount: 10 + (i * 11) % 91,
  ),
);

class PriceQuotationMakerListPage extends StatefulWidget {
  const PriceQuotationMakerListPage({super.key});

  @override
  State<PriceQuotationMakerListPage> createState() =>
      _PriceQuotationMakerListPageState();
}

class _PriceQuotationMakerListPageState
    extends State<PriceQuotationMakerListPage> {
  static const _pageSize = 25;

  final List<_QuotationMakerRow> _rows = List.of(_mockRows);
  int _currentPage = 1;

  int get _totalPages => _rows.isEmpty ? 1 : (_rows.length / _pageSize).ceil();

  List<_QuotationMakerRow> get _pageRows {
    final start = (_currentPage - 1) * _pageSize;
    if (start >= _rows.length) return const [];
    return _rows.sublist(start, (start + _pageSize).clamp(0, _rows.length));
  }

  void _onAction(_QuotationMakerRow row, RowAction action) {
    switch (action) {
      case RowAction.edit:
        context.go('/dev/price-quotation-maker-list/details');
      case RowAction.delete:
        setState(() {
          _rows.remove(row);
          if (_currentPage > _totalPages) _currentPage = _totalPages;
        });
      case RowAction.viewPo:
      case RowAction.addPo:
      case RowAction.repeatOrder:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: isLaptop
              ? Responsive.pagePadding(context)
              : const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(isLaptop),
              const SizedBox(height: 20),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x14000000),
                        offset: Offset(0, 1),
                        blurRadius: 20,
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The table draws the pager (TablePager).
                      Expanded(child: _buildTable()),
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

  Widget _buildHeader(bool isLaptop) {
    const crumbs = ['Dashboard', 'Price Quotation Maker List'];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Price Quotation Maker List',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              const Breadcrumb(crumbs: crumbs),
            ],
          )
        : const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Price Quotation Maker List'),
              Breadcrumb(crumbs: crumbs),
            ],
          );

    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        PrimaryButton(
          label: 'Price Quotation maker',
          height: isLaptop ? 37 : 46,
          borderRadius: isLaptop ? 4 : 6,
          padding: EdgeInsets.symmetric(horizontal: isLaptop ? 12 : 20),
          fontSize: isLaptop ? 12 : 16,
          fontWeight: FontWeight.w500,
          expandForText: true,
          onPressed: () => context.go('/dev/price-quotation-maker'),
        ),
        NotificationIconButton(onTap: () {}),
        ChatIconButton(onTap: () {}),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        title,
        const SizedBox(width: 16),
        Expanded(child: actions),
      ],
    );
  }

  Widget _buildTable() {
    // An empty list keeps the table (header and filters) and says why.
    final rows = _pageRows;

    final cellStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontWeight: FontWeight.w500,
      fontSize: 14,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF2F2F2F),
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);

    UniversalListColumn<_QuotationMakerRow> column(
      String label,
      int flex,
      String Function(_QuotationMakerRow row) value,
    ) => UniversalListColumn<_QuotationMakerRow>(
      label: label,
      flex: flex,
      textAlign: TextAlign.center,
      headerStyle: headerStyle,
      // Every data column filters and sorts (B5).
      hasFilter: true,
      valueOf: value,
      cellBuilder: (context, row) => Text(
        value(row),
        style: cellStyle,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    String two(int value) => value.toString().padLeft(2, '0');

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<_QuotationMakerRow>(
        pageKey: 'price_quotation_maker_list',
        rows: rows,
        allRows: _rows,
        emptyText: 'No price quotations found',
        pinHeader: true,
        onRowTap: (_) => context.go('/dev/price-quotation-maker-list/details'),
        // The table draws the pager, and pages a column-filtered result
        // itself.
        pager: TablePager(
          page: _currentPage,
          pageCount: _totalPages,
          onPageChanged: (page) => setState(() => _currentPage = page),
          pageSize: _pageSize,
        ),
        columns: [
          // The table numbers the rows: across pages, and from 1 for a
          // filtered result.
          UniversalListColumn<_QuotationMakerRow>.serial(
            flex: 4,
            headerStyle: headerStyle,
            format: (n) => '$n',
            cell: (context, text) => Text(
              text,
              style: cellStyle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          column('Quotation No', 14, (row) => row.quotationNo),
          column('No. of USN', 14, (row) => '${row.usnCount}'),
          column('No. of CS number', 16, (row) => '${row.csCount}'),
          column('No. of Item', 14, (row) => '${row.itemCount}'),
          column('No. of Buyer', 14, (row) => two(row.buyerCount)),
          column('No. of Style', 14, (row) => '${row.styleCount}'),
          UniversalListColumn<_QuotationMakerRow>(
            label: 'Action',
            flex: 6,
            textAlign: TextAlign.center,
            headerStyle: headerStyle,
            valueOf: (row) => '',
            cellBuilder: (context, row) => RowActionMenuButton(
              showAddPo: false,
              onSelected: (action) => _onAction(row, action),
            ),
          ),
        ],
      ),
    );
  }
}
