import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:go_router/go_router.dart';
import '../../../../model/order_book/order_book_summary_model.dart';
import '../../../../model/status/statusmap.dart';
import '../../../../services/fetchapi.dart';
import '../../../../services/version_conflict.dart';
import '../../../../widgets/version_conflict_popup.dart';
import '../../../../theme/app_colors.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/confirmation_popup.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/pagination_widget.dart';
import '../../../../widgets/row_action_menu.dart';
import '../../../../widgets/search_widget.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/utility/table_values.dart';

const List<ForecastTableColumn> _draftListColumns = [
  ForecastTableColumn(label: 'SL', flex: 3, minWidth: 40),
  ForecastTableColumn(
    label: 'File ID',
    flex: 9,
    minWidth: 100,
    headerAlign: TextAlign.left,
  ),
  ForecastTableColumn(
    label: 'File Name',
    flex: 19,
    minWidth: 150,
    headerAlign: TextAlign.left,
  ),
  ForecastTableColumn(
    label: 'Buyer',
    flex: 19,
    minWidth: 140,
    headerAlign: TextAlign.left,
  ),
  ForecastTableColumn(
    label: 'Style',
    flex: 19,
    minWidth: 160,
    headerAlign: TextAlign.left,
  ),
  ForecastTableColumn(
    label: 'Factory',
    flex: 8,
    minWidth: 80,
    headerAlign: TextAlign.left,
  ),
  ForecastTableColumn(
    label: 'FOB',
    flex: 8,
    minWidth: 70,
    headerAlign: TextAlign.left,
  ),
  ForecastTableColumn(
    label: 'SMV',
    flex: 8,
    minWidth: 60,
    headerAlign: TextAlign.left,
  ),
  ForecastTableColumn(
    label: 'CM',
    flex: 8,
    minWidth: 70,
    headerAlign: TextAlign.left,
  ),
  ForecastTableColumn(label: 'Action', flex: 6, minWidth: 56),
];

/// The Draft List screen, reached from Order Book's "Draft List" button:
/// title/breadcrumb + search header, the draft files table, and pagination.
class DraftListPage extends StatefulWidget {
  const DraftListPage({super.key});

  @override
  State<DraftListPage> createState() => _DraftListPageState();
}

class _DraftListPageState extends State<DraftListPage> {
  static const _pageSize = 20;
  final FetchApi _fetchApi = FetchApi();
  List<OrderBookSummary> _drafts = [];
  String _searchQuery = '';
  int _currentPage = 1;
  bool _isLoading = true;
  String? _error;

  final Map<int, Set<String>> _activeFilters = {};
  int? _sortColumn;
  bool _sortAscending = true;

  /// Search only; the filter dropdowns list their values from here.
  List<OrderBookSummary> get _searchedDrafts {
    if (_searchQuery.isEmpty) return _drafts;
    final query = _searchQuery.toLowerCase();
    return _drafts.where((draft) {
      return 'DRF-${draft.id}'.toLowerCase().contains(query) ||
          _fileNameFor(draft).toLowerCase().contains(query) ||
          draft.buyerName.toLowerCase().contains(query) ||
          draft.styleNum.toLowerCase().contains(query) ||
          draft.factory.toLowerCase().contains(query);
    }).toList();
  }

  /// Search + column filters + sort: what the table pages through.
  List<OrderBookSummary> get _filteredDrafts {
    final result = _searchedDrafts.where((draft) {
      for (final entry in _activeFilters.entries) {
        if (!entry.value.contains(_valueFor(draft, entry.key))) return false;
      }
      return true;
    }).toList();

    final sortColumn = _sortColumn;
    if (sortColumn != null) {
      result.sort((a, b) {
        final cmp = switch (sortColumn) {
          1 => a.id.compareTo(b.id),
          6 => a.fob.compareTo(b.fob),
          7 => a.smv.compareTo(b.smv),
          8 => a.cm.compareTo(b.cm),
          // Numbers and dates by value, text naturally.
          _ => compareTableValues(
            _valueFor(a, sortColumn),
            _valueFor(b, sortColumn),
          ),
        };
        return _sortAscending ? cmp : -cmp;
      });
    }
    return result;
  }

  /// The text a column shows for a draft (column index = table column).
  String _valueFor(OrderBookSummary draft, int column) => switch (column) {
        1 => 'DRF-${draft.id}',
        2 => _fileNameFor(draft),
        3 => draft.buyerName,
        4 => draft.styleNum,
        5 => draft.factory,
        6 => _money(draft.fob),
        7 => _number(draft.smv),
        8 => _money(draft.cm),
        _ => '',
      };

