import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/widgets/search_widget.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora_supplier/portal/models/pi_submission_row_model.dart';
import 'package:texora_supplier/portal/supplier_portal_layout.dart';
import 'package:texora_supplier/supplier_paths.dart';

const int _pageSize = 10;
const String _pageKey = 'pi_submission_list';

const _months = [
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

String _fmtDate(DateTime? d) => d == null
    ? '-'
    : '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

String _fmtTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '${h.toString().padLeft(2, '0')}:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

String _fmtQty(num n, String unit) {
  final whole = n == n.roundToDouble();
  final text = whole ? n.round().toString() : n.toStringAsFixed(2);
  final grouped = text.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return unit.isEmpty ? grouped : '$grouped $unit';
}

String _statusLabel(PiStatus s) => switch (s) {
  PiStatus.pendingPi => 'Pending PI',
  PiStatus.submitted => 'Submitted',
  PiStatus.returned => 'Returned',
  PiStatus.approved => 'Approved',
};

String _actionLabel(PiStatus s) => switch (s) {
  PiStatus.pendingPi => 'Issue PI',
  PiStatus.submitted => '-',
  PiStatus.returned => 'Resubmit PI',
  PiStatus.approved => '-',
};

TextStyle _dataStyle(BuildContext c) =>
    Responsive.tableRowText(c, AppTextStyles.tableData);

TextStyle _linkStyle(BuildContext c) => _dataStyle(c).copyWith(
  color: AppColors.primary,
  decoration: TextDecoration.underline,
  decorationColor: AppColors.primary,
);

Widget _text(BuildContext c, String v, {TextStyle? style}) => Text(
  v,
  style: style ?? _dataStyle(c),
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
);

class PiSubmissionListPage extends StatefulWidget {
  const PiSubmissionListPage({super.key});

  @override
  State<PiSubmissionListPage> createState() => _PiSubmissionListPageState();
}

class _PiSubmissionListPageState extends State<PiSubmissionListPage> {
  final FetchApi _api = FetchApi();
  late String _query = ServerListStore.savedSearch(_pageKey);
  late final TextEditingController _search = TextEditingController(
    text: _query,
  );

  /// The supplier's bookings with their PI, filtered, sorted, searched and
  /// paged on the server over the whole list.
  // late final ServerListSource<PiSubmissionRow> _source =
  //     ServerListSource.fetchApi(
  //       _api,
  //       '/supplier-portal/pi-submissions/list',
  //       PiSubmissionRow.fromJson,
  //     );

  @override
  void dispose() {
    _search.dispose();
    _api.close();
    super.dispose();
  }

void _createBulkPi() {
  context.go(SupplierPaths.createBulkPi);
}
  void _open(PiSubmissionRow row) {
    switch (row.status) {
      case PiStatus.pendingPi:
        context.go('${SupplierPaths.issuePi}?id=${row.bookingId}');
      case PiStatus.submitted:
      case PiStatus.returned:
      case PiStatus.approved:
        context.go('${SupplierPaths.piStatus}?id=${row.bookingId}');
    }
  }



  List<UniversalListColumn<PiSubmissionRow>> get _columns => [
    // The table numbers the rows: across pages, and from 01 for a
    // filtered result.
    UniversalListColumn<PiSubmissionRow>.serial(flex: 50),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Pi Number',
      filterKey: 'piNumber',
      flex: 120,
      valueOf: (r) => r.piNumber ?? '-',
      cellBuilder: (c, r) => _text(
        c,
        r.piNumber ?? '-',
        style: r.piNumber == null ? null : _linkStyle(c),
      ),
    ),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Booking ID',
      filterKey: 'bookingId',
      flex: 120,
      valueOf: (r) => r.bookingId,
      cellBuilder: (c, r) => _text(c, r.bookingId, style: _linkStyle(c)),
    ),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Buyer',
      filterKey: 'buyer',
      flex: 150,
      valueOf: (r) => r.buyer,
    ),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Category',
      filterKey: 'category',
      flex: 140,
      valueOf: (r) => r.category,
    ),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Item Name',
      filterKey: 'itemName',
      flex: 177,
      valueOf: (r) => r.itemName,
    ),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Factory',
      filterKey: 'factory',
      flex: 100,
      valueOf: (r) => r.factory,
    ),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Booking QTY',
      filterKey: 'quantity',
      flex: 130,
      valueOf: (r) => _fmtQty(r.bookingQty, r.unit),
    ),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Booking Date',
      filterKey: 'bookingDate',
      flex: 130,
      valueOf: (r) => _fmtDate(r.bookingDate),
      // Two lines must fit the 24px left inside a 44px row, so both lines
      // use height 1.0 (12 + 1 + 9 = 22px on desktop, less on laptop).
      cellBuilder: (c, r) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _text(
            c,
            _fmtDate(r.bookingDate),
            style: _dataStyle(c).copyWith(height: 1.0),
          ),
          const SizedBox(height: 1),
          _text(
            c,
            _fmtTime(r.bookingDate),
            style: Responsive.tableHeaderSubText(
              c,
              AppTextStyles.tableData.copyWith(
                fontSize: 9,
                color: AppColors.textMuted,
              ),
            ).copyWith(height: 1.0),
          ),
        ],
      ),
    ),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Required Date',
      filterKey: 'requiredDate',
      flex: 130,
      valueOf: (r) => _fmtDate(r.requiredDate),
    ),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Due Day',
      filterKey: 'dueDays',
      flex: 100,
      valueOf: (r) => r.dueDays == null
          ? '-'
          : '${r.dueDays.toString().padLeft(2, '0')} Days',
    ),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Status',
      filterKey: 'piStatus',
      flex: 100,
      valueOf: (r) => _statusLabel(r.status),
      cellBuilder: (c, r) => _StatusPill(status: r.status),
    ),
    UniversalListColumn<PiSubmissionRow>(
      label: 'Action',
      flex: 141,
      valueOf: (r) => _actionLabel(r.status),
      cellBuilder: (c, r) => switch (r.status) {
        PiStatus.pendingPi => _ActionButton(
          label: 'Issue PI',
          onTap: () => _open(r),
        ),
        PiStatus.returned => _ActionButton(
          label: 'Resubmit PI',
          onTap: () => _open(r),
        ),
        PiStatus.submitted || PiStatus.approved => _text(c, '-'),
      },
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SupplierPortalLayout(
      content: AppSelectionArea(
        child: SafeArea(
          child: Padding(
            padding: Responsive.pagePadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(context),
                const SizedBox(height: 16),
                Expanded(child: _buildCard(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
  final titleBlock = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('PI Submission List', style: Responsive.pageTitleStyle(context)),
      const SizedBox(height: 4),
      Breadcrumb(
        crumbs: const ['Dashboard', 'PI Submission List'],
        onCrumbTap: (i) {
          if (i == 0) context.go(SupplierPaths.dashboard);
        },
      ),
    ],
  );

  final search = SearchWidget(
    hintText: 'Search now',
    controller: _search,
    onChanged: (v) => setState(() => _query = v),
  );

  final createBulk = _CreateBulkPiButton(onTap: _createBulkPi);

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
                controller: _search,
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            icons,
          ],
        ),
        const SizedBox(height: 12),
        createBulk, // on mobile it goes on its own row
      ],
    );
  }

  return Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(child: titleBlock),
      search,
      const SizedBox(width: 12),
      createBulk, // <- new, right after the search box
      const SizedBox(width: 12),
      icons,
    ],
  );
}

  Widget _buildCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      // Server mode: the table draws "Showing 1–10 of 23 (filtered from
      // 85)" and the pager, recounted and back to page 1 after any filter.
      child: UniversalTableWidget<PiSubmissionRow>(
        pageKey: _pageKey,
      rows: piSubmissionDummyRows,
        // rows: const [],
        // server: _source,
        // serverSearch: _query,
        // serverPageSize: _pageSize,
        exportName: 'PI Submissions',
        // "Clear filters" empties the search box too.
        onClearAllFilters: () {
          _search.clear();
          setState(() => _query = '');
        },
        columns: _columns,
        pinHeader: true,
        rowHeight: 44,
        headerHeight: 44,
        onRowTap: _open,
      ),
    );
  }
}

