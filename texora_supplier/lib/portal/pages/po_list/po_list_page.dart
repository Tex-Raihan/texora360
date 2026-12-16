import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/pagination_widget.dart';
import 'package:texora360/widgets/search_widget.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora_supplier/portal/models/po_list_row_model.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/supplier_paths.dart';

/// PO list: supplier purchase orders with delivery progress and billing status.
/// Mock data for now, like the rest of the portal.
class PoListPage extends StatefulWidget {
  const PoListPage({super.key});

  @override
  State<PoListPage> createState() => _PoListPageState();
}

class _PoListPageState extends State<PoListPage> {
  static const _pageSize = 20;

  final TextEditingController _searchController = TextEditingController();
  final List<PoListRow> _all = poListDummyRows;

  String _query = '';
  int _page = 1;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<PoListRow> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all
        .where(
          (r) =>
              r.poNumber.toLowerCase().contains(q) ||
              r.piNumber.toLowerCase().contains(q) ||
              r.bookingId.toLowerCase().contains(q) ||
              r.itemName.toLowerCase().contains(q) ||
              r.factory.toLowerCase().contains(q) ||
              r.status.label.toLowerCase().contains(q),
        )
        .toList();
  }

  void _openPo(PoListRow row) {
    context.go(
      '${SupplierPaths.poDetails}'
      '?id=${Uri.encodeQueryComponent(row.poNumber)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final padding = Responsive.isDesktop(context)
        ? const EdgeInsets.all(16)
        : Responsive.pagePadding(context);

   
    return SupplierPortalLayout(
      content: AppSelectionArea(
        child: SafeArea(
          child: Padding(padding: padding, child: _buildContent(context)),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    final filtered = _filtered;
    final totalPages = (filtered.length / _pageSize).ceil().clamp(1, 9999);
    final page = _page.clamp(1, totalPages);
    final start = (page - 1) * _pageSize;
    final pageRows = filtered.skip(start).take(_pageSize).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(context),
        const SizedBox(height: 16),
        Expanded(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0x1A000000)),
            ),
            child: Column(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final minWidth =
                          Responsive.isLaptop(context) ? 1250.0 : 1400.0;
                      final tableWidth = constraints.maxWidth < minWidth
                          ? minWidth
                          : constraints.maxWidth;
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: tableWidth,
                          height: constraints.maxHeight,
                          child: UniversalTableWidget<PoListRow>(
                            pageKey: 'supplier_po_list',
                            rows: pageRows,
                            allRows: filtered,
                            serialStart: start,
                            rowHeight: 44,
                            headerHeight: 44,
                            autoRowHeight: true,
                            pinHeader: true,
                            onRowTap: _openPo,
                            columns: _columns(),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: PaginationWidget(
                        currentPage: page,
                        totalPages: totalPages,
                        onPageChanged: (p) {
                          if (p == page) return;
                          setState(() => _page = p);
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('PO list', style: Responsive.pageTitleStyle(context)),
        const SizedBox(height: 4),
        Breadcrumb(
          crumbs: const ['Dashboard', 'PO list'],
          onCrumbTap: (i) {
            if (i == 0) context.go(SupplierPaths.dashboard);
          },
        ),
      ],
    );

    final search = SearchWidget(
      hintText: 'Search now',
      controller: _searchController,
      onChanged: (v) => setState(() {
        _query = v;
        _page = 1;
      }),
    );

    // Explicit hasUnread keeps these from reading the staff app's providers.
    final icons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NotificationIconButton(hasUnread: true, onTap: () {}),
        ChatIconButton(hasUnread: true, onTap: () {}),
      ],
    );

    if (Responsive.isMobile(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          titleBlock,
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SearchWidget(
                  hintText: 'Search now',
                  width: double.infinity,
                  controller: _searchController,
                  onChanged: (v) => setState(() {
                    _query = v;
                    _page = 1;
                  }),
                ),
              ),
              icons,
            ],
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: titleBlock),
        search,
        const SizedBox(width: 12),
        icons,
      ],
    );
  }

  List<UniversalListColumn<PoListRow>> _columns() {
    Widget link(BuildContext context, String text) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Responsive.tableRowText(context, AppTextStyles.tableLink)
          .copyWith(
            decoration: TextDecoration.underline,
            decorationColor: AppColors.primary,
          ),
    );

    return [
      UniversalListColumn<PoListRow>(
        label: 'SL',
        flex: 48,
        textAlign: TextAlign.center,
        valueOf: (r) => r.sl.toString().padLeft(2, '0'),
      ),
      UniversalListColumn<PoListRow>(
        label: 'PO Number',
        flex: 120,
        hasFilter: true,
        valueOf: (r) => r.poNumber,
        cellBuilder: (context, r) => link(context, r.poNumber),
      ),
      UniversalListColumn<PoListRow>(
        label: 'PO Date',
        flex: 115,
        hasFilter: true,
        valueOf: (r) => poFmtFullDate(r.poDate),
      ),
      UniversalListColumn<PoListRow>(
        label: 'PI Number',
        flex: 115,
        hasFilter: true,
        valueOf: (r) => r.piNumber,
        cellBuilder: (context, r) => link(context, r.piNumber),
      ),
      UniversalListColumn<PoListRow>(
        label: 'Booking ID',
        flex: 120,
        hasFilter: true,
        valueOf: (r) => r.bookingId,
        cellBuilder: (context, r) => link(context, r.bookingId),
      ),
      UniversalListColumn<PoListRow>(
        label: 'Item Name',
        flex: 195,
        hasFilter: true,
        valueOf: (r) => r.itemName,
      ),
      UniversalListColumn<PoListRow>(
        label: 'Factory',
        flex: 85,
        hasFilter: true,
        valueOf: (r) => r.factory,
      ),
      UniversalListColumn<PoListRow>(
        label: 'PO Qty',
        flex: 105,
        hasFilter: true,
        valueOf: (r) => poFmtQty(r.poQty),
      ),
      UniversalListColumn<PoListRow>(
        label: 'PO Value',
        flex: 100,
        hasFilter: true,
        valueOf: (r) => poFmtCurrency(r.poValue),
      ),
      UniversalListColumn<PoListRow>(
        label: 'Delivery date',
        flex: 110,
        hasFilter: true,
        valueOf: (r) => poFmtShortDate(r.deliveryDate),
      ),
      UniversalListColumn<PoListRow>(
        label: 'Delivered',
        flex: 115,
        hasFilter: true,
        valueOf: (r) => '${r.deliveredPercent}%',
        cellBuilder: (context, r) =>
            _DeliveredProgressCell(percent: r.deliveredPercent),
      ),
      UniversalListColumn<PoListRow>(
        label: 'Status',
        flex: 175,
        hasFilter: true,
        valueOf: (r) => r.status.label,
        cellBuilder: (context, r) => _PoStatusPill(status: r.status),
      ),
    ];
  }
}

