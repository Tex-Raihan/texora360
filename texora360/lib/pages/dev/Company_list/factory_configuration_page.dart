import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:go_router/go_router.dart';

import '../../../main.dart' show routeObserver;
import '../../../model/monthly_capacity/monthly_capacity_configuration_model.dart';
import '../../../services/fetchapi.dart';
import '../../../services/table_filter_store.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../utility/table_values.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/filter_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/pagination_widget.dart';
import '../../../widgets/row_action_menu.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/universal_table_widget.dart'
    show TableEmptyFilterMessage, TableFilterChips;
import 'add_factory_configuration_page.dart';
import 'add_factory_configuration_year_dialog.dart';
import 'factory_configuration_details_page.dart';

const double _rowHeight = 52;
const double _headerHeight = 44;
const Color _tableTextColor = Color(0xFF3E3E3E);
final TextStyle _dataTextStyle = AppTextStyles.tableData.copyWith(
  fontSize: 12,
  fontWeight: FontWeight.w600,
  color: _tableTextColor,
);

/// One row of the table — a thin display projection over
/// [MonthlyCapacityConfiguration] (backend2/dto/monthly_capacity_list.go),
/// which does the actual total/average/highest/lowest computation from
/// the raw monthly fields (see that model's doc comment: nothing is
/// aggregated server-side).
class _FactoryConfiguration {
  final MonthlyCapacityConfiguration source;

  const _FactoryConfiguration(this.source);

  int get configurationYear => source.year;
  int get factoryId => source.factoryId;
  String get factoryCode => source.factoryName;
  int get totalAnnualCapacity => source.totalAnnualCapacity.round();
  int get averageMonthlyCapacity => source.averageMonthlyCapacity.round();
  int get highestMonthlyCapacity => source.highestMonthlyCapacity.round();
  String get highestMonth => source.highestMonthName;
  int get lowestMonthlyCapacity => source.lowestMonthlyCapacity.round();
  String get lowestMonth => source.lowestMonthName;
}

String _formatNumber(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final posFromEnd = digits.length - i;
    buffer.write(digits[i]);
    if (posFromEnd > 1 && posFromEnd % 3 == 1) buffer.write(',');
  }
  return buffer.toString();
}

/// A column's spec: [width] is a flex weight, [hasFilter] toggles the header's
/// [ColumnFilterButton] (mirrors [UniversalTableWidget]'s `_ColumnSpec`), and
/// [valueOf] supplies the string that button sorts/filters against.
class _ColumnSpec {
  final String label;
  final double width;
  final bool hasFilter;
  final String Function(_FactoryConfiguration row) valueOf;

  const _ColumnSpec({
    required this.label,
    required this.width,
    this.hasFilter = false,
    required this.valueOf,
  });
}

final List<_ColumnSpec> _columns = [
  _ColumnSpec(label: '#', width: 5, valueOf: (row) => ''),
  _ColumnSpec(
    label: 'Configuration year',
    width: 14,
    hasFilter: true,
    valueOf: (row) => '${row.configurationYear}',
  ),
  _ColumnSpec(
    label: 'Factory Code',
    width: 12,
    hasFilter: true,
    valueOf: (row) => row.factoryCode,
  ),
  _ColumnSpec(
    label: 'Total Annual Capacity (Min)',
    width: 18,
    hasFilter: true,
    valueOf: (row) => _formatNumber(row.totalAnnualCapacity),
  ),
  _ColumnSpec(
    label: 'Average Monthly Capacity (Min)',
    width: 18,
    hasFilter: true,
    valueOf: (row) => _formatNumber(row.averageMonthlyCapacity),
  ),
  _ColumnSpec(
    label: 'Highest Monthly Capacity (Min)',
    width: 18,
    hasFilter: true,
    valueOf: (row) =>
        '${_formatNumber(row.highestMonthlyCapacity)} (${row.highestMonth})',
  ),
  _ColumnSpec(
    label: 'Lowest Monthly Capacity (Min)',
    width: 18,
    hasFilter: true,
    valueOf: (row) =>
        '${_formatNumber(row.lowestMonthlyCapacity)} (${row.lowestMonth})',
  ),
  _ColumnSpec(label: 'Action', width: 8, valueOf: (row) => ''),
];

/// First column (#) and last column (Action) stay centered.
/// Every other column is left aligned.
bool _isCenteredColumn(int index) => index == 0 || index == _columns.length - 1;

/// Factory Configuration list — sits alongside [CompanyListPage] ("Factory
/// List") in the sidebar. Loads real data from GET /factory-configurations
/// (backend2/controllers/monthly_capacity_list_controller.go). Its table
/// follows Order Book's [UniversalTableWidget] pattern: each filterable
/// column's header carries a [ColumnFilterButton], with sorting and
/// "filter by values" applied locally.
class FactoryConfigurationPage extends StatefulWidget {
  const FactoryConfigurationPage({super.key});

