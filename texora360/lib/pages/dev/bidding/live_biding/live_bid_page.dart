import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../data/mock_live_bids.dart';
import '../../../../models/live_bid_model.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/input_form_fields.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/search_widget.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../../../../widgets/overflow_tooltip_text.dart';

class LiveBidPage extends StatefulWidget {
  const LiveBidPage({super.key});

  @override
  State<LiveBidPage> createState() => _LiveBidPageState();
}

class _LiveBidPageState extends State<LiveBidPage> {
  // Space taken by the pagination row under the table (padding + buttons).
  static const _paginationHeight = 76.0;

  final List<LiveBid> _bids = List.of(mockLiveBids);
  int _currentPage = 1;
  String _search = '';
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// The table's "Clear all": the search box too (the table clears its
  /// own column filters).
  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _search = '';
      _currentPage = 1;
    });
  }

  List<LiveBid> get _filteredRows => _bids.where((bid) {
    final values = [
      bid.quotationNumber,
      bid.item,
      bid.category,
      bid.launchedBy,
      bid.startDateLabel,
      bid.completeDateLabel,
      bid.durationLabel,
    ];
    return values.any((value) => value.toLowerCase().contains(_search));
  }).toList();

  Future<void> _editBid(LiveBid bid) async {
    var startDate = bid.startDate;
    var completeDate = bid.completeDate;
    final updated = await showDialog<LiveBid>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          title: Text('Bid Edit — ${bid.quotationNumber}'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LabeledDateField(
                  label: 'Start Date',
                  hintText: 'Select start date',
                  value: startDate,
                  onChanged: (date) => updateDialog(() {
                    startDate = date;
                    if (completeDate.isBefore(date)) completeDate = date;
                  }),
                ),
                const SizedBox(height: 16),
                LabeledDateField(
                  label: 'Complete Date',
                  hintText: 'Select complete date',
                  value: completeDate,
                  minDate: startDate,
                  onChanged: (date) => updateDialog(() => completeDate = date),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                LiveBid(
                  serial: bid.serial,
                  quotationNumber: bid.quotationNumber,
                  item: bid.item, // add a hovar
                  category: bid.category,
                  launchedBy: bid.launchedBy,
                  startDate: startDate,
                  completeDate: completeDate,
                ),
              ),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || updated == null) return;
    setState(() => _bids[_bids.indexOf(bid)] = updated);
  }

  Future<void> _cancelBid(LiveBid bid) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel bid?'),
        content: Text(
          'Cancel ${bid.quotationNumber} and remove it from the live bid list?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep Bid'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFFF383C),
            ),
            child: const Text('Bid Cancel'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) setState(() => _bids.remove(bid));
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.isLaptop(context);

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LiveBidTopBar(
                searchController: _searchController,
                onSearchChanged: (value) {
                  setState(() {
                    _search = value.trim().toLowerCase();
                    _currentPage = 1;
                  });
                },
              ),
              const SizedBox(height: 20),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, card) {
                    // Rows per page and row height follow the space we have,
                    // so a short window shows fewer rows instead of crushed ones.
                    final metrics = _TableMetrics.fit(
                      height: card.maxHeight - _paginationHeight,
                      isLaptop: isLaptop,
                    );
                    final rows = _filteredRows;
                    final totalPages = rows.isEmpty
                        ? 1
                        : (rows.length / metrics.pageSize).ceil();
                    final page = _currentPage.clamp(1, totalPages);
                    final pageRows = rows
                        .skip((page - 1) * metrics.pageSize)
                        .take(metrics.pageSize)
                        .toList();

                    return Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0x0A000000)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x08000000),
                            offset: Offset(0, 1),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          // The table stays (header and filters) when
                          // nothing matches, and says why.
                          Expanded(
                            child: _LiveBidTable(
                              rows: pageRows,
                              allRows: rows,
                              searched: _search.isNotEmpty,
                              unfilteredCount: _bids.length,
                              onClearAll: _clearSearch,
                              onEditBid: _editBid,
                              onCancelBid: _cancelBid,
                              isLaptop: isLaptop,
                              metrics: metrics,
                              // The table draws the pager.
                              pager: TablePager(
                                page: page,
                                pageCount: totalPages,
                                onPageChanged: (p) =>
                                    setState(() => _currentPage = p),
                                pageSize: metrics.pageSize,
                              ),
                            ),
                          ),
                        ],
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

