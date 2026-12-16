import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:go_router/go_router.dart';
import '../../../model/cost_sheet/cost_sheet_activity_model.dart';
import '../../../model/cost_sheet/cost_sheet_model.dart';
import '../../../model/cost_sheet/revision_log_update_order_model.dart';
import '../../../model/status/statusmap.dart';
import '../../../models/cost_sheet_row_model.dart';
import '../../../services/fetchapi.dart';
import '../../../services/auth_storage.dart';
import '../../../theme/app_colors.dart';
import '../../../utility/responsive.dart';
import '../../../widgets/input_form_fields.dart' show kCurrencySymbols;
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/icon_widgets.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/search_widget.dart';
import '../../../widgets/universal_table_widget.dart';
import '../../../widgets/live_refresh.dart';
import '../../../widgets/server_table/server_list.dart';

const List<String> _costSheetPhases = [
  'All',
  'Phase -1',
  'Phase -2',
  'Phase -3',
  'Phase -4',
];

String _itemRevisionStage(
  String status, {
  required bool savedWithoutStatus,
  String? sentBackStage,
}) => switch (status) {
  CostSheetRevisionStatus.raised => RevisionLogStatus.stageMerchant,
  CostSheetRevisionStatus.submitted => RevisionLogStatus.stageAudit,
  CostSheetRevisionStatus.ceo => RevisionLogStatus.stageCeo,
  CostSheetRevisionStatus.rejected =>
    sentBackStage ?? RevisionLogStatus.stageAuditSentBack,
  CostSheetRevisionStatus.approved => RevisionLogStatus.stageApproved,
  '' when savedWithoutStatus => RevisionLogStatus.stageApproved,
  _ => RevisionLogStatus.stageMerchant,
};

String _orderRevisionStage(String status) => switch (status) {
  RevisionOrderStatus.audit ||
  RevisionOrderStatus.resendAudit => RevisionLogStatus.stageAudit,
  RevisionOrderStatus.ceo ||
  RevisionOrderStatus.resendCeo => RevisionLogStatus.stageCeo,
  RevisionOrderStatus.auditSentBack => RevisionLogStatus.stageAuditSentBack,
  RevisionOrderStatus.ceoSentBack => RevisionLogStatus.stageCeoSentBack,
  RevisionOrderStatus.approved => RevisionLogStatus.stageApproved,
  _ => RevisionLogStatus.stageMerchant,
};

Map<String, String> _materialSentBackStages(
  List<CostSheetActivity> activities,
) {
  final result = <String, String>{};
  final pathPattern = RegExp(r'^(items|itemSets)\[id=(\d+)\]\.revisionStatus$');
  // Activities arrive newest first. Keep the first matching decision for a
  // row so a CEO send-back is not confused with an earlier Audit send-back.
  for (final activity in activities) {
    for (final change in activity.changes) {
      if (change.newValue != CostSheetRevisionStatus.rejected) continue;
      final match = pathPattern.firstMatch(change.path);
      if (match == null) continue;
      final key = '${match.group(1)}:${match.group(2)}';
      result.putIfAbsent(
        key,
        () => change.oldValue == CostSheetRevisionStatus.ceo
            ? RevisionLogStatus.stageCeoSentBack
            : RevisionLogStatus.stageAuditSentBack,
      );
    }
  }
  return result;
}

/// The Cost sheet list screen: title/breadcrumb, a search + phase-filter
/// header, the cost sheet data table (via [CostSheetTableWidget]), and
/// pagination.
class CostsheetListPage extends StatefulWidget {
  const CostsheetListPage({super.key});

  @override
  State<CostsheetListPage> createState() => _CostsheetListPageState();
}