  @override
  State<FactoryConfigurationPage> createState() =>
      _FactoryConfigurationPageState();
}

class _FactoryConfigurationPageState extends State<FactoryConfigurationPage>
    with RouteAware {
  static const int _pageSize = 25;
  static const _pageKey = 'factory_configuration';
  int _currentPage = 1;

  late Map<int, Set<String>> _activeFilters;
  int? _sortColumnIndex;
  bool _sortAscending = true;
  String _searchQuery = '';

  final _fetchApi = FetchApi();
  bool _loading = true;
  String? _loadError;
  List<_FactoryConfiguration> _rows = [];

  @override
  void initState() {
    super.initState();
    _activeFilters = Map.of(TableFilterStore.getFilters(_pageKey));
    final sort = TableFilterStore.getSort(_pageKey);
    _sortColumnIndex = sort.columnIndex;
    _sortAscending = sort.ascending;
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.subscribe(this, ModalRoute.of(context) as PageRoute);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    _fetchApi.close();
    super.dispose();
  }

  /// Fires when a route pushed on top of this page (e.g. the Add or
  /// Details page) is popped back to this one — reloads so a newly
  /// created/edited configuration shows up without relying on the caller
  /// to remember to refresh.
  @override
  void didPopNext() {
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final configs = await _fetchApi.fetchMonthlyCapacityConfigurations();
      if (!mounted) return;
      setState(() {
        _rows = [for (final c in configs) _FactoryConfiguration(c)];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Failed to load factory configurations: $e';
      });
    }
  }

  /// Column [columnIndex]'s filter values: only what the search and the
  /// other column filters leave (cascading, like Excel).
  List<String> _distinctValues(int columnIndex) {
    final query = _searchQuery.trim().toLowerCase();
    return cascadingValues<_FactoryConfiguration>(
      rows: query.isEmpty
          ? _rows
          : _rows.where(
              (row) => _columns.any(
                (column) => column.valueOf(row).toLowerCase().contains(query),
              ),
            ),
      activeFilters: _activeFilters,
      valueOf: (row, column) => _columns[column].valueOf(row),
      column: columnIndex,
    );
  }

  List<_FactoryConfiguration> get _filteredSortedRows {
    final query = _searchQuery.trim().toLowerCase();
    var result = _rows.where((row) {
      for (final entry in _activeFilters.entries) {
        final valueOf = _columns[entry.key].valueOf;
        if (!entry.value.contains(valueOf(row))) return false;
      }
      if (query.isNotEmpty) {
        final matches = _columns.any(
          (column) => column.valueOf(row).toLowerCase().contains(query),
        );
        if (!matches) return false;
      }
      return true;
    }).toList();

    final sortIndex = _sortColumnIndex;
    if (sortIndex != null) {
      final valueOf = _columns[sortIndex].valueOf;
      result.sort((a, b) {
        // Numbers and dates by value, text naturally.
        final cmp = compareTableValues(valueOf(a), valueOf(b));
        return _sortAscending ? cmp : -cmp;
      });
    }
    return result;
  }

  int get _totalPages =>
      (_filteredSortedRows.length / _pageSize).ceil().clamp(1, 999);

  List<_FactoryConfiguration> get _pageRows {
    final rows = _filteredSortedRows;
    final start = (_currentPage - 1) * _pageSize;
    final end = (start + _pageSize).clamp(0, rows.length);
    if (start >= rows.length) return const [];
    return rows.sublist(start, end);
  }

  void _applySort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
      _currentPage = 1;
    });
    TableFilterStore.setSort(_pageKey, columnIndex, ascending);
  }

  void _applyFilter(int columnIndex, Set<String> values) {
    final allValues = _distinctValues(columnIndex);
    setState(() {
      if (values.length >= allValues.length) {
        _activeFilters.remove(columnIndex);
      } else {
        _activeFilters[columnIndex] = values;
      }
      _currentPage = 1;
    });
    TableFilterStore.setFilters(_pageKey, _activeFilters);
  }

  void _clearColumnFilter(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);
      if (_sortColumnIndex == columnIndex) _sortColumnIndex = null;
      _currentPage = 1;
    });
    TableFilterStore.setFilters(_pageKey, _activeFilters);
    if (_sortColumnIndex == null) {
      TableFilterStore.setSort(_pageKey, null, _sortAscending);
    }
  }

  /// A filter chip's ✕: that column's filter only.
  void _removeColumnFilter(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);
      _currentPage = 1;
    });
    TableFilterStore.setFilters(_pageKey, _activeFilters);
  }

  /// The chips' "Clear all": every column filter and the sort.
  void _clearAllColumnFilters() {
    setState(() {
      _activeFilters = {};
      _sortColumnIndex = null;
      _sortAscending = true;
      _currentPage = 1;
    });
    TableFilterStore.clearTable(_pageKey);
  }

  /// Row "..." → Delete. Soft-delete: the backend flags the factory+year's
  /// capacity/performance rows as deleted (DELETE
  /// /factories/:id/configuration/:year) rather than erasing them, so the
  /// pair simply stops showing up in GET /factory-configurations.
  Future<void> _deleteConfiguration(_FactoryConfiguration row) async {
    if (!await ensurePermission(context, PermissionCodes.facManageConfig) ||
        !mounted) {
      return;
    }
    final confirmed = await showConfirmationPopup(
      context,
      message:
          'Delete the ${row.configurationYear} configuration for ${row.factoryCode}?',
    );
    if (confirmed != true) return;
    try {
      await _fetchApi.deleteFactoryConfiguration(
        row.factoryId,
        row.configurationYear,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Factory configuration deleted')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to delete factory configuration: $e')),
      );
    }
  }

  Future<void> _openAddYear(BuildContext context) async {
    if (!await ensurePermission(context, PermissionCodes.facManageConfig) ||
        !context.mounted) {
      return;
    }
    final year = await showAddFactoryConfigurationYearDialog(context);
    if (year == null) return;
    if (!context.mounted) return;
    // No factory is picked here — the Add page's own dropdown makes the
    // user explicitly choose one (and its list is loaded fresh there via
    // GET /factories) before anything is written to the backend.
    context.push(
      '/dev/factory-configuration/add',
      extra: AddFactoryConfigurationArgs(year: year),
    );
    if (!context.mounted) return;
    await _load();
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
              _TopBar(
                onAddYear: () => _openAddYear(context),
                onSearchChanged: (value) {
                  setState(() {
                    _searchQuery = value;
                    _currentPage = 1;
                  });
                },
              ),
              const SizedBox(height: 20),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0D000000),
                        offset: Offset(0, 1),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _buildBody(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _loadError!,
            style: AppTextStyles.tableData.copyWith(color: Colors.red),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final pageRows = _pageRows;
    final startIndex = (_currentPage - 1) * _pageSize;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The active column filters, as chips.
                  ?TableFilterChips.orNull(
                    columnLabels: [for (final c in _columns) c.label],
                    activeFilters: _activeFilters,
                    onRemove: _removeColumnFilter,
                    onClearAll: _clearAllColumnFilters,
                  ),
                  _HeaderRow(
                    activeFilters: _activeFilters,
                    sortColumnIndex: _sortColumnIndex,
                    onSort: _applySort,
                    onFilterApply: _applyFilter,
                    onClear: _clearColumnFilter,
                    distinctValues: _distinctValues,
                  ),
                  Expanded(
                    child: pageRows.isEmpty && _activeFilters.isNotEmpty
                        // A column filter that left nothing: the header
                        // stays, with why.
                        ? Align(
                            alignment: Alignment.topCenter,
                            child: TableEmptyFilterMessage(
                              onClearAll: _clearAllColumnFilters,
                            ),
                          )
                        : pageRows.isEmpty
                        ? Center(
                            child: Text(
                              'No factory configurations yet — use "Add Year" to create one.',
                              style: AppTextStyles.tableData.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          )
                        : SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var i = 0; i < pageRows.length; i++)
                                  _DataRow(
                                    row: pageRows[i],
                                    index: startIndex + i,
                                    onDelete: () =>
                                        _deleteConfiguration(pageRows[i]),
                                  ),
                              ],
                            ),
                          ),
                  ),
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.centerRight,
            child: PaginationWidget(
              currentPage: _currentPage,
              totalPages: _totalPages,
              onPageChanged: (page) => setState(() => _currentPage = page),
            ),
          ),
        ),
      ],
    );
  }
}