class LiveBidTopBar extends StatelessWidget {
  const LiveBidTopBar({
    super.key,
    this.onSearchChanged,
    this.searchController,
  });

  final ValueChanged<String>? onSearchChanged;
  final TextEditingController? searchController;

  @override
  Widget build(BuildContext context) {
    const heading = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HeaderTitle(title: 'LIVE Bid List'),
        SizedBox(height: 2),
        Breadcrumb(
          crumbs: ['Dashboard', 'LIVE Bid List'],
          routes: ['/dev/dashboard', null],
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 650) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: heading),
                  const NotificationIconButton(),
                  const SizedBox(width: 8),
                  const ChatIconButton(),
                ],
              ),
              const SizedBox(height: 12),
              SearchWidget(
                hintText: 'Search now',
                width: double.infinity,
                controller: searchController,
                onChanged: onSearchChanged,
              ),
            ],
          );
        }
        return Row(
          children: [
            const Expanded(child: heading),
            SearchWidget(
              hintText: 'Search now',
              // Laptop: let SearchWidget use its own compact width (250).
              width: Responsive.isLaptop(context)
                  ? null
                  : (constraints.maxWidth > 1000 ? 438 : 280),
              controller: searchController,
              onChanged: onSearchChanged,
            ),
            const SizedBox(width: 12),
            const NotificationIconButton(),
            const SizedBox(width: 8),
            const ChatIconButton(),
          ],
        );
      },
    );
  }
}

/// How many rows fit in the table area, and how tall each one is.
class _TableMetrics {
  final int pageSize;
  final double rowHeight;
  final double headerHeight;

  const _TableMetrics(this.pageSize, this.rowHeight, this.headerHeight);

  factory _TableMetrics.fit({required double height, required bool isLaptop}) {
    final headerHeight = isLaptop ? 38.0 : 44.0;
    final normalRow = isLaptop ? 34.0 : 44.0;
    final minRow = isLaptop ? 26.0 : 36.0;
    final preferred = isLaptop ? 25 : 16;

    final body = height - headerHeight - 1;
    var pageSize = preferred;
    // Not enough room for the usual page: show fewer rows instead of
    // crushing them.
    if (body / pageSize < minRow) {
      pageSize = (body / minRow).floor().clamp(1, preferred);
    }
    final rowHeight = (body / pageSize).clamp(minRow, normalRow).toDouble();
    return _TableMetrics(pageSize, rowHeight, headerHeight);
  }
}

class _LiveBidTable extends StatelessWidget {
  const _LiveBidTable({
    required this.rows,
    required this.allRows,
    required this.searched,
    required this.unfilteredCount,
    required this.onClearAll,
    required this.onEditBid,
    required this.onCancelBid,
    required this.isLaptop,
    required this.metrics,
    required this.pager,
  });

  final List<LiveBid> rows;
  final List<LiveBid> allRows;

  /// The search box narrowed [allRows] from [unfilteredCount] bids.
  final bool searched;
  final int unfilteredCount;
  final VoidCallback onClearAll;
  final ValueChanged<LiveBid> onEditBid;
  final ValueChanged<LiveBid> onCancelBid;
  final bool isLaptop;
  final _TableMetrics metrics;

