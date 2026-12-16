import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/calendar_widget.dart';
import '../../../model/buyer/buyer_summary_model.dart';
import '../../../model/company/factory_model.dart';
import '../../../model/order_projection/order_projection_model.dart';
import '../../../model/order_projection/order_projection_summary_model.dart';
import '../../../model/status/statusmap.dart';
import '../../../services/fetchapi.dart';
import '../../../services/auth_storage.dart';
import '../../../services/version_conflict.dart';
import '../../../widgets/version_conflict_popup.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/confirmation_popup.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/filter_widget.dart';
import '../../../utility/table_values.dart';
import '../../../widgets/universal_table_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/input_form_fields.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/row_action_menu.dart';
import '../../../widgets/stat_card_widget.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/selecting_and_copying_text.dart';
import '../../../services/table_filter_store.dart';

// A projection's brand is one of its buyer's brands (#1851), each a whole
// name: a brand with a comma in it stays one brand.
Iterable<String> _buyerBrandNames(BuyerSummary buyer) =>
    buyer.brands.map((value) => value.trim());

// ═══════════════════════════════════════════════════════════════════
// Order Projection list columns (Figma): SL first, PCD / Delivery date
// labels. Flex only decides how the SPARE width is shared; every column
// always gets at least its minWidth.
// ═══════════════════════════════════════════════════════════════════
const List<ForecastTableColumn> _projectionListColumns = [
  ForecastTableColumn(label: 'SL', flex: 10, minWidth: 40),
  ForecastTableColumn(label: 'Projection\nNumber', flex: 18, minWidth: 92),
  ForecastTableColumn(label: 'Buyer', flex: 24, minWidth: 110),
  ForecastTableColumn(label: 'Brand', flex: 14, minWidth: 60),
  ForecastTableColumn(label: 'Style', flex: 20, minWidth: 115),
  ForecastTableColumn(label: 'Product', flex: 20, minWidth: 80),
  ForecastTableColumn(label: 'Item\nDescription', flex: 48, minWidth: 130),
  ForecastTableColumn(label: 'Order Status', flex: 23, minWidth: 118),
  ForecastTableColumn(label: 'Order\nQTY', flex: 18, minWidth: 96),
  ForecastTableColumn(label: 'PCD\nDate', flex: 18, minWidth: 96),
  ForecastTableColumn(label: 'Delivery\nDate', flex: 18, minWidth: 96),
  ForecastTableColumn(label: 'FOB', flex: 12, minWidth: 64),
  ForecastTableColumn(label: 'CM', flex: 12, minWidth: 64),
  ForecastTableColumn(label: 'SMV', flex: 10, minWidth: 52),
  ForecastTableColumn(label: 'EPM', flex: 12, minWidth: 64),
  ForecastTableColumn(label: 'Productivity', flex: 18, minWidth: 100),
  ForecastTableColumn(label: 'Machine\nEarning', flex: 13, minWidth: 78),
  ForecastTableColumn(label: 'Action', flex: 11, minWidth: 55),
];

const List<ForecastTableColumn> _projectionListColumnsLaptop = [
  ForecastTableColumn(label: 'SL', flex: 8, minWidth: 28),
  ForecastTableColumn(label: 'Projection\nNumber', flex: 22, minWidth: 70),
  ForecastTableColumn(label: 'Buyer', flex: 20, minWidth: 65),
  ForecastTableColumn(label: 'Brand', flex: 12, minWidth: 45),
  ForecastTableColumn(label: 'Style', flex: 18, minWidth: 75),
  ForecastTableColumn(label: 'Product', flex: 16, minWidth: 55),
  ForecastTableColumn(label: 'Item\nDescription', flex: 26, minWidth: 85),
  ForecastTableColumn(label: 'Order Status', flex: 24, minWidth: 92),
  ForecastTableColumn(label: 'Order\nQTY', flex: 15, minWidth: 55),
  ForecastTableColumn(label: 'PCD\nDate', flex: 16, minWidth: 62),
  ForecastTableColumn(label: 'Delivery\nDate', flex: 16, minWidth: 62),
  ForecastTableColumn(label: 'FOB', flex: 11, minWidth: 45),
  ForecastTableColumn(label: 'CM', flex: 11, minWidth: 45),
  ForecastTableColumn(label: 'SMV', flex: 10, minWidth: 40),
  ForecastTableColumn(label: 'EPM', flex: 11, minWidth: 45),
  ForecastTableColumn(label: 'Productivity', flex: 18, minWidth: 62),
  ForecastTableColumn(label: 'Machine\nEarning', flex: 14, minWidth: 55),
  ForecastTableColumn(label: 'Action', flex: 22, minWidth: 48),
];

const EdgeInsets _projectionCellPadding = EdgeInsets.only(
  top: 4,
  right: 4,
  bottom: 4,
  left: 8,
);
const EdgeInsets _projectionCenteredCellPadding = EdgeInsets.symmetric(
  horizontal: 4,
  vertical: 4,
);

/// Table header background (Figma).
const Color _projectionHeaderBg = Color(0xFFF9FAFB);

// --- Add Projection dialog fields -----------------------------------------

