import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/theme/app_colors.dart';
import '../../../model/cost_sheet/cost_sheet_model.dart';
import '../../../model/order_book/order_book_import_result_model.dart';
import '../../../model/order_book/order_book_summary_model.dart';
import '../../../model/permission/permission_codes.dart';
import '../../../model/po_order_book/po_order_book_order_summary_model.dart';
import '../../../model/status/statusmap.dart';
import '../../../models/order_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_text_styles.dart';
import 'add_orders/repeat_order_page.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/universal_table_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/permission_guard.dart';
import '../../../widgets/row_action_menu.dart';
import '../../../widgets/live_refresh.dart';
import 'package:texora360/pages/dev/PO/po_details_dialog.dart';
import 'package:texora360/pages/dev/PO/po_list_dialog.dart';
/// The OAN an order shows in the list, which is also its cost sheet
/// number: `G<yy>-<order book id>`, served per order by GET
/// /cost-sheets/order-numbers (see backend2's OrderBookOAN).
///
/// Built server-side, not here, because it has one source of truth in two
/// states: an order has this number from the moment it's booked, and the
/// cost sheet row — which isn't created until someone saves one — is
/// stamped with that same number when it appears, after which the stored
/// one is what's served. The dash is only for a row the response didn't
/// cover.
String oanLabel(String costSheetOrderNo) =>
    costSheetOrderNo.isEmpty ? '—' : '#$costSheetOrderNo';

/// The Order Book screen: title/breadcrumb + search/actions header, the
/// order data table, and pagination.
class OrderBookPage extends StatefulWidget {
  const OrderBookPage({super.key});

  @override
  State<OrderBookPage> createState() => _OrderBookPageState();
}

