import 'package:flutter/material.dart';
import '../../../../model/order_projection/order_projection_model.dart';
import '../../../../model/order_projection/order_projection_summary_model.dart';
import '../../../../model/status/statusmap.dart';
import '../../../../services/fetchapi.dart';
import '../../../../services/table_filter_store.dart';
import '../../../../services/version_conflict.dart';
import '../../../../widgets/version_conflict_popup.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/search_widget.dart';
import '../../../../widgets/selecting_and_copying_text.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../order_projection_page.dart';

// ═══════════════════════════════════════════════════════════════════
// Projection History table columns (Figma). SL first, no Action column.
// minWidths are kept tight so the columns fit-flex and stretch to fill
// the table instead of falling back to horizontal scrolling.
// ═══════════════════════════════════════════════════════════════════
const List<ForecastTableColumn> _historyTableColumns = [
  ForecastTableColumn(label: 'SL', flex: 10, minWidth: 40),
  ForecastTableColumn(label: 'Projection\nNumber', flex: 18, minWidth: 92),
  ForecastTableColumn(label: 'Buyer', flex: 38, minWidth: 110),
  ForecastTableColumn(label: 'Brand', flex: 14, minWidth: 60),
  ForecastTableColumn(label: 'Style', flex: 24, minWidth: 115),
  ForecastTableColumn(label: 'Product', flex: 24, minWidth: 80),
  ForecastTableColumn(label: 'Item Description', flex: 38, minWidth: 120),
  ForecastTableColumn(label: 'Order Status', flex: 23, minWidth: 116),
  ForecastTableColumn(label: 'Order\nQTY', flex: 18, minWidth: 96),
  ForecastTableColumn(label: 'Ship\nMonth', flex: 18, minWidth: 90),
  ForecastTableColumn(label: 'Production\nMonth', flex: 18, minWidth: 90),
  ForecastTableColumn(label: 'FOB', flex: 12, minWidth: 64),
  ForecastTableColumn(label: 'CM', flex: 12, minWidth: 64),
  ForecastTableColumn(label: 'SMV', flex: 10, minWidth: 52),
  ForecastTableColumn(label: 'EPM', flex: 12, minWidth: 64),
  ForecastTableColumn(label: 'Productivity', flex: 18, minWidth: 96),
  ForecastTableColumn(label: 'Machine\nEarning', flex: 13, minWidth: 74),
];

const List<ForecastTableColumn> _historyTableColumnsLaptop = [
  ForecastTableColumn(label: 'SL', flex: 8, minWidth: 28),
  ForecastTableColumn(label: 'Projection\nNumber', flex: 22, minWidth: 70),
  ForecastTableColumn(label: 'Buyer', flex: 20, minWidth: 65),
  ForecastTableColumn(label: 'Brand', flex: 12, minWidth: 45),
  ForecastTableColumn(label: 'Style', flex: 18, minWidth: 75),
  ForecastTableColumn(label: 'Product', flex: 16, minWidth: 55),
  ForecastTableColumn(label: 'Item Description', flex: 26, minWidth: 85),
  ForecastTableColumn(label: 'Order Status', flex: 24, minWidth: 92),
  ForecastTableColumn(label: 'Order\nQTY', flex: 15, minWidth: 55),
  ForecastTableColumn(label: 'Ship\nMonth', flex: 16, minWidth: 62),
  ForecastTableColumn(label: 'Production\nMonth', flex: 16, minWidth: 62),
  ForecastTableColumn(label: 'FOB', flex: 11, minWidth: 45),
  ForecastTableColumn(label: 'CM', flex: 11, minWidth: 45),
  ForecastTableColumn(label: 'SMV', flex: 10, minWidth: 40),
  ForecastTableColumn(label: 'EPM', flex: 11, minWidth: 45),
  ForecastTableColumn(label: 'Productivity', flex: 18, minWidth: 62),
  ForecastTableColumn(label: 'Machine\nEarning', flex: 14, minWidth: 55),
];

