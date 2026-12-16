import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_model.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_flow.dart';
import 'package:texora360/model/list_query/list_query.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora360/services/version_conflict.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/input_form_fields.dart' show kCurrencySymbols;
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:texora360/widgets/server_table/server_list.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';
import 'package:texora360/widgets/universal_table_widget.dart';
import 'package:texora360/widgets/ceo_decision_widgets.dart';
import '../../../../widgets/live_refresh.dart';

/// Public: the router passes it (`/pending` and `/approved`).
enum CsStatus { pending, approved }

// ═══════════════════════════════════════════════════════════════════
// Model + store
// ═══════════════════════════════════════════════════════════════════
class _CostSheetRow {
  /// Order book id. Used for row selection and for the details route.
  final int id;

  /// Real cost sheet id. This is what the status API needs.
  final int costSheetId;

  final String csNumber;
  final String buyer;
  final String brand;
  final String department;
  final String factory;
  final String style;
  final String orderQty;
  final String fob;
  final String cm;
  final String smv;
  final String epm;
  final String revenuePerDay;
  final String dueSince;

  /// The backend status code of the sheet (301..., 350..., 400...).
  final String costStatus;

  /// Which tab the row belongs to.
  CsStatus status;

  /// The sheet itself is already approved; it is listed as pending only
  /// because a Revision Log change on it is waiting for the CEO's decision.
  /// The decision is made on the cost details page, row by row — so these
  /// rows have a "Review" link instead of the sheet's approve / send back.
  final bool revisionPending;

  _CostSheetRow({
    required this.id,
    required this.costSheetId,
    required this.csNumber,
    required this.buyer,
    required this.brand,
    required this.department,
    required this.factory,
    required this.style,
    required this.orderQty,
    required this.fob,
    required this.cm,
    required this.smv,
    required this.epm,
    required this.revenuePerDay,
    required this.dueSince,
    required this.costStatus,
    this.status = CsStatus.pending,
    this.revisionPending = false,
  });
}

String _money(double value, [String currency = 'USD']) => value == 0
    ? '—'
    : '${kCurrencySymbols[currency] ?? '\$'}${value.toStringAsFixed(2)}';

/// When the sheet arrived at the CEO, in local time (null if unknown).
DateTime? _ceoSubmitted(String iso) => DateTime.tryParse(iso.trim())?.toLocal();

/// Days the sheet has waited with the CEO: today minus the day Audit sent it
/// (whole calendar days: 18 Nov to 21 Nov is "3 Days"), or '—' when there is
/// no date.
String _dueSince(String iso) {
  final date = _ceoSubmitted(iso);
  if (date == null) return '—';
  final today = DateTime.now();
  final days = DateTime(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime(date.year, date.month, date.day)).inDays;
  return '$days ${days == 1 ? 'Day' : 'Days'}';
}

/// Backend item -> table row.
/// Due Since counts the days the row has waited with the CEO: from the day
/// it arrived (item.ceoSubmittedAt) or, for an approved sheet listed
/// only because of a revision, from the day that revision reached the CEO
/// (item.revisionCeoSince).
_CostSheetRow _rowFromItem(
  CostSheetListItem item, {
  bool revisionPending = false,
}) => _CostSheetRow(
  id: item.orderBookId ?? item.id,
  costSheetId: item.id,
  csNumber: item.orderNo.isEmpty ? 'CS-${item.id}' : item.orderNo,
  buyer: item.buyer,
  brand: item.brand.isEmpty ? '—' : item.brand,
  department: item.department.isEmpty ? '—' : item.department,
  factory: item.factory.isEmpty ? '—' : item.factory,
  style: item.style.isEmpty ? '—' : item.style,
  orderQty: item.qty == 0 ? '—' : '${item.qty}',
  fob: _money(item.fob, item.fobCurrency),
  cm: _money(item.cm, item.cmCurrency),
  smv: item.smv == 0 ? '—' : item.smv.toStringAsFixed(2),
  epm: item.epm == 0 ? '—' : item.epm.toStringAsFixed(2),
  revenuePerDay: _money(item.mcEarningPerDay),
  // A sheet waiting for the CEO counts from when it arrived; an approved
  // sheet listed for a revision counts from when that revision reached the CEO.
  dueSince: _dueSince(
    item.status == costSheetCeoApprovedStatus
        ? item.revisionCeoSince
        : item.ceoSubmittedAt,
  ),
  costStatus: item.status,
  revisionPending: revisionPending,
  // A sheet listed for a revision waiting on the CEO is pending work, even
  // though the sheet itself is approved.
  status: item.status == costSheetCeoApprovedStatus && !revisionPending
      ? CsStatus.approved
      : CsStatus.pending,
);