  /// Column [column]'s filter values: only what the search and the other
  /// column filters leave (cascading, like Excel).
  List<String> _distinctValues(int column) =>
      cascadingValues<OrderBookSummary>(
        rows: _searchedDrafts,
        activeFilters: _activeFilters,
        valueOf: _valueFor,
        column: column,
      );

  void _applyFilter(int column, Set<String> values) {
    final all = _distinctValues(column);
    setState(() {
      if (values.length >= all.length) {
        _activeFilters.remove(column);
      } else {
        _activeFilters[column] = values;
      }
      _currentPage = 1;
    });
  }

  void _clearFilter(int column) {
    setState(() {
      _activeFilters.remove(column);
      if (_sortColumn == column) _sortColumn = null;
      _currentPage = 1;
    });
  }

  void _applySort(int column, bool ascending) {
    setState(() {
      _sortColumn = column;
      _sortAscending = ascending;
    });
  }

  String _money(double value) =>
      value == 0 ? '—' : '\$${value.toStringAsFixed(2)}';

  /// 20 instead of 20.0 when the value is whole.
  String _number(double value) => value == 0
      ? '—'
      : (value == value.roundToDouble()
          ? value.toInt().toString()
          : value.toString());

  Widget _draftLink(String text, VoidCallback onTap) {
    const linkColor = Color(0xFF2084FF);
    return Align(
      alignment: Alignment.centerLeft,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Text(
            text,
            style: const TextStyle(
              color: linkColor,
              decoration: TextDecoration.underline,
              decorationColor: linkColor,
            ),
          ),
        ),
      ),
    );
  }

  void _onSearchChanged(String value) {
    setState(() {
      _searchQuery = value;
      _currentPage = 1;
    });
  }

  @override
  void initState() {
    super.initState();
    _loadDrafts();
  }

  @override
  void dispose() {
    _fetchApi.close();
    super.dispose();
  }

  Future<void> _loadDrafts() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final orders = await _fetchApi.fetchOrderBookSummaries();
      if (!mounted) return;
      setState(() {
        _drafts = orders
            .where((order) => isOrderBookDraftStatus(order.status))
            .toList();
        _currentPage = 1;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  /// Draft status codes route the Edit action to the page that created
  /// them — a status-24 (New Order) draft reopens in New Order, 25
  /// (Repeat Order) in Repeat Order, and 26 (Dev to convert costing) in
  /// Convert Costing — so each draft is edited in the same form shape it
  /// was saved from.
  String _editRouteFor(OrderBookSummary draft) {
    if (draft.status == repeatOrderDraftStatus) return '/dev/order-book/repeat-order';
    if (draft.status == convertCostingDraftStatus) return '/dev/order-book/convert-costing';
    return '/dev/order-book/new-order';
  }

  Future<void> _handleAction(OrderBookSummary draft, RowAction action) async {
    final code = switch (action) {
      RowAction.addPo => PermissionCodes.obAddPo,
      RowAction.delete => PermissionCodes.obDeleteOrder,
      // A draft is opened in the form of whichever kind of order it is.
      _ when draft.status == repeatOrderDraftStatus => PermissionCodes.obRepeatOrder,
      _ when draft.status == convertCostingDraftStatus => PermissionCodes.obConvertCosting,
      _ => PermissionCodes.obCreateOrder,
    };
    if (!await ensurePermission(context, code) || !mounted) return;
    switch (action) {
      case RowAction.edit:
        final route = _editRouteFor(draft);
        if (route == '/dev/order-book/new-order') {
          // The id goes in the URL, so a refresh reopens the same draft.
          context.go('$route?id=${draft.id}');
          return;
        }
        await context.push(route, extra: draft.id);
        await _loadDrafts();
      case RowAction.addPo:
        await context.push('/dev/order-book/add-po', extra: draft.id);
        await _loadDrafts();
      case RowAction.delete:
        final confirmed = await showConfirmationPopup(
          context,
          message: 'Delete draft DRF-${draft.id}?',
        );
        if (confirmed != true) return;
        try {
          await _fetchApi.deleteOrderBook(draft.id, version: draft.version);
          await _loadDrafts();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Draft deleted successfully')),
            );
          }
        } on VersionConflictException catch (e) {
          if (!mounted) return;
          await showVersionConflictPopup(context, e);
          if (!mounted) return;
          await _loadDrafts();
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to delete draft: $e')),
            );
          }
        }
      case RowAction.viewPo:
      case RowAction.repeatOrder:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TopBar(onSearchChanged: _onSearchChanged),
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
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _buildTable()),
                      if (_totalPages > 1)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: PaginationWidget(
                              currentPage: _currentPage,
                              totalPages: _totalPages,
                              onPageChanged: (page) {
                                setState(() => _currentPage = page);
                              },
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

  Widget _buildTable() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Failed to load drafts'),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadDrafts, child: const Text('Retry')),
          ],
        ),
      );
    }
    final filteredDrafts = _filteredDrafts;
    // With a column filter on, keep the header so the filter can be cleared.
    if (filteredDrafts.isEmpty && _activeFilters.isEmpty) {
      return Center(
        child: Text(
          _searchQuery.isEmpty
              ? 'No draft orders found'
              : 'No matching drafts found',
        ),
      );
    }

    final start = (_currentPage - 1) * _pageSize;
    final end = (start + _pageSize).clamp(0, filteredDrafts.length);
    final pageDrafts = start >= filteredDrafts.length
        ? const <OrderBookSummary>[]
        : filteredDrafts.sublist(start, end);
    final isLaptop = Responsive.isLaptop(context);

    return ForecastTableWidget(
      columns: _draftListColumns,
      rows: [
        for (var i = 0; i < pageDrafts.length; i++)
          _buildRowCells(pageDrafts[i], start + i + 1),
      ],
      pinHeader: true,
      showOuterBorder: false,
      showLeftBorder: false,
      dataRowHeight: isLaptop ? null : 44,
      groupedSubheaderHeight: isLaptop ? null : 43, // header height
      dataCellPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      headerTextStyle: AppTextStyles.tableHeader.copyWith(
        fontSize: isLaptop ? 10 : 14,
        fontWeight: FontWeight.w500,
      ),
      // Filter icon on every column except SL (0) and Action (9).
      filterValues: {for (var c = 1; c <= 8; c++) c: _distinctValues(c)},
      activeFilters: _activeFilters,
      onFilterApply: _applyFilter,
      onFilterClear: _clearFilter,
      onSort: _applySort,
    );
  }

  int get _totalPages =>
      _filteredDrafts.isEmpty ? 1 : (_filteredDrafts.length / _pageSize).ceil();

  /// The "File Name" column shows which form the draft was saved from,
  /// keyed off its status code — see [_editRouteFor].
  String _fileNameFor(OrderBookSummary row) {
    if (row.status == repeatOrderDraftStatus) return 'Repeat Order';
    if (row.status == convertCostingDraftStatus) return 'Dev to convert costing';
    return 'New Order';
  }

  List<Widget> _buildRowCells(OrderBookSummary row, int serial) {
    // Cells are centred by the table, so left-aligned text needs an Align.
    Widget left(String value) =>
        Align(alignment: Alignment.centerLeft, child: Text(value));

    return [
      Text(serial.toString().padLeft(2, '0')),
      _draftLink('DRF-${row.id}', () => _handleAction(row, RowAction.edit)),
      left(_fileNameFor(row)),
      left(row.buyerName),
      _StyleCell(imageUrl: row.styleImage, text: row.styleNum),
      left(row.factory),
      left(_money(row.fob)),
      left(_number(row.smv)),
      left(_money(row.cm)),
      RowActionMenuButton(onSelected: (action) => _handleAction(row, action)),
    ];
  }
}

class _TopBar extends StatelessWidget {
  final ValueChanged<String>? onSearchChanged;

  const _TopBar({this.onSearchChanged});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Draft List'),
              SizedBox(height: 4),
              Breadcrumb(
                crumbs: ['Dashboard', 'Order Book', 'Draft List'],
                routes: ['/dev/dashboard', '/dev/order-book'],
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              // Reserve ~96px for the two icons + spacing
              const reserved = 96.0;
              const preferred = 438.0;
              final available = constraints.maxWidth - reserved;
              final width = available < preferred ? available : preferred;

              return Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SearchWidget(width: width, onChanged: onSearchChanged),
                  const NotificationIconButton(),
                  const ChatIconButton(),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Style column: small garment thumbnail + the style number.
class _StyleCell extends StatelessWidget {
  final String imageUrl;
  final String text;

  const _StyleCell({required this.imageUrl, required this.text});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: 28,
      height: 32,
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
    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: imageUrl.isEmpty
                ? placeholder
                : Image.network(
                    imageUrl,
                    width: 28,
                    height: 32,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => placeholder,
                  ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}