class ProjectionHistoryPage extends StatefulWidget {
  const ProjectionHistoryPage({super.key});

  @override
  State<ProjectionHistoryPage> createState() => _ProjectionHistoryPageState();
}

class _ProjectionHistoryPageState extends State<ProjectionHistoryPage> {
  static const _pageSize = 20;
  static const _months = [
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

  final FetchApi _fetchApi = FetchApi();
  List<OrderProjectionSummary> _rows = const [];
  String _searchQuery = '';
  String? _factory;
  String? _buyer;
  String? _brand;
  String? _style;
  String? _product;
  String? _orderStatus;
  DateTime? _date;
  int _currentPage = 1;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadRows();
  }

  @override
  void dispose() {
    _fetchApi.close();
    super.dispose();
  }

  Future<void> _loadRows() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final rows = await _fetchApi.fetchAllOrderProjectionSummaries();
      if (!mounted) return;
      setState(() {
        _rows = rows
            .where(
              (row) =>
                  row.isCancelled ||
                  row.orderStatus == OrderProjectionStatus.dropped,
            )
            .toList();
        _currentPage = 1;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  List<OrderProjectionSummary> get _filteredRows {
    final query = _searchQuery.trim().toLowerCase();
    return _rows.where((row) {
      final matchesSearch =
          query.isEmpty ||
          [
            row.projectionNumber,
            row.buyerName,
            row.brand,
            row.style,
            row.product,
            row.itemDescription,
            row.factory,
            _actionLabel(row),
            row.orderQty.toString(),
            row.pcdDate,
            row.deliveryDate,
            row.fob.toString(),
            row.cm.toString(),
            row.smv.toString(),
            row.epm.toString(),
            row.productivity.toString(),
            row.machineEarning.toString(),
          ].any((value) => value.toLowerCase().contains(query));
      final matchesDate =
          _date == null ||
          _sameDate(row.pcdDate, _date!) ||
          _sameDate(row.deliveryDate, _date!);
      return matchesSearch &&
          (_factory == null || row.factory == _factory) &&
          (_buyer == null || row.buyerName == _buyer) &&
          (_brand == null || row.brand == _brand) &&
          (_style == null || row.style == _style) &&
          (_product == null || row.product == _product) &&
          (_orderStatus == null || _actionLabel(row) == _orderStatus) &&
          matchesDate;
    }).toList();
  }

  List<OrderProjectionSummary> get _pageRows {
    final rows = _filteredRows;
    final start = (_currentPage - 1) * _pageSize;
    if (start >= rows.length) return const [];
    return rows.sublist(start, (start + _pageSize).clamp(0, rows.length));
  }

  int get _totalPages {
    final count = _filteredRows.length;
    return count == 0 ? 1 : (count / _pageSize).ceil();
  }

  bool _sameDate(String value, DateTime date) {
    final parsed = DateTime.tryParse(value);
    return parsed != null &&
        parsed.year == date.year &&
        parsed.month == date.month &&
        parsed.day == date.day;
  }

  List<String> _options(String Function(OrderProjectionSummary) value) =>
      _rows.map(value).where((item) => item.trim().isNotEmpty).toSet().toList()
        ..sort();

  void _setFilter(ValueChanged<String?> setter, String? value) {
    setState(() {
      setter(value);
      _currentPage = 1;
    });
  }

  void _clearFilters() {
    setState(() {
      _factory = null;
      _buyer = null;
      _brand = null;
      _style = null;
      _product = null;
      _orderStatus = null;
      _date = null;
      _currentPage = 1;
    });
    // The table's column filters and sort too.
    TableFilterStore.clearTable('projection_history');
  }

  @override
  Widget build(BuildContext context) {
    final rows = _pageRows;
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
              Row(
                children: [
                  const HeaderTitle(title: 'Projection History'),
                  const Spacer(),
                  _HistoryHeaderActions(
                    onSearchChanged: (query) => setState(() {
                      _searchQuery = query;
                      _currentPage = 1;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Breadcrumb(
                crumbs: ['Dashboard', 'Order Projection', 'Projection History'],
                routes: ['/dev/dashboard', '/dev/order-projection'],
              ),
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
                        spreadRadius: 0,
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                        child: ProjectionFiltersRow(
                          factoryOptions: _options((row) => row.factory),
                          buyerOptions: _options((row) => row.buyerName),
                          brandOptions: _options((row) => row.brand),
                          styleOptions: _options((row) => row.style),
                          productOptions: _options((row) => row.product),
                          orderStatusOptions: _options(_actionLabel),
                          selectedFactory: _factory,
                          selectedBuyer: _buyer,
                          selectedBrand: _brand,
                          selectedStyle: _style,
                          selectedProduct: _product,
                          selectedOrderStatus: _orderStatus,
                          selectedDate: _date,
                          onFactoryChanged: (value) =>
                              _setFilter((value) => _factory = value, value),
                          onBuyerChanged: (value) =>
                              _setFilter((value) => _buyer = value, value),
                          onBrandChanged: (value) =>
                              _setFilter((value) => _brand = value, value),
                          onStyleChanged: (value) =>
                              _setFilter((value) => _style = value, value),
                          onProductChanged: (value) =>
                              _setFilter((value) => _product = value, value),
                          onOrderStatusChanged: (value) => _setFilter(
                            (value) => _orderStatus = value,
                            value,
                          ),
                          onDateChanged: (value) => setState(() {
                            _date = value;
                            _currentPage = 1;
                          }),
                          onClear: _clearFilters,
                        ),
                      ),
                      // The table draws the pager (TablePager).
                      Expanded(child: _buildTable(rows)),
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

  Widget _buildTable(List<OrderProjectionSummary> rows) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Failed to load projection history'),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadRows, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (rows.isEmpty) {
      return const Center(child: Text('No projection history found'));
    }
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // Same as Order Projection: Align (top) lets the bordered table hug its
    // rows when the page has few of them.
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: isLaptop ? 8 : 16),
        child: OrderProjectionTableWidget<OrderProjectionSummary>(
          pageKey: 'projection_history',
          columns: _buildTableColumns(isLaptop, rows),
          rows: rows,
          // Column filters cover every projection, and the table draws the
          // pager (paging a filtered result itself).
          allRows: _filteredRows,
          pager: TablePager(
            page: _currentPage,
            pageCount: _totalPages,
            onPageChanged: (page) => setState(() => _currentPage = page),
            pageSize: _pageSize,
          ),
          showOuterBorder: true,
          pinHeader: true,
          showLeftBorder: false,
        ),
      ),
    );
  }

  List<OrderProjectionColumn<OrderProjectionSummary>> _buildTableColumns(
    bool isLaptop,
    List<OrderProjectionSummary> pageRows,
  ) {
    final specs = isLaptop ? _historyTableColumnsLaptop : _historyTableColumns;
    // Each column's text, for its filter and sort (B5); null for SL.
    // Indexes match [cells].
    final values = <String Function(OrderProjectionSummary)?>[
      null, // SL
      (row) => row.projectionNumber,
      (row) => row.buyerName,
      (row) => row.brand,
      (row) => row.style,
      (row) => row.product,
      (row) => row.itemDescription,
      (row) => _actionLabel(row), // what the status pill shows
      (row) => '${_formatInteger(row.orderQty)} PCs',
      (row) => _formatMonth(row.deliveryDate),
      (row) => _formatMonth(row.pcdDate),
      (row) => _formatMoney(row.fob),
      (row) => _formatMoney(row.cm),
      (row) => _formatDecimal(row.smv),
      (row) => _formatMoney(row.epm),
      (row) => _formatInteger(row.productivity),
      (row) => _formatMoney(row.machineEarning),
    ];
    final cells = <Widget Function(BuildContext, OrderProjectionSummary)>[
      // SL: numbered by the table (OrderProjectionColumn.serial).
      (context, row) => const SizedBox.shrink(),
      (context, row) => _projectionLink(row),
      (context, row) => _cell(context, row.buyerName),
      (context, row) => _cell(context, row.brand),
      (context, row) => _HistoryStyleCell(text: row.style),
      (context, row) => _cell(context, row.product),
      (context, row) => _cell(context, row.itemDescription),
      (context, row) => _statusCell(context, row),
      (context, row) => _cell(context, '${_formatInteger(row.orderQty)} PCs'),
      (context, row) => _cell(context, _formatMonth(row.deliveryDate)),
      (context, row) => _cell(context, _formatMonth(row.pcdDate)),
      (context, row) => _cell(context, _formatMoney(row.fob)),
      (context, row) => _cell(context, _formatMoney(row.cm)),
      (context, row) => _cell(context, _formatDecimal(row.smv)),
      (context, row) => _cell(context, _formatMoney(row.epm)),
      (context, row) => _cell(context, _formatInteger(row.productivity)),
      (context, row) => _cell(context, _formatMoney(row.machineEarning)),
    ];

    return [
      for (var i = 0; i < specs.length; i++)
        if (i == 0)
          // SL: the table numbers the rows, across pages and from 01 for a
          // filtered result. Only SL is centred.
          OrderProjectionColumn<OrderProjectionSummary>.serial(
            spec: specs[i],
            builder: (context, serial) => _cell(
              context,
              serial.toString().padLeft(2, '0'),
              center: true,
            ),
          )
        else
          OrderProjectionColumn<OrderProjectionSummary>(
            spec: specs[i],
            cellBuilder: cells[i],
            valueOf: i < values.length ? values[i] : null,
          ),
    ];
  }

  Widget _cell(BuildContext context, String value, {bool center = false}) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final rowTextStyle = AppTextStyles.forecastTableCell.copyWith(
      color: const Color(0xFF3E3E3E),
      fontSize: isLaptop ? 10 : 14,
      fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
      height: 1.2,
      letterSpacing: 0,
    );
    return SelectableOverflowText(
      value,
      style: rowTextStyle,
      textAlign: center ? TextAlign.center : TextAlign.left,
    );
  }

  /// Projection number in the Figma link style (blue, underlined). History
  /// rows have no detail page to open yet, so it isn't tappable.
  Widget _projectionLink(OrderProjectionSummary row) {
    const linkColor = Color(0xFF2084FF);
    return Text(
      row.projectionNumber,
      style: const TextStyle(
        color: linkColor,
        decoration: TextDecoration.underline,
        decorationColor: linkColor,
      ),
    );
  }

  Widget _statusCell(BuildContext context, OrderProjectionSummary row) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final actionLabel = _actionLabel(row);
    final isConfirm = actionLabel == 'Confirm';

    final pill = PopupMenuButton<String>(
      tooltip: 'Change action status',
      initialValue: actionLabel,
      position: PopupMenuPosition.under,
      onSelected: (label) => _changeActionStatus(row, label),
      itemBuilder: (context) => const ['Confirm', 'Cancel']
          .map(
            (label) => PopupMenuItem<String>(value: label, child: Text(label)),
          )
          .toList(),
      child: _HistoryStatusPill(
        label: actionLabel,
        bgColor: isConfirm ? const Color(0xFFE3F4F3) : const Color(0xFFFDE7E7),
        textColor: isConfirm
            ? const Color(0xFF008F86)
            : const Color(0xFFF04444),
      ),
    );

    return isLaptop
        ? Transform.scale(scale: 0.85, alignment: Alignment.center, child: pill)
        : pill;
  }

