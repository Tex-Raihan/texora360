import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../model/consumption_control/fabric_review_model.dart';
import '../../../../model/permission/permission_codes.dart';
import '../../../../widgets/permission_guard.dart';
import '../../../../model/status/statusmap.dart';
import '../../../../services/fetchapi.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/buttons.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../../widgets/search_widget.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../widgets/selecting_and_copying_text.dart';
import '../../../../widgets/universal_table_widget.dart';
import '../cad_review_status.dart';

/// Consumption Control → Fabric Review list.
class FabricReviewListPage extends StatefulWidget {
  final FetchApi? api;

  const FabricReviewListPage({super.key, this.api});

  @override
  State<FabricReviewListPage> createState() => _FabricReviewListPageState();
}

class _FabricReviewListPageState extends State<FabricReviewListPage> {
  static const _pageSize = 15;

  late final FetchApi _api = widget.api ?? FetchApi();
  final _search = TextEditingController();
  Timer? _searchDebounce;
  int _currentPage = 1;
  int _totalCount = 0;
  List<FabricReviewRow> _rows = const [];
  bool _isLoading = true;
  String? _error;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    _loadFabricReviews();
  }

  Future<void> _loadFabricReviews() async {
    final requestVersion = ++_requestVersion;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final all = canDoOrFalse(context, PermissionCodes.csViewAll);
    try {
      final result = await _api.fetchFabricReviews(
        scopeAll: all,

        submitted: false,
        page: _currentPage,
        pageSize: _pageSize,
        search: _search.text,
      );

      // /fabric-reviews, so read it off the visible sheets, matched by item.
      final lineStatuses = await fetchCadReviewLineStatuses(
        _api,
        result.items.map((item) => item.orderBookId),
      );
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _rows = result.items
            .map((item) => _toRow(item, lineStatus: lineStatuses[item.itemId]))
            .toList();
        _totalCount = result.totalCount;
        _currentPage = result.page;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  /// One table row: [lineStatus] is the line's own status from its sheet
  /// (empty when the sheet wasn't loaded); its label and colour then match the
  /// Cost Sheet page. Without it, the sheet-level status is shown instead.
  FabricReviewRow _toRow(FabricReviewItem item, {String? lineStatus}) {
    final realStatus = lineStatus;
    return FabricReviewRow(
      csNumber: item.csNumber,
      buyer: item.buyer,
      style: item.style,
      material: item.material,
      costed: item.costed,
      factory: item.factory,
      merchant: item.merchant,
      assigned: item.assigned,
      dueDay: item.dueDay,
      // With no order to read the sheet from, fall back to the sheet's own
      // status code — never the raw "cad_approved" review code.
      status: realStatus == null
          ? costSheetStatusLabel(
              item.costSheetStatus.isNotEmpty
                  ? item.costSheetStatus
                  : item.status,
            )
          : cadReviewStatusLabel(realStatus),
      statusColor: realStatus == null ? null : cadReviewStatusColor(realStatus),
      itemId: item.itemId,
      costSheetId: item.costSheetId,
      orderBookId: item.orderBookId,
      overdue: item.overdue,
    );
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _currentPage = 1);
      _loadFabricReviews();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // Shares the screen height left after the top bar, table header, pager
    // and padding between the rows, so a full page fits without scrolling.
    final rowHeight = ((MediaQuery.sizeOf(context).height - 240) / _pageSize)
        .clamp(32.0, 56.0);

    return PageLayout(
      content: AppSelectionArea(
        child: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: Responsive.isMobile(context)
                ? const EdgeInsets.all(12)
                : isLaptop
                    ? Responsive.pagePadding(context)
                    : const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TopBar(
                  searchController: _search,
                  onSearchChanged: _onSearchChanged,
                  onViewSubmit: () => context.go(
                    '/dev/consumption-control/fabric-review/submit',
                  ),
                ),
                const SizedBox(height: 16),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        Text('Could not load Fabric Reviews. $_error'),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _loadFabricReviews,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                else if (_rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: Text('No Fabric Reviews found.')),
                  )
                else
                  FabricReviewTable(
                    onRowTap: (row) => context.go(
                      '/dev/consumption-control/fabric-review/details'
                      '?itemId=${row.itemId}'
                      '&orderBookId=${row.orderBookId}'
                      '&cs=${Uri.encodeQueryComponent(row.csNumber)}',
                    ),
                    onCsTap: (row) => context.go(
                      '/dev/cost-sheet/details${row.orderBookId > 0 ? '?orderBookId=${row.orderBookId}' : ''}',
                    ),
                    rows: _rows,
                    allRows: _rows,
                    rowHeight: rowHeight,
                    pager: TablePager(
                      page: _currentPage,
                      pageCount: (_totalCount / _pageSize).ceil().clamp(1, 1 << 30).toInt(),
                      pageSize: _pageSize,
                      onPageChanged: (page) {
                        setState(() => _currentPage = page);
                        _loadFabricReviews();
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Title and breadcrumb on the left; search, View Submit, notifications and
/// chat on the right. The actions drop under the title on narrow screens.
class _TopBar extends StatelessWidget {
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onViewSubmit;

  const _TopBar({
    required this.searchController,
    required this.onSearchChanged,
    required this.onViewSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    const title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        HeaderTitle(title: 'Fabric Review', selectable: true),
        Breadcrumb(
          crumbs: ['Dashboard', 'Fabric Review'],
          routes: ['/dev/dashboard'],
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final searchWidth = isLaptop ? 300.0 : 438.0;

        final actions = Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            SearchWidget(
              width: constraints.maxWidth < searchWidth
                  ? constraints.maxWidth
                  : searchWidth,
              hintText: 'Search now',
              controller: searchController,
              onChanged: onSearchChanged,
            ),
            PrimaryButton(
              label: 'View Submit',
              icon: Icons.visibility_outlined,
              iconLeading: true,
              height: !Responsive.isDesktop(context) ? 37 : 46,
              borderRadius: !Responsive.isDesktop(context) ? 4 : 6,
              padding: EdgeInsets.symmetric(
                horizontal: !Responsive.isDesktop(context) ? 12 : 20,
              ),
              fontSize: !Responsive.isDesktop(context) ? 12 : 16,
              fontWeight: FontWeight.w500,
              expandForText: true,
              onPressed: onViewSubmit,
            ),
            NotificationIconButton(onTap: () {}),
            ChatIconButton(onTap: () {}),
          ],
        );

        if (constraints.maxWidth < 900) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 12), actions],
          );
        }

        return Row(
          children: [
            title,
            const SizedBox(width: 16),
            Expanded(
              child: Align(alignment: Alignment.centerRight, child: actions),
            ),
          ],
        );
      },
    );
  }
}

