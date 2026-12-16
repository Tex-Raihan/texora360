import 'package:flutter/material.dart';
import '../../../../model/order_projection/order_projection_model.dart';
import '../../../../model/order_projection/order_projection_summary_model.dart';
import '../../../../model/status/statusmap.dart';
import '../../../../services/fetchapi.dart';
import '../../../../services/version_conflict.dart';
import '../../../../widgets/version_conflict_popup.dart';
import '../../../../services/table_filter_store.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/pagination_widget.dart';
import '../../../../widgets/search_widget.dart';
import '../../../../utility/table_values.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../order_projection_page.dart';

// ═══════════════════════════════════════════════════════════════════
// Action column is hidden on this page. minWidths are tightened (vs.
// the shared projection columns) so the remaining columns reliably
// fit-flex and stretch to fill the table width instead of falling
// back to horizontal scrolling.
// ═══════════════════════════════════════════════════════════════════
final List<ForecastTableColumn> _droppedOrdersTableColumns = [
  const ForecastTableColumn(
    label: 'Projection\nNumber',
    flex: 24,
    minWidth: 100,
  ),
  const ForecastTableColumn(label: 'Buyer', flex: 22, minWidth: 90),
  const ForecastTableColumn(label: 'Brand', flex: 14, minWidth: 60),
  const ForecastTableColumn(label: 'Style', flex: 16, minWidth: 65),
  const ForecastTableColumn(label: 'Product', flex: 18, minWidth: 70),
  const ForecastTableColumn(label: 'Item Description', flex: 30, minWidth: 100),
  const ForecastTableColumn(label: 'Order Status', flex: 28, minWidth: 90),
  const ForecastTableColumn(label: 'Order\nQTY', flex: 18, minWidth: 70),
  const ForecastTableColumn(label: 'Production\nMonth', flex: 18, minWidth: 80),
  const ForecastTableColumn(label: 'Ship\nDate', flex: 20, minWidth: 80),
  const ForecastTableColumn(label: 'FOB', flex: 13, minWidth: 55),
  const ForecastTableColumn(label: 'CM', flex: 13, minWidth: 55),
  const ForecastTableColumn(label: 'SMV', flex: 11, minWidth: 45),
  const ForecastTableColumn(label: 'EPM', flex: 13, minWidth: 55),
  const ForecastTableColumn(label: 'Productivity', flex: 22, minWidth: 80),
  const ForecastTableColumn(label: 'Machine\nEarning', flex: 16, minWidth: 65),
];

final List<ForecastTableColumn> _droppedOrdersTableColumnsLaptop = [
  const ForecastTableColumn(
    label: 'Projection\nNumber',
    flex: 22,
    minWidth: 60,
  ),
  const ForecastTableColumn(label: 'Buyer', flex: 20, minWidth: 55),
  const ForecastTableColumn(label: 'Brand', flex: 12, minWidth: 38),
  const ForecastTableColumn(label: 'Style', flex: 14, minWidth: 42),
  const ForecastTableColumn(label: 'Product', flex: 16, minWidth: 46),
  const ForecastTableColumn(label: 'Item Description', flex: 26, minWidth: 65),
  const ForecastTableColumn(label: 'Order Status', flex: 24, minWidth: 60),
  const ForecastTableColumn(label: 'Order\nQTY', flex: 15, minWidth: 46),
  const ForecastTableColumn(label: 'Production\nMonth', flex: 16, minWidth: 50),
  const ForecastTableColumn(label: 'Ship\nDate', flex: 16, minWidth: 50),
  const ForecastTableColumn(label: 'FOB', flex: 11, minWidth: 38),
  const ForecastTableColumn(label: 'CM', flex: 11, minWidth: 38),
  const ForecastTableColumn(label: 'SMV', flex: 10, minWidth: 34),
  const ForecastTableColumn(label: 'EPM', flex: 11, minWidth: 38),
  const ForecastTableColumn(label: 'Productivity', flex: 18, minWidth: 50),
  const ForecastTableColumn(label: 'Machine\nEarning', flex: 14, minWidth: 44),
];

class DroppedOrdersPage extends StatefulWidget {
  const DroppedOrdersPage({super.key});

  @override
  State<DroppedOrdersPage> createState() => _DroppedOrdersPageState();
}