  /// `Oct, 2026` — month and year only (Ship Month / Production Month).
  String _formatMonth(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return value.isEmpty ? '—' : value;
    return '${_months[date.month - 1]}, ${date.year}';
  }

  String _formatMoney(double value) => '\$${value.toStringAsFixed(2)}';

  String _formatDecimal(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);

  String _formatInteger(int value) => value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );

  String _actionLabel(OrderProjectionSummary row) {
    final label = orderProjectionActionLabel(row.actionStatus);
    if (label.isNotEmpty) return label;
    return row.orderStatus == OrderProjectionStatus.dropped
        ? 'Cancel'
        : row.actionStatus;
  }

  Future<void> _changeActionStatus(
    OrderProjectionSummary row,
    String label,
  ) async {
    final actionStatus = label == 'Confirm'
        ? orderProjectionConfirmStatus
        : orderProjectionCancelStatus;
    if (row.actionStatus == actionStatus) return;
    try {
      await _fetchApi.patchOrderProjection(row.id, {
        'actionStatus': actionStatus,
      }, version: row.version);
      await _loadRows();
    } on VersionConflictException catch (e) {
      if (!mounted) return;
      await showVersionConflictPopup(context, e);
      if (!mounted) return;
      await _loadRows();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to change status: $error')),
      );
    }
  }
}