// ───────────────────────── status pill ─────────────────────────

class _StatusPill extends StatelessWidget {
  final PiStatus status;
  const _StatusPill({required this.status});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      PiStatus.pendingPi => (
        AppColors.statusCriticalBg,
        AppColors.statusCriticalText,
      ),
      PiStatus.submitted => (
        AppColors.statusSubmittedBg,
        AppColors.statusSubmittedText,
      ),
      PiStatus.returned => (
        AppColors.statusAtRiskBg,
        AppColors.statusAtRiskText,
      ),
      PiStatus.approved => (AppColors.statusGoodBg, AppColors.statusGoodText),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        _statusLabel(status),
        maxLines: 1,
        style: Responsive.tableBadgeText(
          context,
          AppTextStyles.statusPillText.copyWith(color: fg),
        ),
      ),
    );
  }
}

// ───────────────────────── action button ─────────────────────────

class _ActionButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _ActionButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.buttonBg, // #191919
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Container(
          height: 26,
          // left/right 10.5 as in Figma; no `alignment` here, so the width
          // comes from the text (Issue PI about 66, Resubmit PI about 89).
          padding: const EdgeInsets.symmetric(horizontal: 10.5),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              maxLines: 1,
              style: AppTextStyles.buttonPrimary.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
// ───────────────────────── create bulk PI button ─────────────────────────

class _CreateBulkPiButton extends StatelessWidget {
  final VoidCallback onTap;
  const _CreateBulkPiButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.buttonBg, // #191919
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          width: 167,
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 17.5, vertical: 13),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add, size: 18, color: Colors.white),
              const SizedBox(width: 4), // gap: 4px
              Text(
                'Create Bulk PI',
                maxLines: 1,
                style: AppTextStyles.buttonPrimary.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}