List<AddRowField> _buildAddProjectionFields({
  required List<BuyerSummary> buyers,
  required List<Factory> factories,
  bool includeDroppedStatus = false,
}) => [
  AddRowField.dropdown(
    label: 'Factory',
    hintText: 'Select or enter allocated factory',
    options: factories
        .map((factory) => factory.fullName.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList(),
    flex: 14,
    minWidth: 180,
  ),
  AddRowField.dropdown(
    label: 'Buyer',
    hintText: 'Select a buyer',
    options: buyers
        .map((buyer) => buyer.buyerName.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList(),
    flex: 14,
    minWidth: 180,
  ),
  AddRowField.dropdown(
    label: 'Brand',
    hintText: 'Select a brand',
    options: buyers
        .expand(_buyerBrandNames)
        .where((brand) => brand.isNotEmpty)
        .toSet()
        .toList(),
    flex: 14,
    minWidth: 180,
  ),
  AddRowField.text(
    label: 'Style',
    hintText: 'Enter a style',
    flex: 12,
    minWidth: 150,
  ),
  AddRowField.text(
    label: 'Product',
    hintText: 'Enter product name',
    flex: 14,
    minWidth: 180,
  ),
  AddRowField.text(
    label: 'Item Description',
    hintText: 'Enter item description',
    flex: 18,
    minWidth: 220,
  ),
  AddRowField.dropdown(
    label: 'Order Status',
    hintText: 'Select or enter order status',
    options: [
      'In Discussion',
      'Awaiting PO',
      if (includeDroppedStatus) 'Dropped',
    ],
    flex: 14,
    minWidth: 200,
  ),
  AddRowField.text(
    label: 'Order QTY',
    hintText: 'Enter Order QTY',
    flex: 12,
    minWidth: 180,
  ),
  AddRowField.date(label: 'Ship Date', flex: 12, minWidth: 200),
  AddRowField.date(label: 'Production Month', flex: 12, minWidth: 200),
  AddRowField.currency(
    label: 'FOB',
    hintText: 'Enter FOB',
    flex: 12,
    minWidth: 180,
  ),
  AddRowField.currency(
    label: 'CM',
    hintText: 'Enter CM',
    flex: 12,
    minWidth: 180,
  ),
  AddRowField.text(
    label: 'SMV',
    hintText: 'Enter SMV',
    flex: 12,
    minWidth: 180,
  ),
  // EPM is system generated: CM / SMV. The popup renders it read-only and
  // recomputes it whenever CM or SMV changes (see _AddRowsPopupState).
  AddRowField.currency(
    label: 'EPM',
    hintText: 'Auto (CM / SMV)',
    flex: 12,
    minWidth: 180,
  ),
  AddRowField.text(
    label: 'Productivity',
    hintText: 'Enter productivity',
    flex: 12,
    minWidth: 180,
  ),
  AddRowField.currency(
    label: 'Machine Earning',
    hintText: 'Enter machine earning',
    flex: 14,
    minWidth: 220,
  ),
];

Map<String, List<String>> _buildBrandOptionsByBuyer(List<BuyerSummary> buyers) {
  final options = <String, List<String>>{};
  for (final buyer in buyers) {
    final buyerName = buyer.buyerName.trim();
    if (buyerName.isEmpty) continue;

    final buyerBrands = options.putIfAbsent(buyerName, () => <String>[]);
    for (final name in _buyerBrandNames(buyer)) {
      if (name.isNotEmpty && !buyerBrands.contains(name)) {
        buyerBrands.add(name);
      }
    }
  }
  return options;
}

// --- Add Block Capacity dialog fields -------------------------------------

List<AddRowField> _buildAddBlockCapacityFields({
  required List<BuyerSummary> buyers,
  required List<Factory> factories,
}) => [
  AddRowField.dropdown(
    label: 'Factory',
    hintText: 'Select or enter allocated factory',
    options: factories
        .map((factory) => factory.fullName.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList(),
    flex: 14,
    minWidth: 200,
  ),
  AddRowField.dropdown(
    label: 'Buyer',
    hintText: 'Select or enter a buyer',
    options: buyers
        .map((buyer) => buyer.buyerName.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList(),
    flex: 14,
    minWidth: 200,
  ),
  AddRowField.date(label: 'Month', flex: 12, minWidth: 160),
  AddRowField.text(
    label: 'QTY',
    hintText: 'Enter QTY',
    flex: 10,
    minWidth: 130,
  ),
  AddRowField.text(
    label: 'SMV',
    hintText: 'Enter SMV',
    flex: 10,
    minWidth: 130,
  ),
  AddRowField.currency(
    label: 'EPM',
    hintText: 'Enter EPM',
    flex: 12,
    minWidth: 160,
  ),
];

const List<BoxShadow> _forecastCardShadow = [
  BoxShadow(
    color: Color(0x14000000),
    offset: Offset(0, 1),
    blurRadius: 4,
    spreadRadius: 0,
  ),
];

class OrderProjectionPage extends StatefulWidget {
  const OrderProjectionPage({super.key});

  @override
  State<OrderProjectionPage> createState() => _OrderProjectionPageState();
}

class _OrderProjectionPageState extends State<OrderProjectionPage> {
  static const _pageSize = 16;

  final FetchApi _fetchApi = FetchApi();
  List<OrderProjectionSummary> _projections = const [];
  String _searchQuery = '';
  String? _selectedFactory;
  String? _selectedBuyer;
  String? _selectedBrand;
  String? _selectedStyle;
  String? _selectedProduct;
  String? _selectedOrderStatus;
  DateTime? _selectedDate;
  int _currentPage = 1;
  bool _isLoading = true;
  bool _canChangeOrderStatus = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOrderStatusAccess();
    _loadProjections();
  }

  Future<void> _loadOrderStatusAccess() async {
    final role = (await AuthStorage.role ?? '').trim().toLowerCase();
    if (!mounted) return;
    setState(() {
      _canChangeOrderStatus =
          role == 'merchandiser' || role == 'head of merchant';
    });
  }

  @override
  void dispose() {
    _fetchApi.close();
    super.dispose();
  }

  Future<void> _loadProjections() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      // A caller with cs_view_all (e.g. ADMIN) sees every projection in
      // their groups, not just their own — the same set the Capacity Board
      // totals.
      final rows = await _fetchApi.fetchAllOrderProjectionSummaries(
        all: canDo(context, PermissionCodes.csViewAll),
      );
      if (!mounted) return;
      setState(() {
        _projections = rows.where((row) => !row.isCancelled).toList();
        _currentPage = 1;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  List<OrderProjectionSummary> get _filteredRows {
    final query = _searchQuery.trim().toLowerCase();
    return _projections.where((row) {
      final matchesSearch =
          query.isEmpty ||
          [
            row.projectionNumber,
            row.buyerName,
            row.brand,
            row.style,
            row.product,
            row.itemDescription,
            row.factory,
            row.orderType.label,
            row.orderStatus.label,
            row.orderQty.toString(),
            row.pcdDate,
            row.deliveryDate,
            row.fob.toString(),
            row.cm.toString(),
            row.smv.toString(),
            row.epm.toString(),
            row.productivity.toString(),
            row.machineEarning.toString(),
          ].any((value) => value.toLowerCase().contains(query));
      final matchesDate =
          _selectedDate == null ||
          _sameDate(row.pcdDate, _selectedDate!) ||
          _sameDate(row.deliveryDate, _selectedDate!);
      return matchesSearch &&
          (_selectedFactory == null || row.factory == _selectedFactory) &&
          (_selectedBuyer == null || row.buyerName == _selectedBuyer) &&
          (_selectedBrand == null || row.brand == _selectedBrand) &&
          (_selectedStyle == null || row.style == _selectedStyle) &&
          (_selectedProduct == null || row.product == _selectedProduct) &&
          (_selectedOrderStatus == null ||
              row.orderStatus.label == _selectedOrderStatus) &&
          matchesDate;
    }).toList();
  }

  List<OrderProjectionSummary> get _cardRows {
    final filters = TableFilterStore.getFilters('order_projection');
    if (filters.isEmpty) return _filteredRows;
    final columns = _buildTableColumns(false, const []);
    return _filteredRows.where((row) {
      for (final entry in filters.entries) {
        if (entry.key < 0 || entry.key >= columns.length) continue;
        final valueOf = columns[entry.key].valueOf;
        if (valueOf != null && !entry.value.contains(valueOf(row))) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  List<String> _filterOptions(String Function(OrderProjectionSummary) value) =>
      _projections
          .map(value)
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

  bool _sameDate(String value, DateTime date) {
    final parsed = DateTime.tryParse(value);
    return parsed != null &&
        parsed.year == date.year &&
        parsed.month == date.month &&
        parsed.day == date.day;
  }

  void _setFilter(ValueChanged<String?> setter, String? value) {
    setState(() {
      setter(value);
      _currentPage = 1;
    });
  }

  void _clearFilters() {
    setState(() {
      _selectedFactory = null;
      _selectedBuyer = null;
      _selectedBrand = null;
      _selectedStyle = null;
      _selectedProduct = null;
      _selectedOrderStatus = null;
      _selectedDate = null;
      _currentPage = 1;
    });
    // The table's column filters and sort too.
    TableFilterStore.clearTable('order_projection');
  }

  int get _totalPages {
    final count = _filteredRows.length;
    return count == 0 ? 1 : (count / _pageSize).ceil();
  }

  List<OrderProjectionSummary> get _pageRows {
    final rows = _filteredRows;
    final start = (_currentPage - 1) * _pageSize;
    if (start >= rows.length) return const [];
    final end = (start + _pageSize).clamp(0, rows.length);
    return rows.sublist(start, end);
  }

  Future<void> _openAddProjectionDialog() async {
    if (!await ensurePermission(context, PermissionCodes.opCreateProjection) ||
        !mounted) {
      return;
    }
    try {
      final (buyers, factories) = await _loadProjectionFormOptions(
        selectableOnly: true,
      );
      if (!mounted) return;
      final brandsByBuyer = _buildBrandOptionsByBuyer(buyers);

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AddRowsPopup(
          title: 'Add Projection',
          fields: _buildAddProjectionFields(
            buyers: buyers,
            factories: factories,
          ),
          brandOptionsByBuyer: brandsByBuyer,
          showActionsColumn: true,
          maxWidth: 1580,
          submitLabel: 'Save',
          compactForLaptop: true,
          onSubmit: (rows) => _saveProjections(rows, buyers),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to open Add Projection: $error')),
      );
    }
  }

  /// The Buyer and Factory options of the projection and capacity dialogs.
  ///
  /// A projection may only be made for a selectable buyer (#1851), so with
  /// [selectableOnly] the list holds just those. Editing a projection whose
  /// buyer has since become Inactive keeps that buyer ([keepBuyerId]) so
  /// the row can still be saved; the backend only re-checks the buyer when
  /// it changes. Block capacity may name any buyer.
  Future<(List<BuyerSummary>, List<Factory>)> _loadProjectionFormOptions({
    bool selectableOnly = false,
    int? keepBuyerId,
  }) async {
    final results = await Future.wait<Object>([
      _fetchApi.fetchSummaries(selectable: selectableOnly),
      _fetchApi.fetchFactories(),
    ]);
    final buyers = List<BuyerSummary>.of(results[0] as List<BuyerSummary>);
    final factories = results[1] as List<Factory>;

    if (selectableOnly &&
        keepBuyerId != null &&
        keepBuyerId != 0 &&
        !buyers.any((b) => b.id == keepBuyerId)) {
      final all = await _fetchApi.fetchSummaries();
      buyers.addAll(all.where((b) => b.id == keepBuyerId));
    }

    if (buyers.isEmpty || factories.isEmpty) {
      throw StateError(
        selectableOnly
            ? 'At least one active, set-up buyer and one factory must exist '
                  'before adding projections.'
            : 'At least one buyer and factory must exist before managing projections.',
      );
    }
    return (buyers, factories);
  }

  /// Someone else changed this record after the list was loaded: say so and
  /// replace the list with what is stored now.
  Future<void> _onVersionConflict(VersionConflictException e) async {
    if (!mounted) return;
    await showVersionConflictPopup(context, e);
    if (!mounted) return;
    await _loadProjections();
  }

  Future<void> _openEditProjectionDialog(
    OrderProjectionSummary projection,
  ) async {
    try {
      final (buyers, factories) = await _loadProjectionFormOptions(
        selectableOnly: true,
        keepBuyerId: projection.buyerId,
      );
      if (!mounted) return;
      final brandsByBuyer = _buildBrandOptionsByBuyer(buyers);
      // A projection saved before #1851 may carry a brand that isn't one of
      // its buyer's: keep it pickable so the row can still be updated as is.
      final ownBrand = projection.brand.trim();
      final ownBrands = brandsByBuyer[projection.buyerName.trim()];
      if (ownBrand.isNotEmpty &&
          ownBrands != null &&
          !ownBrands.contains(ownBrand)) {
        ownBrands.add(ownBrand);
      }

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AddRowsPopup(
          title: 'Edit Projection',
          fields: _buildAddProjectionFields(
            buyers: buyers,
            factories: factories,
            includeDroppedStatus: true,
          ),
          brandOptionsByBuyer: brandsByBuyer,
          initialRows: [_projectionToFormRow(projection)],
          allowMultipleRows: false,
          showActionsColumn: false,
          maxWidth: 1580,
          submitLabel: 'Update',
          compactForLaptop: true,
          onSubmit: (rows) => _updateProjection(
            projection.id,
            rows.single,
            buyers,
            version: projection.version,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to edit projection: $error')),
      );
    }
  }

  Map<String, String> _projectionToFormRow(OrderProjectionSummary projection) =>
      {
        'Factory': projection.factory,
        'Buyer': projection.buyerName,
        'Brand': projection.brand,
        'Style': projection.style,
        'Product': projection.product,
        'Item Description': projection.itemDescription,
        'Order Status': projection.orderStatus.label,
        'Order QTY': projection.orderQty.toString(),
        'Ship Date': _toDisplayDate(projection.shipDate),
        'Production Month': _toDisplayDate(projection.productionMonth),
        'FOB': projection.fob.toString(),
        'CM': projection.cm.toString(),
        'SMV': projection.smv.toString(),
        'EPM': projection.epm.toString(),
        'Productivity': projection.productivity.toString(),
        'Machine Earning': projection.machineEarning.toString(),
      };

  Future<void> _updateProjection(
    int id,
    Map<String, String> row,
    List<BuyerSummary> buyers, {
    int? version,
  }) async {
    final buyer = buyers.firstWhere((item) => item.buyerName == row['Buyer']);
    try {
      await _patchProjectionRow(id, row, buyer, version);
    } on VersionConflictException catch (e) {
      await _onVersionConflict(e);
      return;
    }
    await _loadProjections();
  }

  Future<void> _patchProjectionRow(
    int id,
    Map<String, String> row,
    BuyerSummary buyer,
    int? version,
  ) async {
    await _fetchApi.patchOrderProjection(id, {
      'buyerId': buyer.id,
      'brand': row['Brand'],
      'brandId': buyer.brandIdFor(row['Brand']),
      'style': row['Style'],
      'product': row['Product'],
      'itemDescription': row['Item Description'],
      'factory': row['Factory'],
      'orderStatus': _orderStatusFromLabel(row['Order Status']!).value,
      'orderQty': int.parse(row['Order QTY']!),
      'pcdDate': _toIsoDate(row['Production Month']!),
      'deliveryDate': _toIsoDate(row['Ship Date']!),
      'fob': double.parse(row['FOB']!),
      'cm': double.parse(row['CM']!),
      'smv': double.parse(row['SMV']!),
      'epm': double.parse(row['EPM']!),
      'productivity': int.parse(row['Productivity']!),
      'machineEarning': double.parse(row['Machine Earning']!),
    }, version: version);
  }

  Future<void> _saveProjections(
    List<Map<String, String>> rows,
    List<BuyerSummary> buyers,
  ) async {
    for (final row in rows) {
      final buyerName = row['Buyer'] ?? '';
      final buyer = buyers.where((item) => item.buyerName == buyerName).first;

      await _fetchApi.createOrderProjection(
        OrderProjection(
          buyerId: buyer.id,
          brand: row['Brand'] ?? '',
          brandId: buyer.brandIdFor(row['Brand']),
          style: row['Style'] ?? '',
          product: row['Product'] ?? '',
          itemDescription: row['Item Description'] ?? '',
          factory: row['Factory'] ?? '',
          orderType: OrderProjectionType.newOrder,
          orderStatus: _orderStatusFromLabel(row['Order Status'] ?? ''),
          orderQty: int.parse(row['Order QTY']!),
          pcdDate: _toIsoDate(row['Production Month']!),
          deliveryDate: _toIsoDate(row['Ship Date']!),
          fob: double.parse(row['FOB']!),
          cm: double.parse(row['CM']!),
          smv: double.parse(row['SMV']!),
          epm: double.parse(row['EPM']!),
          productivity: int.parse(row['Productivity']!),
          machineEarning: double.parse(row['Machine Earning']!),
        ),
      );
    }

    await _loadProjections();
  }

  OrderProjectionStatus _orderStatusFromLabel(String label) =>
      OrderProjectionStatus.values.firstWhere(
        (status) => status.label == label,
        orElse: () => OrderProjectionStatus.inDiscussion,
      );

  String _toIsoDate(String value) {
    final parts = value.split('/');
    if (parts.length != 3) return value;
    return '${parts[2]}-${parts[1].padLeft(2, '0')}-${parts[0].padLeft(2, '0')}';
  }

  String _toDisplayDate(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return value;
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<void> _saveBlockCapacities(
    List<Map<String, String>> rows,
    List<BuyerSummary> buyers,
  ) async {
    for (final row in rows) {
      final buyerName = row['Buyer'] ?? '';
      final buyer = buyers.where((item) => item.buyerName == buyerName).first;

      await _fetchApi.createOrderProjection(
        OrderProjection(
          recordType: OrderProjectionRecordType.capacity,
          factory: row['Factory'] ?? '',
          buyerId: buyer.id,
          buyerName: buyerName,
          pcdDate: _toIsoDate(row['Month'] ?? ''),
          orderQty: int.tryParse(row['QTY'] ?? '') ?? 0,
          smv: double.tryParse(row['SMV'] ?? '') ?? 0,
          epm: double.tryParse(row['EPM'] ?? '') ?? 0,
        ),
      );
    }
    await _loadProjections();
  }

  Map<String, String> _capacityToFormRow(OrderProjectionSummary projection) => {
    'Factory': projection.factory,
    'Buyer': projection.buyerName,
    'Month': _toDisplayDate(projection.productionMonth),
    'QTY': projection.orderQty.toString(),
    'SMV': projection.smv.toString(),
    'EPM': projection.epm.toString(),
  };

  Future<void> _updateBlockCapacity(
    int id,
    Map<String, String> row,
    List<BuyerSummary> buyers, {
    int? version,
  }) async {
    final buyerName = row['Buyer'] ?? '';
    final buyer = buyers.where((item) => item.buyerName == buyerName).first;

    try {
      await _fetchApi.patchOrderProjection(id, {
        'factory': row['Factory'],
        'buyerId': buyer.id,
        'buyerName': buyerName,
        'pcdDate': _toIsoDate(row['Month'] ?? ''),
        'orderQty': int.tryParse(row['QTY'] ?? '') ?? 0,
        'smv': double.tryParse(row['SMV'] ?? '') ?? 0,
        'epm': double.tryParse(row['EPM'] ?? '') ?? 0,
      }, version: version);
    } on VersionConflictException catch (e) {
      await _onVersionConflict(e);
      return;
    }
    await _loadProjections();
  }

  Future<void> _openEditBlockCapacityDialog(
    OrderProjectionSummary projection,
  ) async {
    try {
      final (buyers, factories) = await _loadProjectionFormOptions();
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AddRowsPopup(
          title: 'Edit Block Capacity',
          fields: _buildAddBlockCapacityFields(
            buyers: buyers,
            factories: factories,
          ),
          initialRows: [_capacityToFormRow(projection)],
          allowMultipleRows: false,
          showActionsColumn: false,
          maxWidth: 1580,
          submitLabel: 'Update',
          showRequiredMarker: false,
          compactForLaptop: true,
          onSubmit: (rows) => _updateBlockCapacity(
            projection.id,
            rows.single,
            buyers,
            version: projection.version,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to edit block capacity: $error')),
      );
    }
  }

  Future<void> _openAddBlockCapacityDialog() async {
    if (!await ensurePermission(
          context,
          PermissionCodes.opManageBlockCapacity,
        ) ||
        !mounted) {
      return;
    }
    try {
      final (buyers, factories) = await _loadProjectionFormOptions();
      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AddRowsPopup(
          title: 'Add Block Capacity',
          fields: _buildAddBlockCapacityFields(
            buyers: buyers,
            factories: factories,
          ),
          showActionsColumn: true,
          maxWidth: 1580,
          submitLabel: 'Save',
          showRequiredMarker: false,
          compactForLaptop: true,
          onSubmit: (rows) => _saveBlockCapacities(rows, buyers),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to open Add Block Capacity: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _pageRows;
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: isLaptop
              ? Responsive.pagePadding(context)
              : const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _OrderProjectionHeader(
                onSearchChanged: (query) {
                  setState(() {
                    _searchQuery = query;
                    _currentPage = 1;
                  });
                },
                onAddProjection: _openAddProjectionDialog,
                onBlockCapacity: _openAddBlockCapacityDialog,
              ),
              const SizedBox(height: 20),
              _StatCardsRow(rows: _cardRows),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x14000000),
                        offset: Offset(0, 1),
                        blurRadius: 20,
                        spreadRadius: 0,
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                        child: ProjectionFiltersRow(
                          factoryOptions: _filterOptions((row) => row.factory),
                          buyerOptions: _filterOptions((row) => row.buyerName),
                          brandOptions: _filterOptions((row) => row.brand),
                          styleOptions: _filterOptions((row) => row.style),
                          productOptions: _filterOptions((row) => row.product),
                          orderStatusOptions: _filterOptions(
                            (row) => row.orderStatus.label,
                          ),
                          selectedFactory: _selectedFactory,
                          selectedBuyer: _selectedBuyer,
                          selectedBrand: _selectedBrand,
                          selectedStyle: _selectedStyle,
                          selectedProduct: _selectedProduct,
                          selectedOrderStatus: _selectedOrderStatus,
                          selectedDate: _selectedDate,
                          onFactoryChanged: (value) => _setFilter(
                            (value) => _selectedFactory = value,
                            value,
                          ),
                          onBuyerChanged: (value) => _setFilter(
                            (value) => _selectedBuyer = value,
                            value,
                          ),
                          onBrandChanged: (value) => _setFilter(
                            (value) => _selectedBrand = value,
                            value,
                          ),
                          onStyleChanged: (value) => _setFilter(
                            (value) => _selectedStyle = value,
                            value,
                          ),
                          onProductChanged: (value) => _setFilter(
                            (value) => _selectedProduct = value,
                            value,
                          ),
                          onOrderStatusChanged: (value) => _setFilter(
                            (value) => _selectedOrderStatus = value,
                            value,
                          ),
                          onDateChanged: (value) => setState(() {
                            _selectedDate = value;
                            _currentPage = 1;
                          }),
                          onClear: _clearFilters,
                        ),
                      ),
                      // The table draws the pager (TablePager).
                      Expanded(child: _buildTable(rows)),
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

  Widget _buildTable(List<OrderProjectionSummary> rows) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Failed to load projections', style: AppTextStyles.pageTitle),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadProjections,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (rows.isEmpty) {
      return const Center(child: Text('No order projections found'));
    }
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // Align (top) lets the bordered table hug its rows when the page has
    // few of them, instead of stretching a big empty bordered box.
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: isLaptop ? 8 : 16),
        child: OrderProjectionTableWidget<OrderProjectionSummary>(
          pageKey: 'order_projection',
          onFiltersChanged: () => setState(() {}),
          columns: _buildTableColumns(isLaptop, rows),
          rows: rows,
          // Column filters cover every projection, and the table draws the
          // pager (paging a filtered result itself).
          allRows: _filteredRows,
          pager: TablePager(
            page: _currentPage,
            pageCount: _totalPages,
            onPageChanged: (page) => setState(() => _currentPage = page),
            pageSize: _pageSize,
          ),
          showOuterBorder: true,
          pinHeader: true,
          showLeftBorder: false,
        ),
      ),
    );
  }

  List<OrderProjectionColumn<OrderProjectionSummary>> _buildTableColumns(
    bool isLaptop,
    List<OrderProjectionSummary> pageRows,
  ) {
    final specs = isLaptop
        ? _projectionListColumnsLaptop
        : _projectionListColumns;
    bool isCapacity(OrderProjectionSummary row) =>
        row.recordType == OrderProjectionRecordType.capacity;
    String projectionOnly(OrderProjectionSummary row, String value) =>
        isCapacity(row) ? '' : value;

    // Each column's text, for its filter and sort (B5); null for SL and
    // Action. Indexes match [cells].
    final values = <String Function(OrderProjectionSummary)?>[
      null, // SL
      (row) => row.projectionNumber,
      (row) => row.buyerName,
      (row) => projectionOnly(row, row.brand),
      (row) => projectionOnly(row, row.style),
      (row) => projectionOnly(row, row.product),
      (row) => projectionOnly(row, row.itemDescription),
      (row) => projectionOnly(row, row.orderStatus.label),
      (row) => '${_formatInteger(row.orderQty)} PCs',
      (row) => _formatDate(row.productionMonth),
      (row) => projectionOnly(row, _formatDate(row.shipDate)),
      (row) => projectionOnly(row, _formatMoney(row.fob)),
      (row) => projectionOnly(row, _formatMoney(row.cm)),
      (row) => _formatDecimal(row.smv),
      (row) => _formatMoney(row.epm),
      (row) => projectionOnly(row, _formatInteger(row.productivity)),
      (row) => projectionOnly(row, _formatMoney(row.machineEarning)),
      null, // Action
    ];

    final cells = <Widget Function(BuildContext, OrderProjectionSummary)>[
      // SL: numbered by the table (OrderProjectionColumn.serial).
      (context, row) => const SizedBox.shrink(),
      (context, row) => _projectionLink(context, row),
      (context, row) => _cell(context, row.buyerName),
      (context, row) => _cell(context, projectionOnly(row, row.brand)),
      (context, row) => isCapacity(row)
          ? const SizedBox.shrink()
          : _ProjectionStyleCell(text: row.style),
      (context, row) => _cell(context, projectionOnly(row, row.product)),
      (context, row) =>
          _cell(context, projectionOnly(row, row.itemDescription)),
      (context, row) => _orderStatusCell(context, row),
      (context, row) => _cell(context, '${_formatInteger(row.orderQty)} PCs'),
      (context, row) => _cell(context, _formatDate(row.productionMonth)),
      (context, row) =>
          _cell(context, projectionOnly(row, _formatDate(row.shipDate))),
      (context, row) =>
          _cell(context, projectionOnly(row, _formatMoney(row.fob))),
      (context, row) =>
          _cell(context, projectionOnly(row, _formatMoney(row.cm))),
      (context, row) => _cell(context, _formatDecimal(row.smv)),
      (context, row) => _cell(context, _formatMoney(row.epm)),
      (context, row) =>
          _cell(context, projectionOnly(row, _formatInteger(row.productivity))),
      (context, row) =>
          _cell(context, projectionOnly(row, _formatMoney(row.machineEarning))),
      (context, row) => _scaleForLaptop(
        context,
        ProjectionRowActionMenuButton(
          onSelected: (action) => _handleProjectionAction(row, action),
        ),
      ),
    ];

    return [
      for (var i = 0; i < specs.length; i++)
        if (i == 0)
          // SL: the table numbers the rows, across pages and from 01 for a
          // filtered result.
          OrderProjectionColumn<OrderProjectionSummary>.serial(
            spec: specs[i],
            builder: (context, serial) =>
                _cell(context, serial.toString().padLeft(2, '0'), center: true),
          )
        else
          OrderProjectionColumn<OrderProjectionSummary>(
            spec: specs[i],
            cellBuilder: cells[i],
            valueOf: i < values.length ? values[i] : null,
            // SL and Action are centred; every other column is left-aligned.
            centered: i == specs.length - 1,
          ),
    ];
  }

  /// Table cell text: up to two lines (long buyer names wrap like the Figma
  /// "Mountain / Hardwear"), still selectable.
  Widget _cell(BuildContext context, String value, {bool center = false}) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final rowTextStyle = AppTextStyles.forecastTableCell.copyWith(
      color: const Color(0xFF3E3E3E),
      fontSize: isLaptop ? 10 : 14,
      fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
      height: 1.2,
      letterSpacing: 0,
    );
    return SelectionArea(
      child: Text(
        value,
        style: rowTextStyle,
        textAlign: center ? TextAlign.center : TextAlign.left,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  /// Projection number as a blue underlined link; opens the edit dialog.
  Widget _projectionLink(BuildContext context, OrderProjectionSummary row) {
    const linkColor = Color(0xFF2084FF);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _handleProjectionAction(row, ProjectionRowAction.edit),
        child: Text(
          row.projectionNumber,
          style: const TextStyle(
            color: linkColor,
            decoration: TextDecoration.underline,
            decorationColor: linkColor,
          ),
        ),
      ),
    );
  }

  Widget _scaleForLaptop(BuildContext context, Widget child) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    return isLaptop
        ? Transform.scale(
            scale: 0.85,
            alignment: Alignment.center,
            child: child,
          )
        : child;
  }

  Widget _orderStatusCell(BuildContext context, OrderProjectionSummary row) {
    if (row.recordType == OrderProjectionRecordType.capacity) {
      return const SizedBox.shrink();
    }
    final (backgroundColor, textColor) = _statusColors(row.orderStatus);
    final pill = _ProjectionStatusPill(
      label: row.orderStatus.label,
      bgColor: backgroundColor,
      textColor: textColor,
    );
    if (!_canChangeOrderStatus) {
      return _scaleForLaptop(context, pill);
    }
    return _scaleForLaptop(
      context,
      PopupMenuButton<OrderProjectionStatus>(
        tooltip: 'Change order status',
        initialValue: row.orderStatus,
        position: PopupMenuPosition.under,
        offset: const Offset(0, 4),
        onSelected: (status) => _changeProjectionStatus(row, status),
        itemBuilder: (context) => OrderProjectionStatus.values
            .map(
              (status) => PopupMenuItem<OrderProjectionStatus>(
                value: status,
                child: Row(
                  children: [
                    Expanded(child: Text(status.label)),
                    if (status == row.orderStatus)
                      const Icon(Icons.check, size: 18),
                  ],
                ),
              ),
            )
            .toList(),
        child: pill,
      ),
    );
  }

  Future<void> _changeProjectionStatus(
    OrderProjectionSummary row,
    OrderProjectionStatus status,
  ) async {
    if (!_canChangeOrderStatus) return;
    if (status == row.orderStatus) return;

    if (status == OrderProjectionStatus.dropped) {
      final confirmed = await showConfirmationPopup(
        context,
        message:
            'Are you sure you want to drop ${row.projectionNumber} and move it to Dropped Orders?',
      );
      if (confirmed != true || !mounted) return;
    }

    try {
      final changes = <String, dynamic>{'orderStatus': status.value};
      if (status == OrderProjectionStatus.dropped) {
        changes.addAll({
          'isCancelled': true,
          'actionStatus': orderProjectionCancelStatus,
        });
      }
      await _fetchApi.patchOrderProjection(
        row.id,
        changes,
        version: row.version,
      );
      await _loadProjections();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == OrderProjectionStatus.dropped
                ? '${row.projectionNumber} moved to Dropped Orders.'
                : '${row.projectionNumber} status changed to ${status.label}.',
          ),
        ),
      );
    } on VersionConflictException catch (e) {
      await _onVersionConflict(e);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to change order status: $error')),
      );
    }
  }

  Future<void> _handleProjectionAction(
    OrderProjectionSummary row,
    ProjectionRowAction action,
  ) async {
    final isCapacity = row.recordType == OrderProjectionRecordType.capacity;
    final code = switch (action) {
      ProjectionRowAction.edit when isCapacity =>
        PermissionCodes.opManageBlockCapacity,
      ProjectionRowAction.edit => PermissionCodes.opEditProjection,
      ProjectionRowAction.confirmOrder => PermissionCodes.opConfirmOrder,
      ProjectionRowAction.cancel => PermissionCodes.opDropOrder,
    };
    if (!await ensurePermission(context, code) || !mounted) return;
    if (action == ProjectionRowAction.edit) {
      if (row.recordType == OrderProjectionRecordType.capacity) {
        await _openEditBlockCapacityDialog(row);
      } else {
        await _openEditProjectionDialog(row);
      }
      return;
    }
    final actionStatus = switch (action) {
      ProjectionRowAction.confirmOrder => orderProjectionConfirmStatus,
      ProjectionRowAction.cancel => orderProjectionCancelStatus,
      ProjectionRowAction.edit => null,
    };
    if (actionStatus == null) return;

    final confirmed = await showConfirmationPopup(
      context,
      message:
          'Are you sure you want to ${orderProjectionActionLabel(actionStatus).toLowerCase()} '
          '${row.projectionNumber} and move it to Dropped Orders?',
    );
    if (confirmed != true || !mounted) return;

    try {
      await _fetchApi.patchOrderProjection(row.id, {
        'isCancelled': true,
        'actionStatus': actionStatus,
      }, version: row.version);
      await _loadProjections();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${row.projectionNumber} ${orderProjectionActionLabel(actionStatus).toLowerCase()} '
            'and moved to Dropped Orders.',
          ),
        ),
      );
    } on VersionConflictException catch (e) {
      await _onVersionConflict(e);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Unable to ${orderProjectionActionLabel(actionStatus).toLowerCase()} '
            'order: $error',
          ),
        ),
      );
    }
  }

  (Color, Color) _statusColors(OrderProjectionStatus status) =>
      switch (status) {
        OrderProjectionStatus.dropped => (
          const Color(0x1AF59E0B),
          const Color(0xFFF59E0B),
        ),
        OrderProjectionStatus.awaitingPo => (
          const Color(0x1A2084FF),
          const Color(0xFF2084FF),
        ),
        OrderProjectionStatus.inDiscussion => (
          const Color(0x1A3E3E3E),
          const Color(0xFF3E3E3E),
        ),
      };

  /// `10 Oct, 26` — day, month and a 2-digit year (Figma).
  String _formatDate(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return value.isEmpty ? '—' : value;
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
        '${months[date.month - 1]}, '
        '${(date.year % 100).toString().padLeft(2, '0')}';
  }

  String _formatMoney(double value) => '\$${value.toStringAsFixed(2)}';

  String _formatDecimal(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);

  String _formatInteger(int value) => value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
}

