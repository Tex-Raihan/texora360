import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/materials_booking/awaiting_pi_model.dart';
import 'package:texora360/pages/dev/merchandiser/booking_workflow_widgets.dart';
import 'package:texora360/services/fetchapi.dart';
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

/// Everything a supplier's PI is still to come for: bookings without one, and
/// approved lines not booked yet (some suppliers take the order in their own
/// ERP). Add PI starts with the ticked rows.
class AwaitingPiSubmissionPage extends StatefulWidget {
  final FetchApi? api;

  const AwaitingPiSubmissionPage({super.key, this.api});

  @override
  State<AwaitingPiSubmissionPage> createState() =>
      _AwaitingPiSubmissionPageState();
}

class _AwaitingPiSubmissionPageState extends State<AwaitingPiSubmissionPage> {
  static const _pageSize = 25;

  late final FetchApi _api = widget.api ?? FetchApi();
  final _searchController = TextEditingController();
  final Set<String> _selected = {};
  List<AwaitingPi>? _rows;
  Object? _error;
  String _search = '';
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final rows = await _api.fetchAwaitingPis();
      if (mounted) setState(() => _rows = rows);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<AwaitingPi> get _filteredRows {
    final rows = _rows ?? const <AwaitingPi>[];
    final query = _search.trim().toLowerCase();
    if (query.isEmpty) return rows;
    return rows.where((row) {
      return [
        row.csNumber,
        row.buyer,
        row.style,
        row.usn,
        row.itemName,
        row.supplierName,
        row.bookingLabel,
      ].any((value) => value.toLowerCase().contains(query));
    }).toList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openAddPi() {
    final picked = [
      for (final r in _rows ?? const <AwaitingPi>[])
        if (_selected.contains(r.key)) r,
    ];
    if (picked.map((r) => r.supplierId).toSet().length > 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A PI is from one supplier: select rows of one supplier'),
        ),
      );
      return;
    }
    context.go(
      Uri(
        path: '/dev/pi-management/add',
        queryParameters: picked.isEmpty
            ? null
            : {'lines': picked.map((r) => r.key).join(',')},
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _topBar(),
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
                  child: _rows == null
                      ? BookingLoadState(error: _error, onRetry: _load)
                      : LayoutBuilder(
                          // Below 1000px the flexed columns get too narrow, so
                          // the table scrolls sideways at a readable width.
                          builder: (context, constraints) =>
                              constraints.maxWidth >= 1000
                              ? _table()
                              : SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: SizedBox(
                                    width: 1000,
                                    height: constraints.maxHeight,
                                    child: _table(),
                                  ),
                                ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar() => LayoutBuilder(
    builder: (context, constraints) {
      const title = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          HeaderTitle(title: 'Awaiting PI Submission'),
          Breadcrumb(
            crumbs: ['Dashboard', 'PI Management', 'Awaiting PI Submission'],
          ),
        ],
      );
      final narrow = constraints.maxWidth < 900;
      final actions = Wrap(
        alignment: narrow ? WrapAlignment.start : WrapAlignment.end,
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
            label: _selected.isEmpty ? 'Add PI' : 'Add PI (${_selected.length})',
            icon: Icons.add,
            iconLeading: true,
            backgroundColor: const Color(0xFF171717),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            borderRadius: 5,
            fontSize: 12,
            onPressed: _openAddPi,
          ),
          NotificationIconButton(onTap: () {}),
          ChatIconButton(onTap: () {}),
        ],
      );
      if (narrow) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [title, const SizedBox(height: 12), actions],
        );
      }
      return Row(
        children: [title, const SizedBox(width: 16), Expanded(child: actions)],
      );
    },
  );

  Widget _table() {
    final filteredRows = _filteredRows;
    final pageCount = (filteredRows.length / _pageSize).ceil().clamp(1, 9999);
    final currentPage = _page.clamp(1, pageCount);
    final pageRows = filteredRows
        .skip((currentPage - 1) * _pageSize)
        .take(_pageSize)
        .toList();
    final selectedOnPage = pageRows
        .where((row) => _selected.contains(row.key))
        .length;

    return UniversalTableWidget<AwaitingPi>(
      pageKey: 'awaiting_pi_submission',
      rows: pageRows,
      allRows: filteredRows,
      pinHeader: true,
      pageFiltered: _search.trim().isNotEmpty,
      unfilteredCount: _rows!.length,
      emptyText: 'No PI is awaited.',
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
        onPageChanged: (value) => setState(() => _page = value),
      ),
      columns: [
        UniversalListColumn<AwaitingPi>(
          label: '',
          flex: 3,
          textAlign: TextAlign.center,
          headerBuilder: (context) => _checkbox(
            selectedOnPage == 0
                ? false
                : selectedOnPage == pageRows.length
                ? true
                : null,
            () => setState(() {
              final keys = pageRows.map((r) => r.key);
              selectedOnPage == pageRows.length
                  ? _selected.removeAll(keys)
                  : _selected.addAll(keys);
            }),
          ),
          valueOf: (_) => '',
          cellBuilder: (context, row) => _checkbox(
            _selected.contains(row.key),
            () => setState(() {
              if (!_selected.remove(row.key)) _selected.add(row.key);
            }),
          ),
        ),
        _column('CS Number', 8, (r) => r.csNumber),
        _column('Buyer', 11, (r) => r.buyer),
        _column('Style', 9, (r) => r.style),
        _column('USN', 10, (r) => r.usn),
        _column('Item Name', 14, (r) => r.itemName),
        _column('Supplier', 14, (r) => r.supplierName),
        _column('Booking ID', 9, (r) => r.bookingLabel),
        _column('Qty', 10, (r) => '${formatBookingQty(r.qty)} ${r.unit}'.trim()),
        _column('Booking Date', 10, (r) => formatBookingApiDate(r.bookingDate)),
        _column(
          'Delivery Date',
          10,
          (r) => formatBookingApiDate(r.deliveryDate),
        ),
      ],
    );
  }

  UniversalListColumn<AwaitingPi> _column(
    String label,
    int flex,
    String Function(AwaitingPi) value,
  ) => UniversalListColumn<AwaitingPi>(
    label: label,
    flex: flex,
    filterKey: label,
    hasFilter: true,
    valueOf: value,
    cellBuilder: (context, row) => Text(
      value(row).isEmpty ? '-' : value(row),
      style: AppTextStyles.tableData.copyWith(color: const Color(0xFF2F2F2F)),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );

  Widget _checkbox(bool? value, VoidCallback onTap) => SizedBox(
    width: 26,
    height: 26,
    child: Checkbox(
      value: value,
      tristate: true,
      onChanged: (_) => onTap(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
  );
}
