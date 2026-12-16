import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../model/consumption_control/trims_and_others_model.dart';
import '../../../../model/status/statusmap.dart';
import '../../../../services/fetchapi.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/search_widget.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../fabric_review/fabric_review_list_page.dart';

/// Consumption Control → Trims And Others → Submit, opened by the list page's
/// "View Submit". The list's table with SL in place of the tick boxes.
class TrimsAndOthersSubmitPage extends StatefulWidget {
  final FetchApi? api;

  const TrimsAndOthersSubmitPage({super.key, this.api});

  @override
  State<TrimsAndOthersSubmitPage> createState() =>
      _TrimsAndOthersSubmitPageState();
}

class _TrimsAndOthersSubmitPageState extends State<TrimsAndOthersSubmitPage> {
  static const _pageSize = 15;

  late final FetchApi _api = widget.api ?? FetchApi();
  final _search = TextEditingController();
  Timer? _searchDebounce;
  int _currentPage = 1;
  int _totalCount = 0;
  List<FabricReviewRow> _rows = const [];
  bool _isLoading = true;
  String? _error;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    _loadSubmittedTrimsAndOthers();
  }

  Future<void> _loadSubmittedTrimsAndOthers() async {
    final requestVersion = ++_requestVersion;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final result = await _api.fetchTrimsAndOthers(
        page: _currentPage,
        pageSize: _pageSize,
        search: _search.text,
        submitted: true,
      );
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _rows = result.items.map(_toRow).toList();
        _totalCount = result.totalCount;
        _currentPage = result.page;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  FabricReviewRow _toRow(TrimsAndOthersItem item) {
    final review = item.review;
    const categoryLabels = {
      'trim': 'Stitching Trims',
      'packing': 'Packing Trims',
      'mis': 'Value Addition',
      'other': 'Other Charge',
    };

    return FabricReviewRow(
      csNumber: review.csNumber,
      buyer: review.buyer,
      style: review.style,
      category: item.categoryLabel.isNotEmpty
          ? item.categoryLabel
          : categoryLabels[item.category] ?? item.category,
      material: review.material,
      costed: review.costed,
      factory: review.factory,
      merchant: review.merchant,
      assigned: review.assigned,
      dueDay: review.dueDay,
      status: review.status == 'cad_approved'
          ? 'CAD Approved'
          : costSheetStatusLabel(review.status),
      itemId: review.itemId,
      costSheetId: review.costSheetId,
      orderBookId: review.orderBookId,
      overdue: review.overdue,
    );
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _currentPage = 1);
      _loadSubmittedTrimsAndOthers();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // Shares the screen height left after the top bar, table header, pager
    // and padding between the rows, so a full page fits without scrolling.
    final rowHeight = ((MediaQuery.sizeOf(context).height - 240) / _pageSize)
        .clamp(32.0, 56.0);

    return PageLayout(
      content: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: Responsive.isMobile(context)
                ? const EdgeInsets.all(12)
                : isLaptop
                    ? Responsive.pagePadding(context)
                    : const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TopBar(
                  searchController: _search,
                  onSearchChanged: _onSearchChanged,
                ),
                const SizedBox(height: 16),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        Text(
                          'Could not load submitted Trims and Others. $_error',
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _loadSubmittedTrimsAndOthers,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                else if (_rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(
                      child: Text('No CAD approved Trims and Others found.'),
                    ),
                  )
                else
                  FabricReviewTable(
                    pageKey: 'trims_and_others_submit',
                    showCategory: true,
                    onRowTap: (row) => context.go(
                      '/dev/consumption-control/trims-and-others/details'
                      '?cs=${Uri.encodeQueryComponent(row.csNumber)}'
                      '&costSheetId=${row.costSheetId}'
                      '&orderBookId=${row.orderBookId}'
                      '&from=submit',
                    ),
                    onCsTap: (row) => context.go(
                      '/dev/cost-sheet/details${row.orderBookId > 0 ? '?orderBookId=${row.orderBookId}' : ''}',
                    ),
                    rows: _rows,
                    allRows: _rows,
                    rowHeight: rowHeight,
                    pager: TablePager(
                      page: _currentPage,
                      pageCount: (_totalCount / _pageSize)
                          .ceil()
                          .clamp(1, 1 << 30)
                          .toInt(),
                      pageSize: _pageSize,
                      onPageChanged: (page) {
                        setState(() => _currentPage = page);
                        _loadSubmittedTrimsAndOthers();
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Title and breadcrumb on the left; search, notifications and chat on the
/// right. The actions drop under the title on narrow screens.
class _TopBar extends StatelessWidget {
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;

  const _TopBar({
    required this.searchController,
    required this.onSearchChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    const title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HeaderTitle(title: 'Trims And Others Submit', selectable: true),
        Breadcrumb(
          crumbs: ['Dashboard', 'Trims And Others', 'Submit Details'],
          routes: [
            '/dev/dashboard',
            '/dev/consumption-control/trims-and-others',
          ],
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final searchWidth = isLaptop ? 300.0 : 438.0;

        final actions = Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            SearchWidget(
              width: constraints.maxWidth < searchWidth
                  ? constraints.maxWidth
                  : searchWidth,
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