Widget _columnSlot(
  _ColumnSpec column,
  Widget child, {
  bool showLeftBorder = true,
}) {
  return Expanded(
    flex: column.width.round(),
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: showLeftBorder
          ? const BoxDecoration(
              border: Border(left: BorderSide(color: AppColors.border)),
            )
          : null,
      child: child,
    ),
  );
}

class _HeaderRow extends StatelessWidget {
  final Map<int, Set<String>> activeFilters;
  final int? sortColumnIndex;
  final void Function(int columnIndex, bool ascending) onSort;
  final void Function(int columnIndex, Set<String> values) onFilterApply;
  final void Function(int columnIndex) onClear;
  final List<String> Function(int columnIndex) distinctValues;

  const _HeaderRow({
    required this.activeFilters,
    required this.sortColumnIndex,
    required this.onSort,
    required this.onFilterApply,
    required this.onClear,
    required this.distinctValues,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: _headerHeight,
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _columns.length; i++)
            _columnSlot(
              _columns[i],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Align(
                  alignment: _isCenteredColumn(i)
                      ? Alignment.center
                      : Alignment.centerLeft,
                  child: _columns[i].hasFilter
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                _columns[i].label,
                                textAlign: _isCenteredColumn(i)
                                    ? TextAlign.center
                                    : TextAlign.left,
                                style: AppTextStyles.tableHeader.copyWith(
                                  color: _tableTextColor,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4),
                            ColumnFilterButton(
                              values: distinctValues(i),
                              selected: activeFilters[i],
                              iconColor: _tableTextColor,
                              active:
                                  activeFilters.containsKey(i) ||
                                  sortColumnIndex == i,
                              onSort: (ascending) => onSort(i, ascending),
                              onApply: (values) => onFilterApply(i, values),
                              onClear: () => onClear(i),
                            ),
                          ],
                        )
                      : Text(
                          _columns[i].label,
                          textAlign: _isCenteredColumn(i)
                              ? TextAlign.center
                              : TextAlign.left,
                          style: AppTextStyles.tableHeader.copyWith(
                            color: _tableTextColor,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
              ),
              showLeftBorder: i > 0,
            ),
        ],
      ),
    );
  }
}

