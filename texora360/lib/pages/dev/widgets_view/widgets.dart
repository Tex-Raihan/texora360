import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/data/mock_assemble_efficiency.dart';
import 'package:texora360/data/mock_capacity_heatmap_data.dart';
import 'package:texora360/data/mock_capacity_summary.dart';
import 'package:texora360/data/mock_chart_data.dart';
import 'package:texora360/data/mock_learning_efficiency.dart';
import 'package:texora360/data/mock_performance_overview_data.dart';
import 'package:texora360/data/mock_price_quotation_approvals.dart';
import 'package:texora360/data/mock_price_quotations.dart';
import 'package:texora360/data/mock_production_costing.dart';
import 'package:texora360/data/mock_quarter_capacity_data.dart';
import 'package:texora360/data/mock_tna.dart';
import 'package:texora360/data/mock_trim_card_items.dart';
import 'package:texora360/models/monthly_status_model.dart';
import 'package:texora360/model/order_projection/order_projection_model.dart';
import 'package:texora360/model/order_projection/order_projection_summary_model.dart';
import 'package:texora360/widgets/capacity_heatmap_widget.dart';
import 'package:texora360/widgets/capacity_summary_widget.dart';
import 'package:texora360/widgets/clear_filters_button.dart';
import 'package:texora360/widgets/dropdown_button_widget.dart';
import 'package:texora360/widgets/learning_efficiency_table_widget.dart';
import 'package:texora360/widgets/monthly_projection_chart.dart';
import 'package:texora360/widgets/monthly_status_widget.dart';
import 'package:texora360/widgets/performance_overview_widget.dart';
import 'package:texora360/widgets/period_picker_widget.dart';
import 'package:texora360/widgets/production_costing_table_widget.dart';
import 'package:texora360/widgets/quarterly_capacity_chart.dart';
import 'package:texora360/widgets/see_color_button.dart';
import 'package:texora360/widgets/target_efficiency_hover.dart';
import 'package:texora360/widgets/toggle_button_widget.dart';
import '../../../data/mock_cost_details.dart';
import '../../../data/mock_cost_sheets.dart';
import '../../../data/mock_orders.dart';
import '../../../data/mock_tna_details.dart';
import '../../../models/cost_details_model.dart';
import '../../../models/nav_item.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/assemble_efficiency_popup_widget.dart';
import '../../../widgets/assign_users_widget.dart';
import '../../../data/mock_item_detail_comments.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/challan_records_widget.dart';
import '../../../widgets/collapsible_card_widget.dart';
import '../../../widgets/item_detail_comments_widget.dart';
import '../../../widgets/costing_activity_widget.dart';
import '../../../widgets/details_card_widget.dart';
import '../../../widgets/universal_table_widget.dart';
import '../../../widgets/file_upload_widget.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/filter_widget.dart';
import '../../../widgets/input_form_fields.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/pagination_widget.dart';
import '../../../widgets/row_action_menu.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/stat_card_widget.dart';
import '../../../services/fetchapi.dart';

// Mirrors OrderProjectionPage's column set so the demo table shows the same
// full-width, full-column layout as the real Order Projection screen.
const List<ForecastTableColumn> _orderProjectionColumns = [
  ForecastTableColumn(label: 'Projection\nNumber', flex: 24, minWidth: 120),
  ForecastTableColumn(label: 'Buyer', flex: 22, minWidth: 110),
  ForecastTableColumn(label: 'Brand', flex: 14, minWidth: 70),
  ForecastTableColumn(label: 'Style', flex: 16, minWidth: 80),
  ForecastTableColumn(label: 'Product', flex: 18, minWidth: 90),
  ForecastTableColumn(label: 'Item Description', flex: 30, minWidth: 150),
  ForecastTableColumn(label: 'Order Status', flex: 28, minWidth: 100),
  ForecastTableColumn(label: 'Order QTY', flex: 18, minWidth: 90),
  ForecastTableColumn(label: 'PCD Date', flex: 18, minWidth: 90),
  ForecastTableColumn(label: 'Delivery Date', flex: 20, minWidth: 100),
  ForecastTableColumn(label: 'FOB', flex: 13, minWidth: 65),
  ForecastTableColumn(label: 'CM', flex: 13, minWidth: 65),
  ForecastTableColumn(label: 'SMV', flex: 11, minWidth: 55),
  ForecastTableColumn(label: 'EPM', flex: 13, minWidth: 65),
  ForecastTableColumn(label: 'Productivity', flex: 22, minWidth: 100),
  ForecastTableColumn(label: 'Machine Earning', flex: 24, minWidth: 120),
  ForecastTableColumn(label: 'Action', flex: 11, minWidth: 55),
];

