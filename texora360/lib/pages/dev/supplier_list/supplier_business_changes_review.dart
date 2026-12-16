import 'package:flutter/material.dart';

import '../../../model/supplier/supplier_business_change_model.dart';
import '../../../services/fetchapi.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/ceo_decision_widgets.dart';
import '../../../widgets/supplier_business_config_section.dart';

/// Supplier Details' "Pending Business Configuration Changes": the changes a
/// supplier asked for from its portal Profile that still wait on Source,
/// Audit or the CEO. Each user ticks the ones waiting on their own step and
/// approves or rejects them (a reason is required, and the supplier sees
/// it). The CEO's approval writes the live rows; until then bids keep
/// matching the approved ones. [onReviewed] reloads the page.
class SupplierBusinessChangesReview extends StatefulWidget {
  final FetchApi api;
  final int supplierId;

  /// Every change of the supplier, newest first; only open ones are listed.
  final List<SupplierBusinessConfigChange> changes;

  /// The signed-in user's role ("Source", "Audit", "CEO", "ADMIN"…).
  final String role;

  final Future<void> Function() onReviewed;

  const SupplierBusinessChangesReview({
    super.key,
    required this.api,
    required this.supplierId,
    required this.changes,
    required this.role,
    required this.onReviewed,
  });

  @override
  State<SupplierBusinessChangesReview> createState() =>
      _SupplierBusinessChangesReviewState();
}

class _SupplierBusinessChangesReviewState
    extends State<SupplierBusinessChangesReview> {
  final Set<int> _selected = {};
  bool _busy = false;

  List<SupplierBusinessConfigChange> get _open => [
    for (final c in widget.changes.reversed)
      if (c.isOpen) c,
  ];

  bool _isRole(String role) =>
      widget.role.trim().toLowerCase() == role.toLowerCase();

  /// Whether this user takes [change]'s current step (ADMIN takes any).
  bool _canAct(SupplierBusinessConfigChange change) =>
      _isRole('ADMIN') || _isRole(change.waitingOn);

  @override
  void didUpdateWidget(covariant SupplierBusinessChangesReview oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Drop picks that are no longer open or no longer this user's step.
    final actionable = {
      for (final c in _open)
        if (_canAct(c)) c.id,
    };
    _selected.retainAll(actionable);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _review({required bool approve}) async {
    if (_selected.isEmpty || _busy) return;
    var comment = '';
    if (!approve) {
      final reason = await showCeoReasonDialog(context);
      if (reason == null || !mounted) return;
      comment = reason.trim();
      if (comment.isEmpty) {
        _toast('Add a reason for the supplier to reject the change.');
        return;
      }
    }
    setState(() => _busy = true);
    try {
      final count = _selected.length;
      await widget.api.reviewSupplierBusinessConfigChanges(
        widget.supplierId,
        _selected.toList(),
        approve: approve,
        comment: comment,
      );
      if (!mounted) return;
      _selected.clear();
      _toast(
        approve
            ? '$count change${count == 1 ? '' : 's'} approved'
            : '$count change${count == 1 ? '' : 's'} rejected — the supplier '
                  'will see the reason',
      );
      await widget.onReviewed();
    } catch (e) {
      if (mounted) {
        _toast(e is BuyerApiException ? e.message : 'Failed: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    if (open.isEmpty) return const SizedBox.shrink();
    final actionable = [
      for (final c in open)
        if (_canAct(c)) c,
    ];
    final allPicked =
        actionable.isNotEmpty &&
        actionable.every((c) => _selected.contains(c.id));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFFE0A3)),
        boxShadow: const [
          BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.pending_actions, size: 22, color: Color(0xFFB26A00)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Pending Business Configuration Changes (${open.length})',
                  style: const TextStyle(
                    color: Color(0xFF2F2F2F),
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              SecondaryButton(
                label: 'Reject selected',
                outlined: true,
                borderColor: Colors.red,
                textColor: Colors.red,
                onPressed: _selected.isEmpty || _busy
                    ? null
                    : () => _review(approve: false),
              ),
              const SizedBox(width: 8),
              PrimaryButton(
                label: _busy ? 'Saving…' : 'Approve selected',
                onPressed: _selected.isEmpty || _busy
                    ? null
                    : () => _review(approve: true),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Requested by the supplier from its portal. Bids keep using the '
            'approved configuration until the CEO approves a change.',
            style: TextStyle(color: Color(0xFF6B7280), fontSize: 12),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Table(
              border: const TableBorder(
                top: BorderSide(color: Color(0x0D000000)),
                left: BorderSide(color: Color(0x0D000000)),
                right: BorderSide(color: Color(0x0D000000)),
                bottom: BorderSide(color: Color(0x0D000000)),
                horizontalInside: BorderSide(color: Color(0x0D000000)),
                verticalInside: BorderSide(color: Color(0x0D000000)),
              ),
              columnWidths: const {
                0: FixedColumnWidth(48),
                1: FlexColumnWidth(.8),
                2: FlexColumnWidth(4),
                3: FlexColumnWidth(1.8),
                4: FlexColumnWidth(1.4),
              },
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(
                  decoration: const BoxDecoration(color: Color(0xFFF8F9FB)),
                  children: [
                    Checkbox(
                      value: allPicked,
                      onChanged: actionable.isEmpty || _busy
                          ? null
                          : (v) => setState(() {
                              if (v == true) {
                                _selected.addAll(actionable.map((c) => c.id));
                              } else {
                                _selected.clear();
                              }
                            }),
                    ),
                    const _Head('Change'),
                    const _Head('Before → After'),
                    const _Head('Requested'),
                    const _Head('Stage'),
                  ],
                ),
                for (final c in open) _row(c),
              ],
            ),
          ),
        ],
      ),
    );
  }

  TableRow _row(SupplierBusinessConfigChange c) {
    final canAct = _canAct(c);
    final before = c.before;
    final String detail;
    switch (c.action) {
      case supplierBusinessChangeEdit:
        detail =
            '${before == null ? '—' : supplierBusinessConfigSummary(before)}\n'
            '→ ${supplierBusinessConfigSummary(c.proposed)}';
      case supplierBusinessChangeDelete:
        detail = 'Remove: ${supplierBusinessConfigSummary(c.proposed)}';
      default:
        detail = 'New: ${supplierBusinessConfigSummary(c.proposed)}';
    }
    return TableRow(
      children: [
        Tooltip(
          message: canAct ? '' : 'Waiting on ${c.waitingOn}',
          child: Checkbox(
            value: _selected.contains(c.id),
            onChanged: !canAct || _busy
                ? null
                : (v) => setState(() {
                    if (v == true) {
                      _selected.add(c.id);
                    } else {
                      _selected.remove(c.id);
                    }
                  }),
          ),
        ),
        _Text(c.actionLabel),
        _Text(detail, align: TextAlign.left),
        _Text(
          '${c.requestedByName.isEmpty ? 'Supplier' : c.requestedByName}\n'
          '${supplierBusinessDateTime(c.requestedAt)}',
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Center(child: SupplierBusinessStatusPill(c.statusLabel)),
        ),
      ],
    );
  }
}

class _Head extends StatelessWidget {
  final String value;
  const _Head(this.value);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
    child: Text(
      value,
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: Color(0xFF2F2F2F),
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

class _Text extends StatelessWidget {
  final String value;
  final TextAlign align;
  const _Text(this.value, {this.align = TextAlign.center});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
    child: Text(
      value,
      textAlign: align,
      style: const TextStyle(fontSize: 12, color: Color(0xFF3E3E3E)),
    ),
  );
}