class FabricReviewRow {
  final String csNumber, buyer, style, material, costed;
  final String factory, merchant, assigned, dueDay, status;

  /// The colour [status] is shown in. Null keeps the table's own mapping,
  /// so the Submit and Trims And Others tables are unaffected.
  final Color? statusColor;

  /// Only Trims And Others shows it.
  final String category;

  /// Backend identifiers used by Fabric Review navigation. Defaults preserve
  /// compatibility with the submit and Trims And Others table callers.
  final int itemId;
  final int costSheetId;
  final int orderBookId;
  final bool overdue;

  const FabricReviewRow({
    required this.csNumber,
    required this.buyer,
    required this.style,
    required this.material,
    required this.costed,
    required this.factory,
    required this.merchant,
    required this.assigned,
    required this.dueDay,
    required this.status,
    this.statusColor,
    this.category = '',
    this.itemId = 0,
    this.costSheetId = 0,
    this.orderBookId = 0,
    this.overdue = false,
  });

  List<String> get values => [
    csNumber,
    buyer,
    style,
    material,
    costed,
    factory,
    merchant,
    assigned,
    dueDay,
    status,
  ];
}

// Sample rows retained for the shared submit-page table and previews.
//Dummy values for the submit button, when click on submit button it will shows these dummy values
const fabricReviewSampleRows = [
  FabricReviewRow(
    csNumber: 'G26-2611',
    buyer: 'American Eagleeeee',
    style: 'AFG-LW CK92',
    material: 'Main fabric S/J 160gsm',
    costed: '0.286 kg/pc +5%',
    factory: 'GEAL',
    merchant: 'Sabbir',
    assigned: 'Nasrin A.',
    dueDay: '10 Days',
    status: 'Pending approval',
  ),
  FabricReviewRow(
    csNumber: 'G26-2612',
    buyer: 'Hollister',
    style: 'HLS-TR 488',
    material: 'Cotton Twill 190gsm',
    costed: '0.320 kg/pc +5%',
    factory: 'PABL',
    merchant: 'Emily',
    assigned: 'John S.',
    dueDay: '15 Days',
    status: 'Overdue',
  ),
  FabricReviewRow(
    csNumber: 'G26-2613',
    buyer: 'Abercrombie',
    style: 'ABR-SW 212',
    material: 'Denim 200gsm',
    costed: '0.350 kg/pc +5%',
    factory: 'GEAL',
    merchant: 'Michael',
    assigned: 'Sara K.',
    dueDay: '20 Days',
    status: 'Awaiting merchant',
  ),
  FabricReviewRow(
    csNumber: 'G26-2614',
    buyer: "Levi's",
    style: 'LEI-PT 784',
    material: 'Canvas 220gsm',
    costed: '0.400 kg/pc +5%',
    factory: 'GEAR',
    merchant: 'Nadia',
    assigned: 'Tommy J.',
    dueDay: '12 Days',
    status: 'Marker pending',
  ),
  FabricReviewRow(
    csNumber: 'G26-2615',
    buyer: 'Nike',
    style: 'NKE-JK 983',
    material: 'Polyester 160gsm',
    costed: '0.280 kg/pc +5%',
    factory: 'GEBL',
    merchant: 'Jordan',
    assigned: 'Kate W.',
    dueDay: '7 Days',
    status: 'Awaiting planning',
  ),
  FabricReviewRow(
    csNumber: 'G26-2616',
    buyer: 'Adidas',
    style: 'ADS-TS 347',
    material: 'Mesh 150gsm',
    costed: '0.250 kg/pc +5%',
    factory: 'PABL',
    merchant: 'Sophia',
    assigned: 'Ryan P.',
    dueDay: '5 Days',
    status: 'Over authority',
  ),
  FabricReviewRow(
    csNumber: 'G26-2617',
    buyer: 'Puma',
    style: 'PUM-BG 563',
    material: 'Fleece 280gsm',
    costed: '0.500 kg/pc +5%',
    factory: 'GEAR',
    merchant: 'Liam',
    assigned: 'Ava L.',
    dueDay: '8 Days',
    status: 'Over authority',
  ),
  FabricReviewRow(
    csNumber: 'G26-2618',
    buyer: 'Under Armour',
    style: 'UA-PT 459',
    material: 'Tech fabric 165gsm',
    costed: '0.290 kg/pc +5%',
    factory: 'PABL',
    merchant: 'Mia',
    assigned: 'Jake T.',
    dueDay: '11 Days',
    status: 'Pending approval',
  ),
  FabricReviewRow(
    csNumber: 'G26-2619',
    buyer: 'Reebok',
    style: 'RBK-JK 223',
    material: 'Viscose 180gsm',
    costed: '0.310 kg/pc +5%',
    factory: 'GEAL',
    merchant: 'Noah',
    assigned: 'Ella B.',
    dueDay: '6 Days',
    status: 'Overdue',
  ),
  FabricReviewRow(
    csNumber: 'G26-2620',
    buyer: 'New Balance',
    style: 'NB-TS 342',
    material: 'Knitted fabric 170gsm',
    costed: '0.270 kg/pc +5%',
    factory: 'GEAR',
    merchant: 'Lucas',
    assigned: 'Sophia M.',
    dueDay: '14 Days',
    status: 'Awaiting planning',
  ),
  FabricReviewRow(
    csNumber: 'G26-2621',
    buyer: 'Fila',
    style: 'FIL-BG 567',
    material: 'Cotton blend 160gsm',
    costed: '0.300 kg/pc +5%',
    factory: 'GEBL',
    merchant: 'Zoe',
    assigned: 'Ethan J.',
    dueDay: '9 Days',
    status: 'Marker pending',
  ),
  FabricReviewRow(
    csNumber: 'G26-2622',
    buyer: 'Columbia',
    style: 'COL-JK 412',
    material: 'Softshell 210gsm',
    costed: '0.430 kg/pc +5%',
    factory: 'PABL',
    merchant: 'Owen',
    assigned: 'Grace N.',
    dueDay: '13 Days',
    status: 'Marker pending',
  ),
  FabricReviewRow(
    csNumber: 'G26-2623',
    buyer: 'Champion',
    style: 'CHA-SW 187',
    material: 'Sweat fabric 240gsm',
    costed: '0.450 kg/pc +5%',
    factory: 'GEAR',
    merchant: 'Mason',
    assigned: 'Chloe R.',
    dueDay: '18 Days',
    status: 'Pending approval',
  ),
  FabricReviewRow(
    csNumber: 'G26-2624',
    buyer: 'Dickies',
    style: 'DIC-PT 748',
    material: 'Workwear fabric 300gsm',
    costed: '0.510 kg/pc +5%',
    factory: 'GEBL',
    merchant: 'Eli',
    assigned: 'Hannah A.',
    dueDay: '16 Days',
    status: 'Awaiting merchant',
  ),
  FabricReviewRow(
    csNumber: 'G26-2625',
    buyer: 'Carhartt',
    style: 'CAR-JK 364',
    material: 'Cotton duck 320gsm',
    costed: '0.600 kg/pc +5%',
    factory: 'GEAL',
    merchant: 'Jaxon',
    assigned: 'Abigail W.',
    dueDay: '17 Days',
    status: 'Overdue',
  ),
  FabricReviewRow(
    csNumber: 'G26-2617',
    buyer: 'Puma',
    style: 'PUM-BG 563',
    material: 'Fleece 280gsm',
    costed: '0.500 kg/pc +5%',
    factory: 'GEAR',
    merchant: 'Liam',
    assigned: 'Ava L.',
    dueDay: '8 Days',
    status: 'Over authority',
  ),
];

