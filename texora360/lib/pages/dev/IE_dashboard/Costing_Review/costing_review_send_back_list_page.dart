import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/data/mock_costing_send_back.dart';
import 'package:texora360/models/costing_review_row_model.dart';
import 'package:texora360/models/costing_send_back_row_model.dart';
import 'package:texora360/pages/dev/IE_dashboard/Costing_Review/costing_review_shared.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/search_widget.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

/// Link 1: tapping the CS Number.
const String _csNumberRoute = '/dev/costing-review';

/// Link 2: tapping any other field of the row.
const String _rowRoute = '/dev/costing-review';

const int _pageSize = 20;

/// This page = "Send Back List" (index 3 in [costingReviewTabs]).
const int _activeTab = 3;

class CostingReviewSendBackListPage extends StatefulWidget {
  const CostingReviewSendBackListPage({super.key});

  @override
  State<CostingReviewSendBackListPage> createState() =>
      _CostingReviewSendBackListPageState();
}

class _CostingReviewSendBackListPageState
    extends State<CostingReviewSendBackListPage> {
  final List<CostingSendBackRow> _all = mockCostingSendBack;
  String _query = '';
  int _page = 1;

  List<CostingSendBackRow> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all
        .where(
          (r) =>
              r.csNumber.toLowerCase().contains(q) ||
              r.buyer.toLowerCase().contains(q) ||
              r.style.toLowerCase().contains(q) ||
              r.merchant.toLowerCase().contains(q) ||
              r.reason.toLowerCase().contains(q),
        )
        .toList();
  }

  int get _totalPages => math.max(1, (_filtered.length / _pageSize).ceil());

  List<CostingSendBackRow> get _pageRows {
    final list = _filtered;
    final start = (_page - 1) * _pageSize;
    if (start >= list.length) return const [];
    return list.sublist(start, math.min(start + _pageSize, list.length));
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    return PageLayout(
      content: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopBar(isLaptop),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    UniversalTableWidget<CostingSendBackRow>(
                      pageKey: 'costing_review_send_back',
                      rows: _pageRows,
                      allRows: _filtered,
                      rowHeight: 44,
                      headerHeight: 44,
                      // Catches taps on non-text parts of a row (badges,
                      // thumbnail, empty cell space).
                      onRowTap: (_) => context.go(_rowRoute),
                      columns: _columns(),
                      // The table draws the pager, and pages a
                      // column-filtered result itself.
                      pager: TablePager(
                        page: _page,
                        pageCount: _totalPages,
                        onPageChanged: (p) => setState(() => _page = p),
                        pageSize: _pageSize,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────── top bar ─────────────────────────
  Widget _buildTopBar(bool isLaptop) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const HeaderTitle(title: 'Costing Review', selectable: true),
            const SizedBox(height: 4),
            Breadcrumb(
              crumbs: const ['Dashboard', 'Costing Review', 'Send Back List'],
              routes: const ['/dev/dashboard', '/dev/costing-review', null],
            ),
          ],
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SearchWidget(
                hintText: 'Search now',
                onChanged: (v) => setState(() {
                  _query = v;
                  _page = 1;
                }),
              ),
              for (var i = 0; i < costingReviewTabs.length; i++)
                CostingTabPill(
                  label: costingReviewTabs[i].label,
                  count: costingReviewTabs[i].count,
                  active: i == _activeTab,
                  isLaptop: isLaptop,
                  onTap: i == _activeTab || costingReviewTabs[i].route == null
                      ? null
                      : () => context.go(costingReviewTabs[i].route!),
                ),
              const NotificationIconButton(),
              const ChatIconButton(hasUnread: true),
            ],
          ),
        ),
      ],
    );
  }

  // ───────────────────────── columns ─────────────────────────
  /// Selectable + copyable single-line text. [ClickNotDrag] keeps the row
  /// link working: a click opens [_rowRoute], a drag selects text.
  Widget _selectableCell(String text) => ClickNotDrag(
    onClick: () => context.go(_rowRoute),
    child: SelectableOverflowText(text, style: costingCellStyle),
  );

  // flex values = column widths (px) scaled to the 1588px Figma frame.
  List<UniversalListColumn<CostingSendBackRow>> _columns() {
    UniversalListColumn<CostingSendBackRow> col(
      String label,
      int flex,
      String Function(CostingSendBackRow r) valueOf,
    ) => UniversalListColumn<CostingSendBackRow>(
      label: label,
      flex: flex,
      hasFilter: true,
      valueOf: valueOf,
      cellBuilder: (context, r) => _selectableCell(valueOf(r)),
    );

    return [
      // The table numbers the rows: across pages, and from 01 for a
      // filtered result.
      UniversalListColumn<CostingSendBackRow>.serial(
        flex: 48,
        cell: (context, text) => _selectableCell(text),
      ),
      // CS Number stays a plain-Text link: a selectable text would swallow
      // the tap (see selecting_and_copying_text.dart).
      UniversalListColumn<CostingSendBackRow>(
        label: 'CS Number',
        flex: 120,
        hasFilter: true,
        valueOf: (r) => r.csNumber,
        cellBuilder: (context, r) => InkWell(
          onTap: () => context.go(_csNumberRoute),
          child: Text(
            r.csNumber,
            style: costingCellStyle.copyWith(
              color: AppColors.primary,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.primary,
            ),
          ),
        ),
      ),
      col('Buyer', 219, (r) => r.buyer),
      UniversalListColumn<CostingSendBackRow>(
        label: 'Style',
        flex: 213,
        hasFilter: true,
        valueOf: (r) => r.style,
        cellBuilder: (context, r) => Row(
          children: [
            const CostingStyleThumb(),
            const SizedBox(width: 8),
            Expanded(child: _selectableCell(r.style)),
          ],
        ),
      ),
      col('Order Qty', 121, (r) => r.orderQtyLabel),
      col('Factory', 99, (r) => r.factory),
      col('Merchant', 162, (r) => r.merchant),
      col('SMV in\nCosting', 99, (r) => r.smvLabel),
      UniversalListColumn<CostingSendBackRow>(
        label: 'SMV\nSource',
        flex: 101,
        hasFilter: true,
        valueOf: (r) => r.smvSourceLabel,
        cellBuilder: (context, r) => r.smvSource == CostingSmvSource.manual
            ? CostingBadge(
                r.smvSourceLabel,
                AppColors.statusInDiscussionBg,
                AppColors.statusInDiscussionText,
              )
            : CostingBadge(
                r.smvSourceLabel,
                AppColors.statusAwaitingPoBg,
                AppColors.statusAwaitingPoText,
              ),
      ),
      col('Submitted', 121, (r) => r.submitted),
      col('Send Back\nDate', 129, (r) => r.sendBackDate),
      // Reason wraps to up to 3 lines (SelectableOverflowText is one line
      // only), so it uses Text inside a SelectableTextGroup: still
      // selectable + copyable, and the full text shows in a tooltip.
      UniversalListColumn<CostingSendBackRow>(
        label: 'Reason',
        flex: 156,
        hasFilter: true,
        valueOf: (r) => r.reason,
        cellBuilder: (context, r) => ClickNotDrag(
          onClick: () => context.go(_rowRoute),
          child: SelectableTextGroup(
            child: Tooltip(
              message: r.reason,
              child: Text(
                r.reason,
                style: costingCellStyle,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ),
    ];
  }
}