class _OrderBookPageState extends State<OrderBookPage>
    with LiveRefresh<OrderBookPage> {
  static const _pageSize = 20;

  /// The page the user was last on, kept outside the State because the OAN
  /// link (and the other `go` destinations) replace this route instead of
  /// stacking on it: coming back builds a brand new State, which would
  /// otherwise land on page 1. Clamped on load, so a stale value from a
  /// since-shortened list is harmless.
  static int _lastPage = 1;
  final FetchApi _fetchApi = FetchApi();
  List<OrderBookSummary> _orders =
      []; //A list of orders (buyer, brand, style, factory...)

  /// Each order's own POs, rolled up server-side (GET /po-orderbook/
  /// summary) — keyed by order id so building a row is an O(1) lookup
  /// instead of scanning every PO for each order.
  Map<int, PoOrderBookOrderSummary> _poSummaries = {};

  /// Each order's OAN — which is its cost sheet number (GET
  /// /cost-sheets/order-numbers) — keyed by order id. Every order the
  /// caller can see is in here, cost sheet saved or not (see [oanLabel]).
  Map<int, String> _costSheetOrderNos = {};

  /// Saved cost sheet id per order id (0/absent = no cost sheet yet).
  Map<int, int> _costSheetIds = {};
  String _searchQuery = '';
  final _searchController = TextEditingController();
  int _currentPage = _lastPage;
  bool _isLoading = true;
  String? _error;

  List<OrderBookSummary> get _filteredOrders {
    if (_searchQuery.isEmpty) return _orders;
    final query = _searchQuery.toLowerCase();
    return _orders.where((order) {
      return oanLabel(
            _costSheetOrderNos[order.id] ?? '',
          ).toLowerCase().contains(query) ||
          order.buyerName.toLowerCase().contains(query) ||
          order.brand.toLowerCase().contains(query) ||
          order.styleNum.toLowerCase().contains(query);
    }).toList();
  }

  void _onSearchChanged(String value) {
    setState(() {
      _searchQuery = value;
      _currentPage = _lastPage = 1;
    });
  }

  /// The table's "Clear all": the search box too.
  void _clearSearch() {
    _searchController.clear();
    _onSearchChanged('');
  }

  /// True ONLY at 1440–1919 screen width (the Figma 1440 design).
  /// 1920+ and everything below 1440 keep the original layout.
  bool get _isLaptop =>
      MediaQuery.sizeOf(context).width >= 1024 &&
      MediaQuery.sizeOf(context).width < 1441;

  @override
  void initState() {
    super.initState();
    _loadOrders();
    // Live (#1464): reload when these change on the server, or after a
    // reconnect.
    listenLive(
      resources: const {'orderbook', 'poorderbook', 'costsheet'},
      onChange: _loadOrders,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _fetchApi.close();
    super.dispose();
  }

  Future<void> _loadOrders() async {
    // Already have a list on screen (a reload after coming back from
    // View PO / Edit / Add PO …): keep showing it and refresh quietly,
    // instead of blanking the page behind a spinner.
    final hasData = _orders.isNotEmpty;
    setState(() {
      _isLoading = !hasData;
      _error = null;
    });
    try {
      // A caller with cs_view_all (e.g. ADMIN) sees every order in their
      // groups, not just their own — the same set the Capacity Board totals.
      final all = canDo(context, PermissionCodes.csViewAll);
      final results = await Future.wait([
        _fetchApi.fetchOrderBookSummaries(pageSize: 100, all: all),
        _fetchApi.fetchPoOrderBookOrderSummaries(all: all),
        _fetchApi.fetchCostSheetOrderNumbers(all: all),
      ]);
      final orders = results[0] as List<OrderBookSummary>;
      final poSummaries = results[1] as List<PoOrderBookOrderSummary>;
      final costSheetNumbers = results[2] as List<CostSheetOrderNumber>;
      if (!mounted) return;
      setState(() {
        _orders = orders
            .where((order) => !isOrderBookDraftStatus(order.status))
            .toList();
        _poSummaries = {for (final s in poSummaries) s.orderBookId: s};
        _costSheetOrderNos = {
          for (final n in costSheetNumbers) n.orderBookId: n.orderNo,
        };
        _costSheetIds = {
          for (final n in costSheetNumbers) n.orderBookId: n.costSheetId,
        };
        // Keep the page the user was on. This runs again every time they
        // come back from a pushed route (view PO, edit, add PO, repeat
        // order), and resetting to 1 there threw away their place in the
        // list. Clamped in case the reloaded list is now shorter.
        _isLoading = false;
        _currentPage = _lastPage = _currentPage.clamp(1, _totalPages);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        // A failed background refresh keeps the list already on screen.
        if (!hasData) _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _openAddOrder(AddOrderAction action) async {
    final code = switch (action) {
      AddOrderAction.newOrder => PermissionCodes.obCreateOrder,
      AddOrderAction.repeatOrder => PermissionCodes.obRepeatOrder,
      AddOrderAction.devToConvertCosting => PermissionCodes.obConvertCosting,
    };
    if (!await ensurePermission(context, code) || !mounted) return;
    switch (action) {
      case AddOrderAction.newOrder:
        await context.push('/dev/order-book/new-order');
        await _loadOrders();
      case AddOrderAction.repeatOrder:
        context.go('/dev/order-book/repeat-order');
      case AddOrderAction.devToConvertCosting:
        context.go('/dev/order-book/convert-costing');
    }
  }

  /// "Import" button: uploads an Order Book Excel template (the layout the
  /// Template button downloads) and books every row as an order + PO
  /// (POST /orderbook/import). Rows already stored are skipped server-side,
  /// and any other Excel layout is rejected there. Needs ob_create_order.
  Future<void> _importOrderBookExcel() async {
    if (!await ensurePermission(context, PermissionCodes.obCreateOrder) ||
        !mounted) {
      return;
    }
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
    );
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 20),
              Expanded(child: Text('Importing orders...')),
            ],
          ),
        ),
      ),
    );
    OrderBookImportResult? result;
    String? error;
    try {
      result = await _fetchApi.importOrderBookExcel(bytes, picked.name);
    } on OrderBookApiException catch (e) {
      error = e.message;
    } catch (e) {
      error = 'Failed to import orders: $e';
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();

    if (result == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error ?? 'Import failed')));
      return;
    }
    await _loadOrders();
    if (!mounted) return;
    await _showImportResult(result);
  }

  /// "Template" button: downloads the orders in the database as an Excel
  /// file in the Order Book template layout (GET /orderbook/export) — the
  /// only layout the Import button accepts.
  Future<void> _downloadOrderBookTemplate() async {
    try {
      final bytes = await _fetchApi.downloadOrderBookExcel();
      await FileSaver.instance.saveFile(
        name: 'Order_books',
        bytes: bytes,
        fileExtension: 'xlsx',
        includeExtension: true,
        mimeType: MimeType.microsoftExcel,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not download the template')),
      );
    }
  }

  Future<void> _showImportResult(OrderBookImportResult result) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import Complete'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Rows read: ${result.totalRows}'),
              Text('New buyers added: ${result.buyersCreated.length}'),
              Text('New factories added: ${result.factoriesCreated.length}'),
              // Text('Orders added: ${result.ordersCreated}'),
              Text('POs added: ${result.posCreated}'),
              Text('Skipped (already in database): ${result.skippedExisting}'),
              Text(
                'Skipped (repeated in this sheet): ${result.skippedDuplicate}',
              ),
              Text('Not imported: ${result.failed.length}'),
              if (result.buyersCreated.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'New buyers were added with only their name — complete '
                  'their details from the Buyer page: '
                  '${result.buyersCreated.join(', ')}',
                ),
              ],
              if (result.factoriesCreated.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'New factories were added — check them on the Company '
                  'List page: ${result.factoriesCreated.join(', ')}',
                ),
              ],
              if (result.failed.isNotEmpty || result.skipped.isNotEmpty) ...[
                const SizedBox(height: 12),
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        ..._importRowSection(
                          'Not imported — fix these rows in the sheet and '
                          'upload it again:',
                          result.failed,
                          AppColors.statusAtRiskText,
                        ),
                        if (result.failed.isNotEmpty &&
                            result.skipped.isNotEmpty)
                          const SizedBox(height: 12),
                        ..._importRowSection(
                          'Skipped — already exists, nothing new to add:',
                          result.skipped,
                          AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  /// One titled list of import rows ("Row N: reason") for the Import
  /// Complete dialog; nothing when [rows] is empty.
  List<Widget> _importRowSection(
    String title,
    List<OrderBookImportFailure> rows,
    Color color,
  ) {
    if (rows.isEmpty) return const [];
    return [
      Text(
        '$title (${rows.length})',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 4),
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(
            'Row ${r.row}: ${r.reason}',
            style: TextStyle(color: color),
          ),
        ),
    ];
  }

  /// OAN link: opens this order's cost sheet (created on its first save).
  Future<void> _openCostSheet(OrderRow row) async {
    final orderId = row.orderId;
    if (orderId == 0) return;
    if (!await ensurePermission(context, PermissionCodes.csViewLess) ||
        !mounted) {
      return;
    }
    // go, not push: push leaves the browser URL on the Order Book, so a
    // reload would land back here instead of on the cost sheet. `from`
    // tells the cost sheet to return here after Submit/Approve.
    context.go('/dev/cost-sheet/details?orderBookId=$orderId&from=order-book');
  }



   /// OAN link: opens this order's details page.
Future<void> _openOrderDetails(OrderRow row) async {
  final orderId = row.orderId;
  if (orderId == 0) return;
  if (!await ensurePermission(context, PermissionCodes.obViewDetails) ||
      !mounted) {
    return;
  }
  // push, not go: Back returns to this list with its page and search intact.
  await context.push('/dev/order-book/details', extra: orderId);
}
      Future<void> _openPo(OrderRow row) async {
    final orderId = row.orderId;
    if (orderId == 0 || row.po == '—') return;
    if (!await ensurePermission(context, PermissionCodes.obViewDetails) ||
        !mounted) {
      return;
    }
    try {
      // Same scope as the table. With csViewAll the table counts every
      // user's POs, so the list has to ask for them all as well.
      final all = canDo(context, PermissionCodes.csViewAll);
      final pos = await _fetchApi.fetchPoOrderBookSummaries(
        orderBookId: orderId,
        pageSize: 100,
        all: all,
      );
      if (!mounted || pos.isEmpty) return;

      // Decide from what the table showed (PO#N or a single number), so
      // the click always matches the label the user clicked.
      final shownCount = _poSummaries[orderId]?.poNumbers.length ?? pos.length;
      if (shownCount <= 1 && pos.length == 1) {
        await showPoDetailsDialog(context, pos.first); // one PO: details
      } else {
        await showPoListDialog(context, pos); // several POs: list
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load POs: $e')),
      );
    }
  }
  /// Whether [orderId] already has a saved cost sheet (the server only
  /// creates one on its first save). Falls back to the cost sheet id from the
  /// list load if the lookup itself fails.
  Future<bool> _hasCostSheet(int orderId) async {
    try {
      final result = await _fetchApi.fetchOrderCostSheet(orderId);
      return result.costSheet != null;
    } catch (_) {
      return (_costSheetIds[orderId] ?? 0) > 0;
    }
  }

  Future<void> _handleRowAction(OrderRow row, RowAction action) async {
    final orderId = row.orderId;
    if (orderId == 0) return;
    final code = switch (action) {
      RowAction.viewPo => PermissionCodes.obViewDetails,
      RowAction.edit => PermissionCodes.obEditOrder,
      RowAction.addPo => PermissionCodes.obAddPo,
      RowAction.repeatOrder => PermissionCodes.obRepeatOrder,
      RowAction.delete => PermissionCodes.obDeleteOrder,
    };
    if (!await ensurePermission(context, code) || !mounted) return;

    switch (action) {
      case RowAction.viewPo:
        await _openOrderDetails(row);
        return;
      case RowAction.edit:
        // The id goes in the URL, so refreshing the Edit Order page
        // reopens the same order.
        context.go('/dev/order-book/new-order?id=$orderId');
      case RowAction.addPo:
        await context.push('/dev/order-book/add-po', extra: orderId);
        await _loadOrders();
      case RowAction.repeatOrder:
        await context.push(
          '/dev/order-book/repeat-order',
          extra: RepeatOrderRouteArgs(sourceOrderId: orderId),
        );
        await _loadOrders();
      case RowAction.delete:
        // An order whose cost sheet has been created can't be deleted.
        if (await _hasCostSheet(orderId)) {
          if (!mounted) return;
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Cannot delete order'),
              content: Text(
                'Order ${row.csNumber} cannot be deleted because it already '
                'has a cost sheet.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
          return;
        }
        if (!mounted) return;
        final confirmed = await showConfirmationPopup(
          context,
          message: 'Delete order ${row.csNumber}?',
        );
        if (confirmed != true) return;
        try {
          await _fetchApi.deleteOrderBook(orderId);
          await _loadOrders();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Order deleted successfully')),
            );
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to delete order: $e')),
            );
          }
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = _isLaptop;

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: isLaptop
              ? const EdgeInsets.only(left: 10, right: 10, top: 12, bottom: 12)
              : const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TopBar(
                onAddOrderSelected: _openAddOrder,
                onSearchChanged: _onSearchChanged,
                searchController: _searchController,
                onExport: _importOrderBookExcel,
                onDownloadTemplate: _downloadOrderBookTemplate,
              ),
              const SizedBox(height: 20),
              Expanded(
                child: Padding(
                  // At 1440–1919 the table card insets 16 more on each side
                  // so its edges sit 16px inside the top bar. Everywhere
                  // else: unchanged.
                  padding: EdgeInsets.zero,
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
                      border: Border.fromBorderSide(
                        BorderSide(color: AppColors.border),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // The table draws the pager (TablePager).
                        Expanded(child: _buildTable()),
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

  Widget _buildTable() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Failed to load orders', style: AppTextStyles.pageTitle),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadOrders, child: const Text('Retry')),
          ],
        ),
      );
    }
    // An empty result keeps the table (header and filters) and says why.
    final filteredOrders = _filteredOrders;

    final start = (_currentPage - 1) * _pageSize;
    final end = (start + _pageSize).clamp(0, filteredOrders.length);
    final tableRows = filteredOrders
        .map((order) => _toTableRow(order, _poSummaries[order.id]))
        .toList();
    final pageRows = tableRows.sublist(start, end);

    return UniversalTableWidget(
      pageKey: 'order_book',
      rows: pageRows,
      allRows: tableRows,
      pageFiltered: _searchQuery.isNotEmpty,
      unfilteredCount: _orders.length,
      onClearAllFilters: _clearSearch,
      emptyText: 'No orders found',
      // The Total row covers every order in the list, not just the page on
      // screen, so its quantity, PO and style figures don't shrink as the
      // user pages through.
      totalRows: tableRows,
      pinHeader: true,
      showTotalRow: false,
      serialStart: start,
      // The table draws the pager, and pages a column-filtered result
      // itself (SL from 01).
      pager: TablePager(
        page: _currentPage,
        pageCount: _totalPages,
        onPageChanged: (page) =>
            setState(() => _currentPage = _lastPage = page),
        pageSize: _pageSize,
      ),
      onRowAction: _handleRowAction,
      onPoTap: _openPo,
      onOanTap: _openOrderDetails, 
      onRowTap: _openCostSheet,
    );
  }

  int get _totalPages =>
      _filteredOrders.isEmpty ? 1 : (_filteredOrders.length / _pageSize).ceil();

  OrderRow _toTableRow(OrderBookSummary order, PoOrderBookOrderSummary? po) {
    final poNumbers = po?.poNumbers ?? const <String>[];
    final display = poNumbers.length > 1 ? 'PO#${poNumbers.length}' : poNumbers.join();
    final orderQuantity = po?.orderQty ?? 0;
    final pcd = po?.pcd ?? '';
    final shipDate = po?.shipDate ?? '';

    return OrderRow(
      orderId: order.id,
      csNumber: oanLabel(_costSheetOrderNos[order.id] ?? ''),
      buyer: order.buyerName,
      brand: order.brand,
      style: order.styleNum,
      styleImage: order.styleImage,
      po: display.isEmpty ? '—' : display,
      factory: order.factory.isEmpty ? '—' : order.factory,
      orderQty: orderQuantity == 0 ? '—' : _formatQuantity(orderQuantity),
      shipDate: _formatDate(shipDate),
      predShipDate: '—',
      predShipDelta: '—',
      predShipDeltaStatus: ShipDeltaStatus.onTime,
      // Health, current stage and priority aren't computed yet — left null
      // so the table shows a hyphen instead of a placeholder badge.
      pcdDate: _formatDate(pcd),
      // Booked with "Add size later" — the size breakdown is still owed.
      alert: order.sizeLater ? 'Size pending' : '—',
      tna: '—',
      aiExtractedBy: order.aiExtracted ? order.aiExtractedByName : null,
      aiExtractedAt: order.aiExtractedAt,
    );
  }

  String _formatQuantity(int quantity) {
    final digits = quantity.toString();
    final formatted = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => ',',
    );
    return '$formatted PCs';
  }

  String _formatDate(String value) {
    if (value.isEmpty) return '—';
    final date = DateTime.tryParse(value);
    if (date == null) return value;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${date.day.toString().padLeft(2, '0')} '
        '${months[date.month - 1]}, ${date.year}';
  }
}

