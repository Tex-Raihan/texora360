import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../model/permission/permission_codes.dart';
import '../../../model/po_order_book/po_change_request_model.dart';
import '../../../model/status/statusmap.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/breadcrumb.dart';
import '../../../widgets/header_title.dart';
import '../../../widgets/page_layout.dart';
import '../../../widgets/permission_guard.dart';
import '../../../widgets/po_workflow_widgets.dart';
import '../../../widgets/live_refresh.dart';

/// Audit's queue for the Order Book PO approval flow: every PO submitted
/// for approval, and every edit request (qty / PO FOB / PO number /
/// cancellation) on an approved PO, oldest first
/// (GET /po-orderbook/approvals). Audit approves or rejects each here; a
/// rejection needs a reason.
class PoApprovalsPage extends StatefulWidget {
  const PoApprovalsPage({super.key});

  @override
  State<PoApprovalsPage> createState() => _PoApprovalsPageState();
}

class _PoApprovalsPageState extends State<PoApprovalsPage>
    with LiveRefresh<PoApprovalsPage> {
  final _api = FetchApi();
  PoApprovalQueue _queue = const PoApprovalQueue();
  bool _loading = true;

  /// The queue has loaded at least once: a reload after that (a live
  /// refresh, #1464) keeps it on screen instead of a spinner.
  bool _loadedOnce = false;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
    // Live (#1464): reload when these change on the server, or after a
    // reconnect.
    listenLive(resources: const {'poorderbook'}, onChange: _load);
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    // A live refresh (#1464) happens behind the queue: no spinner, and a
    // failure keeps it on screen (the next change retries).
    final quiet = liveRefreshing && _loadedOnce && _error == null;
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final q = await _api.fetchPoApprovals();
      if (!mounted) return;
      setState(() {
        _queue = q;
        _loading = false;
        _loadedOnce = true;
      });
    } catch (e) {
      if (!mounted || quiet) return;
      setState(() {
        _error = poErrorMessage(
          e,
          fallback: 'Could not load the approval queue',
        );
        _loading = false;
      });
    }
  }

  void _toast(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _run(
    String key,
    Future<void> Function() action,
    String success,
  ) async {
    setState(() => _busy.add(key));
    try {
      await action();
      if (!mounted) return;
      _toast(success);
      await _load();
    } catch (e) {
      if (mounted) _toast(poErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  Future<void> _approvePo(PoApprovalRow r) async {
    if (!await ensurePermission(
          context,
          PermissionCodes.poApproveCodeFor(r.po.status),
        ) ||
        !mounted) {
      return;
    }
    final finalStage = r.po.status == PoStatus.pendingCeo;
    final comment = await promptPoReason(
      context,
      title: 'Approve PO ${r.po.poNumber}',
      message:
          'PO Qty ${poQtyText(r.po.poQty)} × FOB ${poMoney(r.po.poFob, decimals: 4)} = ${poMoney(r.po.poValue)}\n'
          '${finalStage ? 'Its qty then counts towards the cost sheet and capacity.' : 'It then goes to the CEO for final approval.'}',
      hint: 'Comment',
      confirmLabel: 'Approve',
      required: false,
    );
    if (comment == null) return;
    await _run(
      'po${r.po.id}',
      () => _api.approvePo(r.po.id, comment: comment),
      finalStage
          ? 'PO ${r.po.poNumber} approved'
          : 'PO ${r.po.poNumber} sent to the CEO',
    );
  }

  Future<void> _rejectPo(PoApprovalRow r) async {
    if (!await ensurePermission(
          context,
          PermissionCodes.poRejectCodeFor(r.po.status),
        ) ||
        !mounted) {
      return;
    }
    final reason = await promptPoReason(
      context,
      title: 'Reject PO ${r.po.poNumber}',
      message: 'The merchant can correct it and submit it again.',
      confirmLabel: 'Reject',
      destructive: true,
    );
    if (reason == null) return;
    await _run(
      'po${r.po.id}',
      () => _api.rejectPo(r.po.id, reason),
      'PO ${r.po.poNumber} rejected',
    );
  }

  Future<void> _decide(PoChangeRequest cr) async {
    final decision = await showPoChangeRequestDecisionDialog(context, cr);
    if (decision == null || !mounted) return;
    final code = decision.approve
        ? PermissionCodes.poAuditApprove
        : PermissionCodes.poAuditReject;
    if (!await ensurePermission(context, code) || !mounted) return;
    await _run(
      'cr${cr.id}',
      () => decision.approve
          ? _api.approvePoChangeRequest(cr.id, comment: decision.comment)
          : _api.rejectPoChangeRequest(cr.id, decision.comment),
      decision.approve ? 'Edit request approved' : 'Edit request rejected',
    );
  }

  void _openOrder(int orderBookId) => context.push(
    '/dev/order-book/details?scope=approval',
    extra: orderBookId,
  );

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      content: SafeArea(
        child: DefaultTabController(
          length: 2,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          HeaderTitle(title: 'PO Approvals'),
                          SizedBox(height: 4),
                          Breadcrumb(
                            crumbs: ['Dashboard', 'Order Book', 'PO Approvals'],
                            routes: ['/dev/dashboard', '/dev/order-book'],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh',
                      onPressed: _loading ? null : _load,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    Tab(text: 'Pending POs (${_queue.pos.length})'),
                    Tab(
                      text: 'Edit Requests (${_queue.changeRequests.length})',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null
                      ? Center(child: Text(_error!))
                      : TabBarView(
                          children: [_pendingPos(), _changeRequests()],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          offset: Offset(0, 1),
          blurRadius: 4,
        ),
      ],
    ),
    child: child,
  );

  Widget _kv(String k, String v, {bool strong = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(k, style: AppTextStyles.subText),
      Text(
        v,
        style: AppTextStyles.tableData.copyWith(
          fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
          color: strong ? const Color(0xFF004BC4) : null,
        ),
      ),
    ],
  );

  Widget _pendingPos() {
    if (_queue.pos.isEmpty) {
      return const Center(child: Text('No POs waiting for approval'));
    }
    return ListView(
      children: [
        for (final r in _queue.pos)
          _card(
            child: Wrap(
              spacing: 28,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _kv('PO Number', r.po.poNumber),
                _kv(
                  'Order',
                  r.orderNo.isEmpty ? '#${r.po.orderBookId}' : r.orderNo,
                ),
                _kv('Buyer / Style', '${r.po.buyerName} / ${r.styleNum}'),
                _kv('Merchant', r.merchant.isEmpty ? '—' : r.merchant),
                _kv('Submitted', poDateTime(r.po.workflow.submittedAt)),
                _kv('PO Qty', poQtyText(r.po.poQty)),
                _kv('PO FOB', poMoney(r.po.poFob, decimals: 4)),
                _kv(
                  'Style FOB',
                  r.styleFob == 0 ? '—' : poMoney(r.styleFob, decimals: 4),
                ),
                _kv('PO Value', poMoney(r.po.poValue), strong: true),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => _openOrder(r.po.orderBookId),
                      child: const Text('Open order'),
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          showPoActivityDialog(context, r.po.toPoOrderBook()),
                      child: const Text('Activity'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFB91C1C),
                      ),
                      onPressed: _busy.contains('po${r.po.id}')
                          ? null
                          : () => _rejectPo(r),
                      child: const Text('Reject'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF15803D),
                      ),
                      onPressed: _busy.contains('po${r.po.id}')
                          ? null
                          : () => _approvePo(r),
                      child: const Text('Approve'),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _changeRequests() {
    if (_queue.changeRequests.isEmpty) {
      return const Center(child: Text('No edit requests waiting for approval'));
    }
    return ListView(
      children: [
        for (final cr in _queue.changeRequests)
          _card(
            child: Wrap(
              spacing: 28,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _kv('PO Number', cr.poNumber),
                _kv(
                  'Order',
                  cr.orderNo.isEmpty ? '#${cr.orderBookId}' : cr.orderNo,
                ),
                _kv('Buyer / Style', '${cr.buyerName} / ${cr.styleNum}'),
                _kv(
                  'Requested by',
                  '${cr.requestedByName} · ${poDateTime(cr.requestedAt)}',
                ),
                _kv('Change', cr.summary, strong: true),
                if (cr.reason.isNotEmpty) _kv('Reason', cr.reason),
                if (cr.warnings.isNotEmpty)
                  Text(
                    cr.warnings.join(' '),
                    style: AppTextStyles.subText.copyWith(
                      color: const Color(0xFFB45309),
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => _openOrder(cr.orderBookId),
                      child: const Text('Open order'),
                    ),
                    FilledButton(
                      onPressed: _busy.contains('cr${cr.id}')
                          ? null
                          : () => _decide(cr),
                      child: const Text('Review'),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
