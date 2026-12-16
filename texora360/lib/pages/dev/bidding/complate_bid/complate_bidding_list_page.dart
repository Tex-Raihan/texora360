import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/utility/responsive.dart';
import '../../../../model/sourcing/sourcing_models.dart';
import '../../../../services/fetchapi.dart';
import '../../../../services/table_filter_store.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/clear_filters_button.dart';
import '../../../../widgets/filter_dropdown_widget.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../model/list_query/list_query.dart';
import '../../../../widgets/server_table/server_list.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../../items_groups/launch_bidding_form.dart' show formatBiddingDate;
import '../../../../widgets/live_refresh.dart';

/// The Complete Bid List (backend2 GET /bid-quotations/complete): closed bids
/// whose quotation is not approved yet, latest first. Filtering and paging run
/// on the server.
class CompleteBidListPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const CompleteBidListPage({super.key, this.api});

  @override
  State<CompleteBidListPage> createState() => _CompleteBidListPageState();
}

class _CompleteBidListPageState extends State<CompleteBidListPage>
    with LiveRefresh<CompleteBidListPage> {
  static const _pageSize = 25;

  late final FetchApi _api = widget.api ?? FetchApi();

  // The selected filters, by what the dropdown shows.
  String? _category;
  String? _buyer;
  String? _style;
  String? _orderNo;
  static const _pageKey = 'complete_bid_list';
  static const _path = '/bid-quotations/complete/list';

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
      final list = await _api.fetchCompleteBids(page: 1, pageSize: 1);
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
    const crumbs = ['Dashboard', 'Price Quotation', 'Complete Bid List'];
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
      TextAlign align = TextAlign.center,
      Widget Function(BuildContext context, BidQuotationRow row)? cell,
    }) => UniversalListColumn<BidQuotationRow>(
      label: label,
      flex: flex,
      textAlign: align,
      headerAlign: label == 'SL' ? TextAlign.center : TextAlign.left,
      filterKey: key,
      headerStyle: headerStyle,
      valueOf: value,
      cellBuilder:
          cell ??
          (context, row) => Text(
            value(row),
            style: cellStyle,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
    );

    const orange = Color(0xFFF59E0B);

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<BidQuotationRow>(
        pageKey: _pageKey,
        onRowTap: (row) =>
            context.go('/dev/complete-bid-list/details?no=${row.quotationNo}'),
        rows: const [],
        server: _source,
        serverParams: _params,
        serverSearch: _orderNo ?? '',
        serverPageSize: _pageSize,
        serverReloadToken: _reload,
        exportName: 'Complete Bid List',
        onClearAllFilters: () =>
            setState(() => _category = _buyer = _style = _orderNo = null),
        pinHeader: true,
        columns: [
          // The table numbers the rows: across pages, and from 1 for a
          // filtered result.
          UniversalListColumn<BidQuotationRow>.serial(
            flex: 4,
            headerStyle: headerStyle,
            headerAlign: TextAlign.center,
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
            11,
            (row) => row.quotationNo,
            key: 'quotationNo',
          ),
          column('Item', 11, (row) => row.item, key: 'item'),
          column('Category', 12, (row) => row.category, key: 'category'),
          column('Buyer', 11, (row) => row.buyer, key: 'buyer'),
          column('Style', 10, (row) => row.style, key: 'style'),
          column('Source', 11, (row) => row.source, key: 'source'),
          column(
            'Bid Complete Date',
            12,
            (row) => row.bidCompleteDate == null
                ? '-'
                : formatBiddingDate(row.bidCompleteDate!),
            key: 'bidCompleteDate',
          ),
          column(
            'Event Attend',
            9,
            (row) => '${row.eventAttend}',
            key: 'eventAttend',
          ),
          column(
            'Status',
            14,
            (row) => row.statusLabel,
            align: TextAlign.right,
            cell: (context, row) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: orange,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    row.statusLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: cellStyle.copyWith(color: orange),
                  ),
                ),
              ],
            ),
            key: 'statusLabel',
          ),
        ],
      ),
    );
  }
}