/// The Fabric Review table, shared by the list and the submit page.
class FabricReviewTable extends StatelessWidget {
  final List<FabricReviewRow> rows;

  /// Keeps each page's column filters and sort apart.
  final String pageKey;

  /// Every row, so column filters and sort cover all pages.
  final List<FabricReviewRow> allRows;
  final TablePager pager;
  final double rowHeight;
  final void Function(FabricReviewRow row) onRowTap;
  final void Function(FabricReviewRow row) onCsTap;

  /// Adds the Category column after Style.
  final bool showCategory;

  /// When set, a checkbox column takes the SL column's place: the CS numbers
  /// ticked. A tick redraws only the boxes, not the table.
  final ValueNotifier<Set<String>>? selected;

  const FabricReviewTable({
    super.key,
    this.pageKey = 'fabric_review',
    required this.rows,
    required this.allRows,
    required this.pager,
    required this.rowHeight,
    required this.onRowTap,
    required this.onCsTap,
    this.showCategory = false,
    this.selected,
  });

  static final _cellStyle = AppTextStyles.tableData.copyWith(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0,
  );

  static Color _statusColor(String status) => switch (status) {
    'Pending approval' ||
    'With IE' ||
    'With Audit' ||
    'With CEO' ||
    'Resubmitted to IE' ||
    'Resubmitted to Audit' ||
    'Resubmitted to CEO' ||
    costSheetIeReviewStatus ||
    costSheetIeResendStatus ||
    costSheetAuditReviewStatus ||
    costSheetAuditResendStatus ||
    costSheetCeoReviewStatus ||
    costSheetCeoResendStatus => const Color(0xFFF59E0B),
    'Overdue' || 'Sent Back by IE' || 'Sent Back by Audit' ||
    'Sent Back by CEO' ||
    costSheetIeSentBackStatus ||
    costSheetAuditSentBackStatus ||
    costSheetCeoSentBackStatus => const Color(0xFF5856D6),
    'CAD Approved' ||
    'Approved' ||
    costSheetCeoApprovedStatus ||
    costSheetApprovedStatus =>
      const Color(0xFF16A34A),
    'Awaiting planning' => const Color(0xFF007AFF),
    'Over authority' => const Color(0xFFE80000),
    'Marker pending' || 'Draft' || costSheetCreatedStatus || costSheetDraftStatus =>
      const Color(0xFF666666),
    _ => const Color(0xFF666666),
  };

