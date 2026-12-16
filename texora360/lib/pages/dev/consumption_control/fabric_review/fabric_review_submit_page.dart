import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../model/consumption_control/fabric_review_model.dart';
import '../../../../model/status/statusmap.dart';
import '../../../../services/fetchapi.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/search_widget.dart';
import '../../../../widgets/selecting_and_copying_text.dart';
import '../../../../widgets/universal_table_widget.dart';
import 'fabric_review_list_page.dart';

/// Consumption Control → Fabric Review → Submit Details, opened by the list
/// page's "View Submit". Same table as the list.
class FabricReviewSubmitPage extends StatefulWidget {
  final FetchApi? api;

  const FabricReviewSubmitPage({super.key, this.api});

  @override
  State<FabricReviewSubmitPage> createState() => _FabricReviewSubmitPageState();
}
class _FabricReviewSubmitPageState extends State<FabricReviewSubmitPage> {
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
    _loadSubmittedFabricReviews();
  }

  Future<void> _loadSubmittedFabricReviews() async {
    final requestVersion = ++_requestVersion;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final result = await _api.fetchFabricReviews(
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

  FabricReviewRow _toRow(FabricReviewItem item) => FabricReviewRow(
    csNumber: item.csNumber,
    buyer: item.buyer,
    style: item.style,
    material: item.material,
    costed: item.costed,
    factory: item.factory,
    merchant: item.merchant,
    assigned: item.assigned,
    dueDay: item.dueDay,
    status: item.status == 'cad_approved'
        ? 'CAD Approved'
        : costSheetStatusLabel(item.status),
    itemId: item.itemId,
    costSheetId: item.costSheetId,
    orderBookId: item.orderBookId,
    overdue: item.overdue,
  );

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _currentPage = 1);
      _loadSubmittedFabricReviews();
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
      content: AppSelectionArea(
        child: SafeArea(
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
                          Text('Could not load submitted Fabric Reviews. $_error'),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _loadSubmittedFabricReviews,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  else if (_rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(48),
                      child: Center(
                        child: Text('No CAD approved Fabric Reviews found.'),
                      ),
                    )
                  else
                    FabricReviewTable(
                      pageKey: 'fabric_review_submit',
                      onRowTap: (row) => context.go(
                        '/dev/consumption-control/fabric-review/details'
                        '?itemId=${row.itemId}'
                        '&orderBookId=${row.orderBookId}'
                        '&cs=${Uri.encodeQueryComponent(row.csNumber)}'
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
                          _loadSubmittedFabricReviews();
                        },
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
        HeaderTitle(title: 'Fabric Review Submit', selectable: true),
        Breadcrumb(
          crumbs: ['Dashboard', 'Fabric Review', 'Submit Details'],
          routes: ['/dev/dashboard', '/dev/consumption-control/fabric-review'],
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
