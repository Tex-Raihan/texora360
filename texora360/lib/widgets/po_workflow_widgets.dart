import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../model/po_order_book/po_change_request_model.dart';
import '../model/po_order_book/po_order_book_model.dart';
import '../model/status/statusmap.dart';
import '../services/fetchapi.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'attachment_viewer.dart';
import 'costing_activity_widget.dart';

// ===========================================================================
// Formatting
// ===========================================================================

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

/// "15 Oct 2026, 03:38 PM" in local time, or '—'.
String poDateTime(DateTime? t) {
  if (t == null) return '—';
  final l = t.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  final mm = l.minute.toString().padLeft(2, '0');
  return '${l.day.toString().padLeft(2, '0')} ${_months[l.month - 1]} ${l.year}, '
      '${h.toString().padLeft(2, '0')}:$mm ${l.hour < 12 ? 'AM' : 'PM'}';
}

/// "$1,234.50" — PO FOB / value.
String poMoney(num v, {int decimals = 2}) {
  final fixed = v.toStringAsFixed(decimals);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '\$$whole${parts.length > 1 ? '.${parts[1]}' : ''}';
}

/// "12,000" — PO qty.
String poQtyText(int v) =>
    v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

// ===========================================================================
// Status pill
// ===========================================================================

/// Background / text colour of a [PoStatus].
({Color bg, Color fg}) poStatusColors(String status) =>
    switch (PoStatus.normalize(status)) {
      PoStatus.draft => (
        bg: const Color(0xFFF3F4F6),
        fg: const Color(0xFF4B5563),
      ),
      PoStatus.pendingApproval => (
        bg: const Color(0xFFFFF7E6),
        fg: const Color(0xFFB45309),
      ),
      PoStatus.pendingCeo => (
        bg: const Color(0xFFF3E8FF),
        fg: const Color(0xFF7E22CE),
      ),
      PoStatus.approved => (
        bg: const Color(0x1A22BB33),
        fg: const Color(0xFF15803D),
      ),
      PoStatus.rejected => (
        bg: const Color(0xFFFEE2E2),
        fg: const Color(0xFFB91C1C),
      ),
      PoStatus.editRequested => (
        bg: const Color(0xFFE9F3FF),
        fg: const Color(0xFF1D4ED8),
      ),
      PoStatus.superseded => (
        bg: const Color(0xFFF3F4F6),
        fg: const Color(0xFF6B7280),
      ),
      PoStatus.cancelled => (
        bg: const Color(0xFFF3F4F6),
        fg: const Color(0xFF9CA3AF),
      ),
      _ => (bg: const Color(0xFFF3F4F6), fg: const Color(0xFF4B5563)),
    };

/// The solid accent colour the PO section header pill uses for a status.
Color poStatusAccent(String status) => switch (PoStatus.normalize(status)) {
  PoStatus.draft => const Color(0xFF6B7280),
  PoStatus.pendingApproval => const Color(0xFFF59E0B),
  PoStatus.pendingCeo => const Color(0xFFA855F7),
  PoStatus.approved => const Color(0xFF35BD73),
  PoStatus.rejected => const Color(0xFFEF4444),
  PoStatus.editRequested => const Color(0xFF2084FF),
  _ => const Color(0xFF9CA3AF),
};

class PoStatusPill extends StatelessWidget {
  final String status;
  final double fontSize;
  const PoStatusPill({super.key, required this.status, this.fontSize = 11});

