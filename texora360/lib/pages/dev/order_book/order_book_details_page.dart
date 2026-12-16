import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/cost_sheet/cost_sheet_model.dart';
import 'package:texora360/model/order_book/order_book_model.dart';
import 'package:texora360/model/po_order_book/po_order_book_model.dart';
import 'package:texora360/model/po_order_book/po_order_book_summary_model.dart';
import 'package:texora360/model/po_order_book/po_change_request_model.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/version_conflict.dart';
import 'package:texora360/widgets/version_conflict_popup.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:texora360/widgets/confirmation_popup.dart';
import 'package:texora360/widgets/order_Info_widget.dart';
import 'package:texora360/widgets/po_section_widget.dart';
import 'package:texora360/widgets/attachment_viewer.dart';
import 'package:texora360/widgets/ai_created_badge.dart';
import 'package:texora360/widgets/po_workflow_widgets.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/main.dart' show routeObserver;
import '../../../../widgets/breadcrumb.dart';
import '../../../../widgets/header_title.dart';
import '../../../../widgets/icon_widgets.dart';
import '../../../../widgets/page_layout.dart';
import '../../../utility/colour_swatch.dart';

/// Displays one real order and its purchase orders. Data is loaded from
/// `/orderbook/:id` and `/po-orderbook`; this screen contains no sample rows.
class OrderBookDetailsPage extends StatefulWidget {
  final int orderId;
  final bool approvalScope;

  const OrderBookDetailsPage({
    super.key,
    required this.orderId,
    this.approvalScope = false,
  });

  @override
  State<OrderBookDetailsPage> createState() => _OrderBookDetailsPageState();
}