/// Style column: small garment thumbnail + the style number. The projection
/// summary has no image field yet, so the placeholder shows; pass [imageUrl]
/// once it does.
class _ProjectionStyleCell extends StatelessWidget {
  final String text;
  final String imageUrl;

  const _ProjectionStyleCell({required this.text, this.imageUrl = ''});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: 24,
      height: 28,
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: imageUrl.isEmpty
              ? placeholder
              : Image.network(
                  imageUrl,
                  width: 24,
                  height: 28,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => placeholder,
                ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}

/// Order status pill with a dropdown arrow (Figma: 100×24, flat).
class _ProjectionStatusPill extends StatelessWidget {
  final String label;
  final Color bgColor;
  final Color textColor;

  const _ProjectionStatusPill({
    required this.label,
    required this.bgColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return Container(
      width: isLaptop ? 90 : 100,
      height: 24,
      padding: const EdgeInsets.only(left: 8, right: 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(2),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                maxLines: 1,
                style: AppTextStyles.statusPillText.copyWith(
                  color: textColor,
                  fontSize: isLaptop ? 10 : 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          Icon(Icons.arrow_drop_down, size: 20, color: textColor),
        ],
      ),
    );
  }
}

class _StatCardsRow extends StatelessWidget {
  final List<OrderProjectionSummary> rows;