/// Style column: small garment thumbnail + the style number. The projection
/// summary has no image field yet, so the placeholder shows; pass [imageUrl]
/// once it does.
class _HistoryStyleCell extends StatelessWidget {
  final String text;
  final String imageUrl;

  const _HistoryStyleCell({required this.text, this.imageUrl = ''});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: 24,
      height: 28,
      decoration: BoxDecoration(
        color: AppColors.tableHeaderBg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Icon(
        Icons.checkroom_outlined,
        size: 16,
        color: AppColors.textSecondary,
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: imageUrl.isEmpty
              ? placeholder
              : Image.network(
                  imageUrl,
                  width: 24,
                  height: 28,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => placeholder,
                ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}

/// Confirm / Cancel pill with a dropdown arrow (Figma: 100×26, flat).
class _HistoryStatusPill extends StatelessWidget {
  final String label;
  final Color bgColor;
  final Color textColor;

  const _HistoryStatusPill({
    required this.label,
    required this.bgColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return Container(
      width: isLaptop ? 90 : 100,
      height: 26,
      padding: const EdgeInsets.only(left: 8, right: 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(2),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                maxLines: 1,
                style: AppTextStyles.statusPillText.copyWith(
                  color: textColor,
                  fontSize: isLaptop ? 10 : 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          Icon(Icons.arrow_drop_down, size: 20, color: textColor),
        ],
      ),
    );
  }
}

class _HistoryHeaderActions extends StatelessWidget {
  final ValueChanged<String>? onSearchChanged;
  const _HistoryHeaderActions({this.onSearchChanged});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        isLaptop
            ? SearchWidget(onChanged: onSearchChanged)
            : SearchWidget(width: 438, onChanged: onSearchChanged),
        SizedBox(width: isLaptop ? 10 : 16),
        _HistoryIconButton(
          assetPath: 'assets/icons/notification.png',
          onTap: () {},
          isLaptop: isLaptop,
        ),
        SizedBox(width: isLaptop ? 6 : 8),
        _HistoryIconButton(
          assetPath: 'assets/icons/message.png',
          onTap: () {},
          isLaptop: isLaptop,
        ),
      ],
    );
  }
}

class _HistoryIconButton extends StatelessWidget {
  final String assetPath;
  final VoidCallback onTap;
  final bool isLaptop;

  const _HistoryIconButton({
    required this.assetPath,
    required this.onTap,
    this.isLaptop = false,
  });

  @override
  Widget build(BuildContext context) {
    final iconSize = isLaptop ? 16.0 : 20.0;

    return InkResponse(
      onTap: onTap,
      radius: 20,
      child: SizedBox(
        width: 36,
        height: 36,
        child: Center(
          child: Image.asset(assetPath, width: iconSize, height: iconSize),
        ),
      ),
    );
  }
}