  @override
  Widget build(BuildContext context) {
    final c = poStatusColors(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        PoStatus.label(status),
        style: AppTextStyles.badgeText.copyWith(
          color: c.fg,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ===========================================================================
// Errors
// ===========================================================================

/// The message to show for a failed PO request. A duplicate PO names the PO
/// already holding the number and who created it.
String poErrorMessage(
  Object error, {
  String fallback = 'Something went wrong',
}) {
  if (error is PoOrderBookApiException) {
    final dup = error.duplicate;
    if (dup != null) {
      return 'PO ${dup.poNumber} already exists ${dup.where} '
          '(${PoStatus.label(dup.status)}). Duplicate POs are not allowed.';
    }
    return error.message;
  }
  return fallback;
}

/// Shows a duplicate-PO list (from the check endpoint or AI Extract).
Future<void> showDuplicatePosDialog(
  BuildContext context,
  Map<String, DuplicatePoInfo> duplicates,
) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Duplicate PO', style: AppTextStyles.pageTitle),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'These PO numbers already exist for this buyer and can\'t be added again:',
              style: AppTextStyles.tableData,
            ),
            const SizedBox(height: 12),
            for (final d in duplicates.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.block, size: 16, color: Color(0xFFB91C1C)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'PO ${d.key} ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            TextSpan(
                              text:
                                  '${d.value.where} · ${PoStatus.label(d.value.status)}',
                            ),
                          ],
                        ),
                        style: AppTextStyles.tableData,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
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

// ===========================================================================
// Prompts
// ===========================================================================

/// Asks for a comment / reason. Returns null on cancel; with [required] the
/// confirm button stays disabled until something is typed.
Future<String?> promptPoReason(
  BuildContext context, {
  required String title,
  String message = '',
  String hint = 'Reason',
  String confirmLabel = 'Confirm',
  bool required = true,
  bool destructive = false,
}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final ok = !required || controller.text.trim().isNotEmpty;
        return AlertDialog(
          title: Text(title, style: AppTextStyles.pageTitle),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.isNotEmpty) ...[
                  Text(message, style: AppTextStyles.tableData),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: controller,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 4,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: required
                        ? '$hint (required)'
                        : '$hint (optional)',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: destructive
                  ? FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                    )
                  : null,
              onPressed: ok
                  ? () => Navigator.of(ctx).pop(controller.text.trim())
                  : null,
              child: Text(confirmLabel),
            ),
          ],
        );
      },
    ),
  );
}

// ===========================================================================
// Edit request
// ===========================================================================

/// The edit-request form for an Approved PO: a new PO number, qty breakdown
/// or PO FOB — or a cancellation — sent to Audit. Ship date, PCD,
/// destination and attachments aren't here: they're edited on the PO
/// directly. Returns the created request, or null when dismissed.
Future<PoChangeRequest?> showPoEditRequestDialog(
  BuildContext context,
  PoOrderBook po,
) {
  return showDialog<PoChangeRequest>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PoEditRequestDialog(po: po),
  );
}

class _PoEditRequestDialog extends StatefulWidget {
  final PoOrderBook po;
  const _PoEditRequestDialog({required this.po});

  @override
  State<_PoEditRequestDialog> createState() => _PoEditRequestDialogState();
}

class _PoEditRequestDialogState extends State<_PoEditRequestDialog> {
  late final _poNumber = TextEditingController(text: widget.po.poNumber);
  late final _fob = TextEditingController(text: _num(widget.po.poFob));
  final _reason = TextEditingController();
  late final List<PoOrderBookMatrixEntry> _entries = List.of(widget.po.matrix);
  late final List<TextEditingController> _qty = [
    for (final e in _entries)
      TextEditingController(text: '${e.size.isEmpty ? e.orderQty : e.qty}'),
  ];
  bool _cancel = false;
  bool _saving = false;
  String? _error;