  const _StatCardsRow({required this.rows});

  static const double _spacing = 16;

  @override
  Widget build(BuildContext context) {
    final forecastRows = rows
        .where((row) => row.orderStatus != OrderProjectionStatus.dropped)
        .toList();
    final totalQty = forecastRows.fold<int>(
      0,
      (total, row) => total + row.orderQty,
    );
    final totalFob = forecastRows.fold<double>(
      0,
      (total, row) => total + row.fob * row.orderQty,
    );
    final totalCm = forecastRows.fold<double>(
      0,
      (total, row) => total + row.cm * row.orderQty,
    );
    final rowsWithMachineEarning = forecastRows
        .where((row) => row.machineEarning != 0)
        .toList();
    final averageMachineEarning = rowsWithMachineEarning.isEmpty
        ? 0.0
        : rowsWithMachineEarning.fold<double>(
                0,
                (total, row) => total + row.machineEarning,
              ) /
              rowsWithMachineEarning.length;
    final totalMinutes = forecastRows.fold<double>(
      0,
      (total, row) => total + row.smv * row.orderQty,
    );

    final cards = [
      StatCardWidget(
        label: 'Forecast QTY',
        value: _formatNumber(totalQty),
        unit: 'PCs',
        labelColor: const Color(0xFF2F2F2F),
        valueColor: const Color(0xFF2F2F2F),
        boxShadow: _forecastCardShadow,
      ),
      StatCardWidget(
        label: 'Forecast FOB',
        value: '\$${_formatNumber(totalFob)}',
        labelColor: const Color(0xFF2F2F2F),
        valueColor: const Color(0xFF2F2F2F),
        boxShadow: _forecastCardShadow,
      ),
      StatCardWidget(
        label: 'Projected CM',
        value: '\$${_formatNumber(totalCm)}',
        labelColor: const Color(0xFF2F2F2F),
        valueColor: const Color(0xFF2F2F2F),
        boxShadow: _forecastCardShadow,
      ),
      StatCardWidget(
        label: 'Average of Machine Earning',
        value: '\$${averageMachineEarning.toStringAsFixed(2)}',
        labelColor: const Color(0xFF2F2F2F),
        valueColor: const Color(0xFF2F2F2F),
        boxShadow: _forecastCardShadow,
      ),
      StatCardWidget(
        label: 'Total Minutes',
        value: _formatNumber(totalMinutes),
        unit: 'MIN',
        labelColor: const Color(0xFF2F2F2F),
        valueColor: const Color(0xFF2F2F2F),
        boxShadow: _forecastCardShadow,
      ),
    ];
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final spacing = isLaptop ? 8.0 : _spacing;

    final columns = switch (Responsive.getDeviceType(context)) {
      DeviceType.mobile => 2,
      DeviceType.tablet => 3,
      DeviceType.laptop || DeviceType.desktop => cards.length,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final card in cards) SizedBox(width: itemWidth, child: card),
          ],
        );
      },
    );
  }

  String _formatNumber(num value) {
    final isWhole = value == value.roundToDouble();
    final fixed = isWhole ? value.toStringAsFixed(0) : value.toStringAsFixed(2);
    final parts = fixed.split('.');
    final withCommas = parts[0].replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return parts.length > 1 ? '$withCommas.${parts[1]}' : withCommas;
  }
}

class ProjectionFiltersRow extends StatelessWidget {
  final List<String> factoryOptions;
  final List<String> buyerOptions;
  final List<String> brandOptions;
  final List<String> styleOptions;
  final List<String> productOptions;
  final List<String> orderStatusOptions;
  final String? selectedFactory;
  final String? selectedBuyer;
  final String? selectedBrand;
  final String? selectedStyle;
  final String? selectedProduct;
  final String? selectedOrderStatus;
  final DateTime? selectedDate;
  final ValueChanged<String?>? onFactoryChanged;
  final ValueChanged<String?>? onBuyerChanged;
  final ValueChanged<String?>? onBrandChanged;
  final ValueChanged<String?>? onStyleChanged;
  final ValueChanged<String?>? onProductChanged;
  final ValueChanged<String?>? onOrderStatusChanged;
  final ValueChanged<DateTime?>? onDateChanged;
  final VoidCallback? onClear;

  const ProjectionFiltersRow({
    super.key,
    this.factoryOptions = const [],
    this.buyerOptions = const [],
    this.brandOptions = const [],
    this.styleOptions = const [],
    this.productOptions = const [],
    this.orderStatusOptions = const [],
    this.selectedFactory,
    this.selectedBuyer,
    this.selectedBrand,
    this.selectedStyle,
    this.selectedProduct,
    this.selectedOrderStatus,
    this.selectedDate,
    this.onFactoryChanged,
    this.onBuyerChanged,
    this.onBrandChanged,
    this.onStyleChanged,
    this.onProductChanged,
    this.onOrderStatusChanged,
    this.onDateChanged,
    this.onClear,
  });

  static const double _spacing = 16;
  static const double _clearFiltersWidth = 79;

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final filterTextStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 12 : 14,
      fontWeight: isLaptop ? FontWeight.w500 : FontWeight.w600,
      color: const Color(0xFF707070),
    );
    FilterDropdownWidget filter(
      String defaultLabel,
      List<String> options,
      String? selectedValue,
      ValueChanged<String?>? onChanged, {
      String trailingAsset = 'assets/icons/below_icon.png',
      double trailingIconSize = 12,
    }) {
      return FilterDropdownWidget(
        label: selectedValue ?? defaultLabel,
        options: options,
        onSelected: onChanged,
        searchable: options.length > 6,
        width: null,
        height: isLaptop ? 37 : 45,
        padding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
            : const EdgeInsets.only(
                top: 13.5,
                right: 16,
                bottom: 13.5,
                left: 16,
              ),
        trailingAsset: trailingAsset,
        trailingIconSize: trailingIconSize,
        trailingIconColor: const Color(0xFF666666),
        labelStyle: filterTextStyle,
      );
    }

    final dropdowns = [
      filter('Factory', factoryOptions, selectedFactory, onFactoryChanged),
      filter('Buyer', buyerOptions, selectedBuyer, onBuyerChanged),
      filter('Brand', brandOptions, selectedBrand, onBrandChanged),
      filter('Style', styleOptions, selectedStyle, onStyleChanged),
      filter('Product', productOptions, selectedProduct, onProductChanged),
      filter(
        'Order Status',
        orderStatusOptions,
        selectedOrderStatus,
        onOrderStatusChanged,
      ),
      _CalendarFilter(
        label: 'Calendar',
        selectedDate: selectedDate,
        onDateChanged: onDateChanged,
      ),
    ];

    final minimumWidths = isLaptop
        ? const <double>[90, 90, 90, 90, 100, 110, 120]
        : const <double>[172, 112, 112, 112, 120, 130, 145];

    final spacing = isLaptop ? 12.0 : _spacing;

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalSpacing = spacing * dropdowns.length;
        final minimumDropdownsWidth = minimumWidths.reduce((a, b) => a + b);

        final available =
            constraints.maxWidth - _clearFiltersWidth - totalSpacing;

        final fitsRow = available >= minimumDropdownsWidth;
        final extraWidthPerDropdown = fitsRow
            ? (available - minimumDropdownsWidth) / dropdowns.length
            : 0.0;

        final row = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (var index = 0; index < dropdowns.length; index++) ...[
              SizedBox(
                width: minimumWidths[index] + extraWidthPerDropdown,
                child: dropdowns[index],
              ),
              SizedBox(width: spacing),
            ],
            _ClearFiltersButton(onPressed: onClear ?? () {}),
          ],
        );

        if (fitsRow) return row;

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: minimumDropdownsWidth + totalSpacing + _clearFiltersWidth,
            child: row,
          ),
        );
      },
    );
  }
}

class _OrderProjectionHeader extends StatelessWidget {
  final ValueChanged<String>? onSearchChanged;
  final VoidCallback? onAddProjection;
  final VoidCallback? onBlockCapacity;