class _OrderBookDetailsPageState extends State<OrderBookDetailsPage>
    with RouteAware {
  final _fetchApi = FetchApi();
  OrderBook? _order;
  List<PoOrderBookSummary> _purchaseOrders = const [];

  /// This order's OAN, which is also its cost sheet number —
  /// `G<yy>-<order book id>`, from GET /cost-sheets/order-numbers. Served
  /// whether or not the cost sheet row exists yet; empty only if the order
  /// wasn't in the response.
  String _costSheetOrderNo = '';

  /// The order has a saved cost sheet. Before that its POs are approved with
  /// the order; from then on a PO saved for it goes to Audit (Pending
  /// Approval) by itself — the server decides, the page only explains.
  bool _hasCostSheet = false;

  /// A PO workflow step is running (buttons disabled meanwhile).
  bool _busy = false;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    routeObserver.subscribe(this, ModalRoute.of(context) as PageRoute);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    _fetchApi.close();
    super.dispose();
  }

  /// Fires when a route pushed on top of this page (e.g. edit/new-order) is
  /// popped back to this one — reloads so edits show up without relying on
  /// the caller to remember to refresh.
  @override
  void didPopNext() {
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    // Every PO on the order for a role that sees every cost sheet, as the
    // Order Book list does; otherwise only the caller's own. Opened from PO
    // Approvals, the approval scope decides instead.
    final all =
        !widget.approvalScope && canDo(context, PermissionCodes.csViewAll);
    try {
      final results = await Future.wait([
        _fetchApi.fetchOrderBook(widget.orderId),
        _fetchApi.fetchPoOrderBookSummaries(
          orderBookId: widget.orderId,
          pageSize: 100,
          all: all,
          approvalScope: widget.approvalScope,
        ),
        _fetchApi.fetchCostSheetOrderNumbers(orderBookId: widget.orderId),
      ]);
      if (!mounted) return;
      final costSheetNumbers = results[2] as List<CostSheetOrderNumber>;
      setState(() {
        _order = results[0] as OrderBook;
        _purchaseOrders = results[1] as List<PoOrderBookSummary>;
        _costSheetOrderNo = costSheetNumbers.isEmpty
            ? ''
            : costSheetNumbers.first.orderNo;
        _hasCostSheet =
            costSheetNumbers.isNotEmpty &&
            costSheetNumbers.first.costSheetId != 0;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? _ErrorView(error: _error!, onRetry: _loadDetails)
            : _buildContent(_order!),
      ),
    );
  }

  Widget _buildContent(OrderBook order) {
    final images = order.styleImages
        .where((url) => url.isNotEmpty)
        .map<ImageProvider>((url) => NetworkImage(url))
        .toList();

    // Split created-at into date and time parts so the time can render
    // smaller via OrderInfoSection's valueSuffix.
    final createdAt = order.meta.createdAt;
    final createDatePart = createdAt == null
        ? '—'
        : _formatDate(createdAt.toIso8601String());
    final createTimePart = createdAt == null
        ? null
        : TimeOfDay.fromDateTime(createdAt).format(context);

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TopBar(
              onPrintTap: () => _toast('Print is not available yet'),
              onEditTap: _editOrder,
              onNotificationTap: () => _toast('Notifications'),
              onChatTap: () => _toast('Chat'),
            ),
            const SizedBox(height: 20),
            OrderInfoSection(
              oanNo: _costSheetOrderNo.isEmpty ? '—' : '#$_costSheetOrderNo',
              createdBy: order.meta.createdByName.isEmpty
                  ? '—'
                  : order.meta.createdByName,
              createDate: createDatePart,
              valueSuffix: createTimePart,
              totalNumberOfPo: '${_purchaseOrders.length}',
              buyerName: order.buyerName.isEmpty ? '—' : order.buyerName,
              brand: order.brand.isEmpty ? '—' : order.brand,
              styleNumber: order.styleNum.isEmpty ? '—' : order.styleNum,
              factory: order.factory.isEmpty ? '—' : order.factory,
              plannedLine: order.planedLine == 0 ? '—' : '${order.planedLine}',
              fob: order.fob == 0 ? '—' : '\$${order.fob.toStringAsFixed(2)}',
              smv: order.smv == 0 ? '—' : '${order.smv}',
              cm: order.cm == 0 ? '—' : '\$${order.cm.toStringAsFixed(2)}',
              department: order.department.isEmpty ? '—' : order.department,
              size: _countLabel(order.size, 'Size'),
              color: _countLabel(order.colour, 'Color'),
              styleImages: images,
              aiExtractedBy: order.aiExtracted ? order.aiExtractedByName : null,
              aiExtractedAt: order.aiExtractedAt,
            ),
            if (_purchaseOrders.isEmpty) ...[
              const SizedBox(height: 24),
              const Center(
                child: Text('No purchase orders found for this order'),
              ),
            ] else if (_activePos.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildPoTotals(),
            ],
            for (var i = 0; i < _activePos.length; i++) ...[
              const SizedBox(height: 16),
              _buildPoSection(_activePos[i], i),
            ],
            if (_inactivePos.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                'Superseded / cancelled POs',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (var i = 0; i < _inactivePos.length; i++) ...[
                const SizedBox(height: 12),
                if (_inactivePos[i].status == PoStatus.cancelled)
                  _buildCancelledPoCard(
                    _inactivePos[i],
                    _activePos.length + i,
                  )
                else
                  _buildPoSection(_inactivePos[i], _activePos.length + i),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPoSection(PoOrderBookSummary po, int index) {
    final sizes = <String>[];
    // One row per colour row: colour plus item, so two items in the same
    // colour (Auto Extract) show as two rows rather than one overwriting
    // the other. Rows entered by hand have no item — one row per colour.
    final byColour = <String, List<PoOrderBookMatrixEntry>>{};
    for (final entry in po.matrix) {
      if (entry.size.isNotEmpty && !sizes.contains(entry.size)) {
        sizes.add(entry.size);
      }
      byColour.putIfAbsent(entry.rowKey, () => []).add(entry);
    }
    final rows = byColour.entries.map((item) {
      final entries = item.value;
      final colour = entries.first.colour;
      return PoBreakdownRow(
        color: colour.isEmpty ? '—' : colour,
        colorSwatch: _colourFor(colour),
        sizeQtys: {for (final entry in entries) entry.size: entry.qty},
        orderQty: entries.isEmpty ? 0 : entries.first.orderQty,
      );
    }).toList();
    final status = po.status;
    return PoSectionWidget(
      title: '#PO-${(index + 1).toString().padLeft(2, '0')}',
      statusLabel: PoStatus.label(status),
      statusColor: poStatusAccent(status),
      valueSummary: PoValueSummary(
        poFob: po.poFob == 0
            ? '—'
            : poMoney(po.poFob, decimals: _fobDecimals(po.poFob)),
        poQty: poQtyText(po.poQty),
        poValue: po.poFob == 0 ? '—' : poMoney(po.poValue),
      ),
      statusNote: _statusNote(po),
      actions: _poActions(po),
      poNumber: po.poNumber.isEmpty ? '—' : po.poNumber,
      destination: po.destination.isEmpty ? '—' : po.destination,
      pcdDate: _formatDate(po.pcd),
      shipDate: _formatDate(po.shipDate),
      poSheet: _fileInfo(po.poSheet, 'PO sheet'),
      salesContractNumber: po.salesContractNumber.isEmpty
          ? '—'
          : po.salesContractNumber,
      salesContract: _fileInfo(po.salesContract, 'Sales contract'),
      rows: rows,
      sizes: sizes,
      // Only a Draft / Rejected PO can be deleted; an approved one is
      // cancelled through an edit request instead.
      onDeleteTap: PoStatus.canDelete(status)
          ? () => _deletePo(po, index)
          : null,
    );
  }

  Widget _buildCancelledPoCard(PoOrderBookSummary po, int index) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '#PO-${(index + 1).toString().padLeft(2, '0')}',
                  style: const TextStyle(
                    color: Color(0xFF6B7280),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'PO Number: ${po.poNumber.isEmpty ? '—' : po.poNumber}',
                  style: const TextStyle(
                    color: Color(0xFF6B7280),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: const Text(
              'CANCEL',
              style: TextStyle(
                color: Color(0xFFB91C1C),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // PO approval flow
  // -------------------------------------------------------------------------

  List<PoOrderBookSummary> get _activePos =>
      _purchaseOrders.where((p) => !PoStatus.isInactive(p.status)).toList();
  List<PoOrderBookSummary> get _inactivePos =>
      _purchaseOrders.where((p) => PoStatus.isInactive(p.status)).toList();

  int _fobDecimals(double v) => (v * 100).roundToDouble() == v * 100 ? 2 : 4;

  /// Order-level totals across the order's live POs: qty, value, and how
  /// many sit in each status — with "Submit all drafts" when there are any.
  Widget _buildPoTotals() {
    final active = _activePos;
    final qty = active.fold<int>(0, (t, p) => t + p.poQty);
    final value = active.fold<double>(0, (t, p) => t + p.poValue);
    final counts = <String, int>{};
    for (final p in active) {
      counts.update(p.status, (n) => n + 1, ifAbsent: () => 1);
    }
    final drafts = active.where((p) => PoStatus.canSubmit(p.status)).length;
    final canEdit = canDo(context, PermissionCodes.obEditPo);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      child: Wrap(
        spacing: 28,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _total('Total PO Qty', poQtyText(qty)),
          _total('Total PO Value', poMoney(value), strong: true),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in counts.entries)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PoStatusPill(status: e.key),
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text('× ${e.value}'),
                    ),
                  ],
                ),
            ],
          ),
          if (!_hasCostSheet && drafts > 0)
            Text(
              'Draft POs belong to an order saved as a draft — they are approved when the order is added (Add Now).',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: const Color(0xFF6B7280)),
            ),
          if (_hasCostSheet && drafts > 0 && canEdit)
            FilledButton.icon(
              onPressed: _busy ? null : _submitAllDrafts,
              icon: const Icon(Icons.send_outlined, size: 16),
              label: Text(
                'Submit $drafts draft PO${drafts == 1 ? '' : 's'} for approval',
              ),
            ),
        ],
      ),
    );
  }

  Widget _total(String label, String value, {bool strong = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          color: Color(0xFF666666),
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        value,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: strong ? const Color(0xFF004BC4) : const Color(0xFF3E3E3E),
        ),
      ),
    ],
  );

  Widget? _statusNote(PoOrderBookSummary po) {
    final w = po.workflow;
    final parts = <String>[];
    switch (po.status) {
      case PoStatus.approved:
      case PoStatus.editRequested:
        if (w.approvedByName.isNotEmpty) {
          parts.add(
            'Approved by ${w.approvedByName} · ${poDateTime(w.approvedAt)}',
          );
        }
        if (po.status == PoStatus.editRequested)
          parts.add('Edit request waiting for Audit');
      case PoStatus.pendingApproval:
        parts.add(
          'Submitted by ${w.submittedByName.isEmpty ? '—' : w.submittedByName} · ${poDateTime(w.submittedAt)} — waiting for Audit',
        );
      case PoStatus.pendingCeo:
        parts.add(
          'Audit approved by ${w.auditApprovedByName.isEmpty ? '—' : w.auditApprovedByName} · ${poDateTime(w.auditApprovedAt)} — waiting for CEO',
        );
      case PoStatus.rejected:
        parts.add(
          'Rejected by ${w.rejectedByName} · ${poDateTime(w.rejectedAt)}'
          '${w.decisionComment.isEmpty ? '' : ': ${w.decisionComment}'} — edit and resubmit',
        );
      case PoStatus.superseded:
        final next = _purchaseOrders
            .where((p) => p.id == w.supersededByPoId)
            .map((p) => p.poNumber)
            .firstOrNull;
        parts.add(
          'Replaced by ${next == null ? 'a new PO' : 'PO $next'} (PO number change)',
        );
      case PoStatus.cancelled:
        parts.add(
          'Cancelled${w.approvedByName.isEmpty ? '' : ' — approved by ${w.approvedByName}'}'
          '${w.decisionComment.isEmpty ? '' : ': ${w.decisionComment}'}',
        );
    }
    if (w.supersedesPoId != null) {
      final prev = _purchaseOrders
          .where((p) => p.id == w.supersedesPoId)
          .map((p) => p.poNumber)
          .firstOrNull;
      parts.add('Replaces ${prev == null ? 'an earlier PO' : 'PO $prev'}');
    }
    final modified = w.updatedByName.isEmpty
        ? ''
        : 'Last modified by ${w.updatedByName} · ${poDateTime(w.updatedAt)}';
    if (parts.isEmpty && modified.isEmpty && po.sourceFileUrl.isEmpty)
      return null;
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final p in parts)
          Text(
            p,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF505050),
              fontWeight: FontWeight.w500,
            ),
          ),
        if (modified.isNotEmpty)
          Text(
            modified,
            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
          ),
        // A PO filled by Auto Extract just shows "AI Created" on its card.
        if (po.sourceFileUrl.isNotEmpty) const AiCreatedBadge(),
        if (po.sourceFileUrl.isNotEmpty)
          InkWell(
            onTap: () => showAttachmentViewer(
              context,
              url: po.sourceFileUrl,
              title: po.sourceFileName.isEmpty
                  ? 'AI Extract source'
                  : po.sourceFileName,
              subtitle:
                  'Uploaded by ${w.uploadedByName.isEmpty ? '—' : w.uploadedByName} · ${poDateTime(w.uploadedAt)}',
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.auto_awesome,
                  size: 14,
                  color: Color(0xFF2084FF),
                ),
                const SizedBox(width: 4),
                Text(
                  'AI Extract source: ${po.sourceFileName.isEmpty ? 'PO file' : po.sourceFileName}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF2084FF),
                    decoration: TextDecoration.underline,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  List<Widget> _poActions(PoOrderBookSummary po) {
    final status = po.status;
    final canEdit = canDo(context, PermissionCodes.obEditPo);
    // Edit requests stay Audit's; a pending PO is decided by whoever its
    // stage belongs to (Audit, then the CEO).
    final canApprove = canDo(context, PermissionCodes.poAuditApprove);
    final canReject = canDo(context, PermissionCodes.poAuditReject);
    final canApproveStage =
        PoStatus.isPending(status) &&
        canDo(context, PermissionCodes.poApproveCodeFor(status));
    final canRejectStage =
        PoStatus.isPending(status) &&
        canDo(context, PermissionCodes.poRejectCodeFor(status));
    Widget btn(
      String label,
      IconData icon,
      VoidCallback? onTap, {
      Color? color,
      String? tooltip,
    }) {
      final b = OutlinedButton.icon(
        onPressed: _busy ? null : onTap,
        icon: Icon(icon, size: 15, color: onTap == null ? null : color),
        label: Text(
          label,
          style: TextStyle(fontSize: 12, color: onTap == null ? null : color),
        ),
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
      );
      return tooltip == null ? b : Tooltip(message: tooltip, child: b);
    }

    return [
      if (PoStatus.canSubmit(status) && canEdit)
        btn(
          'Submit',
          Icons.send_outlined,
          _hasCostSheet ? () => _submitPo(po) : null,
          color: const Color(0xFF2084FF),
          tooltip: _hasCostSheet
              ? 'Send this PO to Audit for approval'
              : 'Approved when the order is added (Add Now)',
        ),
      if (PoStatus.canCancelDirectly(status) && canEdit)
        btn(
          'Cancel PO',
          Icons.block,
          () => _cancelDraftPo(po),
          color: const Color(0xFF6B7280),
        ),
      if (canApproveStage)
        btn(
          'Approve',
          Icons.check_circle_outline,
          () => _approvePo(po),
          color: const Color(0xFF15803D),
        ),
      if (canRejectStage)
        btn(
          'Reject',
          Icons.cancel_outlined,
          () => _rejectPo(po),
          color: const Color(0xFFB91C1C),
        ),
      if (PoStatus.canRequestEdit(status) && canEdit)
        btn(
          'Request Change',
          Icons.edit_note,
          () => _requestChange(po),
          color: const Color(0xFF2084FF),
        ),
      if (status == PoStatus.editRequested && (canApprove || canReject))
        btn(
          'Review Change',
          Icons.rule,
          () => _reviewChange(po),
          color: const Color(0xFFB45309),
        ),
      btn(
        'Activity',
        Icons.history,
        () => showPoActivityDialog(context, po.toPoOrderBook()),
      ),
    ];
  }

  /// Runs one workflow step with the buttons disabled, then reloads.
  Future<void> _step(Future<void> Function() action, {String? success}) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      if (success != null) _toast(success);
      await _loadDetails();
    } on VersionConflictException catch (e) {
      if (!mounted) return;
      await showVersionConflictPopup(context, e);
      if (mounted) await _loadDetails();
    } catch (e) {
      if (mounted) _toast(poErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitPo(PoOrderBookSummary po) async {
    if (!await ensurePermission(context, PermissionCodes.obEditPo) || !mounted)
      return;
    if (po.poFob <= 0) {
      _toast(
        'Enter the PO FOB for ${po.poNumber} before submitting (Edit order)',
      );
      return;
    }
    await _step(
      () => _fetchApi.submitPo(po.id, version: po.version),
      success: 'PO ${po.poNumber} sent for approval',
    );
  }

  Future<void> _submitAllDrafts() async {
    if (!await ensurePermission(context, PermissionCodes.obEditPo) || !mounted)
      return;
    await _step(() async {
      final res = await _fetchApi.submitOrderPos(widget.orderId);
      if (!mounted) return;
      if (res.failed.isEmpty) {
        _toast(
          '${res.submitted.length} PO${res.submitted.length == 1 ? '' : 's'} sent for approval',
        );
      } else {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              '${res.submitted.length} submitted, ${res.failed.length} not submitted',
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final f in res.failed)
                  Text('• PO ${f.poNumber}: ${f.message}'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    });
  }

  Future<void> _approvePo(PoOrderBookSummary po) async {
    if (!await ensurePermission(
          context,
          PermissionCodes.poApproveCodeFor(po.status),
        ) ||
        !mounted)
      return;
    final finalStage = po.status == PoStatus.pendingCeo;
    final comment = await promptPoReason(
      context,
      title: 'Approve PO ${po.poNumber}',
      message:
          'PO Qty ${poQtyText(po.poQty)} × FOB ${poMoney(po.poFob, decimals: _fobDecimals(po.poFob))} = ${poMoney(po.poValue)}. '
          '${finalStage ? 'Its qty then counts towards the cost sheet materials and capacity.' : 'It then goes to the CEO for final approval.'}',
      hint: 'Comment',
      confirmLabel: 'Approve',
      required: false,
    );
    if (comment == null || !mounted) return;
    await _step(
      () => _fetchApi.approvePo(po.id, comment: comment),
      success: finalStage
          ? 'PO ${po.poNumber} approved'
          : 'PO ${po.poNumber} sent to the CEO',
    );
  }

  Future<void> _rejectPo(PoOrderBookSummary po) async {
    if (!await ensurePermission(
          context,
          PermissionCodes.poRejectCodeFor(po.status),
        ) ||
        !mounted)
      return;
    final reason = await promptPoReason(
      context,
      title: 'Reject PO ${po.poNumber}',
      message: 'The merchant can correct it and submit it again.',
      confirmLabel: 'Reject',
      destructive: true,
    );
    if (reason == null || !mounted) return;
    await _step(
      () => _fetchApi.rejectPo(po.id, reason),
      success: 'PO ${po.poNumber} rejected',
    );
  }

  Future<void> _cancelDraftPo(PoOrderBookSummary po) async {
    if (!await ensurePermission(context, PermissionCodes.obEditPo) || !mounted)
      return;
    final reason = await promptPoReason(
      context,
      title: 'Cancel PO ${po.poNumber}',
      message:
          'The PO is kept on record as Cancelled and its PO number becomes free again.',
      confirmLabel: 'Cancel PO',
      required: false,
      destructive: true,
    );
    if (reason == null || !mounted) return;
    await _step(
      () => _fetchApi.cancelPo(po.id, reason: reason),
      success: 'PO ${po.poNumber} cancelled',
    );
  }

  Future<void> _requestChange(PoOrderBookSummary po) async {
    if (!await ensurePermission(context, PermissionCodes.obEditPo) || !mounted)
      return;
    final cr = await showPoEditRequestDialog(context, po.toPoOrderBook());
    if (cr == null || !mounted) return;
    if (cr.warnings.isNotEmpty) _toast(cr.warnings.join(' '));
    await _step(
      () async {},
      success: cr.warnings.isEmpty ? 'Edit request sent to Audit' : null,
    );
  }

  Future<void> _reviewChange(PoOrderBookSummary po) async {
    List<PoChangeRequest> requests;
    try {
      requests = await _fetchApi.fetchPoChangeRequests(po.id);
    } catch (e) {
      if (mounted) _toast(poErrorMessage(e));
      return;
    }
    if (!mounted) return;
    final pending = requests
        .where((r) => r.status == PoChangeRequestStatus.pending)
        .firstOrNull;
    if (pending == null) {
      _toast('No pending edit request on this PO');
      return;
    }
    final decision = await showPoChangeRequestDecisionDialog(
      context,
      pending,
      poNumber: po.poNumber,
    );
    if (decision == null || !mounted) return;
    await _step(
      () => decision.approve
          ? _fetchApi.approvePoChangeRequest(
              pending.id,
              comment: decision.comment,
            )
          : _fetchApi.rejectPoChangeRequest(pending.id, decision.comment),
      success: decision.approve
          ? 'Edit request approved'
          : 'Edit request rejected',
    );
  }

  Future<void> _editOrder() async {
    if (!await ensurePermission(context, PermissionCodes.obEditOrder) ||
        !mounted) {
      return;
    }
    context.go('/dev/order-book/new-order?id=${widget.orderId}');
  }

  /// Deletes one whole PO block (DELETE /po-orderbook/:id) after a
  /// confirmation, then reloads so the remaining POs renumber themselves.
  Future<void> _deletePo(PoOrderBookSummary po, int index) async {
    if (!await ensurePermission(context, PermissionCodes.obDeletePo) ||
        !mounted) {
      return;
    }
    final label = po.poNumber.isEmpty
        ? '#PO-${(index + 1).toString().padLeft(2, '0')}'
        : po.poNumber;

    final confirmed = await showConfirmationPopup(
      context,
      message:
          'Are you sure you want to delete $label?\n'
          'This removes the PO and its whole size breakdown.',
    );

    if (confirmed != true || !mounted) return;

    try {
      await _fetchApi.deletePoOrderBook(po.id, version: po.version);
      if (!mounted) return;
      _toast('$label deleted');
      await _loadDetails();
    } on VersionConflictException catch (e) {
      if (!mounted) return;
      await showVersionConflictPopup(context, e);
      if (!mounted) return;
      await _loadDetails();
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to delete $label: $e');
    }
  }
//here
  /// Clean file name from a storage URL.
  /// "…/o/uploads%2F3_d1_PO-278.pdf?alt=media&token=x" → "3_d1_PO-278.pdf"
  String _nameFromUrl(String url) {
    if (url.isEmpty) return '';
    final uri = Uri.tryParse(url);
    var path = (uri != null && uri.pathSegments.isNotEmpty)
        ? uri.pathSegments.last // already decodes %2F
        : url.split('?').first;
    try {
      path = Uri.decodeFull(path);
    } catch (_) {}
    return path.split('/').last;
  }

  String _extOf(String name) {
    final n = name.toLowerCase().split('?').first.split('#').first;
    final dot = n.lastIndexOf('.');
    return dot < 0 ? '' : n.substring(dot + 1);
  }

  PoFileInfo _fileInfo(String url, String fallback) {
  final isContractSlot = fallback.toLowerCase().contains('contract');

  final realName = _nameFromUrl(url);
  final ext = _extOf(realName);

  return PoFileInfo(
    // Real name when the URL has an extension, otherwise a plain slot name.
    // No fake ".xlsx" or ".pdf" is added any more.
    fileName: ext.isNotEmpty
        ? realName
        : (isContractSlot ? 'Sales Contract' : 'PO Sheet'),
    fileSizeLabel: '',
    fileType: poFileTypeFromExt(ext), // unknown if no extension
    defaultType: isContractSlot ? PoFileType.pdf : PoFileType.xlsx,
    onView: url.isEmpty
        ? null
        : () => showAttachmentViewer(context, url: url, title: fallback),
    url: url,
  );
}

  String _countLabel(List<String> values, String singular) => values.isEmpty
      ? '—'
      : '${values.length} ${values.length == 1 ? singular : '${singular}s'}';

  String _formatDate(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return value.isEmpty ? '—' : value;
    return '${date.day.toString().padLeft(2, '0')} ${_month(date.month)} ${date.year}';
  }

  String _month(int month) => const [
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
  ][month - 1];

  // Any garment colour name (Lavender, Pink, Navy Blue, Lt Grey, ...) —
  // see colourSwatchFor.
  Color _colourFor(String name) => colourSwatchFor(name);
}

class _ErrorView extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _ErrorView({required this.error, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Failed to load order details'),
        const SizedBox(height: 8),
        Text(error, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

class _TopBar extends StatelessWidget {
  final VoidCallback? onPrintTap;
  final VoidCallback? onEditTap;
  final VoidCallback? onNotificationTap;
  final VoidCallback? onChatTap;

  const _TopBar({
    this.onPrintTap,
    this.onEditTap,
    this.onNotificationTap,
    this.onChatTap,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final buttonHeight = isLaptop ? 32.0 : 40.0;
    final buttonRadius = isLaptop ? 4.0 : 6.0;
    final buttonPadding = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
        : const EdgeInsets.symmetric(horizontal: 20, vertical: 10);
    final buttonFontSize = isLaptop ? 12.0 : 16.0;
    final iconSize = isLaptop ? 14.0 : 20.0;
    final printWidth = isLaptop ? 78.0 : 104.0;
    final editWidth = isLaptop ? 74.0 : 100.0;

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: isLaptop ? 12 : 16,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderTitle(title: 'Order Book Details'),
              SizedBox(height: 4),
              Breadcrumb(
                crumbs: ['Dashboard', 'Order Book', 'View details'],
                routes: ['/dev/dashboard', '/dev/order-book',null],
              ),
            ],
          ),
          Wrap(
            spacing: isLaptop ? 8 : 10,
            runSpacing: isLaptop ? 8 : 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // ── Print — outlined ──
              SecondaryButton(
                label: 'Print',
                icon: Icons.print_outlined,
                iconLeading: true,
                iconSize: iconSize,
                width: printWidth,
                height: buttonHeight,
                borderRadius: buttonRadius,
                borderWidth: 1,
                borderColor: const Color(0x66191919),
                backgroundColor: Colors.transparent,
                textColor: const Color(0xFF3E3E3E),
                padding: buttonPadding,
                fontSize: buttonFontSize,
                fontWeight: FontWeight.w500,
                expandForText: true,
                onPressed: onPrintTap,
              ),
              PrimaryButton(
                label: 'Edit',
                iconWidget: Image.asset(
                  'assets/icons/edit.png',
                  width: iconSize,
                  height: iconSize,
                  fit: BoxFit.contain,
                  color: Colors.white,
                  colorBlendMode: BlendMode.srcIn,
                ),
                iconLeading: true,
                width: editWidth,
                height: buttonHeight,
                borderRadius: buttonRadius,
                backgroundColor: const Color(0xFF2084FF),
                padding: buttonPadding,
                fontSize: buttonFontSize,
                fontWeight: FontWeight.w500,
                expandForText: true,
                onPressed: onEditTap,
              ),

              NotificationIconButton(onTap: onNotificationTap),
              ChatIconButton(onTap: onChatTap),
            ],
          ),
        ],
      ),
    );
  }
}
