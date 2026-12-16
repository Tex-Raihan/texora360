import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../calculations/tna_calculation.dart';
import '../../../model/cost_sheet/cost_sheet_model.dart';
import '../../../models/order_model.dart';
import '../../../models/tna_row_model.dart';
import '../../../services/fetchapi.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/pagination_widget.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/universal_table_widget.dart';

class TnaPage extends StatefulWidget {
  final FetchApi? fetchApi;

  const TnaPage({super.key, this.fetchApi});

  @override
  State<TnaPage> createState() => _TnaPageState();
}

class _TnaPageState extends State<TnaPage> {
  static const _pageSize = 18;

  late final FetchApi _api = widget.fetchApi ?? FetchApi();

  List<CostSheetListItem> _items = const [];
  String _searchQuery = '';
  int _currentPage = 1;
  bool _loading = true;
  String? _error;

  /// Each order's T&A, loaded when its page is first shown.
  final Map<int, Future<TnaReport?>> _reports = {};
  final Map<int, Future<TnaBuyerRows>> _buyers = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _api.fetchCostSheetList();
      if (!mounted) return;
      setState(() {
        _items = [
          for (final item in items)
            if (item.orderBookId != null) item,
        ];
        _reports.clear();
        _buyers.clear();
        _currentPage = 1;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<CostSheetListItem> get _filteredItems {
    if (_searchQuery.isEmpty) return _items;
    final query = _searchQuery.toLowerCase();
    return _items
        .where(
          (i) =>
              'T&A-${i.id}'.toLowerCase().contains(query) ||
              i.orderNo.toLowerCase().contains(query) ||
              i.buyer.toLowerCase().contains(query) ||
              i.style.toLowerCase().contains(query),
        )
        .toList();
  }

  int get _totalPages {
    final count = _filteredItems.length;
    return count == 0 ? 1 : (count / _pageSize).ceil();
  }

  List<CostSheetListItem> get _pageItems {
    final items = _filteredItems;
    final start = (_currentPage - 1) * _pageSize;
    final end = (start + _pageSize).clamp(0, items.length);
    return start >= items.length ? const [] : items.sublist(start, end);
  }

  Future<TnaReport?> _reportFor(int orderBookId) =>
      _reports.putIfAbsent(orderBookId, () async {
        try {
          return await TnaReport.load(_api, orderBookId, buyerCache: _buyers);
        } catch (_) {
          return null; // the row still shows the cost sheet list's fields
        }
      });

  Future<List<TnaRow>> _loadPageRows(List<CostSheetListItem> items) async {
    final reports = await Future.wait([
      for (final item in items) _reportFor(item.orderBookId!),
    ]);
    return [
      for (var i = 0; i < items.length; i++) _toRow(items[i], reports[i]),
    ];
  }

  Future<void> _openRow(TnaRow row) async {
    final orderBookId = row.orderBookId;
    if (orderBookId == null) return;
    if (!await ensurePermission(context, PermissionCodes.tnaViewDetails) ||
        !mounted) {
      return;
    }
    context.go('/dev/tna/details?orderBookId=$orderBookId');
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
                onSearch: (value) => setState(() {
                  _searchQuery = value.trim();
                  _currentPage = 1;
                }),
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
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _table(),
                        Padding(
                          padding: const EdgeInsets.all(16),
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
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _table() {
    if (_loading) return const _Message.loading();
    if (_error != null) {
      return _Message(
        'Could not load T&A list.\n$_error',
        actionLabel: 'Retry',
        onAction: _load,
      );
    }
    final items = _pageItems;
    if (items.isEmpty) {
      return _Message(
        _searchQuery.isEmpty
            ? 'No T&A yet — save a cost sheet for an order to start its T&A.'
            : 'No matching T&A',
      );
    }
    return FutureBuilder<List<TnaRow>>(
      key: ValueKey(items.map((i) => i.id).join(',')),
      future: _loadPageRows(items),
      builder: (context, snapshot) {
        final rows = snapshot.data;
        if (rows == null) return const _Message.loading();
        return TnaTableWidget(
        pageKey: 'tna', 
        rows: rows, 
        serialStart: (_currentPage - 1) * _pageSize,
        onRowTap: _openRow);
      },
    );
  }
}

/// One list row from a cost sheet and (when it loaded) its T&A.
TnaRow _toRow(CostSheetListItem item, TnaReport? report) {
  final data = report?.data;
  String date(String? value) =>
      formatTnaDate(DateTime.tryParse(value?.trim() ?? ''));
  final poNumbers = {
    for (final po in data?.purchaseOrders ?? const [])
      if (po.poNumber.trim().isNotEmpty) po.poNumber.trim(),
  };
  return TnaRow(
    id: 'T&A-${item.id}',
    orderBookId: item.orderBookId,
    oan: _orDash(item.orderNo),
    buyer: _orDash(data?.orderBook.buyerName ?? item.buyer),
    style: _orDash(data?.orderBook.styleNum ?? item.style),
    styleImage:item.styleImage,
    poNumber: poNumbers.isEmpty ? '-' : poNumbers.join(', '),
    orderQty: data == null
        ? formatTnaQty(item.qty.toDouble())
        : formatTnaQty(data.orderQty.toDouble()),
    pcdDate: date(data?.pcd),
    shipDate: date(data?.shipDate ?? item.shipment),
    sample: _progressOf(report?.section(tnaSampleLabel)),
    fabric: _progressOf(report?.section(tnaFabricLabel)),
    stitchingTrim: _progressOf(report?.section(tnaStitchingTrimsLabel)),
    finishingTrim: _progressOf(report?.section(tnaFinishingTrimsLabel)),
    fileApprovals: _progressOf(report?.section(tnaFileApprovalsLabel)),
    risk: report?.overallRisk,
  );
}

/// A card's share of done items, coloured by its highest open risk (green
/// once everything is done); null for a card with no items.
TnaProgress? _progressOf(TnaSection? section) {
  final lines = section?.lines ?? const <TnaLine>[];
  if (lines.isEmpty) return null;
  final completed = lines.where((l) => l.isCompleted).length;
  final status = completed == lines.length
      ? TnaStatus.good
      : switch (tnaHighestRisk(lines.where((l) => !l.isCompleted))) {
          OrderPriority.low => TnaStatus.good,
          OrderPriority.medium => TnaStatus.warning,
          OrderPriority.high => TnaStatus.danger,
          null => null,
        };
  return TnaProgress(
    percentage: (completed * 100 / lines.length).round(),
    status: status,
  );
}

String _orDash(String value) => value.trim().isEmpty ? '-' : value.trim();

class _Message extends StatelessWidget {
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _Message(String this.message, {this.actionLabel, this.onAction});

  const _Message.loading()
    : message = null,
      actionLabel = null,
      onAction = null;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 16),
      child: Center(
        child: message == null
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    message!,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.subText,
                  ),
                  if (actionLabel != null) ...[
                    const SizedBox(height: 12),
                    TextButton(onPressed: onAction, child: Text(actionLabel!)),
                  ],
                ],
              ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final ValueChanged<String> onSearch;

  const _TopBar({required this.onSearch});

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
              HeaderTitle(title: 'T&A'),
              SizedBox(height: 4),
              Breadcrumb(crumbs: ['Dashboard', 'T&A'], routes: ['/dev/dashboard', null],
),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SearchWidget(
                width: Responsive.isMobile(context) ? 220 : 280,
                onChanged: onSearch,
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