class _DroppedOrdersPageState extends State<DroppedOrdersPage> {
  static const _pageSize = 10;
  static const _pageKey = 'dropped_orders';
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
  late Map<int, Set<String>> _activeFilters;
  int? _sortColumn;
  bool _sortAscending = true;

  @override
  void initState() {
    super.initState();
    _activeFilters = Map.of(TableFilterStore.getFilters(_pageKey));
    final sort = TableFilterStore.getSort(_pageKey);
    _sortColumn = sort.columnIndex;
    _sortAscending = sort.ascending;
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
    final rows = _rows.where((row) {
      final matchesColumnFilters = _activeFilters.entries.every(
        (entry) => entry.value.contains(_columnValue(row, entry.key)),
      );
      return matchesColumnFilters && _matchesTop(row);
    }).toList();

    final sortColumn = _sortColumn;
    if (sortColumn != null) {
      rows.sort((a, b) {
        // Numbers and dates by value, text naturally.
        final comparison = compareTableValues(
          _columnValue(a, sortColumn),
          _columnValue(b, sortColumn),
        );
        return _sortAscending ? comparison : -comparison;
      });
    }
    return rows;
  }

  /// Whether [row] passes the search box and the top filters — everything
  /// but the column filters.
  bool _matchesTop(OrderProjectionSummary row) {
    final query = _searchQuery.trim().toLowerCase();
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
  }

  String _columnValue(OrderProjectionSummary row, int column) {
    return switch (column) {
      0 => row.projectionNumber,
      1 => row.buyerName,
      2 => row.brand,
      3 => row.style,
      4 => row.product,
      5 => row.itemDescription,
      6 => _actionLabel(row),
      7 => '${row.orderQty} PCs',
      8 => _formatDate(row.pcdDate),
      9 => _formatDate(row.deliveryDate),
      10 => _formatNumber(row.fob),
      11 => _formatNumber(row.cm),
      12 => _formatNumber(row.smv),
      13 => _formatNumber(row.epm),
      14 => row.productivity.toString(),
      15 => _formatNumber(row.machineEarning),
      _ => '',
    };
  }

  /// Column [column]'s filter values: only what the search, the top filters
  /// and the other column filters leave (cascading, like Excel).
  List<String> _distinctColumnValues(int column) =>
      cascadingValues<OrderProjectionSummary>(
        rows: _rows.where(_matchesTop),
        activeFilters: _activeFilters,
        valueOf: _columnValue,
        column: column,
      );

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

  /// "Clear filters": the top filters, and the table's column filters and
  /// sort too.
  void _clearFilters() {
    setState(() {
      _factory = null;
      _buyer = null;
      _brand = null;
      _style = null;
      _product = null;
      _orderStatus = null;
      _date = null;
      _activeFilters = {};
      _sortColumn = null;
      _sortAscending = true;
      _currentPage = 1;
    });
    TableFilterStore.clearTable(_pageKey);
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
                  const HeaderTitle(title: 'Dropped Orders'),
                  const Spacer(),
                  _AbortedOrdersHeaderActions(
                    onSearchChanged: (query) => setState(() {
                      _searchQuery = query;
                      _currentPage = 1;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Breadcrumb(
                crumbs: ['Dashboard', 'Order Projection', 'Dropped Orders'],
                routes: ['/dev/dashboard', '/dev/order-projection'],
              ),
              const SizedBox(height: 20),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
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
                      Expanded(child: _buildTable(rows)),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: PaginationWidget(
                            currentPage: _currentPage,
                            totalPages: _totalPages,
                            onPageChanged: (page) =>
                                setState(() => _currentPage = page),
                          ),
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

  Widget _buildTable(List<OrderProjectionSummary> rows) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Failed to load dropped orders'),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadRows, child: const Text('Retry')),
          ],
        ),
      );
    }
    // A column filter that leaves nothing keeps the table: its header (and
    // filter icons) stays, with "No rows match the filters".
    if (rows.isEmpty && _activeFilters.isEmpty) {
      return const Center(child: Text('No dropped orders found'));
    }
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final columns = isLaptop
        ? _droppedOrdersTableColumnsLaptop
        : _droppedOrdersTableColumns;
    final filterValues = <int, List<String>>{
      for (var column = 0; column < columns.length; column++)
        column: _distinctColumnValues(column),
    };