class _TopBar extends StatelessWidget {
  final ValueChanged<AddOrderAction> onAddOrderSelected;
  final ValueChanged<String>? onSearchChanged;
  final TextEditingController? searchController;
  final VoidCallback? onExport;
  final VoidCallback? onDownloadTemplate;

  const _TopBar({
    required this.onAddOrderSelected,
    this.onSearchChanged,
    this.searchController,
    this.onExport,
    this.onDownloadTemplate,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 900;

        // Only 1024–1439 (laptop) uses the single-row compact layout.
        // 1440+ (desktop) and everything below 1024 keep their previous
        // layouts untouched.
        final screenWidth = MediaQuery.sizeOf(context).width;
        final isLaptop = screenWidth >= 1024 && screenWidth < 1441;

        if (isMobile) {
          // Mobile-only layout: unchanged.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HeaderTitle(title: 'Order Book'), //selectable: true
                        Breadcrumb(
                          crumbs: ['Dashboard', 'Order Book'],
                          routes: ['/dev/dashboard', null],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  const NotificationIconButton(),
                  const SizedBox(width: 8),
                  const ChatIconButton(),
                ],
              ),
              const SizedBox(height: 16),
              OrderBookActionButtons(
                onExport: onExport,
                onDownloadTemplate: onDownloadTemplate,
                onDraftList: () => _openDraftList(context),
                onAddPo: () => context.go('/dev/order-book/add-po'),
                onAddOrderSelected: (action) => onAddOrderSelected(action),
                onSearchChanged: onSearchChanged,
                searchController: searchController,
              ),
            ],
          );
        }

        if (isLaptop) {
          return SizedBox(
            width: double.infinity,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Order Book',
                      style: AppTextStyles.pageTitle.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Dashboard',
                            style: AppTextStyles.breadcrumb.copyWith(
                              fontSize: 10,
                            ),
                          ),
                          TextSpan(
                            text: '  ›  ',
                            style: AppTextStyles.breadcrumb.copyWith(
                              fontSize: 10,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          TextSpan(
                            text: 'Order Book',
                            style: AppTextStyles.breadcrumbActive.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                OrderBookActionButtons(
                  compact: true,
                  onExport: onExport,
                  onDownloadTemplate: onDownloadTemplate,
                  onDraftList: () => _openDraftList(context),
                  onAddPo: () => context.go('/dev/order-book/add-po'),
                  onAddOrderSelected: (action) => onAddOrderSelected(action),
                  onSearchChanged: onSearchChanged,
                  searchController: searchController,
                ),
                const SizedBox(width: 8),
                const NotificationIconButton(),
                const SizedBox(width: 8),
                const ChatIconButton(),
              ],
            ),
          );
        }

        // Original layout — UNCHANGED for tablet (900–1023), desktop
        // (1440–1919) and large desktop (1920+).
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
                  HeaderTitle(title: 'Order Book'), //selectable: true
                  Breadcrumb(
                    crumbs: ['Dashboard', 'Order Book'],
                    routes: ['/dev/dashboard', null],
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OrderBookActionButtons(
                    onExport: onExport,
                    onDownloadTemplate: onDownloadTemplate,
                    onDraftList: () => _openDraftList(context),
                    onAddPo: () => context.go('/dev/order-book/add-po'),
                    onAddOrderSelected: (action) => onAddOrderSelected(action),
                    onSearchChanged: onSearchChanged,
                    searchController: searchController,
                  ),
                  const NotificationIconButton(),
                  const ChatIconButton(),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// "Draft List" — needs ob_view_drafts.
Future<void> _openDraftList(BuildContext context) async {
  if (!await ensurePermission(context, PermissionCodes.obViewDrafts) ||
      !context.mounted) {
    return;
  }
  context.go('/dev/order-book/drafts-list');
}