  const _OrderProjectionHeader({
    this.onSearchChanged,
    this.onAddProjection,
    this.onBlockCapacity,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Order Projection',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              const Breadcrumb(
                crumbs: ['Dashboard', 'Order Projection'],
                routes: ['/dev/dashboard', null],
              ),
            ],
          )
        : const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Order Projection'),
              Breadcrumb(
                crumbs: ['Dashboard', 'Order Projection'],
                routes: ['/dev/dashboard', null],
              ),
            ],
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (isLaptop) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              title,
              const SizedBox(width: 16),
              Expanded(
                child: _OrderForecastHeaderActions(
                  onSearchChanged: onSearchChanged,
                  onAddProjection: onAddProjection,
                  onBlockCapacity: onBlockCapacity,
                ),
              ),
            ],
          );
        }

        if (constraints.maxWidth < 1200) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              title,
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: _OrderForecastHeaderActions(
                  onSearchChanged: onSearchChanged,
                  onAddProjection: onAddProjection,
                  onBlockCapacity: onBlockCapacity,
                ),
              ),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            title,
            const SizedBox(width: 16),
            Expanded(
              child: _OrderForecastHeaderActions(
                onSearchChanged: onSearchChanged,
                onAddProjection: onAddProjection,
                onBlockCapacity: onBlockCapacity,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _OrderForecastHeaderActions extends StatelessWidget {
  final ValueChanged<String>? onSearchChanged;
  final VoidCallback? onAddProjection;
  final VoidCallback? onBlockCapacity;

  const _OrderForecastHeaderActions({
    this.onSearchChanged,
    this.onAddProjection,
    this.onBlockCapacity,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (isLaptop) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SearchWidget(),
              const SizedBox(width: 10),
              SecondaryButton(
                label: 'Projection History',
                width: 130,
                height: 37,
                backgroundColor: Colors.transparent,
                borderColor: const Color(0x1A191919),
                borderWidth: 2,
                borderRadius: 4,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                fontSize: 12,
                fontWeight: FontWeight.w500,
                expandForText: true,
                onPressed: () => __projectionHistory(context),
                // onPressed: () => _openDroppedOrders(context),
              ),
              const SizedBox(width: 10),
              SecondaryButton(
                label: 'Block Capacity',
                icon: Icons.add,
                iconLeading: true,
                iconSize: 12,
                width: 140,
                height: 37,
                backgroundColor: const Color(0x4D000000),
                borderColor: const Color(0x1A191919),
                borderRadius: 4,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                fontSize: 12,
                fontWeight: FontWeight.w500,
                expandForText: true,
                onPressed: onBlockCapacity,
              ),
              const SizedBox(width: 10),
              PrimaryButton(
                label: 'Add Projection',
                icon: Icons.add,
                iconLeading: true,
                iconSize: 12,
                width: 140,
                height: 37,
                borderRadius: 4,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                fontSize: 12,
                fontWeight: FontWeight.w500,
                expandForText: true,
                onPressed: onAddProjection,
              ),
              const SizedBox(width: 10),
              _HeaderIconButton(
                assetPath: 'assets/icons/notification.png',
                onTap: () {},
              ),
              const SizedBox(width: 8),
              _HeaderIconButton(
                assetPath: 'assets/icons/message.png',
                onTap: () {},
              ),
            ],
          );
        }

        final searchWidth = constraints.maxWidth < 438
            ? constraints.maxWidth
            : 438.0;
        return Wrap(
          alignment: WrapAlignment.end,
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SearchWidget(width: searchWidth, onChanged: onSearchChanged),
            SecondaryButton(
              label: 'Projection History',
              width: 163,
              height: 46,
              backgroundColor: Colors.transparent,
              borderColor: const Color(0x1A191919),
              borderWidth: 2,
              borderRadius: 6,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              fontSize: 16,
              fontWeight: FontWeight.w500,
              expandForText: true,
              onPressed: () => __projectionHistory(context),
              // onPressed: () => _openDroppedOrders(context),
            ),
            SecondaryButton(
              label: 'Block Capacity',
              icon: Icons.add,
              iconLeading: true,
              iconSize: 20,
              width: 181,
              height: 46,
              backgroundColor: const Color(0x4D000000),
              borderColor: const Color(0x1A191919),
              borderRadius: 6,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              fontSize: 16,
              fontWeight: FontWeight.w500,
              expandForText: true,
              onPressed: onBlockCapacity,
            ),
            PrimaryButton(
              label: 'Add Projection',
              icon: Icons.add,
              iconLeading: true,
              iconSize: 20,
              width: 179,
              height: 46,
              borderRadius: 6,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              fontSize: 16,
              fontWeight: FontWeight.w500,
              expandForText: true,
              onPressed: onAddProjection,
            ),
            _HeaderIconButton(
              assetPath: 'assets/icons/notification.png',
              onTap: () {},
            ),
            _HeaderIconButton(
              assetPath: 'assets/icons/message.png',
              onTap: () {},
            ),
          ],
        );
      },
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final String assetPath;
  final VoidCallback onTap;

  const _HeaderIconButton({required this.assetPath, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final iconSize = isLaptop ? 16.0 : 20.0;

    return InkResponse(
      onTap: onTap,
      radius: 20,
      child: SizedBox(
        width: 36,
        height: 36,
        child: Center(
          child: Image.asset(assetPath, width: iconSize, height: iconSize),
        ),
      ),
    );
  }
}

class _CalendarFilter extends StatefulWidget {
  final String label;
  final DateTime? selectedDate;
  final ValueChanged<DateTime?>? onDateChanged;

  const _CalendarFilter({
    required this.label,
    this.selectedDate,
    this.onDateChanged,
  });

  @override
  State<_CalendarFilter> createState() => _CalendarFilterState();
}