  static String _num(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : '$v';

  @override
  void dispose() {
    _poNumber.dispose();
    _fob.dispose();
    _reason.dispose();
    for (final c in _qty) {
      c.dispose();
    }
    super.dispose();
  }

  /// The edited matrix: a sized entry's qty from its cell, and each colour
  /// row's order qty as the sum of its sizes (or its own cell when the row
  /// has no sizes).
  List<PoOrderBookMatrixEntry> _matrix() {
    final rowTotals = <String, int>{};
    for (var i = 0; i < _entries.length; i++) {
      final v = int.tryParse(_qty[i].text.trim()) ?? 0;
      rowTotals.update(_entries[i].rowKey, (t) => t + v, ifAbsent: () => v);
    }
    return [
      for (var i = 0; i < _entries.length; i++)
        _entries[i].copyWith(
          qty: int.tryParse(_qty[i].text.trim()) ?? 0,
          orderQty: rowTotals[_entries[i].rowKey] ?? 0,
        ),
    ];
  }

  bool get _matrixChanged {
    for (var i = 0; i < _entries.length; i++) {
      final was = _entries[i].size.isEmpty
          ? _entries[i].orderQty
          : _entries[i].qty;
      if ((int.tryParse(_qty[i].text.trim()) ?? 0) != was) return true;
    }
    return false;
  }

  Future<void> _submit() async {
    final api = FetchApi();
    final reason = _reason.text.trim();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      PoChangeRequest cr;
      if (_cancel) {
        if (reason.isEmpty) {
          throw PoOrderBookApiException(
            422,
            'Say why the PO is being cancelled',
          );
        }
        cr = await api.createPoChangeRequest(
          widget.po.id,
          cancel: true,
          reason: reason,
        );
      } else {
        final number = _poNumber.text.trim();
        final fob = double.tryParse(_fob.text.trim());
        if (fob == null || fob <= 0) {
          throw PoOrderBookApiException(422, 'Enter a PO FOB above 0');
        }
        cr = await api.createPoChangeRequest(
          widget.po.id,
          poNumber: number != widget.po.poNumber ? number : null,
          poFob: fob != widget.po.poFob ? fob : null,
          matrix: _matrixChanged ? _matrix() : null,
          reason: reason,
        );
      }
      if (mounted) Navigator.of(context).pop(cr);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = poErrorMessage(e, fallback: 'Could not send the edit request');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final po = widget.po;
    final matrix = _matrix();
    final newQty = () {
      final seen = <String>{};
      var t = 0;
      for (final e in matrix) {
        if (seen.add(e.rowKey)) t += e.orderQty;
      }
      return t;
    }();
    final fob = double.tryParse(_fob.text.trim()) ?? 0;
    final decimal = [
      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,4}')),
    ];

    return AlertDialog(
      title: Text(
        'Request PO change — ${po.poNumber}',
        style: AppTextStyles.pageTitle,
      ),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Qty, PO FOB, PO number and cancellation need Audit approval. '
                'Until then the PO keeps its approved figures. '
                'Ship date, PCD, destination and attachments can be edited on the PO directly.',
                style: AppTextStyles.subText,
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _cancel,
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _cancel = v ?? false),
                title: const Text('Cancel this PO'),
                subtitle: const Text(
                  'Releases its qty from the cost sheet and capacity once approved',
                ),
              ),
              if (!_cancel) ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _poNumber,
                        enabled: !_saving,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'PO Number',
                          helperText:
                              'A new number creates a new PO; the old one is kept as Superseded',
                          helperMaxLines: 2,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 160,
                      child: TextField(
                        controller: _fob,
                        enabled: !_saving,
                        inputFormatters: decimal,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'PO FOB (\$)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Qty breakdown', style: AppTextStyles.fieldLabel),
                const SizedBox(height: 8),
                Table(
                  columnWidths: const {
                    0: FlexColumnWidth(2),
                    1: FlexColumnWidth(1),
                    2: FixedColumnWidth(120),
                  },
                  border: TableBorder.all(color: AppColors.border),
                  children: [
                    TableRow(
                      decoration: const BoxDecoration(
                        color: AppColors.tableHeaderBg,
                      ),
                      children: [
                        for (final h in const ['Colour', 'Size', 'Qty'])
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(h, style: AppTextStyles.tableHeader),
                          ),
                      ],
                    ),
                    for (var i = 0; i < _entries.length; i++)
                      TableRow(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              _entries[i].item.isEmpty
                                  ? _entries[i].colour
                                  : '${_entries[i].colour} · ${_entries[i].item}',
                              style: AppTextStyles.tableData,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              _entries[i].size.isEmpty ? '—' : _entries[i].size,
                              style: AppTextStyles.tableData,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            child: TextField(
                              controller: _qty[i],
                              enabled: !_saving,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                isDense: true,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                _CompareRow(
                  label: 'PO Qty',
                  from: poQtyText(po.poQty),
                  to: poQtyText(newQty),
                  changed: newQty != po.poQty,
                ),
                _CompareRow(
                  label: 'PO FOB',
                  from: poMoney(po.poFob, decimals: 4),
                  to: poMoney(fob, decimals: 4),
                  changed: fob != po.poFob,
                ),
                _CompareRow(
                  label: 'PO Value',
                  from: poMoney(po.poQty * po.poFob),
                  to: poMoney(newQty * fob),
                  changed: newQty * fob != po.poQty * po.poFob,
                ),
                if (newQty < po.poQty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Qty reduces from ${poQtyText(po.poQty)} to ${poQtyText(newQty)} — check materials already booked and line planning.',
                      style: AppTextStyles.subText.copyWith(
                        color: const Color(0xFFB45309),
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _reason,
                enabled: !_saving,
                minLines: 2,
                maxLines: 4,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: _cancel ? 'Reason (required)' : 'Reason',
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: AppTextStyles.subText.copyWith(
                    color: const Color(0xFFB91C1C),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_cancel ? 'Request cancellation' : 'Send for approval'),
        ),
      ],
    );
  }
}

class _CompareRow extends StatelessWidget {
  final String label;
  final String from;
  final String to;
  final bool changed;
  const _CompareRow({
    required this.label,
    required this.from,
    required this.to,
    required this.changed,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        SizedBox(
          width: 90,
          child: Text(label, style: AppTextStyles.fieldLabel),
        ),
        Text(from, style: AppTextStyles.tableData),
        if (changed) ...[
          const Icon(
            Icons.arrow_right_alt,
            size: 18,
            color: AppColors.textSecondary,
          ),
          Text(
            to,
            style: AppTextStyles.tableData.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ],
    ),
  );
}

/// Audit's decision on a pending edit request: shows what changes (old →
/// new), the merchant's reason and any warning, and returns approve/reject
/// with a comment (required to reject). Null when dismissed.
Future<({bool approve, String comment})?> showPoChangeRequestDecisionDialog(
  BuildContext context,
  PoChangeRequest cr, {
  String poNumber = '',
}) {
  final comment = TextEditingController();
  const labels = {
    'poNumber': 'PO Number',
    'poQty': 'PO Qty',
    'poFob': 'PO FOB',
    'poValue': 'PO Value',
    'status': 'Status',
  };
  String fmt(String key, dynamic v) {
    if (v is num && (key == 'poFob' || key == 'poValue')) {
      return poMoney(v, decimals: key == 'poFob' ? 4 : 2);
    }
    if (v is num && key == 'poQty') return poQtyText(v.toInt());
    return '$v';
  }

  return showDialog<({bool approve, String comment})>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(
          'Edit request — PO ${poNumber.isEmpty ? cr.poNumber : poNumber}',
          style: AppTextStyles.pageTitle,
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Requested by ${cr.requestedByName} · ${poDateTime(cr.requestedAt)}',
                  style: AppTextStyles.subText,
                ),
                const SizedBox(height: 12),
                if (cr.cancel)
                  Text(
                    'Cancel this PO — its qty is released from the cost sheet and capacity.',
                    style: AppTextStyles.tableData.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  Table(
                    columnWidths: const {0: FixedColumnWidth(110)},
                    children: [
                      for (final key in labels.keys)
                        if (cr.fieldDiffs.containsKey(key))
                          TableRow(
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text(
                                  labels[key]!,
                                  style: AppTextStyles.fieldLabel,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text(
                                  '${fmt(key, cr.fieldDiffs[key]!.old)}  →  ${fmt(key, cr.fieldDiffs[key]!.next)}',
                                  style: AppTextStyles.tableData,
                                ),
                              ),
                            ],
                          ),
                    ],
                  ),
                if (cr.changeTypes.contains(PoChangeType.poNumber))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Approving creates a new PO with the new number; the current one is kept as Superseded.',
                      style: AppTextStyles.subText,
                    ),
                  ),
                if (cr.reason.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('Reason: ${cr.reason}', style: AppTextStyles.tableData),
                ],
                for (final w in cr.warnings)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      w,
                      style: AppTextStyles.subText.copyWith(
                        color: const Color(0xFFB45309),
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                TextField(
                  controller: comment,
                  minLines: 2,
                  maxLines: 4,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Comment (required to reject)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFB91C1C),
            ),
            onPressed: comment.text.trim().isEmpty
                ? null
                : () => Navigator.of(
                    ctx,
                  ).pop((approve: false, comment: comment.text.trim())),
            child: const Text('Reject'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF15803D),
            ),
            onPressed: () => Navigator.of(
              ctx,
            ).pop((approve: true, comment: comment.text.trim())),
            child: const Text('Approve'),
          ),
        ],
      ),
    ),
  );
}