const Color _approveGreen = kCeoApproveGreen;
const Color _sendBackRed = kCeoSendBackRed;
const Color _linkBlue = Color(0xFF2084FF);

/// Opens the existing cost details page for this row's order.
String _costSheetRoute(_CostSheetRow r) =>
    '/dev/cost-sheet/details?orderBookId=${r.id}';

/// Same text style the table uses for its plain cells, so the selectable
/// text looks exactly like the default cell text.
TextStyle _cellStyle(BuildContext context) => Responsive.tableRowText(
  context,
  AppTextStyles.tableData.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.2,
    letterSpacing: 0,
  ),
).copyWith(color: const Color(0xFF242424));

// ═══════════════════════════════════════════════════════════════════
// Page
// ═══════════════════════════════════════════════════════════════════
class CeoCostSheetPage extends StatefulWidget {
  final CsStatus status;

  const CeoCostSheetPage({super.key, this.status = CsStatus.pending});

  @override
  State<CeoCostSheetPage> createState() => _CeoCostSheetPageState();
}

class _CeoCostSheetPageState extends State<CeoCostSheetPage>
    with LiveRefresh<CeoCostSheetPage> {
  static const int _pageSize = 25;

  final FetchApi _api = FetchApi();
  final Map<int, _CostSheetRow> _selected = {};
  List<_CostSheetRow> _visibleRows = const [];
  int _fetchSequence = 0;
  int _reload = 0;
  DateTimeRange? _range;
  bool _busy = false; // true while an approve / send back is running

  OverlayEntry? _banner;
  Timer? _bannerTimer;

  bool get _isPending => widget.status == CsStatus.pending;
  List<_CostSheetRow> get _selectedRows =>
      _selected.values.where((row) => row.status == widget.status).toList();

  late final ServerListSource<_CostSheetRow> _source =
      ServerListSource<_CostSheetRow>(
        fetchPage: (query) async {
          final sequence = ++_fetchSequence;
          final page = await _api.fetchListPage(
            '/cost-sheets/filtered',
            query,
            (json) {
              final item = CostSheetListItem.fromJson(json);
              return _rowFromItem(
                item,
                revisionPending:
                    item.status == costSheetCeoApprovedStatus &&
                    item.revisionsWithCeo > 0,
              );
            },
          );
          if (mounted && sequence == _fetchSequence) {
            setState(() => _visibleRows = page.items);
          }
          return page;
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

  /// The "view all" permission the current rows were loaded with. The list
  /// is loaded only once the permissions are known (see didChangeDependencies):
  /// on a browser reload they are still loading when this page is built, and
  /// asking the server with them unknown returns just the caller's own sheets
  /// — an empty list for the CEO.
  bool? _loadedAll;

  Map<String, String> get _serverParams => {
    if (_isPending) 'reviewQueue': 'true',
    // The Approved tab is fixed scope (not a column filter), so an unfiltered
    // tab is not "filtered from" every cost sheet.
    if (!_isPending) 'status': costSheetCeoApprovedStatus,
    if (_loadedAll == true) 'scope': 'all',
    if (_range != null) 'dateFrom': formatListDate(_range!.start),
    if (_range != null) 'dateTo': formatListDate(_range!.end),
  };

  @override
  void initState() {
    super.initState();
    // Live (#1464): reload when a cost sheet moves (one reaching the CEO, a
    // Revision Log change waiting on the CEO), or after a reconnect — once
    // the first load has happened (didChangeDependencies).
    listenLive(
      resources: const {'costsheet'},
      onChange: () async {
        if (_loadedAll != null) await _load();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final permissions = context.watch<PermissionService>();
    if (!permissions.ready) return;
    final all = permissions.can(PermissionCodes.csViewAll);
    if (_loadedAll != all) {
      _loadedAll = all;
    }
  }

  @override
  void didUpdateWidget(covariant CeoCostSheetPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) {
      _selected.clear();
      _visibleRows = const [];
      _range = null;
    }
  }

  @override
  void dispose() {
    _api.close();
    _dismissBanner();
    super.dispose();
  }

  // ───────────────────────── load data ─────────────────────────
  Future<void> _load() async {
    if (mounted) setState(() => _reload++);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // ───────────────────────── banner ─────────────────────────
  void _dismissBanner() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    _banner?.remove();
    _banner = null;
  }

  /// Top banner (white card, blue top edge) that disappears by itself.
  void _showBanner(List<InlineSpan> message) {
    _dismissBanner();
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        top: 16,
        left: 16,
        right: 16,
        child: Align(
          alignment: Alignment.topCenter,
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 560),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(4),
                border: const Border(
                  top: BorderSide(color: _linkBlue, width: 3),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Text.rich(
                TextSpan(
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    height: 1.35,
                  ),
                  children: message,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context).insert(entry);
    _banner = entry;
    _bannerTimer = Timer(const Duration(seconds: 4), _dismissBanner);
  }

  /// Blue underlined CS number inside the banner; opens its details page.
  InlineSpan _csLink(_CostSheetRow r) => WidgetSpan(
    alignment: PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    child: InkWell(
      onTap: () {
        _dismissBanner();
        context.go(_costSheetRoute(r));
      },
      child: Text(
        r.csNumber,
        style: const TextStyle(
          color: _linkBlue,
          fontSize: 16,
          decoration: TextDecoration.underline,
          decorationColor: _linkBlue,
        ),
      ),
    ),
  );

  // ───────────────────────── actions ─────────────────────────
  Future<bool> _confirm(String title, String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// Green check / "Approve All": CEO approves -> 400_cs_ceo_approved.
  Future<void> _approve(List<_CostSheetRow> rows) =>
      _decide(rows, sendingBack: false);

  /// Red icon / "Send Back" menu / pink icon: CEO sends back to the
  /// Merchandiser -> 320_cs_ceo_snd_back. [reason] is the optional message
  /// typed in the "Write a reason" popup.
  Future<void> _sendBack(List<_CostSheetRow> rows, {String? reason}) =>
      _decide(rows, sendingBack: true, reason: reason);

  /// Pink icon: asks for an optional reason first, then sends back.
  Future<void> _sendBackWithMessage(_CostSheetRow row) async {
    final reason = await showCeoReasonDialog(context);
    if (reason == null || !mounted) return; // closed with X
    await _sendBack([row], reason: reason);
  }

  /// One method for approve and send back. The target status and the
  /// permission both come from the CEO stage in cost_sheet_model.dart, so
  /// nothing is hard-coded here.
  Future<void> _decide(
    List<_CostSheetRow> rows, {
    required bool sendingBack,
    String? reason,
  }) async {
    if (rows.isEmpty || _busy) return;

    final stage = costSheetStageForRole('ceo')!;
    final code = sendingBack
        ? stage.sendBackPermission
        : stage.approvePermission;
    if (!await ensurePermission(context, code) || !mounted) return;

    // Only sheets that are really waiting at the CEO stage (301).
    final valid = rows
        .where((r) => stage.allReview.contains(r.costStatus))
        .toList();
    if (valid.isEmpty) {
      _toast('These cost sheets are not waiting for ${stage.label}.');
      return;
    }

    // Send back has no confirmation (as before). Approve asks first.
    if (!sendingBack) {
      final ok = await _confirm(
        'Approve cost sheet',
        valid.length == 1
            ? 'Approve ${valid.first.csNumber}?'
            : 'Approve ${valid.length} selected cost sheets?',
      );
      if (!ok || !mounted) return;
    }

    setState(() => _busy = true);

    final newStatus = sendingBack ? stage.sentBack : stage.approve;
    final done = <_CostSheetRow>[];
    final failed = <String>[];

    for (final r in valid) {
      try {
        // PATCH /cost-sheets/:id  body: {"status": ...}
        // No version: the list API does not return one, so this is a
        // last-write-wins call. The server still refuses an illegal
        // status transition.
        await _api.patchCostSheet(r.costSheetId, {
          'status': newStatus,
          if (sendingBack && reason != null && reason.isNotEmpty)
            'ceoSendbackCmnt': reason,
        });
        done.add(r);
      } on VersionConflictException {
        failed.add('${r.csNumber} (changed by someone else)');
      } catch (e) {
        failed.add('${r.csNumber} ($e)');
      }
    }
    if (!mounted) return;

    setState(() {
      _busy = false;
      for (final r in done) {
        _selected.remove(r.id);
      }
    });

    if (done.isNotEmpty) {
      if (sendingBack) {
        _showBanner(
          done.length == 1
              ? [
                  const TextSpan(text: 'This "'),
                  _csLink(done.first),
                  const TextSpan(
                    text:
                        '" Cost Sheet was successfully sent back to the Merchandiser',
                  ),
                ]
              : [
                  TextSpan(
                    text:
                        '${done.length} Cost Sheets were successfully sent back to the Merchandiser',
                  ),
                ],
        );
      } else {
        _toast('Approved ${done.length} cost sheet(s)');
      }
    }
    if (failed.isNotEmpty) _toast('Failed: ${failed.join(', ')}');

    // The server is the truth: reload instead of editing rows locally.
    await _load();
  }

  Future<void> _pickDate() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: _range,
    );
    if (picked != null) setState(() => _range = picked);
  }

  void _clearPageFilters() {
    if (_range != null) setState(() => _range = null);
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  // ───────────────────────── build ─────────────────────────
  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final pageRows = _visibleRows;
    final selectableRows = pageRows.where((row) => !row.revisionPending);
    final allSelected =
        selectableRows.isNotEmpty &&
        selectableRows.every((row) => _selected.containsKey(row.id));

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
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(4),
                ),
                clipBehavior: Clip.antiAlias,
                child: _loadedAll == null
                    ? const SizedBox(
                        height: 200,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : UniversalTableWidget<_CostSheetRow>(
                        pageKey: 'ceo_cost_sheet_${widget.status.name}',
                        rows: const [],
                        rowHeight: isLaptop ? 40 : 44,
                        headerHeight: 44,
                        onRowTap: (r) => context.go(_costSheetRoute(r)),
                        columns: _columns(allSelected, pageRows, isLaptop),
                        server: _source,
                        serverParams: _serverParams,
                        serverPageSize: _pageSize,
                        serverReloadToken: _reload,
                        onClearAllFilters: _clearPageFilters,
                        exportName: 'Cost Sheets',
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
    final selected = _selectedRows;
    final hasSelection = _isPending && selected.isNotEmpty && !_busy;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // selectable: the title can be selected and copied.
            const HeaderTitle(title: 'Cost sheet', selectable: true),
            const SizedBox(height: 4),
            Breadcrumb(
              crumbs: [
                'Dashboard',
                'Cost sheet',
                _isPending ? 'Pending Cost Sheet' : 'Approved Cost Sheet',
              ],
              routes: const ['/dev/dashboard', null, null],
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
              _TopButton(
                label: 'Pending Cost Sheet',
                icon: Icons.description_outlined,
                active: _isPending,
                isLaptop: isLaptop,
                onTap: () => context.go('/dev/ceo-cost-sheet/pending'),
              ),
              _TopButton(
                label: 'Approved Cost sheet',
                icon: Icons.task_alt_outlined,
                active: !_isPending,
                isLaptop: isLaptop,
                onTap: () => context.go('/dev/ceo-cost-sheet/approved'),
              ),
              _TopButton(
                label: _range == null
                    ? 'Select Date'
                    : '${_fmt(_range!.start)} - ${_fmt(_range!.end)}',
                icon: Icons.calendar_month_outlined,
                active: false,
                trailingIcon: true,
                isLaptop: isLaptop,
                onTap: _pickDate,
              ),
              if (_isPending)
                _SplitButton(
                  label: 'Approve All',
                  icon: Icons.check,
                  color: AppColors.primary,
                  enabled: hasSelection,
                  isLaptop: isLaptop,
                  onTap: () => _approve(selected),
                  menuLabel: 'Send Back',
                  menuIcon: Icons.reply,
                  menuColor: _sendBackRed,
                  onMenuTap: () => _sendBack(selected),
                ),
              const NotificationIconButton(),
              const ChatIconButton(),
            ],
          ),
        ),
      ],
    );
  }

  // ───────────────────────── columns ─────────────────────────
  List<UniversalListColumn<_CostSheetRow>> _columns(
    bool allSelected,
    List<_CostSheetRow> pageRows,
    bool isLaptop,
  ) {
    Widget checkbox(bool value, ValueChanged<bool?>? onChanged) => SizedBox(
      width: 20,
      height: 20,
      child: Checkbox(
        value: value,
        onChanged: onChanged,
        activeColor: AppColors.primary,
        side: const BorderSide(color: AppColors.textSecondary, width: 1.2),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );

    // Plain text column: the value can be selected and copied in full
    // (SelectableOverflowText never cuts it off with "…").
    UniversalListColumn<_CostSheetRow> col(
      String label,
      int flex,
      String filterKey,
      String Function(_CostSheetRow r) valueOf,
    ) => UniversalListColumn<_CostSheetRow>(
      label: label,
      flex: flex,
      filterKey: filterKey,
      valueOf: valueOf,
      cellBuilder: (context, r) =>
          SelectableOverflowText(valueOf(r), style: _cellStyle(context)),
    );

    return [
      UniversalListColumn<_CostSheetRow>(
        label: '',
        flex: 1,
        valueOf: (r) => '',
        headerBuilder: (_) => checkbox(
          allSelected,
          _isPending
              ? (v) => setState(() {
                  // Rows listed only for a waiting revision are decided on
                  // their own page, not with the sheet-level Approve All.
                  final ids = pageRows
                      .where((r) => !r.revisionPending)
                      .toList();
                  if (v == true) {
                    for (final row in ids) {
                      _selected[row.id] = row;
                    }
                  } else {
                    for (final row in ids) {
                      _selected.remove(row.id);
                    }
                  }
                })
              : null,
        ),
        cellBuilder: (_, r) => checkbox(
          _selected.containsKey(r.id),
          _isPending && !r.revisionPending
              ? (v) => setState(() {
                  if (v == true) {
                    _selected[r.id] = r;
                  } else {
                    _selected.remove(r.id);
                  }
                })
              : null,
        ),
      ),
      // CS Number stays a plain-Text link: a selectable text would swallow
      // the tap (see selecting_and_copying_text.dart).
      UniversalListColumn<_CostSheetRow>(
        label: 'CS Number',
        flex: 2,
        filterKey: 'orderNo',
        valueOf: (r) => r.csNumber,
        cellBuilder: (context, r) => InkWell(
          onTap: () => context.go(_costSheetRoute(r)),
          child: Text(
            r.csNumber,
            style: TextStyle(
              color: _linkBlue,
              fontSize: isLaptop ? 12 : 13,
              decoration: TextDecoration.underline,
              decorationColor: _linkBlue,
            ),
          ),
        ),
      ),
      col('Buyer', 3, 'buyer', (r) => r.buyer),
      col('Brand', 2, 'brand', (r) => r.brand),
      col('Department', 3, 'department', (r) => r.department),
      col('Factory', 2, 'factory', (r) => r.factory),
      col('Style', 2, 'style', (r) => r.style),
      col('Order QTY', 2, 'qty', (r) => r.orderQty),
      col('FOB', 2, 'fob', (r) => r.fob),
      col('CM', 2, 'cm', (r) => r.cm),
      col('SMV', 2, 'smv', (r) => r.smv),
      col('EPM', 2, 'epm', (r) => r.epm),
      col('Revenue/\nMC/Day', 3, 'mcEarningPerDay', (r) => r.revenuePerDay),
      col('Due\nSince', 2, 'ceoWaitSince', (r) => r.dueSince),
      // Action column (buttons, not selectable)
      UniversalListColumn<_CostSheetRow>(
        label: 'Action',
        flex: 4,
        textAlign: TextAlign.center,
        valueOf: (r) => '',
        cellBuilder: (_, r) => r.status == CsStatus.approved
            ? const Text(
                'Approved',
                style: TextStyle(
                  color: _approveGreen,
                  fontWeight: FontWeight.w600,
                ),
              )
            : r.revisionPending
            // The sheet is approved already; the CEO decides the waiting
            // revision(s) on its details page.
            ? InkWell(
                onTap: () => context.go(_costSheetRoute(r)),
                child: Text(
                  'Review revision',
                  style: TextStyle(
                    color: _linkBlue,
                    fontSize: isLaptop ? 12 : 13,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                    decorationColor: _linkBlue,
                  ),
                ),
              )
            : CeoDecisionCircles(
                onApprove: () => _approve([r]),
                onSendBack: () => _sendBack([r]),
                onSendBackWithReason: () => _sendBackWithMessage(r),
              ),
      ),
    ];
  }
}

// ═══════════════════════════════════════════════════════════════════
// Small widgets
// ═══════════════════════════════════════════════════════════════════

/// Top-bar pill: solid blue when [active], grey outline otherwise.
class _TopButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final bool trailingIcon;
  final bool isLaptop;
  final VoidCallback onTap;

  const _TopButton({
    required this.label,
    required this.icon,
    required this.active,
    required this.isLaptop,
    required this.onTap,
    this.trailingIcon = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : AppColors.textPrimary;
    final text = Text(
      label,
      style: TextStyle(
        color: fg,
        fontSize: isLaptop ? 12 : 14,
        fontWeight: FontWeight.w500,
      ),
    );
    final ic = Icon(icon, size: isLaptop ? 14 : 18, color: fg);

    return Material(
      color: active ? AppColors.primary : const Color(0xFFF2F2F2),
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Container(
          height: isLaptop ? 32 : 42,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            border: active ? null : Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: trailingIcon
                ? [text, const SizedBox(width: 8), ic]
                : [ic, const SizedBox(width: 8), text],
          ),
        ),
      ),
    );
  }
}