class _CalendarFilterState extends State<_CalendarFilter> {
  DateTime? _selectedDate;
  final GlobalKey _calendarButtonKey = GlobalKey();
  OverlayEntry? _calendarPopupEntry;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.selectedDate;
  }

  @override
  void didUpdateWidget(covariant _CalendarFilter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDate != widget.selectedDate) {
      _selectedDate = widget.selectedDate;
    }
  }

  void _closeCalendarPopup() {
    _calendarPopupEntry?.remove();
    _calendarPopupEntry = null;
  }

  void _showCalendarPopup() {
    _closeCalendarPopup();

    final buttonContext = _calendarButtonKey.currentContext;
    if (buttonContext == null) return;

    final renderBox = buttonContext.findRenderObject() as RenderBox;
    final buttonPosition = renderBox.localToGlobal(Offset.zero);
    final buttonSize = renderBox.size;

    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final overlayWidth = overlay.size.width;

    const popupWidth = 406.0;
    const screenMargin = 16.0;

    var left = overlayWidth - popupWidth - screenMargin;
    if (left < screenMargin) left = screenMargin;

    _calendarPopupEntry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _closeCalendarPopup,
            ),
          ),
          Positioned(
            left: left,
            top: buttonPosition.dy + buttonSize.height + 8,
            child: Material(
              color: Colors.white,
              elevation: 8,
              borderRadius: BorderRadius.circular(8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: popupWidth,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: CalendarWidget(
                    initialDate: _selectedDate ?? DateTime.now(),
                    width: popupWidth,
                    height: 330,
                    onDateChanged: (date) {
                      setState(() => _selectedDate = date);
                      widget.onDateChanged?.call(date);
                      _closeCalendarPopup();
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    Overlay.of(context).insert(_calendarPopupEntry!);
  }

  @override
  void dispose() {
    _closeCalendarPopup();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final filterTextStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 12 : 14,
      fontWeight: isLaptop ? FontWeight.w500 : FontWeight.w600,
      color: const Color(0xFF707070),
    );

    return KeyedSubtree(
      key: _calendarButtonKey,
      child: FilterDropdownWidget(
        label: _selectedDate == null
            ? widget.label
            : MaterialLocalizations.of(
                context,
              ).formatCompactDate(_selectedDate!),
        width: null,
        height: isLaptop ? 37 : 45,
        padding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
            : const EdgeInsets.only(
                top: 13.5,
                right: 16,
                bottom: 13.5,
                left: 16,
              ),
        trailingAsset: 'assets/icons/calender_plus.png',
        trailingIconSize: isLaptop ? 14 : 20,
        trailingIconColor: const Color(0xFF666666),
        labelStyle: filterTextStyle,
        onTap: _showCalendarPopup,
      ),
    );
  }
}

class _ClearFiltersButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _ClearFiltersButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return SizedBox(
      width: ProjectionFiltersRow._clearFiltersWidth,
      height: 17,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          'Clear filters',
          maxLines: 1,
          softWrap: false,
          style: AppTextStyles.dropdownLabel.copyWith(
            color: AppColors.primary,
            fontSize: isLaptop ? 12 : 14,
            fontWeight: FontWeight.w500,
            height: 1.2,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// AddRowsPopup
// ═══════════════════════════════════════════════════════════════════
class AddRowsPopup extends StatefulWidget {
  final String title;
  final List<AddRowField> fields;
  final bool showActionsColumn;
  final double maxWidth;
  final String submitLabel;
  final Future<void> Function(List<Map<String, String>> rows)? onSubmit;
  final bool showRequiredMarker;
  final List<Map<String, String>> initialRows;
  final bool allowMultipleRows;
  final Map<String, List<String>>? brandOptionsByBuyer;
  final bool compactForLaptop;

  const AddRowsPopup({
    super.key,
    required this.title,
    required this.fields,
    this.showActionsColumn = true,
    this.maxWidth = 1620,
    this.submitLabel = 'Save',
    this.onSubmit,
    this.showRequiredMarker = true,
    this.initialRows = const [],
    this.allowMultipleRows = true,
    this.brandOptionsByBuyer,
    this.compactForLaptop = false,
  });

  @override
  State<AddRowsPopup> createState() => _AddRowsPopupState();
}

class _AddRowsPopupState extends State<AddRowsPopup> {
  static const _integerFieldLabels = {'Order QTY', 'QTY', 'Productivity'};

  /// EPM is never typed by the user: the system derives it as CM / SMV.
  /// Auto mode turns on only when the popup actually carries all three
  /// columns (Add/Edit Projection does; Add Block Capacity has no CM, so
  /// its EPM stays a normal input).
  int get _cmFieldIndex => widget.fields.indexWhere((f) => f.label == 'CM');
  int get _smvFieldIndex => widget.fields.indexWhere((f) => f.label == 'SMV');
  int get _epmFieldIndex => widget.fields.indexWhere((f) => f.label == 'EPM');
  bool get _autoEpm =>
      _cmFieldIndex >= 0 && _smvFieldIndex >= 0 && _epmFieldIndex >= 0;

  bool _isAutoEpmField(int fieldIndex) =>
      _autoEpm && fieldIndex == _epmFieldIndex;

  /// The ship date gates the production month: production has to be finished
  /// by the shipment, so the Production Month cell stays locked until a ship
  /// date is picked and then only opens up to that day. Wired up only on a
  /// popup carrying both columns (Add/Edit Projection does; Add Block Capacity
  /// has a single "Month", which stays a plain date cell).
  int get _shipDateFieldIndex =>
      widget.fields.indexWhere((f) => f.label == 'Ship Date');
  int get _productionDateFieldIndex =>
      widget.fields.indexWhere((f) => f.label == 'Production Month');
  bool get _gatesProductionDate =>
      _shipDateFieldIndex >= 0 && _productionDateFieldIndex >= 0;

  /// Row [rowIndex]'s ship date, or null while its cell is empty.
  DateTime? _shipDateOf(int rowIndex) => _parsePopupDate(
    _textControllers[rowIndex][_shipDateFieldIndex]?.text ?? '',
  );

  /// Drops a production month the row's new ship date rules out, and tells the
  /// user why. Called whenever that row's ship date is picked.
  void _applyShipDateTo(int rowIndex, DateTime shipDate) {
    final production = _textControllers[rowIndex][_productionDateFieldIndex];
    final current = _parsePopupDate(production?.text ?? '');
    final clears = current != null && current.isAfter(shipDate);
    setState(() {
      if (clears) production!.text = '';
    });
    if (clears) {
      _showValidationAlert(
        'Row ${rowIndex + 1}: the production month was after the new ship '
        'date, so it has been cleared. Please select it again.',
        title: 'Production Month Cleared',
      );
    }
  }

  /// Writes CM / SMV into the row's EPM cell. With either input missing or
  /// an SMV of zero there is nothing to divide, so the cell is cleared,
  /// except on the first pass over an edit popup's existing row
  /// ([keepWhenUncomputable]), where a stored EPM is left alone until CM
  /// or SMV is actually touched.
  void _recomputeEpm(
    List<TextEditingController?> row, {
    bool keepWhenUncomputable = false,
  }) {
    final epm = row[_epmFieldIndex];
    if (epm == null) return;
    final cm = double.tryParse(row[_cmFieldIndex]?.text.trim() ?? '');
    final smv = double.tryParse(row[_smvFieldIndex]?.text.trim() ?? '');

    final String next;
    if (cm == null ||
        smv == null ||
        !cm.isFinite ||
        !smv.isFinite ||
        smv == 0) {
      if (keepWhenUncomputable) return;
      next = '';
    } else {
      next = (cm / smv).toStringAsFixed(2);
    }
    if (epm.text != next) epm.text = next;
  }

  /// Keeps [row]'s EPM in step with its CM and SMV cells for as long as the
  /// row exists. The listeners hold the row's own controller list, so they
  /// survive the re-indexing that deleting a row above causes.
  void _bindAutoEpm(List<TextEditingController?> row) {
    if (!_autoEpm) return;
    void recompute() => _recomputeEpm(row);
    row[_cmFieldIndex]?.addListener(recompute);
    row[_smvFieldIndex]?.addListener(recompute);
    _recomputeEpm(row, keepWhenUncomputable: true);
  }

  final List<List<TextEditingController?>> _textControllers = [];
  final List<List<String?>> _selectedValues = [];
  bool _allowClose = false;
  bool _confirmingClose = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialRows.isEmpty) {
      _appendRow();
    } else {
      for (final values in widget.initialRows) {
        _appendRow(values);
      }
    }
  }

  @override
  void dispose() {
    for (final row in _textControllers) {
      for (final c in row) {
        c?.dispose();
      }
    }
    super.dispose();
  }

  void _appendRow([Map<String, String> values = const {}]) {
    _textControllers.add([
      for (final field in widget.fields)
        field.isDropdown
            ? null
            : TextEditingController(text: values[field.label] ?? ''),
    ]);
    _selectedValues.add([
      for (final field in widget.fields)
        field.isDropdown ? values[field.label] : null,
    ]);
    _bindAutoEpm(_textControllers.last);
  }

  void _addRow() {
    setState(() => _appendRow());
  }

  /// Copies [index]'s values into a fresh row placed directly below it, so a
  /// duplicated row stays next to the one whose copy icon was pressed.
  void _duplicateRow(int index) {
    final values = <String, String>{};
    for (var i = 0; i < widget.fields.length; i++) {
      final field = widget.fields[i];
      final value = field.isDropdown
          ? _selectedValues[index][i]
          : _textControllers[index][i]?.text;
      if (value != null && value.isNotEmpty) values[field.label] = value;
    }
    setState(() {
      _appendRow(values);
      final at = index + 1;
      if (at < _textControllers.length - 1) {
        _textControllers.insert(at, _textControllers.removeLast());
        _selectedValues.insert(at, _selectedValues.removeLast());
      }
    });
  }

  void _removeRow(int index) {
    setState(() {
      for (final c in _textControllers[index]) {
        c?.dispose();
      }
      _textControllers.removeAt(index);
      _selectedValues.removeAt(index);
    });
  }

  Future<void> _requestClose() async {
    if (_confirmingClose) return;
    _confirmingClose = true;

    final shouldClose = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _CloseConfirmationDialog(),
    );

    _confirmingClose = false;
    if (shouldClose != true || !mounted) return;

    setState(() => _allowClose = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  /// Submit — validates every field. If any is empty, shows a required
  /// alert instead of saving.
  Future<void> _submit() async {
    if (_isSubmitting) return;

    for (var r = 0; r < _textControllers.length; r++) {
      for (var i = 0; i < widget.fields.length; i++) {
        final field = widget.fields[i];
        final bool isEmpty;
        if (field.isDropdown) {
          final selected = _selectedValues[r][i];
          isEmpty = selected == null || selected.isEmpty;
        } else {
          final controller = _textControllers[r][i];
          isEmpty = controller == null || controller.text.trim().isEmpty;
        }
        if (isEmpty) {
          _showRequiredAlert();
          return;
        }

        if (!field.isDropdown) {
          final value = _textControllers[r][i]!.text.trim();
          final validationMessage = _fieldValidationMessage(field, value);
          if (validationMessage != null) {
            _showValidationAlert('Row ${r + 1}: $validationMessage');
            return;
          }
        }
      }

      // Production can't run past the shipment. The calendar already rules
      // those days out, so this catches a stored row the edit popup opened on.
      if (_gatesProductionDate) {
        final shipDate = _shipDateOf(r);
        final production = _parsePopupDate(
          _textControllers[r][_productionDateFieldIndex]?.text ?? '',
        );
        if (shipDate != null &&
            production != null &&
            production.isAfter(shipDate)) {
          _showValidationAlert(
            'Row ${r + 1}: the production month cannot be after the ship date.',
          );
          return;
        }
      }
    }

    final rows = <Map<String, String>>[
      for (var r = 0; r < _textControllers.length; r++)
        {
          for (var i = 0; i < widget.fields.length; i++)
            widget.fields[i].label: widget.fields[i].isDropdown
                ? _selectedValues[r][i] ?? ''
                : _textControllers[r][i]?.text.trim() ?? '',
        },
    ];

    setState(() => _isSubmitting = true);
    try {
      await widget.onSubmit?.call(rows);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Unable to save: $error')));
      return;
    }
    if (!mounted) return;

    setState(() => _allowClose = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  String? _fieldValidationMessage(AddRowField field, String value) {
    if (_integerFieldLabels.contains(field.label)) {
      final number = int.tryParse(value);
      if (number == null || number < 0) {
        return '${field.label} must be a non-negative whole number '
            '(for example, 100).';
      }
    } else if (field.isCurrency || field.label == 'SMV') {
      final number = double.tryParse(value);
      if (number == null || !number.isFinite || number < 0) {
        return '${field.label} must be a non-negative number '
            '(for example, 4 or 4.50).';
      }
      if (field.label == 'SMV' && _autoEpm && number == 0) {
        return 'SMV must be greater than zero so EPM (CM / SMV) '
            'can be calculated.';
      }
    }
    return null;
  }

  void _showValidationAlert(String message, {String title = 'Invalid Field'}) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: Color(0xFF3E3E3E),
          ),
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 14, color: Color(0xFF707070)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'OK',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showRequiredAlert() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: const Text(
          'Required Fields',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: Color(0xFF3E3E3E),
          ),
        ),
        content: const Text(
          'Please fill up all the required fields before saving.',
          style: TextStyle(fontSize: 14, color: Color(0xFF707070)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'OK',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<ForecastTableColumn> get _columns => [
    const ForecastTableColumn(label: 'SL', flex: 4, minWidth: 40),
    for (final field in widget.fields)
      ForecastTableColumn(
        label: widget.showRequiredMarker ? '${field.label} *' : field.label,
        flex: field.flex,
        minWidth: field.minWidth,
      ),
    if (widget.showActionsColumn)
      const ForecastTableColumn(label: 'Action', flex: 8, minWidth: 108),
  ];

  static const TextStyle _slTextStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.2,
    letterSpacing: 0,
    color: Color(0xFF3E3E3E),
  );

  Widget _buildDataCell(int rowIndex, int fieldIndex) {
    final field = widget.fields[fieldIndex];
    final controller = _textControllers[rowIndex][fieldIndex];
    final baseStyle = _PopupTextField.resolvedTextStyle(context);

    if (field.isDropdown) {
      var options = field.options;
      if (field.label == 'Brand' && widget.brandOptionsByBuyer != null) {
        final buyerIndex = widget.fields.indexWhere(
          (item) => item.label == 'Buyer',
        );
        final selectedBuyer = buyerIndex < 0
            ? null
            : _selectedValues[rowIndex][buyerIndex];
        options = widget.brandOptionsByBuyer![selectedBuyer] ?? const [];
      }

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: TableSelectField(
          hintText: field.hintText,
          value: _selectedValues[rowIndex][fieldIndex],
          options: options,
          hintStyle: baseStyle,
          // Factory / Buyer / Brand all run long, so every cell opens the
          // searchable menu the rest of the app's dropdowns use.
          searchable: true,
          menuMaxHeight: 220,
          onSelected: (value) => setState(() {
            _selectedValues[rowIndex][fieldIndex] = value;
            if (field.label == 'Buyer' && widget.brandOptionsByBuyer != null) {
              final brandIndex = widget.fields.indexWhere(
                (item) => item.label == 'Brand',
              );
              if (brandIndex >= 0) {
                final brands = widget.brandOptionsByBuyer![value] ?? const [];
                final selectedBrand = _selectedValues[rowIndex][brandIndex];
                if (!brands.contains(selectedBrand)) {
                  _selectedValues[rowIndex][brandIndex] = null;
                }
              }
            }
          }),
        ),
      );
    }
    if (field.isDate) {
      if (_gatesProductionDate && fieldIndex == _shipDateFieldIndex) {
        return _PopupDateField(
          controller: controller!,
          onChanged: (date) => _applyShipDateTo(rowIndex, date),
        );
      }
      if (_gatesProductionDate && fieldIndex == _productionDateFieldIndex) {
        final shipDate = _shipDateOf(rowIndex);
        return _PopupDateField(
          controller: controller!,
          enabled: shipDate != null,
          maxDate: shipDate,
          onDisabledTap: () => _showValidationAlert(
            'Please select the ship date before the production month.',
            title: 'Ship Date Required',
          ),
        );
      }
      return _PopupDateField(controller: controller!);
    }
    if (field.isCurrency) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: _PopupCurrencyField(
          hintText: field.hintText,
          controller: controller!,
          // EPM is derived from CM / SMV, so the cell only displays it.
          readOnly: _isAutoEpmField(fieldIndex),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: _PopupTextField(
        hintText: field.hintText,
        controller: controller,
        keyboardType: _integerFieldLabels.contains(field.label)
            ? TextInputType.number
            : field.label == 'SMV'
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        // Order QTY / QTY / Productivity take whole numbers; SMV takes a
        // plain decimal. Anything else typed or pasted is dropped as it's
        // entered, so the cell always parses on submit.
        inputFormatters: _integerFieldLabels.contains(field.label)
            ? [FilteringTextInputFormatter.digitsOnly]
            : field.label == 'SMV'
            ? decimalInputFormatters
            : null,
      ),
    );
  }

  List<List<Widget>> get _rows => [
    for (var r = 0; r < _textControllers.length; r++)
      [
        DefaultTextStyle(
          style: _slTextStyle,
          child: SelectableOverflowText('${r + 1}'),
        ),
        for (var i = 0; i < widget.fields.length; i++) _buildDataCell(r, i),
        if (widget.showActionsColumn)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              InkWell(
                onTap: () {},
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Center(
                        child: Image.asset(
                          'assets/icons/message.png',
                          width: 18,
                          height: 18,
                          fit: BoxFit.contain,
                        ),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: Color(0xFFFF0000),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.allowMultipleRows) ...[
                const SizedBox(width: 10),
                InkWell(
                  onTap: () => _duplicateRow(r),
                  borderRadius: BorderRadius.circular(4),
                  child: const SizedBox(
                    width: 24,
                    height: 24,
                    child: Center(
                      child: Icon(
                        Icons.content_copy_outlined,
                        size: 18,
                        color: Color(0xFF3E3E3E),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 10),
              InkWell(
                onTap: _textControllers.length > 1 ? () => _removeRow(r) : null,
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: Center(
                    child: Image.asset(
                      'assets/icons/delete.png',
                      width: 20,
                      height: 20,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ],
          ),
      ],
  ];

  @override
  Widget build(BuildContext context) {
    final isCompactLaptop =
        widget.compactForLaptop &&
        Responsive.getDeviceType(context) == DeviceType.laptop;

    final screenWidth = MediaQuery.sizeOf(context).width;

    final popupPadding = isCompactLaptop ? 16.0 : 24.0;

    final titleFontSize = isCompactLaptop ? 14.0 : 18.0;
    final sectionGap = isCompactLaptop ? 14.0 : 20.0;
    final circleSize = isCompactLaptop ? 18.0 : 24.0;
    final circleIconSize = isCompactLaptop ? 14.0 : 18.0;
    final closeIconSize = isCompactLaptop ? 16.0 : 20.0;

    final headerTextSize = isCompactLaptop ? 10.0 : 12.0;

    final submitWidth = isCompactLaptop ? 110.0 : 140.0;
    final submitHeight = isCompactLaptop ? 37.0 : 46.0;
    final submitFontSize = isCompactLaptop ? 12.0 : 16.0;
    final submitRadius = isCompactLaptop ? 4.0 : 6.0;
    final submitPadH = isCompactLaptop ? 12.0 : 20.0;
    final submitPadV = isCompactLaptop ? 8.0 : 13.5;

    final laptopPopupWidth = screenWidth - 16 > 1200
        ? 1200.0
        : screenWidth - 16;

    return PopScope(
      canPop: _allowClose,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _requestClose();
        }
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.all(isCompactLaptop ? 8.0 : 24.0),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isCompactLaptop ? laptopPopupWidth : widget.maxWidth,
          ),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.all(popupPadding),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SelectableOverflowText(
                      widget.title,
                      style: TextStyle(
                        fontSize: titleFontSize,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                        letterSpacing: 0,
                        color: const Color(0xFF3E3E3E),
                      ),
                    ),

                    if (widget.allowMultipleRows) ...[
                      SizedBox(width: isCompactLaptop ? 8.0 : 10.0),
                      _AddCircleButton(
                        onTap: _addRow,
                        size: circleSize,
                        iconSize: circleIconSize,
                      ),
                    ],

                    const Spacer(),

                    InkWell(
                      onTap: _requestClose,
                      child: Icon(
                        Icons.close,
                        size: closeIconSize,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),

                SizedBox(height: sectionGap),

                SizedBox(
                  width: double.infinity,
                  child: ForecastTableWidget(
                    columns: _columns,
                    rows: _rows,
                    showRequiredMarker: widget.showRequiredMarker,
                    enableTextSelection: false,
                    selectableHeader: true,
                    expandToAvailableWidth: false,
                    headerTextStyle: TextStyle(
                      fontSize: headerTextSize,
                      fontWeight: FontWeight.w500,
                      height: 1.2,
                      letterSpacing: 0,
                      color: const Color(0xFF3E3E3E),
                    ),
                  ),
                ),

                SizedBox(height: sectionGap),

                Center(
                  child: PrimaryButton(
                    label: _isSubmitting ? 'Saving...' : widget.submitLabel,
                    width: submitWidth,
                    height: submitHeight,
                    borderRadius: submitRadius,
                    backgroundColor: const Color(0xFF191919),
                    padding: EdgeInsets.symmetric(
                      horizontal: submitPadH,
                      vertical: submitPadV,
                    ),
                    fontSize: submitFontSize,
                    fontWeight: FontWeight.w500,
                    expandForText: true,
                    onPressed: _isSubmitting ? null : _submit,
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

class _CloseConfirmationDialog extends StatelessWidget {
  const _CloseConfirmationDialog();

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final width = isLaptop ? 340.0 : 493.0;
    final height = isLaptop ? 104.0 : 148.0;
    final padding = isLaptop
        ? const EdgeInsets.fromLTRB(20, 20, 20, 20)
        : const EdgeInsets.fromLTRB(33, 34, 33, 34);
    final messageFontSize = isLaptop ? 13.0 : 20.0;
    final messageHeight = isLaptop ? 18.0 : 24.0;
    final gap = isLaptop ? 12.0 : 20.0;
    final buttonGap = isLaptop ? 16.0 : 33.0;

    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: width,
        height: height,
        padding: padding,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: double.infinity,
              height: messageHeight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: Text(
                  'Are you sure you want to close this window?',
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: messageFontSize,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF3E3E3E),
                  ),
                ),
              ),
            ),
            SizedBox(height: gap),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _CloseConfirmationButton(
                  label: 'YES',
                  color: const Color(0xFF07988F),
                  isLaptop: isLaptop,
                  onTap: () => Navigator.of(context).pop(true),
                ),
                SizedBox(width: buttonGap),
                _CloseConfirmationButton(
                  label: 'NO',
                  color: const Color(0xFFFF3B38),
                  isLaptop: isLaptop,
                  onTap: () => Navigator.of(context).pop(false),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CloseConfirmationButton extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool isLaptop;

  const _CloseConfirmationButton({
    required this.label,
    required this.color,
    required this.onTap,
    this.isLaptop = false,
  });

  @override
  Widget build(BuildContext context) {
    final width = isLaptop ? 64.0 : 98.0;
    final height = isLaptop ? 26.0 : 36.0;
    final fontSize = isLaptop ? 12.0 : 16.0;

    return Material(
      color: color,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: width,
          height: height,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontSize: fontSize,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddCircleButton extends StatelessWidget {
  final VoidCallback onTap;
  final double size;
  final double iconSize;

  const _AddCircleButton({
    required this.onTap,
    this.size = 24,
    this.iconSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.125),
        decoration: const BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.add, size: iconSize, color: Colors.white),
      ),
    );
  }
}

/// Base hint / value style for popup text cells.
class _PopupTextField extends StatelessWidget {
  final String hintText;
  final TextEditingController? controller;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  const _PopupTextField({
    required this.hintText,
    this.controller,
    this.keyboardType,
    this.inputFormatters,
  });

  /// Base hint / value style — desktop look. Kept as a constant for
  /// callers that don't have a BuildContext (e.g. passing as a fixed
  /// style in another const tree). Laptop callers should use
  /// [resolvedTextStyle] instead, which shrinks it to 10px.
  static const TextStyle textStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.2,
    letterSpacing: 0,
    color: Color(0xFFD3D3D3),
  );

  /// Laptop hint/value style — 10px instead of 12px. Everything else
  /// (weight, line height, hint colour) stays identical.
  static TextStyle resolvedTextStyle(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    return textStyle.copyWith(fontSize: isLaptop ? 10 : 12);
  }

  @override
  Widget build(BuildContext context) {
    final effective = resolvedTextStyle(context);

    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      style: effective.copyWith(color: AppColors.textPrimary),
      decoration: InputDecoration(
        isDense: true,
        isCollapsed: true,
        hintText: hintText,
        hintStyle: effective,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
      ),
    );
  }
}

/// Borderless date cell used by the projection popup. It keeps the shared
/// [CalendarWidget] anchored to the cell and mirrors the table's compact
/// input styling. Laptop shrinks its height and hint to match the other
/// cells.
/// `DD/MM/YYYY` — the text every popup date cell holds.
String _formatPopupDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

/// The date a popup date cell's text stands for, or null while it is empty or
/// half-typed.
DateTime? _parsePopupDate(String value) {
  final parts = value.split('/');
  if (parts.length != 3) return null;
  final day = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final year = int.tryParse(parts[2]);
  if (day == null || month == null || year == null) return null;
  return DateTime(year, month, day);
}

class _PopupDateField extends StatefulWidget {
  final TextEditingController controller;

  /// Latest selectable day; later days are greyed out in the calendar. Set on
  /// a cell bounded by another cell's date (Production Month vs Ship Date).
  final DateTime? maxDate;

  /// When false the calendar does not open — used for a cell that depends on
  /// another one being filled in first (see [onDisabledTap]).
  final bool enabled;

  /// Called instead of opening the calendar while [enabled] is false.
  final VoidCallback? onDisabledTap;

  /// Called after the cell's text is updated, so the popup can react to the
  /// new date (e.g. drop a Production Month the new Ship Date rules out).
  final ValueChanged<DateTime>? onChanged;

  const _PopupDateField({
    required this.controller,
    this.maxDate,
    this.enabled = true,
    this.onDisabledTap,
    this.onChanged,
  });

  @override
  State<_PopupDateField> createState() => _PopupDateFieldState();
}

class _PopupDateFieldState extends State<_PopupDateField> {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _calendarEntry;
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    // An edit popup opens with the stored date already in the controller, and
    // the cell can also be cleared from outside (see _clearDateCell).
    _selectedDate = _parsePopupDate(widget.controller.text);
    widget.controller.addListener(_syncFromController);
  }

  void _syncFromController() {
    final parsed = _parsePopupDate(widget.controller.text);
    if (parsed == _selectedDate) return;
    setState(() => _selectedDate = parsed);
  }

  void _closeCalendar() {
    _calendarEntry?.remove();
    _calendarEntry = null;
  }

  void _openCalendar() {
    _closeCalendar();
    _calendarEntry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _closeCalendar,
            ),
          ),
          CompositedTransformFollower(
            link: _layerLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomRight,
            followerAnchor: Alignment.topRight,
            offset: const Offset(0, 8),
            child: Material(
              color: Colors.white,
              elevation: 8,
              borderRadius: BorderRadius.circular(8),
              child: CalendarWidget(
                initialDate: _selectedDate ?? widget.maxDate ?? DateTime.now(),
                maxDate: widget.maxDate,
                width: 340,
                height: 310,
                onDateChanged: (date) {
                  setState(() => _selectedDate = date);
                  widget.controller.text = _formatPopupDate(date);
                  _closeCalendar();
                  widget.onChanged?.call(date);
                },
              ),
            ),
          ),
        ],
      ),
    );
    Overlay.of(context).insert(_calendarEntry!);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncFromController);
    _closeCalendar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final baseStyle = _PopupTextField.resolvedTextStyle(context);

    return CompositedTransformTarget(
      link: _layerLink,
      child: InkWell(
        onTap: widget.enabled ? _openCalendar : widget.onDisabledTap,
        child: SizedBox(
          height: isLaptop ? 32 : 40,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.controller.text.isEmpty
                        ? 'DD/MM/YY'
                        : widget.controller.text,
                    style: widget.controller.text.isEmpty
                        ? baseStyle
                        : baseStyle.copyWith(color: AppColors.textPrimary),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Center(
                    child: Image.asset(
                      'assets/icons/calander.png',
                      width: 18,
                      height: 18,
                    ),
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

/// Numeric popup cell with the shared currency dropdown used by FOB/CM
/// fields elsewhere in the app. Laptop shrinks its height and hint to
/// match the other cells.
class _PopupCurrencyField extends StatefulWidget {
  final String hintText;
  final TextEditingController controller;

  /// A display-only cell: the value is system generated (EPM = CM / SMV),
  /// so it can't be typed into or focused, and it rebuilds as the
  /// controller is rewritten.
  final bool readOnly;

  const _PopupCurrencyField({
    required this.hintText,
    required this.controller,
    this.readOnly = false,
  });

  @override
  State<_PopupCurrencyField> createState() => _PopupCurrencyFieldState();
}

class _PopupCurrencyFieldState extends State<_PopupCurrencyField> {
  String _currency = 'USD';

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final baseStyle = _PopupTextField.resolvedTextStyle(context);

    return SizedBox(
      height: isLaptop ? 32 : 40,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: widget.controller,
              readOnly: widget.readOnly,
              enableInteractiveSelection: !widget.readOnly,
              canRequestFocus: !widget.readOnly,
              mouseCursor: widget.readOnly
                  ? SystemMouseCursors.basic
                  : SystemMouseCursors.text,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              // FOB / CM / EPM / Machine Earning are amounts: digits and a
              // single decimal point only.
              inputFormatters: decimalInputFormatters,
              style: baseStyle.copyWith(color: AppColors.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                isCollapsed: true,
                hintText: widget.hintText,
                hintStyle: baseStyle,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          const SizedBox(width: 6),
          CurrencySuffix(
            currency: _currency,
            onChanged: (value) => setState(() => _currency = value),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ORDER PROJECTION TABLE
// ═══════════════════════════════════════════════════════════════════
class OrderProjectionColumn<T> {
  final ForecastTableColumn spec;
  final String Function(T row)? valueOf;
  final Widget Function(BuildContext context, T row) cellBuilder;

  /// SL and Action stay centred; every other column is left-aligned.
  final bool centered;

  /// Set on the SL column ([OrderProjectionColumn.serial]): builds the cell
  /// from the row's number, which the table works out — across pages, and
  /// from 1 for a filtered result.
  final Widget Function(BuildContext context, int serial)? serialBuilder;

  const OrderProjectionColumn({
    required this.spec,
    required this.cellBuilder,
    this.valueOf,
    this.centered = false,
  }) : serialBuilder = null;

  /// The SL column: [builder] gets the row's number. It has no filter.
  OrderProjectionColumn.serial({
    required this.spec,
    required Widget Function(BuildContext context, int serial) builder,
    this.centered = true,
  }) : serialBuilder = builder,
       valueOf = null,
       cellBuilder = _noCell;

  static Widget _noCell(BuildContext context, Object? row) =>
      const SizedBox.shrink();

  bool get hasFilter => valueOf != null;
}

class OrderProjectionTableWidget<T> extends StatefulWidget {
  final String pageKey;
  final VoidCallback? onFiltersChanged;
  final List<T> rows;
  final List<OrderProjectionColumn<T>> columns;

  /// A 1px rounded (8px) border around the header + rows.
  final bool showOuterBorder;
  final bool pinHeader;
  final double horizontalPadding;
  final bool showLeftBorder;

  /// Every row of the list when [rows] is one page of it: column filters,
  /// sort and filter values then cover the whole list (see [pager]).
  final List<T>? allRows;

  /// The page's own paging: the table draws the pager, and pages a
  /// column-filtered or sorted result itself (SL from 01) — as
  /// UniversalTableWidget's.
  final TablePager? pager;

  const OrderProjectionTableWidget({
    super.key,
    required this.pageKey,
    this.onFiltersChanged,
    required this.rows,
    required this.columns,
    this.showOuterBorder = true,
    this.pinHeader = false,
    this.horizontalPadding = 0,
    this.showLeftBorder = true,
    this.allRows,
    this.pager,
  });

  @override
  State<OrderProjectionTableWidget<T>> createState() =>
      _OrderProjectionTableWidgetState<T>();
}

class _OrderProjectionTableWidgetState<T>
    extends State<OrderProjectionTableWidget<T>> {
  late Map<int, Set<String>> _activeFilters;
  int? _sortColumnIndex;
  bool _sortAscending = true;
  final ScrollController _horizontalScrollController = ScrollController();

  /// The page of a filtered or sorted result the table pages itself.
  int _ownPage = 1;

  bool get _columnOperation =>
      _activeFilters.isNotEmpty || _sortColumnIndex != null;

  /// The whole list when the page handed it over, else [rows].
  List<T> get _allRows => widget.allRows ?? widget.rows;

  @override
  void initState() {
    super.initState();
    _activeFilters = Map.of(TableFilterStore.getFilters(widget.pageKey));
    final sort = TableFilterStore.getSort(widget.pageKey);
    _sortColumnIndex = sort.columnIndex;
    _sortAscending = sort.ascending;
    TableFilterStore.addResetListener(widget.pageKey, _onStoreReset);
  }

  @override
  void dispose() {
    TableFilterStore.removeResetListener(widget.pageKey, _onStoreReset);
    _horizontalScrollController.dispose();
    super.dispose();
  }

  /// A page's "Clear filters" (TableFilterStore.clearTable) or a menu
  /// change reset this table: no column filter, no sort.
  void _onStoreReset() {
    if (!mounted) return;
    setState(() {
      _activeFilters = {};
      _sortColumnIndex = null;
      _sortAscending = true;
      _ownPage = 1;
    });
    widget.onFiltersChanged?.call();
  }

  /// The chips' "Clear all": every column filter and the sort.
  void _clearAll() => TableFilterStore.clearTable(widget.pageKey);

  /// A chip's ✕: that column's filter only.
  void _removeFilter(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
    widget.onFiltersChanged?.call();
  }

  /// A column's filter values: only what the other column filters leave
  /// (cascading), over the whole list.
  List<String> _valuesFor(int column) => cascadingValues<T>(
    rows: _allRows,
    activeFilters: _activeFilters,
    valueOf: (row, c) => widget.columns[c].valueOf?.call(row) ?? '',
    column: column,
  );

  List<String> _distinctValues(OrderProjectionColumn<T> column) {
    final index = widget.columns.indexOf(column);
    return index < 0 || column.valueOf == null ? const [] : _valuesFor(index);
  }

  List<T> get _visibleRows {
    // A filter or sort covers the whole list, not just this page.
    final source = _columnOperation ? _allRows : widget.rows;
    var result = source.where((row) {
      for (final entry in _activeFilters.entries) {
        if (entry.key >= widget.columns.length) continue;
        final valueOf = widget.columns[entry.key].valueOf;
        if (valueOf == null) continue;
        if (!entry.value.contains(valueOf(row))) return false;
      }
      return true;
    }).toList();

    final sortIndex = _sortColumnIndex;
    if (sortIndex != null && sortIndex < widget.columns.length) {
      final valueOf = widget.columns[sortIndex].valueOf;
      if (valueOf != null) {
        result.sort((a, b) {
          // Numbers and dates by value, text naturally.
          final cmp = compareTableValues(valueOf(a), valueOf(b));
          return _sortAscending ? cmp : -cmp;
        });
      }
    }
    return result;
  }

  void _applySort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
      _ownPage = 1;
    });
    TableFilterStore.setSort(widget.pageKey, columnIndex, ascending);
  }

  void _applyFilter(int columnIndex, Set<String> values) {
    final allValues = _valuesFor(columnIndex);
    setState(() {
      if (values.length >= allValues.length) {
        _activeFilters.remove(columnIndex);
      } else {
        _activeFilters[columnIndex] = values;
      }
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
    widget.onFiltersChanged?.call();
  }

  void _clearColumn(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);
      if (_sortColumnIndex == columnIndex) _sortColumnIndex = null;
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
    widget.onFiltersChanged?.call();
    if (_sortColumnIndex == null) {
      TableFilterStore.setSort(widget.pageKey, null, _sortAscending);
    }
  }

  double get _totalMinWidth =>
      widget.columns.fold(0, (sum, c) => sum + c.spec.minWidth);

  int get _totalFlex => widget.columns.fold(0, (sum, c) => sum + c.spec.flex);

  /// Every column gets its minWidth, and the spare width is shared out by
  /// flex. This guarantees no column is ever narrower than its minWidth
  /// (a plain flex split could squeeze small-flex columns below it, which is
  /// what clipped "Productivity", "Machine" and the dates).
  List<double> _columnWidths(double availableWidth) {
    final extra = availableWidth > _totalMinWidth
        ? availableWidth - _totalMinWidth
        : 0.0;
    final totalFlex = _totalFlex;
    return [
      for (final column in widget.columns)
        column.spec.minWidth +
            (totalFlex == 0 ? 0.0 : extra * column.spec.flex / totalFlex),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // With a pager, a filtered or sorted result is paged by the table,
    // numbered from 1 (B1).
    final slice = tablePageSlice(
      matched: _visibleRows,
      columnOperation: _columnOperation,
      filtered: _activeFilters.isNotEmpty,
      unfilteredCount: _allRows.length,
      usesAllRows: widget.allRows != null,
      pager: widget.pager,
      ownPage: _ownPage,
      onOwnPageChanged: (page) => setState(() => _ownPage = page),
      summaryStyle: AppTextStyles.tableData.copyWith(
        color: AppColors.textSecondary,
      ),
    );
    final rows = slice.rows;

    final grid = LayoutBuilder(
      builder: (context, constraints) {
        final horizontalInset = widget.horizontalPadding * 2;
        // The border (1px each side) eats into the width the rows can use.
        final borderInset = widget.showOuterBorder ? 2.0 : 0.0;
        final availableWidth =
            constraints.maxWidth > horizontalInset + borderInset
            ? constraints.maxWidth - horizontalInset - borderInset
            : 0.0;
        final fits = availableWidth >= _totalMinWidth;
        final widths = _columnWidths(availableWidth);
        final fixedTableWidth = _totalMinWidth + horizontalInset;

        final header = _OrderProjectionHeaderRow<T>(
          columns: widget.columns,
          widths: widths,
          showFirstColumnLeftBorder: widget.showLeftBorder,
          horizontalPadding: widget.horizontalPadding,
          activeFilters: _activeFilters,
          sortColumnIndex: _sortColumnIndex,
          distinctValues: _distinctValues,
          onSort: _applySort,
          onFilterApply: _applyFilter,
          onClear: _clearColumn,
        );

        final dataRows = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The column filters left nothing: the header stays, with why.
            if (rows.isEmpty && _activeFilters.isNotEmpty)
              TableEmptyFilterMessage(onClearAll: _clearAll),
            for (var i = 0; i < rows.length; i++)
              _OrderProjectionDataRow<T>(
                columns: widget.columns,
                row: rows[i],
                serial: slice.firstSerial + i,
                widths: widths,
                showFirstColumnLeftBorder: widget.showLeftBorder,
                // The outer border closes the table, so the last row doesn't
                // draw its own bottom line (that would double it).
                showBottomBorder:
                    i != rows.length - 1 || !widget.showOuterBorder,
                horizontalPadding: widget.horizontalPadding,
              ),
          ],
        );

        final table = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [header, dataRows],
        );

        final Widget content;
        if (widget.pinHeader) {
          final pinnedTable = SizedBox(
            width: fits ? constraints.maxWidth - borderInset : fixedTableWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Flexible(child: SingleChildScrollView(child: dataRows)),
              ],
            ),
          );
          content = fits
              ? pinnedTable
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: pinnedTable,
                );
        } else {
          content = fits
              ? table
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(width: fixedTableWidth, child: table),
                );
        }

        if (!widget.showOuterBorder) return content;

        return Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(8),
          ),
          // Clips the header background to the rounded corners.
          clipBehavior: Clip.antiAlias,
          child: content,
        );
      },
    );

    // The active column filters as chips above, the pager below (B1, B2).
    final chips = TableFilterChips.orNull(
      columnLabels: [for (final c in widget.columns) c.spec.label],
      activeFilters: _activeFilters,
      onRemove: _removeFilter,
      onClearAll: _clearAll,
    );
    final footer = slice.footer;
    if (chips == null && footer == null) return grid;
    // The grid may be pinned (and fill its space) or hug its rows.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?chips,
        if (widget.pinHeader) Flexible(child: grid) else grid,
        ?footer,
      ],
    );
  }
}

