import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/data/mock_costing_review_pending.dart';
import 'package:texora360/models/costing_review_row_model.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora360/widgets/search_widget.dart';
import 'package:texora360/pages/dev/IE_dashboard/Costing_Review/costing_review_shared.dart';

/// Link 1: tapping the CS Number.
const String _csNumberRoute = '/dev/costing-review';

/// Link 2: tapping any other field of the row.
const String _rowRoute = '/dev/costing-review';

/// Put the jacket image from Figma here. If the file is missing, a
/// placeholder icon is shown instead.

const int _pageSize = 20;

/// The four top-bar tabs. Fill in each `route` when that page exists
/// (a null route = the tab does nothing yet).
const int _activeTab = 0; // this page = "Pending List"

class CostingReviewPendingListPage extends StatefulWidget {
  const CostingReviewPendingListPage({super.key});

  @override
  State<CostingReviewPendingListPage> createState() =>
      _CostingReviewPendingListPageState();
}

class _CostingReviewPendingListPageState
    extends State<CostingReviewPendingListPage> {
  final List<CostingReviewRow> _all = mockCostingReviewPending;
  String _query = '';
  int _page = 1;

  List<CostingReviewRow> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all
        .where(
          (r) =>
              r.csNumber.toLowerCase().contains(q) ||
              r.buyer.toLowerCase().contains(q) ||
              r.style.toLowerCase().contains(q) ||
              r.merchant.toLowerCase().contains(q),
        )
        .toList();
  }

  int get _totalPages => math.max(1, (_filtered.length / _pageSize).ceil());

  List<CostingReviewRow> get _pageRows {
    final list = _filtered;
    final start = (_page - 1) * _pageSize;
    if (start >= list.length) return const [];
    return list.sublist(start, math.min(start + _pageSize, list.length));
  }

  TextStyle get _cellStyle => AppTextStyles.tableData.copyWith(
    fontWeight: FontWeight.w500,
    fontSize: 12,
    height: 1.2,
    letterSpacing: 0,
    color: AppColors.textPrimary,
  );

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
                    UniversalTableWidget<CostingReviewRow>(
                      pageKey: 'costing_review_pending',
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
            // selectable: the title can be selected and copied.
            const HeaderTitle(title: 'Costing Review', selectable: true),
            const SizedBox(height: 4),
            Breadcrumb(
              crumbs: const ['Dashboard', 'Costing Review', 'Pending List'],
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
  /// Selectable + copyable text for a table cell. [ClickNotDrag] keeps the
  /// row link working: a click opens [_rowRoute], a drag selects text.
  Widget _selectableCell(String text) => ClickNotDrag(
    onClick: () => context.go(_rowRoute),
    child: SelectableOverflowText(text, style: _cellStyle),
  );

  // flex values = column widths (px) from the 1588px Figma frame.
  List<UniversalListColumn<CostingReviewRow>> _columns() {
    UniversalListColumn<CostingReviewRow> col(
      String label,
      int flex,
      String Function(CostingReviewRow r) valueOf,
    ) => UniversalListColumn<CostingReviewRow>(
      label: label,
      flex: flex,
      hasFilter: true,
      valueOf: valueOf,
      cellBuilder: (context, r) => _selectableCell(valueOf(r)),
    );

    return [
      // The table numbers the rows: across pages, and from 01 for a
      // filtered result.
      UniversalListColumn<CostingReviewRow>.serial(
        flex: 48,
        cell: (context, text) => _selectableCell(text),
      ),
      // CS Number stays a plain-Text link: a selectable text would swallow
      // the tap (see selecting_and_copying_text.dart).
      UniversalListColumn<CostingReviewRow>(
        label: 'CS Number',
        flex: 121,
        hasFilter: true,
        valueOf: (r) => r.csNumber,
        cellBuilder: (context, r) => InkWell(
          onTap: () => context.go(_csNumberRoute),
          child: Text(
            r.csNumber,
            style: _cellStyle.copyWith(
              color: AppColors.primary,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.primary,
            ),
          ),
        ),
      ),
      col('Buyer', 254, (r) => r.buyer),
      UniversalListColumn<CostingReviewRow>(
        label: 'Style',
        flex: 254,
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
      col('Order Qty', 119, (r) => r.orderQtyLabel),
      col('Factory', 101, (r) => r.factory),
      col('Merchant', 160, (r) => r.merchant),
      col('SMV in\nCosting', 112, (r) => r.smvLabel),
      UniversalListColumn<CostingReviewRow>(
        label: 'SMV\nSource',
        flex: 88,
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
      col('Submitted', 118, (r) => r.submitted),
      col('Due Day', 102, (r) => r.dueDay),
      UniversalListColumn<CostingReviewRow>(
        label: 'CM check',
        flex: 110,
        hasFilter: true,
        valueOf: (r) => r.cmCheckLabel,
        cellBuilder: (context, r) {
          switch (r.cmCheck) {
            case CostingCmCheck.cmShort:
              return CostingBadge(
                r.cmCheckLabel,
                AppColors.statusAtRiskBg,
                AppColors.statusAtRiskText,
              );
            case CostingCmCheck.ok:
              return CostingBadge(
                r.cmCheckLabel,
                AppColors.statusGoodBg,
                AppColors.statusGoodText,
              );
            case CostingCmCheck.check:
              return CostingBadge(
                r.cmCheckLabel,
                AppColors.statusCriticalBg,
                AppColors.statusCriticalText,
              );
          }
        },
      ),
    ];
  }
}

// ═══════════════════════════════════════════════════════════════════
// Small widgets
// ═══════════════════════════════════════════════════════════════════

/// Top-bar tab: solid blue with a white count pill when [active], grey with
/// a darker grey count pill otherwise.
