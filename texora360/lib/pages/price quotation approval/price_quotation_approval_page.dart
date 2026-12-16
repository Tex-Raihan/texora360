import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:texora360/widgets/clear_filters_button.dart';

import '../../../model/status/statusmap.dart';
import '../../../models/price_quotation_row_model.dart';
import '../../../services/fetchapi.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/search_widget.dart';
import '../../../services/table_filter_store.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/server_table/server_list.dart';
import '../../../widgets/universal_table_widget.dart';

const List<String> _topButtons = [
  'All',
  'Fabric',
  'Stitching Trim',
  'Packing',
  'Value Addition',
  'Other Charge',
];

class PriceQuotationApprovalPage extends StatefulWidget {
  final FetchApi? api;

  const PriceQuotationApprovalPage({super.key, this.api});

  @override
  State<PriceQuotationApprovalPage> createState() =>
      _PriceQuotationApprovalPageState();
}

class _PriceQuotationApprovalPageState
    extends State<PriceQuotationApprovalPage> {
  static const _pageKey = 'price_quotation_approval';
  static const _pageSize = 20;

  String _selectedCategory = 'All';
  late String _searchQuery = ServerListStore.savedSearch(_pageKey);
  late final TextEditingController _searchController = TextEditingController(
    text: _searchQuery,
  );
  late final FetchApi _api = widget.api ?? FetchApi();

  /// Every line of the CEO-approved cost sheets, filtered, sorted, searched
  /// and paged on the server over the whole list.
  late final _source = ServerListSource<PriceQuotationRow>.fetchApi(
    _api,
    '/cost-sheets/approved-items/list',
    _rowFromJson,
  );

  /// The fixed scope and the category buttons, ANDed with the search box
  /// and the column filters.
  Map<String, String> get _params => {
    'scope': 'all',
    'status': costSheetCeoApprovedStatus,
    if (_selectedCategory != 'All') 'category': _selectedCategory,
  };

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// "Clear filters": the category, the search, and the table's column
  /// filters and sort.
  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _selectedCategory = 'All';
      _searchQuery = '';
    });
    TableFilterStore.clearTable(_pageKey);
  }

  /// Clicking a row: a CEO-approved one opens its Awarded Details, any other
  /// its Price Quotation Approval details.
  Future<void> _openRow(PriceQuotationRow row) =>
      row.status == PriceQuotationStatus.approved
      ? _openAwardedDetails(row)
      : _openQuotationDetails(row);

  Future<void> _openQuotationDetails(PriceQuotationRow row) async {
    if (!await ensurePermission(context, PermissionCodes.paViewDetails) ||
        !mounted) {
      return;
    }

    var eventId = row.eventId;
    var quotationNo = row.quotationNo;
    if (eventId == 0) {
      try {
        // Closed bids whose quotation is not approved yet.
        final candidates = await _api.fetchCompleteBids(
          search: row.itemName,
          pageSize: 100,
        );
        for (final candidate in candidates.items) {
          final detail = await _api.fetchBidQuotation(candidate.eventId);
          final containsItem = (detail['costSheets'] as List? ?? const []).any(
            (value) =>
                value is Map &&
                (value['itemId'] as num?)?.toInt() == row.itemId,
          );
          if (containsItem) {
            eventId = candidate.eventId;
            quotationNo = candidate.quotationNo;
            break;
          }
        }
      } catch (_) {
        return;
      }
    }
    if (!mounted) return;
    // The page shows this row's item; with no closed bid holding it yet
    // (no eventId), without any offers.
    context.go(
      '/dev/price-quotation-approval/details'
      '?orderBookId=${row.orderBookId}'
      '&itemId=${row.itemId}'
      '&status=${row.status.name}'
      '${eventId == 0 ? '' : '&eventId=$eventId'}'
      '&no=${Uri.encodeQueryComponent(quotationNo)}',
    );
  }

  /// Clicking a row's CS Number opens that order's cost sheet details.
  void _openCostSheet(PriceQuotationRow row) {
    if (row.orderBookId <= 0) return;
    context.go('/dev/cost-sheet/details?orderBookId=${row.orderBookId}');
  }

  /// Opens a CEO-approved row's bid on the Awarded List details page (same
  /// tab), from the row or its Item Name.
  Future<void> _openAwardedDetails(PriceQuotationRow row) async {
    if (row.status != PriceQuotationStatus.approved) return;

    var eventId = row.eventId;
    var bidCode = row.quotationNo;
    try {
      final candidates = await _api.fetchApprovedQuotations(
        search: row.itemName,
        pageSize: 100,
      );
      for (final candidate in candidates.items) {
        if (eventId != 0 && candidate.eventId != eventId) continue;
        final detail = await _api.fetchBidQuotation(candidate.eventId);
        final containsItem = (detail['costSheets'] as List? ?? const []).any(
          (value) =>
              value is Map && (value['itemId'] as num?)?.toInt() == row.itemId,
        );
        if (containsItem) {
          eventId = candidate.eventId;
          bidCode = candidate.eventCode.isEmpty
              ? candidate.quotationNo
              : candidate.eventCode;
          break;
        }
      }
    } catch (_) {
      return;
    }
    if (!mounted || eventId == 0) return;
    context.go(
      '/dev/awarded-list/details'
      '?no=${Uri.encodeQueryComponent(bidCode)}'
      '&id=$eventId',
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: Responsive.pagePadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TopBar(
                  selectedButton: _selectedCategory,
                  onButtonSelected: (category) =>
                      setState(() => _selectedCategory = category),
                  onSearchChanged: (query) =>
                      setState(() => _searchQuery = query),
                  searchController: _searchController,
                  onClearFilters: _clearFilters,
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _buildTable(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTable() {
    const link = Color(0xFF2084FF);
    final linkStyle = AppTextStyles.tableData.copyWith(
      color: link,
      decoration: TextDecoration.underline,
      decorationColor: link,
    );
    Widget text(String value, {TextStyle? style}) => Text(
      value,
      style: style ?? AppTextStyles.tableData,
      overflow: TextOverflow.ellipsis,
    );
    Widget tappable(Widget child, VoidCallback onTap) => MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: child),
    );
    UniversalListColumn<PriceQuotationRow> column(
      String label,
      int flex,
      String key,
      String Function(PriceQuotationRow r) value, {
      Widget Function(BuildContext context, PriceQuotationRow r)? cell,
    }) => UniversalListColumn<PriceQuotationRow>(
      label: label,
      flex: flex,
      filterKey: key,
      valueOf: value,
      cellBuilder: cell ?? (context, r) => text(value(r)),
    );

    return UniversalTableWidget<PriceQuotationRow>(
      pageKey: _pageKey,
      rows: const [],
      server: _source,
      serverSearch: _searchQuery,
      serverParams: _params,
      serverPageSize: _pageSize,
      exportName: 'Price Approvals',
      // "Clear filters" also clears the search box and the category.
      onClearAllFilters: () {
        _searchController.clear();
        setState(() {
          _selectedCategory = 'All';
          _searchQuery = '';
        });
      },
      onRowTap: _openRow,
      autoRowHeight: true,
      columns: [
        // The table numbers the rows: across pages, and from 01 for a
        // filtered result.
        UniversalListColumn<PriceQuotationRow>.serial(flex: 4),
        column(
          'CS Number',
          8,
          'csNumber',
          (r) => r.csNumber,
          cell: (context, r) => tappable(
            text(r.csNumber, style: linkStyle),
            () => _openCostSheet(r),
          ),
        ),
        column('Buyer', 10, 'buyer', (r) => r.buyer),
        column('Style', 7, 'style', (r) => r.style),
        column(
          'USN Number',
          10,
          'usn',
          (r) => r.resolvedUsnNumber,
          cell: (context, r) => text(r.resolvedUsnNumber, style: linkStyle),
        ),
        column(
          'Item Name',
          12,
          'itemName',
          (r) => r.itemName,
          cell: (context, r) => r.status == PriceQuotationStatus.approved
              ? tappable(text(r.itemName), () => _openAwardedDetails(r))
              : text(r.itemName),
        ),
        column(
          'Item Description',
          14,
          'itemDescription',
          (r) => r.itemDescription,
        ),
        column('Source', 10, 'source', (r) => r.source),
        column(
          'Cost Price',
          8,
          'costPrice',
          (r) => r.costPrice,
          cell: (context, r) => text(r.costPrice, style: linkStyle),
        ),
        column(
          'Approved\nPrice',
          8,
          'approvedPrice',
          (r) => r.approvedPrice,
          cell: (context, r) =>
              r.status != PriceQuotationStatus.approved ||
                  r.approvedPrice == '-'
              ? text('-')
              : text(r.approvedPrice, style: linkStyle),
        ),
        column(
          'Status',
          12,
          'status',
          (r) => r.status.label,
          cell: (context, r) => IntrinsicWidth(
            child: PriceQuotationStatusCell(
              status: r.status,
              approvedDate: r.approvedDate,
            ),
          ),
        ),
      ],
    );
  }
}

/// One line of GET /cost-sheets/approved-items/list as the table's row.
PriceQuotationRow _rowFromJson(Map<String, dynamic> json) {
  String shown(Object? value) {
    final text = '${value ?? ''}'.trim();
    return text.isEmpty ? '-' : text;
  }

  String money(Object? amount, String currency) {
    final prefix = currency.trim().isEmpty ? '' : '${currency.trim()} ';
    return '$prefix${((amount as num?) ?? 0).toDouble().toStringAsFixed(2)}';
  }

  final currency = json['currency'] as String? ?? '';
  final approved = (json['approvedPrice'] as num?)?.toDouble() ?? 0;
  final status = PriceQuotationStatus.values.firstWhere(
    (s) => s.label == json['status'],
    orElse: () => PriceQuotationStatus.waitingForBidding,
  );
  return PriceQuotationRow(
    itemId: (json['itemId'] as num?)?.toInt() ?? 0,
    orderBookId: (json['orderBookId'] as num?)?.toInt() ?? 0,
    csNumber: shown(json['csNumber']),
    buyer: shown(json['buyer']),
    style: shown(json['style']),
    usnNumber: shown(json['usn']),
    itemName: shown(json['itemName']),
    itemDescription: shown(json['itemDescription']),
    source: shown(json['source']),
    costPrice: money(json['costPrice'], currency),
    approvedPrice: approved > 0 ? money(approved, currency) : '-',
    status: status,
    approvedDate: json['approvedDate'] as String?,
    category: json['category'] as String?,
  );
}

class _TopBar extends StatelessWidget {
  final String selectedButton;
  final ValueChanged<String> onButtonSelected;
  final ValueChanged<String> onSearchChanged;
  final TextEditingController searchController;
  final VoidCallback onClearFilters;

  const _TopBar({
    required this.selectedButton,
    required this.onButtonSelected,
    required this.onSearchChanged,
    required this.searchController,
    required this.onClearFilters,
  });

  @override
  Widget build(BuildContext context) {
    final titleColumn = const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HeaderTitle(title: 'Price Approvals'),
        SizedBox(height: 4),
        Breadcrumb(crumbs: ['Dashboard', 'Price Approvals']),
      ],
    );

    final filterButtons = Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final button in _topButtons)
          if (button == selectedButton)
            PrimaryButton(
              label: button,
              height: 46,
              backgroundColor: AppColors.primary,
              borderColor: AppColors.filterButtonBorder,
              onPressed: () => onButtonSelected(button),
            )
          else
            SecondaryButton(
              label: button,
              borderColor: AppColors.filterButtonBorder,
              onPressed: () => onButtonSelected(button),
            ),
      ],
    );

    final rightSideIcons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Select date',
          visualDensity: VisualDensity.compact,
          onPressed: () async {
            await showDatePicker(
              context: context,
              firstDate: DateTime(2020),
              lastDate: DateTime(2100),
            );
          },
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
        ),
        ClearFiltersButton(onPressed: onClearFilters),
        const SizedBox(width: 4),
        const NotificationIconButton(),
        const ChatIconButton(),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 900;

        final mobileControls = Wrap(
          spacing: 8,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SearchWidget(
              width: 220,
              height: 46,
              compact: true,
              controller: searchController,
              onChanged: onSearchChanged,
            ),
            filterButtons,
            rightSideIcons,
          ],
        );

        if (isMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: titleColumn),
                  const SizedBox.shrink(),
                ],
              ),
              const SizedBox(height: 12),
              mobileControls,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 245, child: titleColumn),
            const SizedBox(width: 12),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: SearchWidget(
                      width: double.infinity,
                      height: 46,
                      compact: true,
                      controller: searchController,
                      onChanged: onSearchChanged,
                    ),
                  ),
                  const SizedBox(width: 10),
                  filterButtons,
                  const SizedBox(width: 8),
                  rightSideIcons,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