Widget _orderProjectionColumnSlot(double width, Widget child) =>
    SizedBox(width: width, child: child);

class _OrderProjectionCell extends StatelessWidget {
  final Widget child;
  final bool showLeftBorder;
  final EdgeInsetsGeometry padding;
  final AlignmentGeometry alignment;
  final double minHeight;

  const _OrderProjectionCell({
    required this.child,
    this.showLeftBorder = true,
    this.padding = _projectionCellPadding,
    this.alignment = Alignment.centerLeft,
    this.minHeight = 44,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final effectivePadding = isLaptop
        ? const EdgeInsets.only(top: 2, bottom: 2, left: 4, right: 4)
        : padding;

    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: effectivePadding,
      decoration: BoxDecoration(
        border: Border(
          left: showLeftBorder
              ? const BorderSide(color: AppColors.border)
              : BorderSide.none,
        ),
      ),
      alignment: alignment,
      child: DefaultTextStyle(
        style: AppTextStyles.tableData.copyWith(
          fontSize: isLaptop ? 10 : 14,
          fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
          height: 1.2,
          color: const Color(0xFF3E3E3E),
        ),
        child: child,
      ),
    );
  }
}

class _OrderProjectionHeaderRow<T> extends StatelessWidget {
  final List<OrderProjectionColumn<T>> columns;
  final List<double> widths;
  final bool showFirstColumnLeftBorder;
  final double horizontalPadding;
  final Map<int, Set<String>> activeFilters;
  final int? sortColumnIndex;
  final List<String> Function(OrderProjectionColumn<T> column) distinctValues;
  final void Function(int columnIndex, bool ascending) onSort;
  final void Function(int columnIndex, Set<String> values) onFilterApply;
  final void Function(int columnIndex) onClear;