// ===========================================================================
// Activity / audit trail
// ===========================================================================

/// The PO's audit trail: a Created → Submitted → Approved stepper (the same
/// horizontal timeline Costing Activity uses), then every recorded event —
/// who modified what and when, including changes that applied directly —
/// its edit requests, and every replaced attachment (view-only).
Future<void> showPoActivityDialog(BuildContext context, PoOrderBook po) {
  return showDialog<void>(
    context: context,
    builder: (_) => _PoActivityDialog(po: po),
  );
}

class _PoActivityDialog extends StatefulWidget {
  final PoOrderBook po;
  const _PoActivityDialog({required this.po});

  @override
  State<_PoActivityDialog> createState() => _PoActivityDialogState();
}

class _PoActivityDialogState extends State<_PoActivityDialog> {
  late final Future<(List<PoActivityEntry>, List<PoChangeRequest>)> _future =
      () async {
        final api = FetchApi();
        final results = await Future.wait([
          api.fetchPoActivities(widget.po.id),
          api.fetchPoChangeRequests(widget.po.id),
        ]);
        return (
          results[0] as List<PoActivityEntry>,
          results[1] as List<PoChangeRequest>,
        );
      }();

  static const _fieldLabels = {
    'poNumber': 'PO Number',
    'poFob': 'PO FOB',
    'poQty': 'PO Qty',
    'poValue': 'PO Value',
    'shipDate': 'Ship Date',
    'pcd': 'PCD',
    'destination': 'Destination',
    'poSheet': 'PO Sheet',
    'salesContract': 'Sales Contract',
    'salesContractNumber': 'Sales Contract No',
    'status': 'Status',
    'matrix': 'Qty breakdown',
  };

