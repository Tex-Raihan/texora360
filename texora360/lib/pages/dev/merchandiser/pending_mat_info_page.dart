import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../model/permission/permission_codes.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/live_refresh.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/permission_guard.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../../../widgets/universal_table_widget.dart';
import '../uns_pool/usn_link.dart';

const _allFactories = 'All Factories';

/// Merchandiser → Pending Mat. Info list page: the USNs with a query from
/// Sourcing that is still unanswered.
class PendingMatInfoPage extends StatefulWidget {
  /// Tests pass their own; in the app it defaults to a [FetchApi].
  final FetchApi? api;

  const PendingMatInfoPage({super.key, this.api});

  @override
  State<PendingMatInfoPage> createState() => _PendingMatInfoPageState();
}

class _PendingMatInfoPageState extends State<PendingMatInfoPage>
    with LiveRefresh<PendingMatInfoPage> {
  static const int _pageSize = 20;

  late final FetchApi _api = widget.api ?? FetchApi();
  List<UnsVerifyTask> _tasks = const [];
  List<String> _factories = const [];
  bool _loading = true;
  String? _error;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedFactory;
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _load();
    _loadFactories();
    listenLive(
      resources: const {'uns_verification', 'orderbook', 'costsheet'},
      onChange: _load,
    );
  }

  /// Reads every page: the table filters and pages the whole list itself.
  Future<void> _load() async {
    // A live refresh keeps the rows on screen: no spinner, and a failure
    // waits for the next change.
    final quiet = liveRefreshing && _error == null && !_loading;
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final tasks = <UnsVerifyTask>[];
      for (var page = 1; ; page++) {
        final result = await _api.fetchUnsVerifications(
          queriedOnly: true,
          page: page,
          pageSize: 100,
        );
        tasks.addAll(result.items);
        if (result.items.isEmpty || tasks.length >= result.totalCount) break;
      }
      if (!mounted) return;
      setState(() {
        _tasks = tasks;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || quiet) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load pending material info';
      });
    }
  }

  Future<void> _loadFactories() async {
    try {
      final factories = await _api.fetchFactories();
      if (!mounted) return;
      setState(
        () => _factories = [
          for (final f in factories)
            if (f.shortName.isNotEmpty) f.shortName,
        ],
      );
    } catch (_) {
      // The filter just stays empty; the list itself still loads.
    }
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    _searchController.dispose();
    super.dispose();
  }

  List<UnsVerifyTask> get _filteredRows {
    final query = _searchQuery.trim().toLowerCase();
    return _tasks.where((row) {
      if (_selectedFactory != null && row.line.factory != _selectedFactory) {
        return false;
      }
      if (query.isEmpty) return true;
      return [
        row.line.csNumber,
        row.style,
        row.line.usn,
        row.line.buyer,
        row.line.categoryLabel,
        row.line.itemName,
        row.verificationType,
      ].any((v) => v.toLowerCase().contains(query));
    }).toList();
  }

  /// The CS Number link: opens the line's cost sheet at this USN, as the
  /// USN Pool does.
  Future<void> _openCostSheet(UnsLine line) async {
    if (!await ensurePermission(context, PermissionCodes.csViewLess) ||
        !mounted) {
      return;
    }
    if (line.orderBookId == 0) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('This cost sheet is not linked to an order'),
        ),
      );
      return;
    }
    context.go(
      '/dev/cost-sheet/details?orderBookId=${line.orderBookId}'
      '&usn=${Uri.encodeQueryComponent(line.usn)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final isTablet = Responsive.isTablet(context);
    final isDesktop = Responsive.isDesktop(context);
    final filtered = _filteredRows;
    final pageCount = filtered.isEmpty
        ? 1
        : (filtered.length / _pageSize).ceil();
    final safePage = _currentPage.clamp(1, pageCount);
    final pageRows = filtered
        .skip((safePage - 1) * _pageSize)
        .take(_pageSize)
        .toList();

    final rowHeight = (isMobile || isTablet)
        ? 44.0
        : ((MediaQuery.sizeOf(context).height - 240) / _pageSize).clamp(
            38.0,
            52.0,
          );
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
                    selectedFactory: _selectedFactory,
                    factories: [_allFactories, ..._factories],
                    onSearchChanged: (value) => setState(() {
                      _searchQuery = value;
                      _currentPage = 1;
                    }),
                    onFactorySelected: (factory) => setState(() {
                      _selectedFactory = factory == _allFactories
                          ? null
                          : factory;
                      _currentPage = 1;
                    }),
                  ),
                  SizedBox(height: isMobile ? 12 : 16),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Column(
                        children: [
                          Text(_error!, style: AppTextStyles.tableData),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _load,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  else
                    _PendingMatInfoTable(
                      rows: pageRows,
                      allRows: filtered,
                      rowHeight: rowHeight,
                      headerHeight: headerHeight,
                      onCsNumberTap: (row) => _openCostSheet(row.line),
                      onRowTap: (row) => context.go(
                        '/dev/merchandiser/pending-mat-info/query'
                        '?item=${row.line.itemId}'
                        '&order=${row.line.orderBookId}'
                        '&cs=${Uri.encodeQueryComponent(row.line.csNumber)}'
                        '&usn=${Uri.encodeQueryComponent(row.line.usn)}',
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
  final String? selectedFactory;
  final List<String> factories;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onFactorySelected;

  const _TopBar({
    required this.searchController,
    required this.selectedFactory,
    required this.factories,
    required this.onSearchChanged,
    required this.onFactorySelected,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final isDesktop = Responsive.isDesktop(context);

    const title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HeaderTitle(title: 'Pending Mat. Info', selectable: true),
        Breadcrumb(
          crumbs: ['Dashboard', 'Pending Mat. Info'],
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
          searchWidth = 220.0;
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
            FilterDropdownWidget(
              label: selectedFactory ?? 'Factory',
              options: factories,
              height: controlHeight,
              padding: EdgeInsets.symmetric(horizontal: !isDesktop ? 12 : 16),
              labelStyle: !isDesktop
                  ? AppTextStyles.dropdownLabel.copyWith(fontSize: 12)
                  : null,
              borderRadius: !isDesktop ? 4 : 6,
              onSelected: onFactorySelected,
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

class _PendingMatInfoTable extends StatelessWidget {
  final List<UnsVerifyTask> rows;
  final List<UnsVerifyTask> allRows;
  final double rowHeight;
  final double headerHeight;
  final ValueChanged<UnsVerifyTask> onRowTap;
  final ValueChanged<UnsVerifyTask> onCsNumberTap;
  final TablePager pager;

  const _PendingMatInfoTable({
    required this.rows,
    required this.allRows,
    required this.rowHeight,
    required this.headerHeight,
    required this.onRowTap,
    required this.onCsNumberTap,
    required this.pager,
  });

  static const double _minTableWidth = 1180;

  UniversalListColumn<UnsVerifyTask> _textColumn(
    BuildContext context,
    String label,
    int flex,
    String Function(UnsVerifyTask row) value, {
    bool hasFilter = true,
  }) {
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);
    return UniversalListColumn<UnsVerifyTask>(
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
      color: AppColors.primary,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.primary,
    );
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
              child: UniversalTableWidget<UnsVerifyTask>(
                pageKey: 'pending_mat_info',
                rows: rows,
                allRows: allRows,
                pager: pager,
                rowHeight: rowHeight,
                headerHeight: headerHeight,
                onRowTap: onRowTap,
                columns: [
                  UniversalListColumn<UnsVerifyTask>.serial(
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
                  UniversalListColumn<UnsVerifyTask>(
                    label: 'CS Number',
                    flex: 7,
                    hasFilter: true,
                    valueOf: (r) => r.line.csNumber,
                    cellCursor: SystemMouseCursors.click,
                    cellBuilder: (context, row) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onCsNumberTap(row),
                      child: Text(
                        row.line.csNumber,
                        style: linkStyle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  _textColumn(context, 'Style', 9, (r) => r.style),
                  UniversalListColumn<UnsVerifyTask>(
                    label: 'USN',
                    flex: 9,
                    hasFilter: true,
                    valueOf: (r) => r.line.usn,
                    cellBuilder: (context, row) => UsnLink(
                      itemId: row.line.itemId,
                      csNumber: row.line.csNumber,
                      usn: row.line.usn,
                      child: Text(
                        row.line.usn,
                        style: linkStyle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  _textColumn(context, 'Buyer', 10, (r) => r.line.buyer),
                  _textColumn(
                    context,
                    'Category',
                    7,
                    (r) => r.line.categoryLabel,
                  ),
                  _textColumn(context, 'Item Name', 14, (r) => r.line.itemName),
                  _textColumn(
                    context,
                    'Verification Type',
                    13,
                    (r) => r.verificationType,
                  ),
                  _textColumn(context, 'QTY', 8, (r) => r.line.qtyLabel),
                  _textColumn(
                    context,
                    'Due Day',
                    6,
                    (r) => r.line.dueDaysLabel,
                  ),
                  UniversalListColumn<UnsVerifyTask>(
                    label: 'Status',
                    flex: 8,
                    hasFilter: true,
                    valueOf: (r) => '${r.line.statusPercent}%',
                    cellBuilder: (context, row) =>
                        _StatusProgressCell(percent: row.line.statusPercent),
                  ),
                  _textColumn(
                    context,
                    'Number of Query',
                    8,
                    (r) => '${r.queryCount}'.padLeft(2, '0'),
                    hasFilter: false,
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

class _StatusProgressCell extends StatelessWidget {
  final int percent;

  const _StatusProgressCell({required this.percent});

  static const Color _statusRed = Color(0xFFD92D20);
  static const Color _trackGrey = Color(0xFFD0D5DD);

  @override
  Widget build(BuildContext context) {
    final cellStyle = Responsive.tableRowText(context, AppTextStyles.tableData);
    final clamped = percent.clamp(0, 100);
    // Keep a visible minimum indicator at low percentages (1%–6%).
    final visualFraction = (clamped / 100).clamp(0.06, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final barWidth = (constraints.maxWidth - 8).clamp(36.0, 72.0);
        final fillWidth = barWidth * visualFraction;
        return Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: barWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: barWidth,
                      height: 3,
                      decoration: BoxDecoration(
                        color: _trackGrey,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Container(
                      width: fillWidth,
                      height: 3,
                      decoration: BoxDecoration(
                        color: _statusRed,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Positioned(
                      left: (fillWidth - 3).clamp(0.0, barWidth - 6),
                      top: 3,
                      child: CustomPaint(
                        size: const Size(6, 4),
                        painter: const _DownTrianglePainter(_statusRed),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '$clamped%',
                  style: cellStyle.copyWith(
                    fontSize: Responsive.isDesktop(context) ? 11 : 10,
                    color: _statusRed,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DownTrianglePainter extends CustomPainter {
  final Color color;

  const _DownTrianglePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _DownTrianglePainter oldDelegate) =>
      oldDelegate.color != color;
}
