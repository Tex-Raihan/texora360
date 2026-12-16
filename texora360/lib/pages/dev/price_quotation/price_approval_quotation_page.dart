import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../model/sourcing/sourcing_models.dart';
import '../../../services/fetchapi.dart';
import '../../../services/table_filter_store.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/clear_filters_button.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../model/list_query/list_query.dart';
import '../../../widgets/server_table/server_list.dart';
import '../../../widgets/universal_table_widget.dart';
import '../items_groups/add_item_popups.dart' show money;
import '../items_groups/launch_bidding_form.dart' show formatBiddingDate;
import '../../../widgets/live_refresh.dart';

/// The Approved Quotation List (backend2 GET /bid-quotations/approved):
/// approved quotations, latest approved first. Filtering and paging run on
/// the server.
class ApprovedQuotationListPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const ApprovedQuotationListPage({super.key, this.api});

  @override
  State<ApprovedQuotationListPage> createState() =>
      _ApprovedQuotationListPageState();
}

class _ApprovedQuotationListPageState extends State<ApprovedQuotationListPage>
    with LiveRefresh<ApprovedQuotationListPage> {
  static const _pageSize = 25;

  late final FetchApi _api = widget.api ?? FetchApi();

  // The selected filters, by what the dropdown shows.
  String? _category;
  String? _buyer;
  String? _style;
  String? _orderNo;
  static const _pageKey = 'approved_quotation_list';
  static const _path = '/bid-quotations/approved/list';

  late final _source = ServerListSource<BidQuotationRow>.fetchApi(
    _api,
    _path,
    BidQuotationRow.fromJson,
  );

  /// The dropdowns' choices: every value in the list, before its filters.
  BidQuotationFilters _filters = const BidQuotationFilters();

  /// The Order No dropdown's choices: every quotation number in the list.
  List<String> _orderOptions = const [];

  /// Bumped to make the table refetch its page.
  int _reload = 0;

  @override
  void initState() {
    super.initState();
    _loadOptions();
    // Live (#1464): reload when these change on the server, or after a
    // reconnect.
    listenLive(
      resources: const {'bid_quotation', 'bidding_event'},
      onChange: () {
        setState(() => _reload++);
        _loadOptions();
      },
    );
  }

  Future<void> _loadOptions() async {
    try {
      final list = await _api.fetchApprovedQuotations(page: 1, pageSize: 1);
      final orders = await _api.fetchListValues(
        _path,
        const ListQuery(),
        'quotationNo',
      );
      if (!mounted) return;
      setState(() {
        _filters = list.filters;
        _orderOptions = [
          for (final v in orders.values)
            if (!v.blank) v.value,
        ];
      });
    } catch (_) {
      // The dropdowns just stay empty; the table loads on its own.
    }
  }

  /// The dropdowns, sent to the server with every request (the category
  /// dropdown shows labels; the server takes the option's value).
  Map<String, String> get _params => {
    if (_category != null)
      'category': _filters.categories
          .firstWhere(
            (o) => o.label == _category,
            orElse: () =>
                BidQuotationOption(value: _category!, label: _category!),
          )
          .value,
    'buyer': ?_buyer,
    'style': ?_style,
  };

  /// "Clear filters": the top filters, and the table's column filters and
  /// sort.
  void _clearFilters() {
    setState(() {
      _category = _buyer = _style = _orderNo = null;
    });
    TableFilterStore.clearTable(_pageKey);
  }

  @override
  Widget build(BuildContext context) {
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
              _buildHeader(isLaptop),
              const SizedBox(height: 20),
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
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The table draws the pager (TablePager).
                      Expanded(child: _buildTable()),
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

  Widget _buildHeader(bool isLaptop) {
    const crumbs = ['Dashboard', 'Price Quotation', 'Approved Quotation List'];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Price Quotation',
                style: AppTextStyles.pageTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              const Breadcrumb(crumbs: crumbs),
            ],
          )
        : const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Price Quotation'),
              Breadcrumb(crumbs: crumbs),
            ],
          );

    final labelStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 12 : 14,
      fontWeight: isLaptop ? FontWeight.w500 : FontWeight.w600,
      color: const Color(0xFF707070),
    );

    Widget filter(
      String label,
      List<String> options,
      String? selected,
      ValueChanged<String> onChanged,
    ) => SizedBox(
      width: isLaptop ? 110 : 130,
      child: FilterDropdownWidget(
        label: selected ?? label,
        options: options,
        onSelected: (v) {
          setState(() {
            onChanged(v);
          });
        },
        searchable: options.length > 6,
        width: null,
        height: isLaptop ? 37 : 45,
        padding: isLaptop
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 13.5),
        trailingAsset: 'assets/icons/below_icon.png',
        trailingIconSize: 12,
        trailingIconColor: const Color(0xFF666666),
        labelStyle: labelStyle,
      ),
    );

    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        filter(
          'Category',
          [for (final o in _filters.categories) o.label],
          _category,
          (v) => _category = v,
        ),
        filter('Buyer', _filters.buyers, _buyer, (v) => _buyer = v),
        filter('Style', _filters.styles, _style, (v) => _style = v),
        filter('Order No', _orderOptions, _orderNo, (v) => _orderNo = v),
        ClearFiltersButton(onPressed: _clearFilters),
        NotificationIconButton(onTap: () {}),
        ChatIconButton(onTap: () {}),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        title,
        const SizedBox(width: 16),
        Expanded(child: actions),
      ],
    );
  }

  /// "13 Nov, 2026", or "-" when the backend sent no date.
  static String _date(DateTime? d) => d == null ? '-' : formatBiddingDate(d);

  /// "$1.55", or "-" when there is no price.
  static String _price(double v) => v == 0 ? '-' : money(v);

  Widget _buildTable() {
    final cellStyle = AppTextStyles.tableData.copyWith(
      fontFamily: 'Inter',
      fontWeight: FontWeight.w500,
      fontSize: 14,
      height: 1.2,
      letterSpacing: 0,
      color: const Color(0xFF2F2F2F),
    );
    final headerStyle = cellStyle.copyWith(fontWeight: FontWeight.w400);

    UniversalListColumn<BidQuotationRow> column(
      String label,
      int flex,
      String Function(BidQuotationRow row) value, {
      String? key,
    }) => UniversalListColumn<BidQuotationRow>(
      label: label,
      flex: flex,
      textAlign: TextAlign.center,
      headerStyle: headerStyle,
      // Every data column filters and sorts on the server (B5).
      filterKey: key,
      valueOf: value,
      cellBuilder: (context, row) => Text(
        value(row),
        style: cellStyle,
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<BidQuotationRow>(
        pageKey: _pageKey,
        rows: const [],
        server: _source,
        serverParams: _params,
        serverSearch: _orderNo ?? '',
        serverPageSize: _pageSize,
        serverReloadToken: _reload,
        exportName: 'Approved Quotation List',
        onClearAllFilters: () =>
            setState(() => _category = _buyer = _style = _orderNo = null),
        pinHeader: true,
        onRowTap: (row) => context.go(
          '/dev/approved-quotation-list/details?no=${row.quotationNo}',
        ),
        columns: [
          // The table numbers the rows: across pages, and from 1 for a
          // filtered result.
          UniversalListColumn<BidQuotationRow>.serial(
            flex: 4,
            headerStyle: headerStyle,
            format: (n) => '$n',
            cell: (context, text) => Text(
              text,
              style: cellStyle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          column(
            'Quotation No',
            10,
            (row) => row.quotationNo,
            key: 'quotationNo',
          ),
          column('Item', 10, (row) => row.item, key: 'item'),
          column('Category', 10, (row) => row.category, key: 'category'),
          column('Buyer', 10, (row) => row.buyer, key: 'buyer'),
          column('Style', 8, (row) => row.style, key: 'style'),
          column('Source', 9, (row) => row.source, key: 'source'),
          column(
            'Bid Complete Date',
            10,
            (row) => _date(row.bidCompleteDate),
            key: 'bidCompleteDate',
          ),
          column(
            'Approved date',
            9,
            (row) => _date(row.approvedDate),
            key: 'approvedDate',
          ),
          column('CS Price', 6, (row) => _price(row.csPrice), key: 'csPrice'),
          column(
            'Approved Price',
            8,
            (row) => _price(row.approvedPrice),
            key: 'approvedPrice',
          ),
          column(
            'Approve Supplier',
            12,
            (row) => row.approvedSuppliers.isEmpty
                ? '-'
                : row.approvedSuppliers.join(', '),
            key: 'approvedSuppliers',
          ),
        ],
      ),
    );
  }
}