/// "Approve All" split button: a white outlined main button (coloured text
/// and icon) joined to a caret box with no gap between them. The caret opens
/// a one-item menu ("Send Back"). Faded and inert until a row is ticked.
class _SplitButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool enabled;
  final bool isLaptop;
  final VoidCallback onTap;

  final String menuLabel;
  final IconData menuIcon;
  final Color menuColor;
  final VoidCallback onMenuTap;

  const _SplitButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.enabled,
    required this.isLaptop,
    required this.onTap,
    required this.menuLabel,
    required this.menuIcon,
    required this.menuColor,
    required this.onMenuTap,
  });

  @override
  Widget build(BuildContext context) {
    final h = isLaptop ? 32.0 : 42.0;
    final fg = enabled ? color : color.withValues(alpha: 0.4);
    const side = BorderSide(color: AppColors.border);
    const leftRadius = BorderRadius.horizontal(left: Radius.circular(4));
    const rightRadius = BorderRadius.horizontal(right: Radius.circular(4));

    final main = Material(
      color: Colors.white,
      borderRadius: leftRadius,
      child: InkWell(
        borderRadius: leftRadius,
        onTap: enabled ? onTap : null,
        child: Container(
          height: h,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(
            border: Border.fromBorderSide(side),
            borderRadius: leftRadius,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: isLaptop ? 14 : 16, color: fg),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: isLaptop ? 12 : 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final caret = PopupMenuButton<int>(
      enabled: enabled,
      tooltip: '',
      offset: Offset(0, h + 4),
      onSelected: (_) => onMenuTap(),
      itemBuilder: (_) => [
        PopupMenuItem<int>(
          value: 0,
          height: 40,
          child: Row(
            children: [
              Icon(menuIcon, size: 16, color: menuColor),
              const SizedBox(width: 8),
              Text(
                menuLabel,
                style: TextStyle(
                  color: menuColor,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        width: isLaptop ? 28 : 34,
        height: h,
        decoration: const BoxDecoration(
          color: Colors.white,
          // No left border: the main button's right border is the divider.
          border: Border(top: side, right: side, bottom: side),
          borderRadius: rightRadius,
        ),
        child: Icon(
          Icons.arrow_drop_down,
          size: isLaptop ? 18 : 22,
          color: enabled ? AppColors.textSecondary : AppColors.border,
        ),
      ),
    );

    return Row(mainAxisSize: MainAxisSize.min, children: [main, caret]);
  }
}
