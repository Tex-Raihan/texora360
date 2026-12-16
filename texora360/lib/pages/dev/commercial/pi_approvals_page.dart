import 'package:flutter/material.dart';
import 'package:texora360/pages/dev/commercial/supplier_pi_dialog.dart';
import 'package:texora360/pages/dev/merchandiser/booking_workflow_widgets.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/po_workflow_widgets.dart';

/// The suppliers' PIs waiting for the signed-in approver, oldest first
/// (backend2 GET /supplier-pis/approvals): Audit's, then the CEO's. A return
/// needs a reason.
class PiApprovalsPage extends StatefulWidget {
  final FetchApi? api;

  const PiApprovalsPage({super.key, this.api});

  @override
  State<PiApprovalsPage> createState() => _PiApprovalsPageState();
}

class _PiApprovalsPageState extends State<PiApprovalsPage> {
  late final FetchApi _api = widget.api ?? FetchApi();
  List<Map<String, dynamic>>? _pis;
  Object? _error;

  /// A decision is being made.
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _pis = null;
      _error = null;
    });
    try {
      final pis = await _api.fetchPiApprovals();
      if (mounted) setState(() => _pis = pis);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Runs [action], and loads the queue again when it says so.
  Future<void> _run(Future<bool> Function() action) async {
    setState(() => _busy = true);
    final changed = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (changed) await _load();
  }

  @override
  Widget build(BuildContext context) => PageLayout(
    content: SafeArea(
      child: Padding(
        padding: Responsive.pagePadding(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HeaderTitle(title: 'PI Approvals'),
                      Breadcrumb(crumbs: ['Dashboard', 'PI Approvals']),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _busy ? null : _load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: switch (_pis) {
                null => BookingLoadState(error: _error, onRetry: _load),
                [] => const Center(
                  child: Text('No PIs waiting for your approval'),
                ),
                final pis => ListView(
                  children: [for (final pi in pis) _card(pi)],
                ),
              },
            ),
          ],
        ),
      ),
    ),
  );

  Widget _card(Map<String, dynamic> pi) {
    final lines = (pi['lines'] as List).cast<Map<String, dynamic>>();
    final warnings = supplierPiWarnings(pi);
    bool has(String key) => '${pi[key] ?? ''}'.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 28,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _field('PI Number', '${pi['piNumber']}'),
              _field('Supplier', '${pi['supplierName']}'),
              _field(
                'Buyer',
                lines.map((l) => '${l['buyer']}').toSet().join(', '),
              ),
              _field('Items', '${lines.length}'),
              _field(
                'Total PI value',
                formatBookingMoney(
                  (pi['totalValue'] as num).toDouble(),
                  '${pi['currency']}',
                ),
              ),
              _field(
                'Submitted',
                poDateTime(DateTime.tryParse('${pi['submittedAt']}')),
              ),
              _field('Stage', '${pi['status']}'),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => showSupplierPiDialog(
                              context,
                              _api,
                              (pi['id'] as num).toInt(),
                            ),
                          ),
                    child: const Text('View details'),
                  ),
                  if (has('returnPath'))
                    OutlinedButton(
                      style: supplierPiReturnStyle,
                      onPressed: _busy ? null : () => _decide(pi, false),
                      child: const Text('Return'),
                    ),
                  if (has('approvePath'))
                    FilledButton(
                      style: supplierPiApproveStyle,
                      onPressed: _busy ? null : () => _decide(pi, true),
                      child: const Text('Approve'),
                    ),
                ],
              ),
            ],
          ),
          if (warnings.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              warnings.join('  ·  '),
              style: AppTextStyles.tableData.copyWith(
                color: const Color(0xFFB42318),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _decide(Map<String, dynamic> pi, bool approve) =>
      _run(() => decideSupplierPi(context, _api, pi, approve: approve));

  Widget _field(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: AppTextStyles.fieldLabel),
      const SizedBox(height: 2),
      Text(
        value,
        style: AppTextStyles.tableData.copyWith(fontWeight: FontWeight.w600),
      ),
    ],
  );
}