  String _value(String path, dynamic v) {
    if (v == null) return '—';
    if (path == 'status' && v is String) return PoStatus.label(v);
    if (path == 'poSheet' || path == 'salesContract') {
      return v.toString().isEmpty ? '—' : 'file';
    }
    return '$v';
  }

  @override
  Widget build(BuildContext context) {
    final po = widget.po;
    final w = po.workflow;
    final size = MediaQuery.sizeOf(context);
    final steps = [
      CostingActivityStep(
        iconAsset: 'assets/icons/created.png',
        label: 'Created By',
        name: w.createdByName.isEmpty ? '—' : w.createdByName,
        timestamp: poDateTime(w.createdAt),
      ),
      CostingActivityStep(
        iconAsset: 'assets/icons/edit.png',
        label: 'Modified By',
        name: w.updatedByName.isEmpty ? '—' : w.updatedByName,
        timestamp: poDateTime(w.updatedAt),
      ),
      CostingActivityStep(
        iconAsset: 'assets/icons/submitted.png',
        label: 'Submitted By',
        name: w.submittedByName.isEmpty ? '—' : w.submittedByName,
        timestamp: poDateTime(w.submittedAt),
      ),
      CostingActivityStep(
        iconAsset: 'assets/icons/approved.png',
        label: po.status == PoStatus.rejected ? 'Rejected By' : 'Approved By',
        name: po.status == PoStatus.rejected
            ? w.rejectedByName
            : (w.approvedByName.isEmpty ? '—' : w.approvedByName),
        timestamp: poDateTime(
          po.status == PoStatus.rejected ? w.rejectedAt : w.approvedAt,
        ),
      ),
    ];
    final completed = w.approvedAt != null || w.rejectedAt != null
        ? 3
        : w.submittedAt != null
        ? 2
        : 1;

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: size.width.clamp(320, 1000).toDouble(),
        height: (size.height - 32).clamp(320, 860).toDouble(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'PO ${po.poNumber} — Activity',
                      style: AppTextStyles.pageTitle,
                    ),
                  ),
                  PoStatusPill(status: po.status, fontSize: 12),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<(List<PoActivityEntry>, List<PoChangeRequest>)>(
                future: _future,
                builder: (context, snap) {
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: CostingActivityTimeline(
                          title: 'PO Activity',
                          steps: steps,
                          completedThrough: completed,
                          centerLabels: true,
                        ),
                      ),
                      if (w.decisionComment.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Audit comment: ${w.decisionComment}',
                          style: AppTextStyles.subText,
                        ),
                      ],
                      if (po.sourceFileUrl.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          'AI Extract source',
                          style: AppTextStyles.sectionTitle,
                        ),
                        _AttachmentRow(
                          label: po.sourceFileName.isEmpty
                              ? 'Source PO file'
                              : po.sourceFileName,
                          detail:
                              'Uploaded by ${w.uploadedByName.isEmpty ? '—' : w.uploadedByName} · ${poDateTime(w.uploadedAt)}',
                          url: po.sourceFileUrl,
                        ),
                      ],
                      if (w.attachmentHistory.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Replaced attachments',
                          style: AppTextStyles.sectionTitle,
                        ),
                        for (final a in w.attachmentHistory.reversed)
                          _AttachmentRow(
                            label: '${a.fieldLabel} (previous version)',
                            detail:
                                'Replaced by ${a.replacedByName.isEmpty ? '—' : a.replacedByName} · ${poDateTime(a.replacedAt)}',
                            url: a.url,
                          ),
                      ],
                      const SizedBox(height: 16),
                      if (snap.connectionState != ConnectionState.done)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: CircularProgressIndicator(),
                          ),
                        )
                      else if (snap.hasError)
                        Text(
                          poErrorMessage(
                            snap.error!,
                            fallback: 'Could not load the activity',
                          ),
                          style: AppTextStyles.subText,
                        )
                      else ...[
                        if (snap.data!.$2.isNotEmpty) ...[
                          Text(
                            'Edit requests',
                            style: AppTextStyles.sectionTitle,
                          ),
                          const SizedBox(height: 6),
                          for (final cr in snap.data!.$2)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.edit_note, size: 20),
                              title: Text(
                                cr.summary,
                                style: AppTextStyles.tableData,
                              ),
                              subtitle: Text(
                                'Requested by ${cr.requestedByName} · ${poDateTime(cr.requestedAt)}'
                                '${cr.reason.isEmpty ? '' : ' — ${cr.reason}'}'
                                '${cr.decidedByName.isEmpty ? '' : '\n${PoChangeRequestStatus.label(cr.status)} by ${cr.decidedByName} · ${poDateTime(cr.decidedAt)}${cr.decisionComment.isEmpty ? '' : ' — ${cr.decisionComment}'}'}',
                                style: AppTextStyles.subText,
                              ),
                              trailing: Text(
                                PoChangeRequestStatus.label(cr.status),
                                style: AppTextStyles.badgeText,
                              ),
                            ),
                          const SizedBox(height: 12),
                        ],
                        Text(
                          'Modification log',
                          style: AppTextStyles.sectionTitle,
                        ),
                        const SizedBox(height: 6),
                        if (snap.data!.$1.isEmpty)
                          Text(
                            'Nothing recorded yet.',
                            style: AppTextStyles.subText,
                          ),
                        for (final a in snap.data!.$1)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.border),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      a.actionLabel,
                                      style: AppTextStyles.fieldLabel,
                                    ),
                                    const Spacer(),
                                    Text(
                                      '${a.actorName.isEmpty ? '—' : a.actorName} · ${poDateTime(a.createdAt)}',
                                      style: AppTextStyles.subText,
                                    ),
                                  ],
                                ),
                                if (a.message.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      a.message,
                                      style: AppTextStyles.tableData,
                                    ),
                                  ),
                                for (final c
                                    in a.changes
                                        .where(
                                          (c) => _fieldLabels.containsKey(
                                            c.path
                                                .split(RegExp(r'[.\[]'))
                                                .first,
                                          ),
                                        )
                                        .take(12))
                                  Text(
                                    '• ${_fieldLabels[c.path.split(RegExp(r'[.\[]')).first]}'
                                    '${c.path.contains('[') || c.path.contains('.') ? ' (${c.path})' : ''}: '
                                    '${_value(c.path, c.old)} → ${_value(c.path, c.next)}',
                                    style: AppTextStyles.subText,
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AttachmentRow extends StatelessWidget {
  final String label;
  final String detail;
  final String url;
  const _AttachmentRow({
    required this.label,
    required this.detail,
    required this.url,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.description_outlined, size: 20),
    title: Text(label, style: AppTextStyles.tableData),
    subtitle: Text(detail, style: AppTextStyles.subText),
    trailing: TextButton.icon(
      icon: const Icon(Icons.visibility_outlined, size: 16),
      label: const Text('View'),
      onPressed: () => showAttachmentViewer(context, url: url, title: label),
    ),
  );
}