List<Widget> _buildOrderProjectionRowCells(OrderProjectionSummary row) {
  Widget text(String value) => Text(value, textAlign: TextAlign.center);

  final (backgroundColor, textColor) = switch (row.orderStatus) {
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

  return [
    text(row.projectionNumber),
    text(row.buyerName),
    text(row.brand),
    text(row.style),
    text(row.product),
    text(row.itemDescription),
    ForecastStatusPill(
      label: row.orderStatus.label,
      bgColor: backgroundColor,
      textColor: textColor,
    ),
    text('${row.orderQty} PCs'),
    text(row.pcdDate),
    text(row.deliveryDate),
    text('\$${row.fob.toStringAsFixed(2)}'),
    text('\$${row.cm.toStringAsFixed(2)}'),
    text(row.smv.toString()),
    text('\$${row.epm.toStringAsFixed(2)}'),
    text(row.productivity.toString()),
    text('\$${row.machineEarning.toStringAsFixed(2)}'),
    const Icon(Icons.more_vert, size: 16),
  ];
}

const List<MonthlyStatusData> _monthlyStatusRows = [
  MonthlyStatusData(
    label: 'RedTape',
    jan: '38,000',
    feb: '760,000',
    mar: '1,200,000',
    apr: '900,000',
    may: '680,000',
    jun: '1,300,000',
    jul: '400,000',
    aug: '800,000',
    sep: '1,100,000',
    oct: '1,500,000',
    nov: '950,000',
    dec: '670,000',
    total: '8,670,000',
  ),
  MonthlyStatusData(
    label: 'BlueSky',
    jan: '35,000',
    feb: '740,000',
    mar: '1,150,000',
    apr: '850,000',
    may: '700,000',
    jun: '1,250,000',
    jul: '450,000',
    aug: '750,000',
    sep: '1,200,000',
    oct: '1,600,000',
    nov: '980,000',
    dec: '690,000',
    total: '9,690,000',
  ),
  MonthlyStatusData(
    label: 'GreenLight',
    jan: '40,000',
    feb: '780,000',
    mar: '1,300,000',
    apr: '920,000',
    may: '720,000',
    jun: '1,350,000',
    jul: '420,000',
    aug: '850,000',
    sep: '1,300,000',
    oct: '1,700,000',
    nov: '1,000,000',
    dec: '700,000',
    total: '8,700,000',
  ),
];

const MonthlyStatusData _monthlyStatusGrandTotal = MonthlyStatusData(
  label: 'Grand Total',
  jan: '113,000',
  feb: '2,280,000',
  mar: '3,650,000',
  apr: '2,670,000',
  may: '2,100,000',
  jun: '3,900,000',
  jul: '1,270,000',
  aug: '2,400,000',
  sep: '3,600,000',
  oct: '4,800,000',
  nov: '2,930,000',
  dec: '2,060,000',
  total: '27,060,000',
  isGrandTotal: true,
);

/// Dev-only catalog of every reusable widget under `lib/widgets`, except
/// [Sidebar] (that one is already on screen as the page shell). Lets us
/// eyeball each component's states/variants in isolation instead of hunting
/// through the real pages that happen to use them.
class WidgetsViewPage extends StatefulWidget {
  const WidgetsViewPage({super.key});

  @override
  State<WidgetsViewPage> createState() => _WidgetsViewPageState();
}

class _WidgetsViewPageState extends State<WidgetsViewPage> {
  final FetchApi _fetchApi = FetchApi();
  List<OrderProjectionSummary> _orderProjectionRows = const [];
  final Map<String, GlobalKey> _sectionKeys = {
    for (final item in widgetCatalogNavItems) item.id: GlobalKey(),
  };
  final TextEditingController _searchDemoController = TextEditingController();

  int _paginationPage = 1;
  static const int _paginationTotal = 7;

  Set<String>? _columnFilterSelected;
  bool _columnFilterActive = false;
  static const List<String> _columnFilterValues = [
    'RedTape',
    'BlueTape',
    'Zara',
    'H&M',
  ];

  DateTime? _dateFieldValue;
  String? _dropzoneFileName;
  String? _cellFileName;
  double _uploadProgress = 0.45;
  List<ImageProvider?> _styleImageThumbnails = [null, null];
  String _unitToggleValue = 'MIN';
  bool _labeledUploadAttached = true;
  String? _lastScrolledSection;
  String _searchDemoText = '';

  Future<void> _loadOrderProjectionRows() async {
    try {
      final rows = await _fetchApi.fetchOrderProjectionSummaries(pageSize: 100);
      if (!mounted) return;
      setState(() => _orderProjectionRows = rows);
    } catch (_) {
      debugPrint('Unable to load order projection catalog rows.');
    }
  }

  static const List<String> _searchDemoSuggestions = [
    'RedTape',
    'BlueTape',
    'Zara',
    'G26-13',
    'G26-14',
    'Order Book',
    'Capacity Board',
    'Draft List',
    'Add PO',
    'Export',
    'T&A',
  ];

  List<String> get _visibleSearchSuggestions {
    final query = _searchDemoText.trim().toLowerCase();
    if (query.isEmpty) return const [];

    return _searchDemoSuggestions
        .where((word) => word.toLowerCase().contains(query))
        .take(6)
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _searchDemoController.addListener(_handleSearchDemoTextChanged);
    _loadOrderProjectionRows();
  }

  @override
  void dispose() {
    _searchDemoController.removeListener(_handleSearchDemoTextChanged);
    _searchDemoController.dispose();
    _fetchApi.close();
    super.dispose();
  }

  void _handleSearchDemoTextChanged() {
    final value = _searchDemoController.text;
    if (value == _searchDemoText) return;

    setState(() {
      _searchDemoText = value;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final section = GoRouterState.of(context).uri.queryParameters['section'];
    if (section == null || section == _lastScrolledSection) return;

    _lastScrolledSection = section;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final sectionContext = _sectionKeys[section]?.currentContext;
      if (sectionContext == null) return;

      Scrollable.ensureVisible(
        sectionContext,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        alignment: 0.02,
      );
    });
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  void _selectSearchDemoSuggestion(String word) {
    _searchDemoController.text = word;
    _searchDemoController.selection = TextSelection.collapsed(
      offset: word.length,
    );
    _toast('Search: $word');
  }

  Widget _catalogSection(
    String id, {
    required String title,
    required Widget child,
    double? width,
  }) {
    final selectedSection = GoRouterState.of(
      context,
    ).uri.queryParameters['section'];
    if (selectedSection != null &&
        _sectionKeys.containsKey(selectedSection) &&
        selectedSection != id) {
      return const SizedBox.shrink();
    }

    return _Section(
      key: _sectionKeys[id],
      title: title,
      width: width,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      title: 'Widgets',
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _catalogSection(
              'buttons',
              title: 'Buttons',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ButtonCatalogGroup(
                    title: 'Primary buttons',
                    children: [
                      PrimaryButton(
                        label: 'Add Order',
                        icon: Icons.add,
                        iconLeading: true,
                        borderRadius: 6,
                        onPressed: () => _toast('Primary icon button tapped'),
                      ),
                      PrimaryButton.addNow(
                        onPressed: () => _toast('Add Now tapped'),
                      ),
                      PrimaryButton(
                        label: 'Submit to Approval',
                        onPressed: () => _toast('Submit to Approval tapped'),
                      ),
                      PrimaryButton(
                        label: 'T&A Submit',
                        backgroundColor: AppColors.primary,
                        onPressed: () => _toast('T&A Submit tapped'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _ButtonCatalogGroup(
                    title: 'Secondary buttons',
                    children: [
                      SecondaryButton(
                        label: 'Export',
                        icon: Icons.file_download_outlined,
                        onPressed: () => _toast('Export tapped'),
                      ),
                      SecondaryButton(
                        label: 'Print',
                        icon: Icons.print_outlined,
                        onPressed: () => _toast('Print tapped'),
                      ),
                      SecondaryButton(
                        label: 'Upload',
                        icon: Icons.file_upload_outlined,
                        onPressed: () => _toast('Upload tapped'),
                      ),
                      SecondaryButton(
                        label: 'Add PO',
                        icon: Icons.add,
                        iconLeading: true,
                        width: 120,
                        borderRadius: 6,
                        onPressed: () => _toast('Add PO tapped'),
                      ),
                      SecondaryButton(
                        label: 'Draft List',
                        width: 120,
                        borderRadius: 6,
                        onPressed: () => _toast('Draft List tapped'),
                      ),
                      SecondaryButton(
                        label: '+ Add More',
                        onPressed: () => _toast('Add More tapped'),
                      ),
                      SecondaryButton(
                        label: 'Save as Draft',
                        outlined: true,
                        onPressed: () => _toast('Save as Draft tapped'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _ButtonCatalogGroup(
                    title: 'Menu and text buttons',
                    children: [
                      TertiaryButton(
                        label: 'Tertiary link',
                        onPressed: () => _toast('TertiaryButton tapped'),
                      ),
                      AddOrderMenuButton(
                        onSelected: (action) =>
                            _toast('AddOrderMenuButton: ${action.name}'),
                      ),
                      RowActionMenuButton(
                        onSelected: (action) =>
                            _toast('RowAction: ${action.name}'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _ButtonCatalogGroup(
                    title: 'Icon buttons',
                    children: [
                      NotificationIconButton(
                        onTap: () => _toast('Notification tapped'),
                      ),
                      NotificationIconButton(
                        hasUnread: false,
                        onTap: () => _toast('Notification read tapped'),
                      ),
                      ChatIconButton(onTap: () => _toast('Chat tapped')),
                      FeedbackDotIcon(onTap: () => _toast('Feedback tapped')),
                      DeleteIconButton(onTap: () => _toast('Delete tapped')),
                      const DeleteIconButton(),
                      SmallAddCircleButton(
                        onTap: () => _toast('Small add tapped'),
                      ),
                      const CircleAssetIconBadge(
                        asset: 'assets/icons/created.png',
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _ButtonCatalogGroup(
                    title: 'Filter and selector buttons',
                    children: [
                      UnitToggleButton(
                        options: const ['MIN', 'QTY'],
                        selected: _unitToggleValue,
                        onChanged: (value) =>
                            setState(() => _unitToggleValue = value),
                      ),
                      FactoryDropdownButton(
                        label: 'Factory',
                        options: const ['RedTape', 'BlueTape', 'Zara'],
                        onSelected: (value) => _toast('Factory: $value'),
                      ),
                      ClearFiltersButton(
                        onPressed: () => _toast('Filters cleared'),
                      ),
                      ColumnFilterIcon(
                        onTap: () => _toast('ColumnFilterIcon tapped'),
                      ),
                      ColumnFilterButton(
                        values: _columnFilterValues,
                        selected: _columnFilterSelected,
                        active: _columnFilterActive,
                        onSort: (ascending) =>
                            _toast('Sort ${ascending ? 'A-Z' : 'Z-A'}'),
                        onApply: (values) => setState(() {
                          _columnFilterSelected = values;
                          _columnFilterActive = true;
                        }),
                        onClear: () => setState(() {
                          _columnFilterSelected = null;
                          _columnFilterActive = false;
                        }),
                      ),
                      const SeeColorButton(),
                    ],
                  ),
                ],
              ),
            ),
            _catalogSection(
              'page-header-actions',
              title: 'Page header actions',
              child: _PageHeaderActionsDemo(
                onExport: () => _toast('Export tapped'),
                onDraftList: () => _toast('Draft List tapped'),
                onAddPo: () => _toast('Add PO tapped'),
                onAddOrderSelected: (action) =>
                    _toast('Add order: ${action.name}'),
                onNotification: () => _toast('Notification tapped'),
                onChat: () => _toast('Chat tapped'),
              ),
            ),
            _catalogSection(
              'search-widget',
              title: 'Search widget',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SearchWidget(
                            controller: _searchDemoController,
                            hintText: 'Search buyer, style, order...',
                            onChanged: (_) {},
                          ),
                          if (_visibleSearchSuggestions.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _SearchSuggestionsPanel(
                              suggestions: _visibleSearchSuggestions,
                              onSelected: _selectSearchDemoSuggestion,
                            ),
                          ],
                        ],
                      ),
                      SearchWidget(
                        hintText: 'Search CS number',
                        width: 220,
                        onChanged: (v) {},
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Try:', style: AppTextStyles.tableData),
                      for (final word in const [
                        'RedTape',
                        'G26-13',
                        'Order Book',
                        'Capacity',
                        'Draft',
                      ])
                        _SearchSuggestionChip(
                          label: word,
                          onTap: () => _selectSearchDemoSuggestion(word),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            _catalogSection(
              'header-title-breadcrumb',
              title: 'Header title & breadcrumb',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  HeaderTitle(title: 'Order Book'),
                  SizedBox(height: 8),
                  Breadcrumb(crumbs: ['Dashboard', 'Order Book', 'Details']),
                ],
              ),
            ),
            _catalogSection(
              'stat-card',
              title: 'Stat card',
              child: const _StatCardCatalog(),
            ),
            _catalogSection(
              'trim-card-tiles',
              title: 'Trim card tiles',
              child: Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final item in mockTrimCardItems)
                    SizedBox(
                      width: 360,
                      child: TrimCardTile(
                        usn: item.usn,
                        fabricName: item.fabricName,
                        expandedText: true,
                        onTap: () => _toast('${item.usn} tapped'),
                      ),
                    ),
                ],
              ),
            ),
            _catalogSection(
              'filter-dropdown',
              title: 'Filter dropdown',
              child: _FilterDropdownCatalog(
                onSelected: (label, value) => _toast('$label: $value'),
                onCalendarTap: () => _toast('Calendar tapped'),
              ),
            ),
            _catalogSection(
              'capacity-board-controls',
              title: 'Capacity board controls',
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  UnitToggleButton(
                    options: const ['MIN', 'QTY'],
                    selected: _unitToggleValue,
                    onChanged: (value) =>
                        setState(() => _unitToggleValue = value),
                  ),
                  FactoryDropdownButton(
                    label: 'Factory',
                    options: const ['RedTape', 'BlueTape', 'Zara'],
                    onSelected: (value) => _toast('Factory: $value'),
                  ),
                  ClearFiltersButton(
                    onPressed: () => _toast('Filters cleared'),
                  ),
                  const SeeColorButton(),
                  TargetEfficiencyHover(rows: mockAssembleEfficiencyRows),
                ],
              ),
            ),
            _catalogSection(
              'column-filter',
              title: 'Column filter (table header)',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ColumnFilterIcon(
                    onTap: () => _toast('ColumnFilterIcon tapped'),
                  ),
                  const SizedBox(width: 24),
                  Text('Buyer', style: AppTextStyles.tableHeader),
                  ColumnFilterButton(
                    values: _columnFilterValues,
                    selected: _columnFilterSelected,
                    active: _columnFilterActive,
                    onSort: (ascending) =>
                        _toast('Sort ${ascending ? 'A→Z' : 'Z→A'}'),
                    onApply: (values) => setState(() {
                      _columnFilterSelected = values;
                      _columnFilterActive = true;
                    }),
                    onClear: () => setState(() {
                      _columnFilterSelected = null;
                      _columnFilterActive = false;
                    }),
                  ),
                ],
              ),
            ),
            _catalogSection(
              'row-action-menu',
              title: 'Row action menu',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Row actions:', style: AppTextStyles.tableData),
                  RowActionMenuButton(
                    onSelected: (action) => _toast('RowAction: ${action.name}'),
                  ),
                ],
              ),
            ),
            _catalogSection(
              'form-fields',
              title: 'Form fields',
              child: Wrap(
                spacing: 16,
                runSpacing: 16,
                crossAxisAlignment: WrapCrossAlignment.start,
                children: [
                  SizedBox(
                    width: 220,
                    child: LabeledTextField(
                      label: 'Style Number',
                      hintText: 'Enter style number',
                      onChanged: (v) => _toast('Style Number: $v'),
                    ),
                  ),
                  SizedBox(
                    width: 180,
                    child: LabeledTextField(
                      label: 'FOB',
                      hintText: '0.00',
                      keyboardType: TextInputType.number,
                      suffix: CurrencySuffix(
                        currency: 'USD',
                        onChanged: (v) => _toast('Currency: $v'),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 200,
                    child: LabeledDateField(
                      label: 'Ship Date',
                      hintText: 'Select date',
                      value: _dateFieldValue,
                      onChanged: (d) => setState(() => _dateFieldValue = d),
                    ),
                  ),
                ],
              ),
            ),
            _catalogSection(
              'file-upload',
              title: 'File upload',
              child: Wrap(
                spacing: 16,
                runSpacing: 16,
                crossAxisAlignment: WrapCrossAlignment.start,
                children: [
                  ImageUploadDropzone(
                    fileName: _dropzoneFileName,
                    onChooseFile: () =>
                        setState(() => _dropzoneFileName = 'style-photo.png'),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FileUploadBar(
                        onSelectFiles: () => _toast('FileUploadBar tapped'),
                      ),
                      const SizedBox(height: 16),
                      FileUploadProgressTile(
                        fileName: 'PO-Sheet.xlsx',
                        fileSizeLabel: '1.2 MB',
                        progress: _uploadProgress,
                        onCancel: () => setState(() => _uploadProgress = 0),
                        onRemove: () =>
                            _toast('FileUploadProgressTile removed'),
                      ),
                      const SizedBox(height: 16),
                      FileUploadCell(
                        fileName: _cellFileName,
                        onTap: () => setState(
                          () => _cellFileName = 'Sales-Contract.pdf',
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    width: 330,
                    child: StyleImageUploadField(
                      thumbnails: _styleImageThumbnails,
                      onUpload: () => setState(
                        () => _styleImageThumbnails = [
                          ..._styleImageThumbnails,
                          null,
                        ],
                      ),
                      onRemoveThumbnail: (index) => setState(
                        () =>
                            _styleImageThumbnails = [..._styleImageThumbnails]
                              ..removeAt(index),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SizedBox(
                        width: 330,
                        child: LabeledUploadField(
                          label: 'PO Sheet',
                          fileName: _labeledUploadAttached
                              ? 'PO-Sheet-RedTape.xlsx'
                              : null,
                          fileSizeLabel: _labeledUploadAttached
                              ? '1.2 MB'
                              : null,
                          onTap: () =>
                              setState(() => _labeledUploadAttached = true),
                          onDownload: () => _toast('Download tapped'),
                        ),
                      ),
                      const SizedBox(width: 16),
                      SecondaryButton(
                        label: _labeledUploadAttached
                            ? 'Clear Attached File'
                            : 'Attach Demo File',
                        icon: _labeledUploadAttached
                            ? Icons.close
                            : Icons.attach_file,
                        onPressed: () => setState(
                          () =>
                              _labeledUploadAttached = !_labeledUploadAttached,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            _catalogSection(
              'pagination',
              title: 'Pagination',
              child: PaginationWidget(
                currentPage: _paginationPage,
                totalPages: _paginationTotal,
                onPageChanged: (page) => setState(() => _paginationPage = page),
              ),
            ),
            _catalogSection(
              'forecast-table',
              title: 'Forecast table',
              child: ForecastTableWidget(
                columns: _orderProjectionColumns,
                rows: _orderProjectionRows
                    .map(_buildOrderProjectionRowCells)
                    .toList(),
              ),
            ),
            _catalogSection(
              'projection-table',
              title: 'Projection table',
              child: ProjectionTableWidget(
                columns: _orderProjectionColumns,
                rows: _orderProjectionRows
                    .take(5)
                    .map(_buildOrderProjectionRowCells)
                    .toList(),
              ),
            ),
            _catalogSection(
              'universal-table-order-book',
              title: 'Universal table (Order Book)',
              child: UniversalTableWidget(
                pageKey: 'widgets_demo',
                rows: mockOrders.take(5).toList(),
                onRowAction: (row, action) =>
                    _toast('${row.csNumber}: ${action.name}'),
              ),
            ),
            _catalogSection(
              'cost-sheet-table',
              title: 'Cost sheet table',
              child: CostSheetTableWidget(
                pageKey: 'widgets_demo_cost_sheet',
                rows: mockCostSheets.take(5).toList(),
                onRowTap: (row) => _toast('${row.csNumber} tapped'),
              ),
            ),
            _catalogSection(
              'tna-table',
              title: 'T&A table',
              child: TnaTableWidget(
                pageKey: 'widgets_demo_tna',
                rows: mockTnaRows.take(6).toList(),
                onRowTap: (row) => _toast('${row.id} tapped'),
              ),
            ),
            _catalogSection(
              'price-quotation-table',
              title: 'Price quotation table',
              child: PriceQuotationTableWidget(
                pageKey: 'widgets_demo_price_quotation',
                rows: mockPriceQuotations.take(6).toList(),
                onRowTap: (row) => _toast('${row.csNumber} tapped'),
              ),
            ),
            _catalogSection(
              'price-quotation-approval-table',
              title: 'Price quotation approval table',
              child: PriceQuotationApprovalTableWidget(
                rows: mockPriceQuotationApprovals.take(6).toList(),
                onRowTap: (row) => _toast('${row.supplierName} tapped'),
              ),
            ),
            _catalogSection(
              'production-costing-table',
              title: 'Production costing table',
              child: ProductionCostingTableWidget(
                rows: mockProductionCostingRows.take(8).toList(),
              ),
            ),
            _catalogSection(
              'learning-efficiency-table',
              title: 'Learning efficiency table',
              child: LearningEfficiencyTableWidget(
                rows: mockLearningEfficiencyRows.take(6).toList(),
                totalRow: mockLearningEfficiencyTotal,
                assembleEfficiencyRows: mockAssembleEfficiencyRows,
              ),
            ),
            _catalogSection(
              'assemble-efficiency-popup-table',
              title: 'Assemble efficiency popup table',
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: AssembleEfficiencyTableWidget(
                  rows: mockAssembleEfficiencyRows,
                ),
              ),
            ),
            _catalogSection(
              'add-po-section',
              title: 'Add PO section',
              child: const AddPoSection(useMockColours: true),
            ),
            _catalogSection(
              'monthly-status-table',
              title: 'Monthly status table',
              child: const MonthlyStatusWidget(
                title: 'Buyer Wise Status',
                labelColumnTitle: 'Buyer',
                rows: _monthlyStatusRows,
                grandTotal: _monthlyStatusGrandTotal,
              ),
            ),
            _catalogSection(
              'dashboard-charts',
              title: 'Dashboard Charts',
              width: 826,
              child: MonthlyProjectionChart(
                data:
                    mockMonthlyProjectionData, // <-- Passed in from the new data file
              ),
            ),
            _catalogSection(
              'quarterly-capacity-trend',
              title: 'Quarterly Capacity Trend',
              width: 826,
              child: QuarterlyCapacityChart(data: mockQuarterCapacityData),
            ),
            _catalogSection(
              'capacity-summary-monthly',
              title: 'Capacity Summary (Monthly)',
              child: const CapacitySummaryWidget(data: mockCapacitySummaryData),
            ),
            _catalogSection(
              'capacity-summary-next-6-months',
              title: 'Capacity Summary (Next 6 Months)',
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: SizedBox(
                  height: 520,
                  child: CapacityHeatmapWidget(
                    months: mockHeatmapMonths,
                    rows: mockCapacityHeatmapData,
                  ),
                ),
              ),
            ),
            _catalogSection(
              'performance-overview-ytd',
              title: 'Performance Overview (YTD)',
              child: PerformanceOverviewWidget(
                metrics: mockPerformanceOverviewData,
              ),
            ),
            _catalogSection(
              'custom-date-selector-popup',
              title: 'Custom Date Selector (Popup)',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SecondaryButton(
                    label: 'Open Date Selector',
                    icon:
                        Icons.calendar_month_outlined, // Adjust icon as needed
                    onPressed: () {
                      showDialog(
                        context: context,
                        barrierColor: Colors.black.withValues(
                          alpha: 0.1,
                        ), // Optional: dim background
                        builder: (BuildContext context) {
                          return const CustomDateSelectorPopup();
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
            _catalogSection(
              'add-table-rows-dialog',
              // universal_table_widget.dart's AddRowField + AddTableRowsDialog
              // — the "Add <section>" popup opened from a CollapsibleCard's
              // leading `+` (see CostDetailsPage's Operational Breakdown /
              // Fabric / Value Addition / etc. sections for real usage).
              title: 'Add table rows dialog',
              child: SecondaryButton(
                label: 'Open Add Rows Dialog',
                icon: Icons.add,
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => const AddTableRowsDialog(
                    title: 'Add Demo Rows',
                    fields: [
                      AddRowField.dropdown(
                        label: 'Department',
                        hintText: 'Select a department',
                        options: ["Men's", "Women's", 'Kids', 'Unisex'],
                      ),
                      AddRowField.text(label: 'SMV', hintText: 'Enter smv'),
                    ],
                  ),
                ),
              ),
            ),
            _catalogSection(
              'assign-users-dialog',
              // assign_users_widget.dart's AssignUsersDialog — the "Assign
              // Users" popup opened from a Cost sheet's "Assign To" button
              // (see CostDetailsPage for real usage).
              title: 'Assign users dialog',
              child: SecondaryButton(
                label: 'Open Assign Users Dialog',
                icon: Icons.person_add_alt_outlined,
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => const AssignUsersDialog(),
                ),
              ),
            ),
            _catalogSection(
              'challan-records-dialog',
              // universal_table_widget.dart's ChallanTableWidget — a
              // grouped Delivery/Receive Qty by size (S/M/L/XL) table,
              // opened here via the "Challan Records" popup.
              title: 'Challan records dialog',
              child: SecondaryButton(
                label: 'Open Challan Records Dialog',
                icon: Icons.receipt_long_outlined,
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => const ChallanRecordsDialog(),
                ),
              ),
            ),
            _catalogSection(
              'item-detail-comments-dialog',
              // item_detail_comments_widget.dart's ItemDetailCommentsDialog
              // — the split "item detail + comments" popup opened from a
              // row's feedback icon (e.g. CostDetailsPage's Operational
              // Breakdown / Fabric sections). Three demo variants: a plain
              // title header, a "USN Code / Status" header with a swatch
              // image, and a "Supplier Name: ..." header with a solid
              // status pill, a 2-column field grid, and file attachments.
              title: 'Item detail + comments dialog',
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SecondaryButton(
                    label: 'Open (Operational Breakdown)',
                    icon: Icons.chat_bubble_outline,
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => ItemDetailCommentsDialog(
                        title: 'Operational Breakdown',
                        details: mockOperationalBreakdownDetails,
                        comments: mockItemDetailComments,
                        onPrint: () => _toast('Print tapped'),
                        onEdit: () => _toast('Edit tapped'),
                        onDelete: () => _toast('Delete tapped'),
                      ),
                    ),
                  ),
                  SecondaryButton(
                    label: 'Open (Fabric)',
                    icon: Icons.chat_bubble_outline,
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => ItemDetailCommentsDialog(
                        title: 'Fabric',
                        usnCode: 'F591-ERYYT6',
                        status: 'Pending',
                        details: mockFabricDetails,
                        imageAsset: 'assets/images/cloth.png',
                        comments: mockItemDetailComments,
                        onPrint: () => _toast('Print tapped'),
                        onEdit: () => _toast('Edit tapped'),
                        onDelete: () => _toast('Delete tapped'),
                      ),
                    ),
                  ),
                  SecondaryButton(
                    label: 'Open (Supplier)',
                    icon: Icons.chat_bubble_outline,
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => ItemDetailCommentsDialog(
                        title: 'R-PAC Bangladesh',
                        headerLabel: 'Supplier Name',
                        statusPillLabel: 'Approved',
                        details: mockSupplierDetails,
                        columns: 2,
                        attachments: mockSupplierAttachments,
                        compactWidth: 480,
                        height: 500,
                        comments: mockItemDetailComments,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _catalogSection(
              'tna-details-table',
              title: 'T&A details table',
              child: TnaDetailsTableWidget(groups: mockTnaDetailsGroups),
            ),
            _catalogSection(
              'details-card',
              title: 'Details card',
              child: const DetailsCard(
                title: 'Buyer Details',
                details: {
                  'Buyer': ['Redtape'],
                  'Brand': ['RTS'],
                  'Label': ['RTD-D'],
                  'Department': ['Mens'],
                  'Season': ['AW -26'],
                },
              ),
            ),
            _catalogSection(
              'costing-activity-timeline',
              title: 'Costing activity timeline',
              child: CostingActivityTimeline(
                title: 'Costing Activity',
                completedThrough: 0,
                steps: const [
                  CostingActivityStep(
                    iconAsset: 'assets/icons/created.png',
                    label: 'Created By',
                    name: 'Joybordhan',
                    timestamp: '15 Oct 2026, 03:38 PM',
                  ),
                  CostingActivityStep(
                    iconAsset: 'assets/icons/submitted.png',
                    label: 'Submitted By',
                    name: 'Taslima Shila',
                    timestamp: '15 Oct 2026, 03:38 PM',
                  ),
                  CostingActivityStep(
                    iconAsset: 'assets/icons/bom.png',
                    label: 'BOM & Feasibility Verified By',
                    name: 'Sabbir Munshi',
                    timestamp: '15 Oct 2026, 03:38 PM',
                  ),
                  CostingActivityStep(
                    iconAsset: 'assets/icons/audited.png',
                    label: 'Audited By',
                    name: 'Hasan Mahmud',
                    timestamp: '15 Oct 2026, 03:38 PM',
                  ),
                  CostingActivityStep(
                    iconAsset: 'assets/icons/approved.png',
                    label: 'Approved By',
                    name: 'Abul Masud',
                    timestamp: '15 Oct 2026, 03:38 PM',
                  ),
                ],
              ),
            ),
            _catalogSection(
              'collapsible-card',
              title: 'Collapsible card',
              child: _CollapsibleCardCatalog(
                onAction: () => _toast('Collapsible card action tapped'),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// Bordered card wrapping one widget's demo, labeled with its name.
class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  final double? width;

  const _Section({
    super.key,
    required this.title,
    required this.child,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final resolvedWidth = width == null
            ? double.infinity
            : width!.clamp(0, constraints.maxWidth).toDouble();

        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Container(
            width: resolvedWidth,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.pageTitle.copyWith(fontSize: 16),
                ),
                const SizedBox(height: 16),
                child,
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CollapsibleCardCatalog extends StatelessWidget {
  final VoidCallback onAction;

  const _CollapsibleCardCatalog({required this.onAction});

  static const List<String> _costDetailTitles = [
    'Operational Breakdown:',
    'Fabric:',
    'Stitching Trims:',
    'Finishing & Packing Trims:',
    'Value Addition:',
    'Other Charge:',
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CollapsibleCard(
          title: 'Status Details',
          child: _StatusDetailsPreview(),
        ),
        const SizedBox(height: 16),
        for (final title in _costDetailTitles) ...[
          CollapsibleCard(
            title: title,
            leading: SmallAddCircleButton(onTap: onAction),
            subtitle: const _LineItemStatsPreview(stats: mockLineItemStats),
            extraAction: FeedbackDotIcon(onTap: onAction),
            child: const _CollapsibleRowsPreview(
              rows: [
                ('Item Name', 'Non Iron Plain Weave Fabrics'),
                ('Source', 'Nominated'),
                ('Consumption', '1.92'),
                ('Cost Price', '\$2.04'),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        CollapsibleCard(
          title: 'Revision Log:',
          leading: SmallAddCircleButton(onTap: onAction),
          subtitle: const _LineItemStatsPreview(stats: mockSupplementaryStats),
          extraAction: FeedbackDotIcon(onTap: onAction),
          child: const _CollapsibleRowsPreview(
            rows: [
              ('Reason', 'Buyer requested cost refresh'),
              ('Updated By', 'Taslima Shila'),
              ('Previous Cost', '\$12.80'),
              ('Revised Cost', '\$12.64'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        CollapsibleCard(
          title: '${_TnaCardTitles.sample}:',
          extraAction: FeedbackDotIcon(onTap: onAction),
          child: const _CollapsibleRowsPreview(
            rows: [
              ('Activity', 'Fit sample approval'),
              ('Plan Date', '05 Aug, 2026'),
              ('Actual Date', '07 Aug, 2026'),
              ('Status', 'Delayed'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        CollapsibleCard(
          title: '${_TnaCardTitles.fileApprovals}:',
          extraAction: FeedbackDotIcon(onTap: onAction),
          child: const _CollapsibleRowsPreview(
            rows: [
              ('Activity', 'PO sheet approval'),
              ('Plan Date', '18 Aug, 2026'),
              ('Actual Date', '18 Aug, 2026'),
              ('Status', 'Completed'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const CollapsibleCard(
          title: 'Phase-wise Costing Comparison:',
          child: _PhaseComparisonPreview(),
        ),
      ],
    );
  }
}

class _TnaCardTitles {
  static String get sample => mockTnaDetailsGroups.first.label;
  static String get fileApprovals => mockTnaDetailsGroups.last.label;
}

class _LineItemStatsPreview extends StatelessWidget {
  final List<LineItemStat> stats;

  const _LineItemStatsPreview({required this.stats});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final stat in stats)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _statColor(stat.emphasis),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${stat.label}: ${stat.value}',
              style: AppTextStyles.badgeText.copyWith(
                color: AppColors.textPrimary,
                fontSize: 11,
              ),
            ),
          ),
      ],
    );
  }

  Color _statColor(StatEmphasis emphasis) {
    return switch (emphasis) {
      StatEmphasis.unitPrice => AppColors.statUnitPriceBg,
      StatEmphasis.avgPrice => AppColors.statAvgPriceBg,
      StatEmphasis.quantity => AppColors.statQuantityBg,
      StatEmphasis.totalCost => AppColors.statTotalCostBg,
      StatEmphasis.good => AppColors.statCostBg,
      StatEmphasis.highlight => AppColors.statPlBg,
      StatEmphasis.none => AppColors.pageBackground,
    };
  }
}

class _StatusDetailsPreview extends StatelessWidget {
  const _StatusDetailsPreview();

  @override
  Widget build(BuildContext context) {
    return const Wrap(
      spacing: 18,
      runSpacing: 12,
      children: [
        _StatusLegendItem(color: AppColors.statusGoodText, label: 'Completed'),
        _StatusLegendItem(
          color: AppColors.statusCriticalText,
          label: 'In Progress',
        ),
        _StatusLegendItem(color: AppColors.statusAtRiskText, label: 'Delayed'),
        _StatusLegendItem(color: AppColors.textSecondary, label: 'Pending'),
      ],
    );
  }
}

class _StatusLegendItem extends StatelessWidget {
  final Color color;
  final String label;

  const _StatusLegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(label, style: AppTextStyles.tableData),
      ],
    );
  }
}

class _CollapsibleRowsPreview extends StatelessWidget {
  final List<(String, String)> rows;

  const _CollapsibleRowsPreview({required this.rows});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.pageBackground,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          for (final row in rows)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                border: row == rows.last
                    ? null
                    : const Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 140,
                    child: Text(row.$1, style: AppTextStyles.tableHeader),
                  ),
                  Expanded(child: Text(row.$2, style: AppTextStyles.tableData)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PhaseComparisonPreview extends StatelessWidget {
  const _PhaseComparisonPreview();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: const [
        _PhaseMiniCard(
          title: 'Initial Costing',
          value: '\$12.80',
          status: 'Draft',
        ),
        _PhaseMiniCard(
          title: 'Revised Costing',
          value: '\$12.64',
          status: 'Submitted',
        ),
        _PhaseMiniCard(
          title: 'Approved Costing',
          value: '\$12.40',
          status: 'Approved',
        ),
      ],
    );
  }
}

class _PhaseMiniCard extends StatelessWidget {
  final String title;
  final String value;
  final String status;

  const _PhaseMiniCard({
    required this.title,
    required this.value,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.pageBackground,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTextStyles.tableHeader),
          const SizedBox(height: 10),
          Text(value, style: AppTextStyles.pageTitle.copyWith(fontSize: 20)),
          const SizedBox(height: 6),
          Text(
            status,
            style: AppTextStyles.tableData.copyWith(
              color: status == 'Approved'
                  ? AppColors.statusGoodText
                  : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ButtonCatalogGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _ButtonCatalogGroup({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTextStyles.tableHeader),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        ),
      ],
    );
  }
}

class _StatCardCatalog extends StatelessWidget {
  const _StatCardCatalog();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StatCardCatalogGroup(
          title: 'Capacity board cards',
          cards: [
            StatCardWidget(
              label: 'Total Available Capacity',
              value: '4.58 M',
              unit: 'Minutes',
            ),
            StatCardWidget(
              label: 'Confirmed Booked',
              value: '2.14 M',
              unit: 'Minutes',
            ),
            StatCardWidget(
              label: 'Projection Booked',
              value: '1.31 M',
              unit: 'Minutes',
            ),
            StatCardWidget(
              label: 'Open Capacity',
              value: '1.13 M',
              unit: 'Minutes',
            ),
            StatCardWidget(
              label: 'Utilization',
              value: '76%',
              trendPercent: '5.6%',
            ),
            StatCardWidget(
              label: 'Line Efficiency',
              value: '76%',
              trendPercent: '5.6%',
            ),
          ],
        ),
        SizedBox(height: 18),
        _StatCardCatalogGroup(
          title: 'Order projection cards',
          cards: [
            StatCardWidget(
              label: 'Forecast QTY',
              value: '245,000',
              unit: 'PCs',
            ),
            StatCardWidget(label: 'Forecast FOB', value: '\$1.10 M'),
            StatCardWidget(label: 'Projected CM', value: '\$535.5 K'),
            StatCardWidget(label: 'Average of Machine Earning', value: '\$32'),
            StatCardWidget(label: 'Total Minutes', value: '245,000 MIN'),
          ],
        ),
        SizedBox(height: 18),
        _StatCardCatalogGroup(
          title: 'T&A cards',
          cards: [
            StatCardWidget(label: 'Total Items', value: '18'),
            StatCardWidget(label: 'Completed', value: '6 (33%)'),
            StatCardWidget(label: 'In Progress', value: '5 (28%)'),
            StatCardWidget(label: 'Delayed / At Risk', value: '0 (0%)'),
          ],
        ),
        SizedBox(height: 18),
        _StatCardCatalogGroup(
          title: 'Price quotation approval cards',
          cards: [
            StatCardWidget(label: 'Budgeted Value', value: '2,425.70'),
            StatCardWidget(label: 'Lowest Bid Value', value: '1591.26'),
            StatCardWidget(label: 'P&L', value: '834.44'),
            StatCardWidget(label: 'P&L %', value: '34.40%'),
          ],
        ),
      ],
    );
  }
}

class _StatCardCatalogGroup extends StatelessWidget {
  final String title;
  final List<StatCardWidget> cards;

  const _StatCardCatalogGroup({required this.title, required this.cards});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTextStyles.tableHeader),
        const SizedBox(height: 10),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final card in cards) SizedBox(width: 260, child: card),
          ],
        ),
      ],
    );
  }
}

class _FilterDropdownCatalog extends StatelessWidget {
  final void Function(String label, String value) onSelected;
  final VoidCallback onCalendarTap;

  const _FilterDropdownCatalog({
    required this.onSelected,
    required this.onCalendarTap,
  });

  @override
  Widget build(BuildContext context) {
    final orderProjectionStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: 14,
      color: AppColors.textSecondary,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FilterDropdownCatalogGroup(
          title: 'Default filter dropdowns',
          children: [
            const FilterDropdownWidget(label: 'Static label'),
            FilterDropdownWidget(
              label: 'Buyer',
              options: const ['RedTape', 'BlueTape', 'Zara'],
              onSelected: (value) => onSelected('Buyer', value),
            ),
            FilterDropdownWidget(
              label: 'Brand',
              options: const ['RTS', 'BlueSky', 'GreenLight'],
              onSelected: (value) => onSelected('Brand', value),
            ),
            FilterDropdownWidget(
              label: 'Style',
              options: const ['RDM1191', 'RDM92', 'RDM93'],
              onSelected: (value) => onSelected('Style', value),
            ),
            FilterDropdownWidget(
              label: 'Product',
              options: const ['Shirt', 'T-Shirt', 'Polo'],
              onSelected: (value) => onSelected('Product', value),
            ),
            FilterDropdownWidget(
              label: 'Order Status',
              options: const ['Submitted', 'Awaiting PO', 'In Discussion'],
              onSelected: (value) => onSelected('Order Status', value),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _FilterDropdownCatalogGroup(
          title: 'Date and calendar filters',
          children: [
            FilterDropdownWidget(
              label: 'Ship Month',
              trailingAsset: 'assets/icons/calender_plus.png',
              options: const ['Sep 2026', 'Oct 2026', 'Nov 2026'],
              onSelected: (value) => onSelected('Ship Month', value),
            ),
            FilterDropdownWidget(
              label: 'Calendar',
              trailingAsset: 'assets/icons/calender_plus.png',
              trailingIconColor: AppColors.textSecondary,
              onTap: onCalendarTap,
            ),
          ],
        ),
        const SizedBox(height: 18),
        _FilterDropdownCatalogGroup(
          title: 'Order projection filter row',
          children: [
            for (final label in const [
              'Factory',
              'Buyer',
              'Brand',
              'Style',
              'Product',
              'Order Status',
            ])
              FilterDropdownWidget(
                label: label,
                width: 145,
                trailingIconColor: AppColors.textSecondary,
                labelStyle: orderProjectionStyle,
                options: const ['All', 'RedTape', 'BlueTape'],
                onSelected: (value) => onSelected(label, value),
              ),
          ],
        ),
        const SizedBox(height: 18),
        _FilterDropdownCatalogGroup(
          title: 'Compact chart filters',
          children: [
            FilterDropdownWidget(
              label: 'This Year',
              width: 121,
              height: 32,
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 6.5,
              ),
              options: const ['This Year', 'Last Year', '2025', '2026'],
              onSelected: (value) => onSelected('This Year', value),
            ),
            FilterDropdownWidget(
              label: '2026',
              width: 121,
              height: 32,
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 6.5,
              ),
              options: const ['2026', '2025', '2024'],
              onSelected: (value) => onSelected('Year', value),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _FilterDropdownCatalogGroup(
          title: 'Form and suffix dropdowns',
          children: [
            SizedBox(
              width: 280,
              child: FilterDropdownWidget(
                label: 'Select department',
                width: double.infinity,
                height: 50,
                options: const ["Men's", "Women's", 'Kids', 'Unisex'],
                onSelected: (value) => onSelected('Department', value),
              ),
            ),
            CurrencySuffix(
              currency: 'USD',
              onChanged: (value) => onSelected('Currency', value),
            ),
            CurrencySuffix(
              currency: 'BDT',
              onChanged: (value) => onSelected('Currency', value),
            ),
          ],
        ),
      ],
    );
  }
}

class _FilterDropdownCatalogGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _FilterDropdownCatalogGroup({
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTextStyles.tableHeader),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        ),
      ],
    );
  }
}

class _SearchSuggestionChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SearchSuggestionChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.tableHeaderBg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(
          label,
          style: AppTextStyles.tableData.copyWith(color: AppColors.primary),
        ),
      ),
    );
  }
}

class _SearchSuggestionsPanel extends StatelessWidget {
  final List<String> suggestions;
  final ValueChanged<String> onSelected;

  const _SearchSuggestionsPanel({
    required this.suggestions,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 438,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < suggestions.length; i++) ...[
            InkWell(
              onTap: () => onSelected(suggestions[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.search,
                      size: 16,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        suggestions[i],
                        style: AppTextStyles.tableData,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (i != suggestions.length - 1)
              const Divider(height: 1, color: AppColors.border),
          ],
        ],
      ),
    );
  }
}

class _PageHeaderActionsDemo extends StatelessWidget {
  final VoidCallback onExport;
  final VoidCallback onDraftList;
  final VoidCallback onAddPo;
  final ValueChanged<AddOrderAction> onAddOrderSelected;
  final VoidCallback onNotification;
  final VoidCallback onChat;

  const _PageHeaderActionsDemo({
    required this.onExport,
    required this.onDraftList,
    required this.onAddPo,
    required this.onAddOrderSelected,
    required this.onNotification,
    required this.onChat,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 900;
        final titleBlock = const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            HeaderTitle(title: 'Order Book'),
            Breadcrumb(crumbs: ['Dashboard', 'Order Book']),
          ],
        );
        final mobileActionBlock = Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OrderBookActionButtons(
              onExport: onExport,
              onDraftList: onDraftList,
              onAddPo: onAddPo,
              addOrderMenuHint: 'Choose one order type',
              onAddOrderSelected: onAddOrderSelected,
            ),
            NotificationIconButton(onTap: onNotification),
            ChatIconButton(onTap: onChat),
          ],
        );

        if (isMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: 16),
              mobileActionBlock,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            titleBlock,
            const SizedBox(width: 24),
            Expanded(
              child: _PageHeaderActionRow(
                onExport: onExport,
                onDraftList: onDraftList,
                onAddPo: onAddPo,
                onAddOrderSelected: onAddOrderSelected,
                onNotification: onNotification,
                onChat: onChat,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PageHeaderActionRow extends StatelessWidget {
  final VoidCallback onExport;
  final VoidCallback onDraftList;
  final VoidCallback onAddPo;
  final ValueChanged<AddOrderAction> onAddOrderSelected;
  final VoidCallback onNotification;
  final VoidCallback onChat;

  const _PageHeaderActionRow({
    required this.onExport,
    required this.onDraftList,
    required this.onAddPo,
    required this.onAddOrderSelected,
    required this.onNotification,
    required this.onChat,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: SearchWidget(width: double.infinity)),
        const SizedBox(width: 10),
        SecondaryButton(
          label: 'Export',
          iconWidget: const Icon(
            Icons.file_download_outlined,
            size: 18,
            color: Color(0xFF2F2F2F),
          ),
          backgroundColor: const Color(0xFFEEEEEE),
          borderColor: const Color(0x1A191919),
          width: 120,
          borderRadius: 6,
          borderWidth: 1,
          onPressed: onExport,
        ),
        const SizedBox(width: 10),
        SecondaryButton(
          label: 'Draft List',
          backgroundColor: const Color(0x1A191919),
          borderColor: const Color(0x1A191919),
          borderWidth: 2,
          width: 120,
          borderRadius: 6,
          onPressed: onDraftList,
        ),
        const SizedBox(width: 10),
        SecondaryButton(
          label: 'Add PO',
          iconWidget: const Icon(
            Icons.add,
            size: 20,
            color: AppColors.textPrimary,
          ),
          iconLeading: true,
          backgroundColor: const Color(0xFFEEEEEE),
          borderColor: const Color(0x1A191919),
          width: 120,
          borderRadius: 6,
          borderWidth: 1,
          onPressed: onAddPo,
        ),
        const SizedBox(width: 10),
        AddOrderMenuButton(
          hint: 'Choose one order type',
          onSelected: onAddOrderSelected,
        ),
        const SizedBox(width: 10),
        NotificationIconButton(onTap: onNotification),
        const SizedBox(width: 10),
        ChatIconButton(onTap: onChat),
      ],
    );
  }
}