    return SizedBox(
      width: double.infinity,
      child: ForecastTableWidget(
        columns: columns,
        rows: rows.map(_buildRowCells).toList(),
        pinHeader: true,
        showOuterBorder: false,
        showLeftBorder: false,
        horizontalPadding: isLaptop ? 8 : 20,
        filterValues: filterValues,
        activeFilters: _activeFilters,
        onFilterApply: (column, values) {
          setState(() {
            _activeFilters = {..._activeFilters, column: values};
            _currentPage = 1;
          });
          TableFilterStore.setFilters(_pageKey, _activeFilters);
        },
        onFilterClear: (column) {
          setState(() {
            _activeFilters = {..._activeFilters}..remove(column);
            _currentPage = 1;
          });
          TableFilterStore.setFilters(_pageKey, _activeFilters);
        },
        onSort: (column, ascending) {
          setState(() {
            _sortColumn = column;
            _sortAscending = ascending;
          });
          TableFilterStore.setSort(_pageKey, column, ascending);
        },
      ),
    );
  }

  List<Widget> _buildRowCells(OrderProjectionSummary row) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final style = AppTextStyles.forecastTableCell.copyWith(
      color: const Color(0xFF3E3E3E),
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w600,
      height: 1.2,
      letterSpacing: 0,
    );
    Widget text(String value) =>
        Text(value, style: style, textAlign: TextAlign.center);
    final actionLabel = _actionLabel(row);
    final isConfirm = actionLabel == 'Confirm';
    Widget scaleForLaptop(Widget child) => isLaptop
        ? Transform.scale(
            scale: 0.85,
            alignment: Alignment.center,
            child: child,
          )
        : child;

    return [
      text(row.projectionNumber),
      text(row.buyerName),
      text(row.brand),
      text(row.style),
      text(row.product),
      text(row.itemDescription),
      scaleForLaptop(_buildStatusCell(row, actionLabel, isConfirm)),
      text('${row.orderQty} PCs'),
      text(_formatDate(row.pcdDate)),
      text(_formatDate(row.deliveryDate)),
      text(_formatNumber(row.fob)),
      text(_formatNumber(row.cm)),
      text(_formatNumber(row.smv)),
      text(_formatNumber(row.epm)),
      text(row.productivity.toString()),
      text(_formatNumber(row.machineEarning)),
    ];
  }

  String _formatDate(String value) =>
      value.length >= 10 ? value.substring(0, 10) : value;
  String _formatNumber(num value) =>
      value.toStringAsFixed(2).replaceFirst(RegExp(r'\.00$'), '');

  String _actionLabel(OrderProjectionSummary row) {
    final label = orderProjectionActionLabel(row.actionStatus);
    if (label.isNotEmpty) return label;
    return row.orderStatus == OrderProjectionStatus.dropped
        ? 'Cancel'
        : row.actionStatus;
  }

  Widget _buildStatusCell(
    OrderProjectionSummary row,
    String actionLabel,
    bool isConfirm,
  ) {
    return PopupMenuButton<String>(
      tooltip: 'Change action status',
      initialValue: actionLabel,
      position: PopupMenuPosition.under,
      onSelected: (label) => _changeActionStatus(row, label),
      itemBuilder: (context) => const ['Confirm', 'Cancel']
          .map(
            (label) => PopupMenuItem<String>(value: label, child: Text(label)),
          )
          .toList(),
      child: ForecastStatusPill(
        label: actionLabel,
        bgColor: isConfirm ? const Color(0xFFE3F4F3) : const Color(0xFFFDE7E7),
        textColor: isConfirm
            ? const Color(0xFF008F86)
            : const Color(0xFFF04444),
      ),
    );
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

class _AbortedOrdersHeaderActions extends StatelessWidget {
  final ValueChanged<String>? onSearchChanged;
  const _AbortedOrdersHeaderActions({this.onSearchChanged});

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
        _HeaderIconButton(
          assetPath: 'assets/icons/notification.png',
          onTap: () {},
          isLaptop: isLaptop,
        ),
        SizedBox(width: isLaptop ? 6 : 8),
        _HeaderIconButton(
          assetPath: 'assets/icons/message.png',
          onTap: () {},
          isLaptop: isLaptop,
        ),
      ],
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final String assetPath;
  final VoidCallback onTap;
  final bool isLaptop;

  const _HeaderIconButton({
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