  /// A 14 × 14 box, radius 2, with a 1px border. Material's box is always 18,
  /// so it is scaled down, and the border and radius are scaled up to match.
  Widget _checkbox(bool value, ValueChanged<bool> onChanged) {
    const scale = 14 / Checkbox.width;
    return Transform.scale(
      scale: scale,
      child: Checkbox(
        value: value,
        onChanged: (v) => onChanged(v ?? false),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.primary
              : const Color(0x33000000),
        ),
        side: const BorderSide(color: Color(0x80000000), width: 1 / scale),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(2 / scale),
        ),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  /// Tick boxes; the header one ticks or clears the rows on this page.
  UniversalListColumn<FabricReviewRow> _checkboxColumn(
    ValueNotifier<Set<String>> ticked,
  ) {
    void set(Iterable<String> ids, bool on) => ticked.value = on
        ? {...ticked.value, ...ids}
        : ticked.value.difference(ids.toSet());
    Widget box(
      bool Function(Set<String>) value,
      ValueChanged<bool> onChanged,
    ) => ValueListenableBuilder<Set<String>>(
      valueListenable: ticked,
      builder: (context, ids, _) => _checkbox(value(ids), onChanged),
    );
    return UniversalListColumn<FabricReviewRow>(
      label: '',
      flex: 4,
      valueOf: (r) => '',
      headerBuilder: (_) => box(
        (ids) => rows.isNotEmpty && rows.every((r) => ids.contains(r.csNumber)),
        (on) => set(rows.map((r) => r.csNumber), on),
      ),
      cellBuilder: (_, r) => Center(
        child: box(
          (ids) => ids.contains(r.csNumber),
          (on) => set([r.csNumber], on),
        ),
      ),
    );
  }

  UniversalListColumn<FabricReviewRow> _column(
    String label,
    int flex,
    String Function(FabricReviewRow row) value, {
    Color? Function(FabricReviewRow row)? color,
    bool underline = false,
    // What a click on the text does instead of opening the row.
    void Function(FabricReviewRow row)? onTap,
  }) => UniversalListColumn<FabricReviewRow>(
    label: label,
    flex: flex,
    hasFilter: true,
    textCursor: true,
    valueOf: value,
    cellBuilder: (context, row) {
      // The selectable text takes clicks itself, so the row tap is repeated
      // here: a click opens the row, a drag still selects.
      final text = ClickNotDrag(
        onClick: () => (onTap ?? onRowTap)(row),
        child: Text(
          value(row),
          style: _cellStyle.copyWith(color: color?.call(row)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
      if (!underline) return text;
      return Align(
        alignment: Alignment.centerLeft,
        // Without this the text box fills the cell's height, and the line
        // lands at the bottom of the cell instead of under the text.
        child: IntrinsicHeight(
          child: Stack(
            children: [
              text,
              Positioned(
                left: 0,
                right: 0,
                bottom: 1, // bigger = line closer to the text
                child: IgnorePointer(
                  child: Container(
                    height: 1,
                    color: color?.call(row) ?? AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  static const double _minTableWidth = 1100;

  @override
  Widget build(BuildContext context) {
    return AppSelectionArea(
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tableWidth = constraints.maxWidth > _minTableWidth
                ? constraints.maxWidth
                : _minTableWidth;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: tableWidth,
                child: UniversalTableWidget<FabricReviewRow>(
        pageKey: pageKey,
        rows: rows,
        allRows: allRows,
        pager: pager,
        rowHeight: rowHeight,
        headerHeight: 44,
        onRowTap: onRowTap,
        columns: [
          if (selected case final ticked?)
            _checkboxColumn(ticked)
          else
            UniversalListColumn<FabricReviewRow>.serial(
              flex: 4,
              cell: (context, text) => Center(
                child: Text(
                  text,
                  style: _cellStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          _column(
            'CS Number',
            9,
            (r) => r.csNumber,
            color: (_) => AppColors.primary,
            underline: true,
            onTap: onCsTap,
          ),
          _column('Buyer', 11, (r) => r.buyer),
          UniversalListColumn<FabricReviewRow>(
            label: 'Style',
            flex: 14,
            hasFilter: true,
            textCursor: true,
            valueOf: (r) => r.style,
            cellBuilder: (context, row) => ClickNotDrag(
              onClick: () => onRowTap(row),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: Image.asset(
                      'assets/images/style.jpg',
                      width: 28,
                      height: 28,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      row.style,
                      style: _cellStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (showCategory) _column('Category', 12, (r) => r.category),
          _column('Material', 15, (r) => r.material),
          _column('Costed', 11, (r) => r.costed),
          _column('Factory', 8, (r) => r.factory),
          _column('Merchant', 9, (r) => r.merchant),
          _column('Assigned', 9, (r) => r.assigned),
          _column(
            'Due Day',
            8,
            (r) => r.dueDay,
            color: (r) => r.overdue ? const Color(0xFFFF0000) : null,
          ),
          UniversalListColumn<FabricReviewRow>(
            label: 'Status',
            flex: 11,
            hasFilter: true,
            textCursor: true,
            valueOf: (r) => r.status,
            cellBuilder: (context, row) {
              final color = row.statusColor ?? _statusColor(row.status);
              return ClickNotDrag(
                onClick: () => onRowTap(row),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        row.status,
                        style: _cellStyle.copyWith(color: color),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
              ),
            );
          },
        ),
      ),
    );
  }
}