  const _OrderProjectionHeaderRow({
    required this.columns,
    required this.widths,
    required this.showFirstColumnLeftBorder,
    required this.horizontalPadding,
    required this.activeFilters,
    required this.sortColumnIndex,
    required this.distinctValues,
    required this.onSort,
    required this.onFilterApply,
    required this.onClear,
  });

  Widget _headerLabel(String label, TextStyle style, TextAlign align) {
    if (!label.contains('\n')) {
      return SelectableOverflowText(label, style: style, textAlign: align);
    }
    return SelectionArea(
      child: Text(
        label,
        textAlign: align,
        style: style,
        maxLines: 2,
        softWrap: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final headerPadding = isLaptop
        ? const EdgeInsets.only(top: 4, right: 6, bottom: 4, left: 8)
        : const EdgeInsets.only(top: 5, right: 6, bottom: 5, left: 8);
    const centeredHeaderPadding = EdgeInsets.symmetric(
      horizontal: 6,
      vertical: 5,
    );
    final headerStyle = AppTextStyles.tableHeader.copyWith(
      fontSize: isLaptop ? 10 : 14,
      fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF3E3E3E),
    );

    return Container(
      height: isLaptop ? 34 : null,
      decoration: const BoxDecoration(
        color: _projectionHeaderBg,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < columns.length; i++)
                _orderProjectionColumnSlot(
                  widths[i],
                  _OrderProjectionCell(
                    showLeftBorder: i != 0 || showFirstColumnLeftBorder,
                    padding: columns[i].centered
                        ? centeredHeaderPadding
                        : headerPadding,
                    alignment: columns[i].centered
                        ? Alignment.center
                        : Alignment.centerLeft,
                    minHeight: isLaptop ? 0 : 43,
                    child: columns[i].hasFilter
                        ? Row(
                            children: [
                              Expanded(
                                child: _headerLabel(
                                  columns[i].spec.label,
                                  headerStyle,
                                  TextAlign.left,
                                ),
                              ),
                              ColumnFilterButton(
                                values: distinctValues(columns[i]),
                                selected: activeFilters[i],
                                active:
                                    activeFilters.containsKey(i) ||
                                    sortColumnIndex == i,
                                onSort: (ascending) => onSort(i, ascending),
                                onApply: (values) => onFilterApply(i, values),
                                onClear: () => onClear(i),
                              ),
                            ],
                          )
                        : _headerLabel(
                            columns[i].spec.label,
                            headerStyle,
                            columns[i].centered
                                ? TextAlign.center
                                : TextAlign.left,
                          ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderProjectionDataRow<T> extends StatelessWidget {
  final List<OrderProjectionColumn<T>> columns;
  final T row;

  /// The row's SL, for a [OrderProjectionColumn.serial] column.
  final int serial;
  final List<double> widths;
  final bool showFirstColumnLeftBorder;
  final bool showBottomBorder;
  final double horizontalPadding;

  const _OrderProjectionDataRow({
    required this.columns,
    required this.row,
    required this.serial,
    required this.widths,
    required this.showFirstColumnLeftBorder,
    required this.showBottomBorder,
    this.horizontalPadding = 0,
  });

  @override
  Widget build(BuildContext context) {
    final rowContent = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < columns.length; i++)
            _orderProjectionColumnSlot(
              widths[i],
              _OrderProjectionCell(
                showLeftBorder: i != 0 || showFirstColumnLeftBorder,
                padding: columns[i].centered
                    ? _projectionCenteredCellPadding
                    : _projectionCellPadding,
                alignment: columns[i].centered
                    ? Alignment.center
                    : Alignment.centerLeft,
                child:
                    columns[i].serialBuilder?.call(context, serial) ??
                    columns[i].cellBuilder(context, row),
              ),
            ),
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: showBottomBorder
              ? const BorderSide(color: AppColors.border)
              : BorderSide.none,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: rowContent,
      ),
    );
  }
}

/// "Dropped Orders" — needs op_view_dropped.
Future<void> __projectionHistory(BuildContext context) async {
  if (!await ensurePermission(context, PermissionCodes.opViewDropped) ||
      !context.mounted) {
    return;
  }
  context.go('/dev/order-projection/projection-history');
}

// Future<void> _openDroppedOrders(BuildContext context) async {
//   if (!await ensurePermission(context, PermissionCodes.opViewDropped) ||
//       !context.mounted) {
//     return;
//   }
//   context.go('dev/order-projection/projection-history');
// }