class _CostsheetListPageState extends State<CostsheetListPage>
    with LiveRefresh<CostsheetListPage> {
  static const _pageSize = 14;
  final FetchApi _api = FetchApi();
  // Kept across visits: opening a sheet replaces this page (see _openRow),
  // so the phase picked here is restored when the user comes back.
  static String _lastSelectedPhase = _costSheetPhases.first;
  String _selectedPhase = _lastSelectedPhase;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  int _reload = 0;
  bool? _merchantOwnSheetsOnly;
  late final ServerListSource<CostSheetRow> _source =
      ServerListSource<CostSheetRow>(
        fetchPage: (query) async {
          final page = await _api.fetchListPage(
            '/cost-sheets/filtered',
            query,
            CostSheetListItem.fromJson,
          );
          final revisions = await _loadRevisionStatuses(page.items);
          final liveQty = await _api
              .fetchPoOrderBookOrderSummaries()
              .then(
                (summaries) => {
                  for (final summary in summaries)
                    summary.orderBookId: (
                      costed: summary.costedQty,
                      total: summary.orderQty,
                    ),
                },
              )
              .catchError((_) => <int, ({int costed, int total})>{});
          return page.map(
            (item) => _toRow(
              item,
              revisionStatuses: revisions[item.id],
              liveQty: item.orderBookId == null
                  ? null
                  : liveQty[item.orderBookId],
            ),
          );
        },
        fetchValues: (query, column, {valueSearch = ''}) =>
            _api.fetchListValues(
              '/cost-sheets/filtered',
              query,
              column,
              valueSearch: valueSearch,
            ),
        downloadExcel: (query, columns) => _api.downloadListExcel(
          '/cost-sheets/filtered',
          query,
          columns: columns,
        ),
      );

  Map<String, String> get _serverParams => {
    'reviewQueue': 'true',
    if (_merchantOwnSheetsOnly == true) 'ownerOnly': 'true',
    if (_merchantOwnSheetsOnly == false &&
        canDo(context, PermissionCodes.csViewAll))
      'scope': 'all',
    if (_selectedPhaseNumber > 0) 'phase': '$_selectedPhaseNumber',
  };

  @override
  void initState() {
    super.initState();
    _loadMerchantScope();
    _load();
    // Live (#1464): reload when these change on the server, or after a
    // reconnect.
    listenLive(resources: const {'costsheet', 'poorderbook'}, onChange: _load);
  }

  Future<void> _loadMerchantScope() async {
    final role = (await AuthStorage.role ?? '').trim().toLowerCase();
    if (!mounted) return;
    setState(() {
      _merchantOwnSheetsOnly = role == 'merchandiser';
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _reload++);
  }

  /// The list endpoint currently returns only Audit/CEO counts. Load the
  /// actual revision rows in small parallel batches so the Status column can
  /// show the requested revision type, USN and workflow owner immediately.
  /// When the endpoint starts returning `revisionStatuses`, those records are
  /// used directly and no detail request is made for that sheet.
  Future<Map<int, List<CostSheetListRevisionStatus>>> _loadRevisionStatuses(
    List<CostSheetListItem> items,
  ) async {
    final result = <int, List<CostSheetListRevisionStatus>>{
      for (final item in items)
        if (item.revisionStatuses.isNotEmpty) item.id: item.revisionStatuses,
    };
    final missing = [
      for (final item in items)
        if (item.revisionStatuses.isEmpty && item.orderBookId != null) item,
    ];

    // Avoid opening dozens of connections at once on a large cost-sheet list.
    const batchSize = 6;
    for (var start = 0; start < missing.length; start += batchSize) {
      final end = (start + batchSize).clamp(0, missing.length);
      final loaded = await Future.wait(
        missing.sublist(start, end).map((item) async {
          final statuses = await _fetchRevisionStatuses(item);
          return MapEntry(item.id, statuses);
        }),
      );
      for (final entry in loaded) {
        if (entry.value.isNotEmpty) result[entry.key] = entry.value;
      }
    }
    return result;
  }

  Future<List<CostSheetListRevisionStatus>> _fetchRevisionStatuses(
    CostSheetListItem item,
  ) async {
    final orderBookId = item.orderBookId;
    if (orderBookId == null) return const [];

    final detailFuture = _api.fetchOrderCostSheet(orderBookId);
    final orderRevisionFuture = _api.fetchRevisionOrderChanges(orderBookId);
    OrderCostSheet? detail;
    List<RevisionLogUpdateOrderLine> orderRevisions = const [];
    try {
      detail = await detailFuture;
    } catch (_) {
      // The order-level request below can still provide FOB/SMV statuses.
    }
    try {
      orderRevisions = await orderRevisionFuture;
    } catch (_) {
      // Item revision statuses from the cost-sheet detail still remain useful.
    }

    final statuses = <CostSheetListRevisionStatus>[];
    final sheet = detail?.costSheet;
    var sentBackStages = <String, String>{};
    final hasMaterialSendBack =
        sheet != null &&
        (sheet.items.any(
              (line) =>
                  line.inRevisionLog &&
                  line.revisionStatus == CostSheetRevisionStatus.rejected,
            ) ||
            sheet.itemSets.any(
              (line) =>
                  line.revision &&
                  line.revisionStatus == CostSheetRevisionStatus.rejected,
            ));
    if (sheet != null && hasMaterialSendBack) {
      try {
        sentBackStages = _materialSentBackStages(
          await _api.fetchCostSheetActivities(sheet.id),
        );
      } catch (_) {
        // Older activity records may be unavailable. The status then uses the
        // safe Audit sent-back fallback used before CEO review was introduced.
      }
    }
    if (sheet != null) {
      for (final line in sheet.items.where((line) => line.inRevisionLog)) {
        final kind = line.isNewItemRevision
            ? RevisionLogStatus.kindNewMaterial
            : line.revisionType == CostSheetRevisionType.price
            ? RevisionLogStatus.kindPrice
            : RevisionLogStatus.kindQty;
        final status = RevisionLogStatus.statusFor(
          kind,
          _itemRevisionStage(
            line.revisionStatus,
            savedWithoutStatus: line.id != 0,
            sentBackStage: sentBackStages['items:${line.id}'],
          ),
        );
        if (status.isNotEmpty) {
          statuses.add(
            CostSheetListRevisionStatus(
              status: status,
              usn: line.isNewItemRevision
                  ? line.usn
                  : line.extraText('changesUsn').isNotEmpty
                  ? line.extraText('changesUsn')
                  : line.usn,
              // The same status code the Cost Details Revision Log shows.
              code: CostSheetRevisionStatus.label(line.revisionStatus),
            ),
          );
        }
      }
      for (final line in sheet.itemSets.where((line) => line.revision)) {
        final status = RevisionLogStatus.statusFor(
          RevisionLogStatus.kindNewMaterial,
          _itemRevisionStage(
            line.revisionStatus,
            savedWithoutStatus: line.id != 0,
            sentBackStage: sentBackStages['itemSets:${line.id}'],
          ),
        );
        if (status.isNotEmpty) {
          statuses.add(
            CostSheetListRevisionStatus(
              status: status,
              usn: line.usn,
              code: CostSheetRevisionStatus.label(line.revisionStatus),
            ),
          );
        }
      }
    }

    for (final row in orderRevisions) {
      final status = RevisionLogStatus.statusFor(
        row.isFob ? RevisionLogStatus.kindFob : RevisionLogStatus.kindSmv,
        _orderRevisionStage(row.status),
      );
      if (status.isNotEmpty) {
        statuses.add(
          CostSheetListRevisionStatus(
            status: status,
            // Its own usn, so two order-level changes at the same stage
            // are counted as two rather than merged into one.
            usn: row.usn,
            code: RevisionOrderStatus.label(row.status),
          ),
        );
      }
    }

    final unique = <String, CostSheetListRevisionStatus>{};
    for (final status in statuses) {
      unique['${status.status}|${status.code}|${status.usn}'] = status;
    }
    // Only a revision waiting on an approver (Audit or the CEO) speaks for
    // the sheet in the list. One that is approved, or still with the
    // merchant (not submitted / sent back), needs nobody's decision, so the
    // sheet shows its own status — a CEO-approved sheet reads Approved.
    return [
      for (final status in unique.values)
        if (const {
          'Audit',
          'CEO',
        }.contains(RevisionLogStatus.workflowLabel(status.status)))
          status,
    ];
  }

  /// 0 for "All", else 1–4 — the Phase-wise Costing phase the selected
  /// button stands for ("Phase -N" sits at index N of [_costSheetPhases]).
  int get _selectedPhaseNumber => _costSheetPhases.indexOf(_selectedPhase);

  Future<void> _openRow(CostSheetRow row) async {
    if (!await ensurePermission(context, PermissionCodes.csViewLess) ||
        !mounted) {
      return;
    }
    final orderBookId = row.orderBookId;
    if (orderBookId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This cost sheet is not linked to an order'),
        ),
      );
      return;
    }
    // go, not push: go_router's push leaves the browser URL on the list, so
    // a reload landed back here instead of on the open cost sheet. go puts
    // the sheet's own URL in the address bar; coming back rebuilds this
    // page, which reloads the list in initState.
    context.go('/dev/cost-sheet/details?orderBookId=$orderBookId');
  }

  static CostSheetRow _toRow(
    CostSheetListItem item, {
    List<CostSheetListRevisionStatus>? revisionStatuses,
    ({int costed, int total})? liveQty,
  }) {
    // The qty the sheet is costed on — the same figure Cost Details uses —
    // with the order's full PO total beside it while some of it is still
    // waiting for PO approval.
    final qty = liveQty?.costed ?? item.qty;
    final totalQty = liveQty?.total ?? qty;
    final created = item.createdAt;
    final ship = DateTime.tryParse(item.shipment);
    // Whole calendar days between the dates the Create and Ship Date
    // columns show (both local), so the same day reads as 0, not 1.
    final createdDay = created?.toLocal();
    final shipDay = ship?.toLocal();
    final leadDays = createdDay != null && shipDay != null
        ? DateTime.utc(shipDay.year, shipDay.month, shipDay.day)
              .difference(
                DateTime.utc(createdDay.year, createdDay.month, createdDay.day),
              )
              .inDays
        : null;
    final revisions = revisionStatuses ?? item.revisionStatuses;
    // The Status cell always shows the sheet's own status
    // (100_cs_draft, 101_cs_ie, 400_cs_ceo_approved, …). Revision Log
    // changes waiting on Audit / the CEO are listed only in its tooltip,
    // Audit's first.
    bool waitingOn(CostSheetListRevisionStatus r, String owner) =>
        RevisionLogStatus.workflowLabel(r.status) == owner;
    final revisionDetails = [
      for (final r in [
        for (final r in revisions)
          if (waitingOn(r, 'Audit')) r,
        for (final r in revisions)
          if (waitingOn(r, 'CEO')) r,
      ])
        [r.label, if (r.code.isNotEmpty && r.usn.isNotEmpty) r.usn].join(' · '),
    ].join('\n');
    return CostSheetRow(
      orderBookId: item.orderBookId,
      csNumber: item.orderNo.isEmpty ? 'CS-${item.id}' : item.orderNo,
      buyer: item.buyer,
      style: item.style,
      styleImage: item.styleImage,
      orderQty: qty == 0 && totalQty == 0
          ? '—'
          : totalQty != qty
          ? '${_formatQty(qty)} / ${_formatQty(totalQty)}'
          : _formatQty(qty),
      cm: _money(item.cm, item.cmCurrency),
      fob: _money(item.fob, item.fobCurrency),
      mcEarning: _money(item.mcEarningPerDay),
      createDate: created == null ? '—' : _formatDate(created),
      shipDate: ship == null ? '—' : _formatDate(ship),
      approveDate: _formatDateString(item.approvedDate),
      orderLeadTime: leadDays == null
          ? '—'
          : '$leadDays ${leadDays.abs() <= 1 ? 'day' : 'days'}',
      phases: item.phases.toSet(),
      revisionStatusDetails: revisionDetails,
      // The sheet's own status code, as the Cost Details page shows its
      // codes; the pill keeps its colour from [status] below.
      workflowStatusLabel: item.status,
      // The pill shows whose desk the sheet is on. A sheet any stage sent
      // back is the merchant's again, so it reads as a draft.
      status: switch (item.status) {
        costSheetIeReviewStatus ||
        costSheetIeResendStatus ||
        costSheetSubmittedStatus => CostSheetStatus.submitted,
        costSheetAuditReviewStatus ||
        costSheetAuditResendStatus => CostSheetStatus.audit,
        costSheetCeoReviewStatus ||
        costSheetCeoResendStatus => CostSheetStatus.ceo,
        costSheetCeoApprovedStatus ||
        costSheetApprovedStatus => CostSheetStatus.approved,
        _ => CostSheetStatus.draft,
      },
    );
  }

  static String _money(double value, [String currency = 'USD']) => value == 0
      ? '—'
      : '${kCurrencySymbols[currency] ?? '\$'}${value.toStringAsFixed(2)}';

  static String _formatQty(int qty) {
    final digits = qty.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => ',',
    );
    return '$digits PCs';
  }

  static String _formatDateString(String value) {
    final date = DateTime.tryParse(value);
    return date == null ? '—' : _formatDate(date);
  }

  static String _formatDate(DateTime date) {
    const months = [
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
    final local = date.toLocal();
    return '${local.day.toString().padLeft(2, '0')} '
        '${months[local.month - 1]}, ${local.year}';
  }

  void _clearListFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedPhase = _lastSelectedPhase = _costSheetPhases.first;
    });
  }

  Widget _buildTable() => CostSheetTableWidget(
    pageKey: 'cost_sheet',
    rows: const [],
    server: _source,
    serverSearch: _searchQuery,
    serverParams: _serverParams,
    serverPageSize: _pageSize,
    serverReloadToken: _reload,
    exportName: 'Cost Sheets',
    serverEmptyMessage: _selectedPhaseNumber > 0
        ? 'No cost sheets have Phase $_selectedPhaseNumber data yet'
        : 'No cost sheets found for this view',
    onClearAllServerFilters: _clearListFilters,
    onRowTap: _openRow,
  );

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _TopBar(
                selectedPhase: _selectedPhase,
                searchController: _searchController,
                onPhaseSelected: (phase) => setState(() {
                  _selectedPhase = _lastSelectedPhase = phase;
                }),
                onSearchChanged: (value) => setState(() {
                  _searchQuery = value;
                }),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        offset: Offset(0, 1),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // The table draws the pager (TablePager).
                          if (_merchantOwnSheetsOnly == null)
                            const Center(child: CircularProgressIndicator())
                          else
                            _buildTable(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final String selectedPhase;
  final TextEditingController searchController;
  final ValueChanged<String> onPhaseSelected;
  final ValueChanged<String> onSearchChanged;

  const _TopBar({
    required this.selectedPhase,
    required this.searchController,
    required this.onPhaseSelected,
    required this.onSearchChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final buttonHeight = isLaptop ? 36.0 : 46.0;
    final buttonFontSize = isLaptop ? 12.0 : 16.0;
    final buttonRadius = isLaptop ? 4.0 : 6.0;
    final buttonPadding = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 12);

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Cost sheet'),
              Breadcrumb(
                crumbs: ['Dashboard', 'All Cost sheet'],
                routes: ['/dev/dashboard', null],
              ),
            ],
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SearchWidget(
                controller: searchController,
                onChanged: onSearchChanged,
                compact: isLaptop,
                width: Responsive.isMobile(context) ? 220 : 280,
              ),
              for (final phase in _costSheetPhases)
                if (phase == selectedPhase)
                  PrimaryButton(
                    label: phase,
                    backgroundColor: AppColors.primary,
                    borderColor: const Color(0x1A000000),
                    borderWidth: 1,
                    height: buttonHeight,
                    fontSize: buttonFontSize,
                    borderRadius: buttonRadius,
                    padding: buttonPadding,
                    onPressed: () => onPhaseSelected(phase),
                  )
                else
                  SecondaryButton(
                    label: phase,
                    borderColor: const Color(0x1A000000),
                    borderWidth: 1,
                    height: buttonHeight,
                    fontSize: buttonFontSize,
                    borderRadius: buttonRadius,
                    padding: buttonPadding,
                    onPressed: () => onPhaseSelected(phase),
                  ),
              const NotificationIconButton(),
              const ChatIconButton(),
            ],
          ),
        ],
      ),
    );
  }
}