// ───────────────────────── delivered progress bar ─────────────────────────

class _DeliveredProgressCell extends StatelessWidget {
  const _DeliveredProgressCell({required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    final clamped = percent.clamp(0, 100);
    final alignX = (clamped / 50.0 - 1.0).clamp(-1.0, 1.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 4,
          decoration: BoxDecoration(
            color: AppColors.imagePlaceholder,
            borderRadius: BorderRadius.circular(4),
          ),
          clipBehavior: Clip.antiAlias,
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: clamped / 100.0,
              heightFactor: 1,
              child: const ColoredBox(color: AppColors.statusGoodText),
            ),
          ),
        ),
        const SizedBox(height: 3),
        Align(
          alignment: Alignment(alignX, 0),
          child: Text(
            '$clamped%',
            maxLines: 1,
            style: Responsive.tableRowText(
              context,
              AppTextStyles.tableData.copyWith(
                fontSize: 10,
                height: 1.0,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────── status pill ─────────────────────────

class _PoStatusPill extends StatelessWidget {
  const _PoStatusPill({required this.status});

  final PoListStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      PoListStatus.toAcknowledge => (
        AppColors.statusCriticalBg,
        AppColors.statusCriticalText,
      ),
      PoListStatus.partDelivered => (
        AppColors.statusAwaitingPoBg,
        AppColors.statusAwaitingPoText,
      ),
      PoListStatus.deliveredBillSubmitted => (
        AppColors.statusApprovedBg,
        AppColors.statusApprovedText,
      ),
      PoListStatus.paid => (
        AppColors.statusGoodBg,
        AppColors.statusGoodText,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        status.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Responsive.tableBadgeText(
          context,
          AppTextStyles.statusPillText.copyWith(color: fg),
        ),
      ),
    );
  }
}
