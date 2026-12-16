import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/data/mock_awaiting_pi_submission.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/search_widget.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

class AwaitingPiSubmissionPage extends StatefulWidget {
  const AwaitingPiSubmissionPage({super.key});

  @override
  State<AwaitingPiSubmissionPage> createState() =>
      _AwaitingPiSubmissionPageState();
}

class _AwaitingPiSubmissionPageState extends State<AwaitingPiSubmissionPage> {
  static const _pageSize = 25;

  final _searchController = TextEditingController();
  final Set<String> _selectedCsNumbers = {};
  String _search = '';
  int _page = 1;

  List<AwaitingPiSubmissionRow> get _filteredRows {
    final query = _search.trim().toLowerCase();
    if (query.isEmpty) return MockAwaitingPiSubmissionData.rows;
    return MockAwaitingPiSubmissionData.rows.where((row) {
      return [
        row.csNumber,
        row.buyer,
        row.style,
        row.itemName,
        row.itemDescription,
        row.supplier,
        row.bookingDate,
        row.dueDays,
      ].any((value) => value.toLowerCase().contains(query));
    }).toList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openAddPi() => context.go('/dev/pi-management/add');

  @override
  Widget build(BuildContext context) {
    final filteredRows = _filteredRows;
    final pageCount = (filteredRows.length / _pageSize)
        .ceil()
        .clamp(1, 9999)
        .toInt();
    final currentPage = _page.clamp(1, pageCount).toInt();
    final start = (currentPage - 1) * _pageSize;
    final pageRows = filteredRows.skip(start).take(_pageSize).toList();
    final selectedOnPage = pageRows
        .where((row) => _selectedCsNumbers.contains(row.csNumber))
        .length;
    final cellStyle = AppTextStyles.tableData.copyWith(
      color: const Color(0xFF2F2F2F),
      fontSize: 10,
    );

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final titleColumn = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HeaderTitle(title: 'Awaiting PI Submission'),
                      Breadcrumb(
                        crumbs: [
                          'Dashboard',
                          'PI Management',
                          'Awaiting PI Submission',
                        ],
                      ),
                    ],
                  );
                  final actions = Wrap(
                    alignment: constraints.maxWidth < 900
                        ? WrapAlignment.start
                        : WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SearchWidget(
                        hintText: 'Search now',
                        controller: _searchController,
                        onChanged: (value) => setState(() {
                          _search = value;
                          _page = 1;
                        }),
                      ),
                      PrimaryButton(
                        label: 'Add PI',
                        icon: Icons.add,
                        iconLeading: true,
                        backgroundColor: const Color(0xFF171717),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        borderRadius: 5,
                        fontSize: 12,
                        onPressed: _openAddPi,
                      ),
                      NotificationIconButton(onTap: () {}),
                      ChatIconButton(onTap: () {}),
                    ],
                  );

                  // Narrow screens stack the actions under the title so the
                  // search box and buttons wrap instead of overflowing.
                  if (constraints.maxWidth < 900) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        titleColumn,
                        const SizedBox(height: 12),
                        SizedBox(width: double.infinity, child: actions),
                      ],
                    );
                  }

                  return Row(
                    children: [
                      titleColumn,
                      const SizedBox(width: 16),
                      Expanded(child: actions),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final table =
                          UniversalTableWidget<AwaitingPiSubmissionRow>(
                            pageKey: 'awaiting_pi_submission',
                            rows: pageRows,
                            allRows: filteredRows,
                            pinHeader: true,
                            rowHeight: 31,
                            headerHeight: 34,
                            pageFiltered: _search.trim().isNotEmpty,
                            unfilteredCount:
                                MockAwaitingPiSubmissionData.rows.length,
                            emptyText: 'No PI submissions are awaiting action.',
                            onClearAllFilters: () {
                              _searchController.clear();
                              setState(() {
                                _search = '';
                                _page = 1;
                              });
                            },
                            pager: TablePager(
                              page: currentPage,
                              pageCount: pageCount,
                              pageSize: _pageSize,
                              onPageChanged: (value) =>
                                  setState(() => _page = value),
                            ),
                            columns: [
                              UniversalListColumn<AwaitingPiSubmissionRow>(
                                label: '',
                                flex: 3,
                                textAlign: TextAlign.center,
                                headerBuilder: (context) => _selectionCheckbox(
                                  value: selectedOnPage == 0
                                      ? false
                                      : selectedOnPage == pageRows.length
                                      ? true
                                      : null,
                                  onChanged: (selected) => setState(() {
                                    for (final row in pageRows) {
                                      if (selected == true) {
                                        _selectedCsNumbers.add(row.csNumber);
                                      } else {
                                        _selectedCsNumbers.remove(row.csNumber);
                                      }
                                    }
                                  }),
                                ),
                                valueOf: (_) => '',
                                cellBuilder: (context, row) =>
                                    _selectionCheckbox(
                                      value: _selectedCsNumbers.contains(
                                        row.csNumber,
                                      ),
                                      onChanged: (selected) => setState(() {
                                        if (selected == true) {
                                          _selectedCsNumbers.add(row.csNumber);
                                        } else {
                                          _selectedCsNumbers.remove(
                                            row.csNumber,
                                          );
                                        }
                                      }),
                                    ),
                              ),
                              _column(
                                'CS Number',
                                8,
                                (row) => row.csNumber,
                                cellBuilder: (context, row) => Text(
                                  row.csNumber,
                                  style: cellStyle.copyWith(
                                    color: const Color(0xFF1683E8),
                                    decoration: TextDecoration.underline,
                                    decorationColor: const Color(0xFF1683E8),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              _column(
                                'Buyer',
                                12,
                                (row) => row.buyer,
                                style: cellStyle,
                              ),
                              _column(
                                'Style',
                                9,
                                (row) => row.style,
                                style: cellStyle,
                              ),
                              _column(
                                'Item Name',
                                11,
                                (row) => row.itemName,
                                style: cellStyle,
                              ),
                              _column(
                                'Item Description',
                                14,
                                (row) => row.itemDescription,
                                style: cellStyle,
                              ),
                              _column(
                                'Supplier',
                                16,
                                (row) => row.supplier,
                                style: cellStyle,
                              ),
                              _column(
                                'Booking Date',
                                10,
                                (row) => row.bookingDate,
                                style: cellStyle,
                              ),
                              _column(
                                'Due Days',
                                8,
                                (row) => row.dueDays,
                                style: cellStyle,
                              ),
                            ],
                          );
                      // Below 900px the flexed columns get too narrow, so the
                      // table scrolls horizontally at a readable width.
                      if (constraints.maxWidth >= 900) return table;
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: 900,
                          height: constraints.maxHeight,
                          child: table,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  UniversalListColumn<AwaitingPiSubmissionRow> _column(
    String label,
    int flex,
    String Function(AwaitingPiSubmissionRow) value, {
    TextStyle? style,
    Widget Function(BuildContext, AwaitingPiSubmissionRow)? cellBuilder,
  }) => UniversalListColumn<AwaitingPiSubmissionRow>(
    label: label,
    flex: flex,
    filterKey: label,
    hasFilter: true,
    valueOf: value,
    cellBuilder:
        cellBuilder ??
        (context, row) => Text(
          value(row),
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
  );

  Widget _selectionCheckbox({
    required bool? value,
    required ValueChanged<bool?> onChanged,
  }) => SizedBox(
    width: 26,
    height: 26,
    child: Checkbox(
      value: value,
      tristate: true,
      onChanged: onChanged,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
  );
}
