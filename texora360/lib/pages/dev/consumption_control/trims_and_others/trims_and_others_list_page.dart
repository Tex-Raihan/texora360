import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../model/consumption_control/trims_and_others_model.dart';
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
import '../../../../widgets/universal_table_widget.dart';
import '../cad_review_status.dart';
import '../fabric_review/fabric_review_list_page.dart';

/// Consumption Control → Trims And Others list, on the Fabric Review table
/// with tick boxes and a Category column.
class TrimsAndOthersListPage extends StatefulWidget {
  final FetchApi? api;

  const TrimsAndOthersListPage({super.key, this.api});

  @override
  State<TrimsAndOthersListPage> createState() => _TrimsAndOthersListPageState();
}

class _TrimsAndOthersListPageState extends State<TrimsAndOthersListPage> {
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
  final _selected = ValueNotifier<Set<String>>({});

  @override
  void initState() {
    super.initState();
    _loadTrimsAndOthers();
  }

  Future<void> _loadTrimsAndOthers() async {
    final requestVersion = ++_requestVersion;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final all = canDoOrFalse(context, PermissionCodes.csViewAll);
    try {
      final result = await _api.fetchTrimsAndOthers(
        scopeAll: all,
        // A submitted line is CAD approved: it leaves this list and is shown
        // on Trims And Others Submit (the approved list) instead.
        submitted: false,
        page: _currentPage,
        pageSize: _pageSize,
        search: _search.text,
      );
      // A line's real status (the Cost Sheet page's Status pill) is not on
      // /trims-and-others, so read it off the visible sheets, matched by item.
      final lineStatuses = await fetchCadReviewLineStatuses(
        _api,
        result.items.map((item) => item.review.orderBookId),
      );
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _rows = result.items
            .map(
              (item) =>
                  _toRow(item, lineStatus: lineStatuses[item.review.itemId]),
            )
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

  FabricReviewRow _toRow(TrimsAndOthersItem item, {String? lineStatus}) {
    final review = item.review;
    const categoryLabels = {
      'trim': 'Stitching Trims',
      'packing': 'Packing Trims',
      'mis': 'Value Addition',
      'other': 'Other Charge',
    };
    return FabricReviewRow(
      csNumber: review.csNumber,
      buyer: review.buyer,
      style: review.style,
      category: item.categoryLabel.isNotEmpty
          ? item.categoryLabel
          : categoryLabels[item.category] ?? item.category,
      material: review.material,
      costed: review.costed,
      factory: review.factory,
      merchant: review.merchant,
      assigned: review.assigned,
      dueDay: review.dueDay,
      // Same rules as the Fabric Review list and the Cost Sheet page: the
      // line's own status when its sheet was read, else the sheet-level code
      // — never the raw "cad_approved" review code.
      status: lineStatus == null
          ? costSheetStatusLabel(
              review.costSheetStatus.isNotEmpty
                  ? review.costSheetStatus
                  : review.status,
            )
          : cadReviewStatusLabel(lineStatus),
      statusColor: lineStatus == null ? null : cadReviewStatusColor(lineStatus),
      itemId: review.itemId,
      costSheetId: review.costSheetId,
      orderBookId: review.orderBookId,
      overdue: review.overdue,
    );
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _currentPage = 1);
      _loadTrimsAndOthers();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    _selected.dispose();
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
      content: SafeArea(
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
                    '/dev/consumption-control/trims-and-others/submit',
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
                        Text('Could not load Trims And Others. $_error'),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _loadTrimsAndOthers,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                else if (_rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: Text('No Trims And Others found.')),
                  )
                else
                  FabricReviewTable(
                    pageKey: 'trims_and_others',
                    showCategory: true,
                    selected: _selected,
                    onRowTap: (row) => context.go(
                      '/dev/consumption-control/trims-and-others/details'
                      '?cs=${Uri.encodeQueryComponent(row.csNumber)}'
                      '&costSheetId=${row.costSheetId}'
                      '&orderBookId=${row.orderBookId}',
                    ),
                    onCsTap: (row) => context.go(
                      '/dev/cost-sheet/details${row.orderBookId > 0 ? '?orderBookId=${row.orderBookId}' : ''}',
                    ),
                    rows: _rows,
                    allRows: _rows,
                    rowHeight: rowHeight,
                    pager: TablePager(
                      page: _currentPage,
                      pageCount: (_totalCount / _pageSize)
                          .ceil()
                          .clamp(1, 1 << 30)
                          .toInt(),
                      pageSize: _pageSize,
                      onPageChanged: (page) {
                        setState(() => _currentPage = page);
                        _loadTrimsAndOthers();
                      },
                    ),
                  ),
              ],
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
        HeaderTitle(title: 'Trims And Others', selectable: true),
        Breadcrumb(
          crumbs: ['Dashboard', 'Trims And Others'],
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

// Sample data until the API is ready: buyer, style, category, material,
// costed, factory, merchant, assigned, due days, status.
const _seed = [
  (
    'American Eagle',
    'AFG-LW CK92',
    'Stitching',
    'Main fabric S/J 160gsm',
    '0.286',
    'GEAL',
    'Sabbir',
    'Nasrin A.',
    10,
    'Pending approval',
  ),
  (
    'Puma',
    'PUM-XL 123',
    'Packing Trims',
    'Polyester Blend 180gsm',
    '0.320',
    'GEBM',
    'Amina',
    'Rahim B.',
    15,
    'Awaiting planning',
  ),
  (
    'Nike',
    'NIK-MT 456',
    'Stitching',
    'Cotton 200gsm',
    '0.310',
    'GEAL',
    'Farhan',
    'Zara A.',
    12,
    'Awaiting merchant',
  ),
  (
    'Adidas',
    'ADI-RT 789',
    'Packing Trims',
    'Organic Cotton 220gsm',
    '0.330',
    'GEBM',
    'Lina',
    'Saad H.',
    8,
    'Overdue',
  ),
  (
    'Under Armour',
    'UA-FT 147',
    'Stitching',
    'Nylon 190gsm',
    '0.295',
    'GEAL',
    'Omar',
    'Maya L.',
    20,
    'Marker pending',
  ),
  (
    'Reebok',
    'REB-CL 236',
    'Packing Trims',
    'Bamboo Fabric 250gsm',
    '0.340',
    'GEBM',
    'Nida',
    'Khalid M.',
    18,
    'Over authority',
  ),
  (
    'New Balance',
    'NB-SL 567',
    'Stitching',
    'Linen 230gsm',
    '0.250',
    'GEAL',
    'Sara',
    'Rami A.',
    14,
    'Marker pending',
  ),
  (
    'ASICS',
    'ASI-KT 678',
    'Stitching',
    'Wool Blend 240gsm',
    '0.360',
    'GEBM',
    'Jamal',
    'Ayesha K.',
    11,
    'Awaiting merchant',
  ),
  (
    'Columbia',
    'COL-RT 890',
    'Packing Trims',
    'Modal 160gsm',
    '0.275',
    'GEAL',
    'Nashit',
    'Lara M.',
    22,
    'Overdue',
  ),
  (
    'North Face',
    'NF-JK 234',
    'Stitching',
    'Silk 300gsm',
    '0.415',
    'GEBM',
    'Anwar',
    'Zeenat A.',
    17,
    'Pending approval',
  ),
  (
    'Lacoste',
    'LAC-PK 543',
    'Packing Trims',
    'Tencel 210gsm',
    '0.330',
    'GEAL',
    'Mariam',
    'Hassan T.',
    9,
    'Awaiting merchant',
  ),
  (
    'Tommy Hilfiger',
    'TH-TS 876',
    'Stitching',
    'Polyester 175gsm',
    '0.305',
    'GEBM',
    'Rania',
    'Samir F.',
    13,
    'Over authority',
  ),
  (
    'H&M',
    'HM-TR 457',
    'Stitching',
    'Jersey 150gsm',
    '0.290',
    'GEAL',
    'Tariq',
    'Nadia S.',
    25,
    'Marker pending',
  ),
  (
    'Zara',
    'ZAR-BL 678',
    'Stitching',
    'Viscose 160gsm',
    '0.280',
    'GEBM',
    'Khadija',
    'Omar L.',
    10,
    'Overdue',
  ),
  (
    'Bershka',
    'BER-CF 890',
    'Packing Trims',
    'Acrylic 190gsm',
    '0.295',
    'GEAL',
    'Sadia',
    'Rafiq M.',
    16,
    'Marker pending',
  ),
  (
    'Forever 21',
    'F21-TP 234',
    'Stitching',
    'Cotton Twill 220gsm',
    '0.310',
    'GEBM',
    'Yasmin',
    'Ibrahim A.',
    19,
    'Pending approval',
  ),
  (
    'Urban Outfitters',
    'UO-JK 567',
    'Stitching',
    'Canvas 240gsm',
    '0.350',
    'GEAL',
    'Kareem',
    'Alina P.',
    21,
    'Overdue',
  ),
  (
    'Gap',
    'GAP-SK 234',
    'Packing Trims',
    'Denim 300gsm',
    '0.430',
    'GEBM',
    'Layla',
    'Owais R.',
    23,
    'Over authority',
  ),
  (
    'Mango',
    'MG-TS 890',
    'Stitching',
    'Silk Blends 260gsm',
    '0.365',
    'GEAL',
    'Fouad',
    'Tania J.',
    24,
    'Awaiting merchant',
  ),
  (
    'Boohoo',
    'BHO-DN 456',
    'Packing Trims',
    'Polyester Spandex 185gsm',
    '0.310',
    'GEBM',
    'Aaliyah',
    'Zain M.',
    26,
    'Awaiting planning',
  ),
];

/// The design's 20 rows repeated to fill 5 pages, each with its own CS number.
final trimsSampleRows = [
  for (var i = 0; i < _seed.length * 5; i++)
    _row('G26-${2611 + i}', _seed[i % _seed.length]),
];

FabricReviewRow _row(
  String csNumber,
  (String, String, String, String, String, String, String, String, int, String)
  s,
) => FabricReviewRow(
  csNumber: csNumber,
  buyer: s.$1,
  style: s.$2,
  category: s.$3,
  material: s.$4,
  costed: '${s.$5} kg/pc +5%',
  factory: s.$6,
  merchant: s.$7,
  assigned: s.$8,
  dueDay: '${s.$9} Days',
  status: s.$10,
);