  /// The page's paging: the table draws the pager, and pages a
  /// column-filtered result itself.
  final TablePager pager;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _buildTable(context, constraints),
  );

  Widget _buildTable(BuildContext context, BoxConstraints constraints) {
    final style = AppTextStyles.tableData.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF3E3E3E),
    );
    final headerStyle = AppTextStyles.tableHeader.copyWith(
      fontSize: isLaptop ? 10 : 12,
      fontWeight: FontWeight.w500,
    );

    UniversalListColumn<LiveBid> column(
      String label,
      int flex,
      String Function(LiveBid) value, {
      bool filter = true,
    }) => UniversalListColumn<LiveBid>(
      label: label,
      flex: flex,
      valueOf: value,
      hasFilter: filter,
      textAlign: TextAlign.center,
      headerAlign: label == 'SL' ? TextAlign.center : TextAlign.left,
      headerStyle: headerStyle,
      cellBuilder: (context, bid) => OverflowTooltipText(
        value(bid),
        style: style,
        textAlign: TextAlign.center,
      ),
    );

    final table = UniversalTableWidget<LiveBid>(
      pageKey: 'live_bid_list',
      rows: rows,
      allRows: allRows,
      pageFiltered: searched,
      unfilteredCount: unfilteredCount,
      onClearAllFilters: onClearAll,
      emptyText: 'No live bids found',
      onRowTap: (bid) => context.go(
        Uri(
          path: '/dev/live-bid-list/details',
          queryParameters: {'no': bid.quotationNumber},
        ).toString(),
      ),
      pinHeader: false,
      rowHeight: metrics.rowHeight,
      headerHeight: metrics.headerHeight,
      pager: pager,
      columns: [
        // The table numbers the rows: across pages, and from 1 for a
        // filtered result.
        UniversalListColumn<LiveBid>.serial(
          flex: 4,
          headerStyle: headerStyle,
          headerAlign: TextAlign.center,
          format: (n) => '$n',
          cell: (context, text) => OverflowTooltipText(
            text,
            style: style,
            textAlign: TextAlign.center,
          ),
        ),
        column('Quotation Number', 12, (bid) => bid.quotationNumber),
        column('Item', 19, (bid) => bid.item),
        column('Category', 12, (bid) => bid.category),
        column('Launch By', 19, (bid) => bid.launchedBy),
        column('Start Date', 12, (bid) => bid.startDateLabel),
        column('Complete Date', 12, (bid) => bid.completeDateLabel),
        column('Duration', 8, (bid) => bid.durationLabel),
        UniversalListColumn<LiveBid>(
          label: 'Action',
          flex: 7,
          valueOf: (_) => '',
          textAlign: TextAlign.center,
          headerAlign: TextAlign.center,
          headerStyle: headerStyle,
          cellBuilder: (context, bid) => PopupMenuButton<String>(
            tooltip: 'Bid actions',
            padding: EdgeInsets.zero,
            position: PopupMenuPosition.under,
            color: Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
              side: const BorderSide(color: Color(0x0A000000)),
            ),
            constraints: BoxConstraints.tightFor(width: isLaptop ? 150 : 173),
            icon: Icon(
              Icons.more_vert,
              size: isLaptop ? 20 : 24,
              color: AppColors.textPrimary,
            ),
            onSelected: (action) =>
                action == 'edit' ? onEditBid(bid) : onCancelBid(bid),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'edit',
                height: isLaptop ? 32 : 40,
                child: Row(
                  children: [
                    Image.asset(
                      'assets/icons/edit.png',
                      width: isLaptop ? 14 : 16,
                      height: isLaptop ? 14 : 16,
                      fit: BoxFit.contain,
                      color: const Color(0xFF3E3E3E),
                    ),
                    const SizedBox(width: 8),
                    Text('Bid Edit', style: style),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'cancel',
                height: isLaptop ? 32 : 40,
                child: Row(
                  children: [
                    Icon(
                      Icons.cancel_outlined,
                      size: isLaptop ? 14 : 16,
                      color: const Color(0xFFFF383C),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Bid Cancel',
                      style: style.copyWith(color: const Color(0xFFFF383C)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (constraints.maxWidth >= 1000) return table;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(width: 1000, height: constraints.maxHeight, child: table),
    );
  }
}