class _DataRow extends StatelessWidget {
  final _FactoryConfiguration row;
  final int index;
  final VoidCallback onDelete;

  const _DataRow({
    required this.row,
    required this.index,
    required this.onDelete,
  });

  void _openDetails(BuildContext context) {
    context.push(
      '/dev/factory-configuration/details',
      extra: FactoryConfigurationDetailsArgs(
        year: row.configurationYear,
        factoryId: row.factoryId,
        factoryCodes: [row.factoryCode],
        selectedFactoryCode: row.factoryCode,
        startInEditMode: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _openDetails(context),
      child: Container(
        height: _rowHeight,
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _cell(0, Text('${index + 1}', style: _dataTextStyle)),
            _cell(
              1,
              Text('${row.configurationYear}', style: _dataTextStyle),
            ),
            _cell(2, Text(row.factoryCode, style: _dataTextStyle)),
            _cell(
              3,
              Text(
                _formatNumber(row.totalAnnualCapacity),
                style: _dataTextStyle,
              ),
            ),
            _cell(
              4,
              Text(
                _formatNumber(row.averageMonthlyCapacity),
                style: _dataTextStyle,
              ),
            ),
            _cell(
              5,
              Text(
                '${_formatNumber(row.highestMonthlyCapacity)} (${row.highestMonth})',
                style: _dataTextStyle,
              ),
            ),
            _cell(
              6,
              Text(
                '${_formatNumber(row.lowestMonthlyCapacity)} (${row.lowestMonth})',
                style: _dataTextStyle,
              ),
            ),
            _cell(
              7,
              RowActionMenuButton(
                showAddPo: false,
                onSelected: (action) {
                  switch (action) {
                    case RowAction.edit:
                      _openDetails(context);
                    case RowAction.delete:
                      onDelete();
                    case RowAction.viewPo:
                    case RowAction.addPo:
                    case RowAction.repeatOrder:
                      break;
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(int columnIndex, Widget child) {
    return _columnSlot(
      _columns[columnIndex],
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Align(
          alignment: _isCenteredColumn(columnIndex)
              ? Alignment.center
              : Alignment.centerLeft,
          child: child,
        ),
      ),
      showLeftBorder: columnIndex > 0,
    );
  }
}

class _TopBar extends StatelessWidget {
  final VoidCallback onAddYear;
  final ValueChanged<String> onSearchChanged;

  const _TopBar({required this.onAddYear, required this.onSearchChanged});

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
              HeaderTitle(title: 'Factory Configuration'),
              SizedBox(height: 4),
              Breadcrumb(
                crumbs: ['Dashboard', 'Factory Configuration'],
                routes: ['/dev/dashboard', '/dev/factory-configuration'],
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SearchWidget(
                width: Responsive.isMobile(context) ? 220 : 320,
                onChanged: onSearchChanged,
              ),
              PrimaryButton(
                label: 'Add Year',
                icon: Icons.add,
                iconLeading: true,
                onPressed: onAddYear,
              ),
              const NotificationIconButton(),
              const ChatIconButton(),
            ],
          ),
        ],
      ),
    );
  }
}