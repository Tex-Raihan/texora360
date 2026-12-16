import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/data/mock_awarded_bids.dart' show formatMoney;
import 'package:texora360/model/sourcing/sourcing_models.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/search_widget.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import '../../../widgets/live_refresh.dart';

/// The Awarded List (backend2 GET /awarded-bids): bids whose quotation the
/// CEO approved, latest approved first. Search, Excel-style column filters,
/// sort, paging and export run on the server over every row
/// (GET /awarded-bids/list).
class AwardedListPage extends StatefulWidget {
  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  const AwardedListPage({super.key, this.api});

  @override
  State<AwardedListPage> createState() => _AwardedListPageState();
}

class _AwardedListPageState extends State<AwardedListPage>
    with LiveRefresh<AwardedListPage> {
  static const _pageSize = 20;
  static const _pageKey = 'awarded_list';

  late final FetchApi _api = widget.api ?? FetchApi();
  late final _source = ServerListSource<AwardedBidRow>.fetchApi(
    _api,
    '/awarded-bids/list',
    AwardedBidRow.fromJson,
  );

  /// Kept when the user opens a bid and comes Back.
  late String _search = ServerListStore.savedSearch(_pageKey);
  late final _searchController = TextEditingController(text: _search);

  /// Bumped to make the table refetch its page.
  int _reload = 0;

  @override
  void initState() {
    super.initState();
    // Live (#1464): reload when these change on the server, or after a
    // reconnect.
    listenLive(
      resources: const {'bid_quotation', 'bidding_event'},
      onChange: () => setState(() => _reload++),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
                      // The table draws the pager, filters and export.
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

  // ── Header ──

  Widget _buildHeader(bool isLaptop) {
    const crumbs = ['Dashboard', 'Awarded List'];
    final title = isLaptop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Awarded List',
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
              HeaderTitle(title: 'Awarded List'),
              Breadcrumb(crumbs: crumbs),
            ],
          );

    final actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SearchWidget(
          hintText: 'Search now',
          controller: _searchController,
          onChanged: (v) => setState(() => _search = v),
        ),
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

  // ── Table ──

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

    // Every cell's text is selectable and copyable in full (never cut off
    // with "…"). A link still opens on a plain click: ClickNotDrag reads the
    // click from the pointer, because the selection area would take it.
    Widget link(String text, {VoidCallback? onTap}) {
      final linkText = MouseRegion(
        cursor: SystemMouseCursors.click,
        child: DefaultSelectionStyle.merge(
          mouseCursor: SystemMouseCursors.click,
          child: SelectableOverflowText(
            text,
            style: cellStyle.copyWith(
              color: AppColors.primary,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.primary,
            ),
          ),
        ),
      );
      return onTap == null
          ? linkText
          : ClickNotDrag(onClick: onTap, child: linkText);
    }

    Widget plain(String text, {TextAlign align = TextAlign.left}) =>
        DefaultSelectionStyle.merge(
          mouseCursor: SystemMouseCursors.text,
          child: SelectableOverflowText(
            text,
            style: cellStyle,
            textAlign: align,
          ),
        );

    UniversalListColumn<AwardedBidRow> column(
      String label,
      int flex,
      String Function(AwardedBidRow row) value, {
      String? key,
      TextAlign align = TextAlign.left,
      Widget Function(BuildContext context, AwardedBidRow row)? cell,
      MouseCursor? cellCursor,
    }) => UniversalListColumn<AwardedBidRow>(
      label: label,
      flex: flex,
      textAlign: align,
      // The I-beam over the whole cell; a link column shows the hand instead.
      textCursor: cellCursor == null,
      cellCursor: cellCursor,
      headerAlign: align == TextAlign.center
          ? TextAlign.center
          : TextAlign.left,
      filterKey: key,
      headerStyle: headerStyle,
      valueOf: value,
      cellBuilder: cell ?? (context, row) => plain(value(row), align: align),
    );

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x0A000000))),
      ),
      child: UniversalTableWidget<AwardedBidRow>(
        pageKey: _pageKey,
        rows: const [],
        pinHeader: true,
        server: _source,
        serverSearch: _search,
        serverPageSize: _pageSize,
        serverReloadToken: _reload,
        exportName: 'Awarded List',
        onClearAllFilters: () => setState(() {
          _search = '';
          _searchController.clear();
        }),
        columns: [
          // The table numbers the rows: across pages, and from 01 for a
          // filtered result.
          UniversalListColumn<AwardedBidRow>.serial(
            flex: 4,
            headerStyle: headerStyle,
            textAlign: TextAlign.left,
            headerAlign: TextAlign.left,
            cell: (context, text) => plain(text),
          ),
          column(
            'Bid ID',
            8,
            (row) => row.bidId,
            cellCursor: SystemMouseCursors.click,
            cell: (context, row) => link(
              row.bidId,
              onTap: () => context.go(
                '/dev/awarded-list/details?no=${row.bidId}&id=${row.eventId}',
              ),
            ),
            key: 'bidId',
          ),
          column(
            'Type',
            8,
            (row) => row.type,
            cellCursor: SystemMouseCursors.click,
            cell: (context, row) => link(row.type),
            key: 'type',
          ),
          column(
            'Source Type',
            10,
            (row) => row.sourceType,
            cell: (context, row) =>
                row.isNominated ? link(row.sourceType) : plain(row.sourceType),
            key: 'sourceType',
          ),
          column('Item Name', 13, (row) => row.itemName, key: 'itemName'),
          column(
            'Total Approved Supplier/Name',
            17,
            (row) => row.approvedSupplier,
            key: 'approvedSupplier',
          ),
          column(
            'Total CS Value',
            9,
            (row) => '\$${formatMoney(row.totalCsValue)}',
            align: TextAlign.center,
            key: 'totalCsValue',
          ),
          column(
            'Total Bid Value',
            9,
            (row) => '\$${formatMoney(row.totalBidValue)}',
            align: TextAlign.center,
            key: 'totalBidValue',
          ),
          column(
            'Total Saved Value',
            9,
            (row) =>
                '${row.totalSavedValue < 0 ? '-' : ''}\$${formatMoney(row.totalSavedValue)}',
            align: TextAlign.center,
            key: 'totalSavedValue',
          ),
          column(
            'Approve By',
            7,
            (row) => row.approvedBy,
            align: TextAlign.center,
            key: 'approvedBy',
          ),
        ],
      ),
    );
  }
}
