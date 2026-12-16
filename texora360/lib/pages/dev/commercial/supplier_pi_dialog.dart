import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/universalfileuploder&downloder/universal_file_downloder.dart';
import 'package:texora360/widgets/po_workflow_widgets.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';

/// A submitted PI (backend2 GET /supplier-pis/:id), from the supplier's portal
/// or entered by staff: its items, charges, documents, terms, remarks and
/// approval history. Audit and the CEO decide on it here, and a returned one
/// staff entered is opened for correction. True when it was decided on.
Future<bool> showSupplierPiDialog(
  BuildContext context,
  FetchApi api,
  int id,
) async {
  final pi = api.fetchSupplierPi(id);
  final action = await showDialog<_PiAction>(
    context: context,
    builder: (_) => _SupplierPiDialog(pi: pi),
  );
  if (action == null || !context.mounted) return false;
  if (action == _PiAction.correct) {
    context.go('/dev/pi-management/add?pi=$id');
    return false;
  }
  final loaded = await pi;
  if (!context.mounted) return false;
  return decideSupplierPi(
    context,
    api,
    loaded,
    approve: action == _PiAction.approve,
  );
}

enum _PiAction { approve, returnPi, correct }

/// Asks for the comment, then approves or returns [pi]. True when the PI is
/// to be loaded again: it was decided on, or someone else changed it.
Future<bool> decideSupplierPi(
  BuildContext context,
  FetchApi api,
  Map<String, dynamic> pi, {
  required bool approve,
}) async {
  final number = _text(pi['piNumber']);
  final path = '${approve ? pi['approvePath'] : pi['returnPath']}';
  final isFinal = path.startsWith('ceo');
  final messenger = ScaffoldMessenger.of(context);
  final comment = await promptPoReason(
    context,
    title: '${approve ? 'Approve' : 'Return'} PI $number',
    message: [
      '${_text(pi['supplierName'])}, ${_text(pi['currency'])} '
          '${_number(pi['totalValue'], minDecimals: 2)}.',
      if (!approve)
        '${_text(pi['enteredBy']) == '-' ? 'The supplier' : 'The merchandiser'}'
            ' sees the reason, corrects the PI and submits it again.'
      else ...[
        ...supplierPiWarnings(pi),
        isFinal
            ? 'This is the final approval.'
            : 'It then goes to the CEO for final approval.',
      ],
    ].join('\n'),
    hint: approve ? 'Comment' : 'Reason',
    confirmLabel: approve ? 'Approve' : 'Return',
    required: !approve,
    destructive: !approve,
  );
  if (comment == null) return false;
  var changed = true;
  String message;
  try {
    await api.decideSupplierPi(
      (pi['id'] as num).toInt(),
      path,
      revision: (pi['revision'] as num).toInt(),
      comment: comment,
    );
    message = !approve
        ? 'PI $number returned'
        : isFinal
        ? 'PI $number approved'
        : 'PI $number sent to the CEO';
  } on BuyerApiException catch (e) {
    message = e.message;
    changed = e.statusCode == 409;
  } catch (_) {
    message = 'Could not reach the server. Please try again.';
    changed = false;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
  return changed;
}

/// What an approver should notice: items over the approved price, over their
/// booking, or over what the order needs, and a missing file.
List<String> supplierPiWarnings(Map<String, dynamic> pi) {
  double n(Object? v) => (v as num?)?.toDouble() ?? 0;
  final lines = (pi['lines'] as List? ?? const []).cast<Map<String, dynamic>>();
  String names(bool Function(Map<String, dynamic>) over) =>
      lines.where(over).map((l) => _text(l['itemName'])).toSet().join(', ');
  final price = names(
    (l) => n(l['value']) - n(l['qty']) * n(l['approvedPrice']) > 0.005,
  );
  final booking = names(
    (l) =>
        _text(l['bookingNo']) != '-' &&
        n(l['qty']) - n(l['bookingQty']) > 0.0001,
  );
  final required = names((l) => n(l['overRequiredQty']) > 0);
  return [
    if (price.isNotEmpty) 'Over the approved price: $price',
    if (booking.isNotEmpty) 'Over the booking qty: $booking',
    if (required.isNotEmpty) 'Over the required qty in total: $required',
    if ((pi['documents'] as List? ?? const []).isEmpty)
      'No PI file is attached',
  ];
}

String _text(Object? v) {
  final text = '${v ?? ''}'.trim();
  return text.isEmpty ? '-' : text;
}

String _number(Object? v, {int decimals = 4, int minDecimals = 0}) {
  final parts = ((v as num?) ?? 0).toStringAsFixed(decimals).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  var fraction = parts[1];
  while (fraction.length > minDecimals && fraction.endsWith('0')) {
    fraction = fraction.substring(0, fraction.length - 1);
  }
  return fraction.isEmpty ? whole : '$whole.$fraction';
}

final supplierPiReturnStyle = OutlinedButton.styleFrom(
  foregroundColor: const Color(0xFFB91C1C),
);
final supplierPiApproveStyle = FilledButton.styleFrom(
  backgroundColor: const Color(0xFF15803D),
);

class _SupplierPiDialog extends StatelessWidget {
  const _SupplierPiDialog({required this.pi});

  final Future<Map<String, dynamic>> pi;

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AppColors.surface,
    title: const Text('Supplier PI'),
    content: SizedBox(
      width: 900,
      child: FutureBuilder<Map<String, dynamic>>(
        future: pi,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Text('Could not load this PI.');
          if (!snapshot.hasData) {
            return const SizedBox(
              height: 120,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return AppSelectionArea(
            child: SingleChildScrollView(child: _details(snapshot.data!)),
          );
        },
      ),
    ),
    actions: [
      FutureBuilder<Map<String, dynamic>>(
        future: pi,
        builder: (context, snapshot) {
          final pi = snapshot.data ?? const {};
          bool has(String key) => _text(pi[key]) != '-';
          void close([_PiAction? action]) => Navigator.of(context).pop(action);
          return Wrap(
            spacing: 8,
            children: [
              TextButton(onPressed: close, child: const Text('Close')),
              if (pi['canCorrect'] == true)
                FilledButton(
                  onPressed: () => close(_PiAction.correct),
                  child: const Text('Correct PI'),
                ),
              if (has('returnPath'))
                OutlinedButton(
                  style: supplierPiReturnStyle,
                  onPressed: () => close(_PiAction.returnPi),
                  child: const Text('Return'),
                ),
              if (has('approvePath'))
                FilledButton(
                  style: supplierPiApproveStyle,
                  onPressed: () => close(_PiAction.approve),
                  child: const Text('Approve'),
                ),
            ],
          );
        },
      ),
    ],
  );

  Widget _details(Map<String, dynamic> pi) {
    List<Map<String, dynamic>> maps(String key) =>
        (pi[key] as List? ?? const []).cast<Map<String, dynamic>>();
    final currency = _text(pi['currency']);
    String money(Object? v) => '$currency ${_number(v, minDecimals: 2)}';
    final documents = maps('documents');
    final receivedVia = switch (pi['receivedVia']) {
      'email' => 'Email',
      'supplier_erp' => "Supplier's own ERP",
      'other' => 'Other',
      _ => 'Supplier portal',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_text(pi['returnReason']) case final reason when reason != '-')
          _notice('Returned: $reason'),
        // Nobody has anything left to decide on an approved PI.
        if (pi['status'] != 'Approved')
          for (final w in supplierPiWarnings(pi)) _notice(w),
        Wrap(
          spacing: 24,
          runSpacing: 12,
          children: [
            _field('Status', _text(pi['status'])),
            _field('PI Number', _text(pi['piNumber'])),
            _field('Supplier', _text(pi['supplierName'])),
            _field('PI Date', _text(pi['piDate'])),
            _field('Valid Until', _text(pi['validUntil'])),
            _field('Delivery Date', _text(pi['deliveryDate'])),
            _field('Payment Term', _text(pi['paymentTerm'])),
            _field('Received Via', receivedVia),
            if (_text(pi['enteredBy']) != '-') ...[
              _field('Receive Date', _text(pi['receivedDate'])),
              _field('Entered By', _text(pi['enteredBy'])),
            ],
          ],
        ),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 20,
            horizontalMargin: 8,
            columns: [
              for (final label in const [
                'Booking ID',
                'USN',
                'Item Name',
                'Booking Qty',
                'PI Qty',
                'Approved Price',
                'PI Price',
                'PI Value',
              ])
                DataColumn(label: Text(label, style: AppTextStyles.fieldLabel)),
            ],
            rows: [
              for (final l in maps('lines'))
                DataRow(
                  cells: [
                    for (final value in [
                      _text(l['bookingNo']) == '-'
                          ? 'No booking'
                          : _text(l['bookingNo']),
                      _text(l['usn']),
                      _text(l['piItemName']) == '-'
                          ? _text(l['itemName'])
                          : '${l['itemName']} (${l['piItemName']})',
                      _text(l['bookingNo']) == '-'
                          ? '-'
                          : '${_number(l['bookingQty'])} ${l['unit'] ?? ''}',
                      '${_number(l['qty'])} ${l['unit'] ?? ''}',
                      _number(l['approvedPrice'], minDecimals: 2),
                      _number(l['unitPrice'], minDecimals: 2),
                      _number(l['value'], minDecimals: 2),
                    ])
                      DataCell(Text(value, style: AppTextStyles.tableData)),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 24,
          runSpacing: 12,
          children: [
            _field('Lines total', money(pi['linesValue'])),
            for (final c in maps('charges'))
              _field(_text(c['name']), money(c['amount'])),
            _field('Total PI value', money(pi['totalValue'])),
          ],
        ),
        const SizedBox(height: 16),
        _field(
          'Documents',
          documents.isEmpty ? '-' : null,
          child: documents.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final d in documents)
                      TextButton.icon(
                        onPressed: () => UniversalFileDownloader.downloadFile(
                          fileUrl: '${d['url'] ?? ''}',
                        ),
                        icon: const Icon(Icons.description_outlined, size: 18),
                        label: Text(_text(d['name'])),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        _field('Term & Condition', _text(pi['terms'])),
        const SizedBox(height: 12),
        _field('Remarks', _text(pi['remarks'])),
        const SizedBox(height: 12),
        _field(
          'History',
          null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in maps('steps'))
                Text(
                  [
                    poDateTime(DateTime.tryParse('${s['at']}')),
                    switch (s['action']) {
                      'submit' => 'Submitted',
                      'audit_approve' => 'Audit approved',
                      'audit_return' => 'Audit returned',
                      'ceo_approve' => 'CEO approved',
                      'ceo_return' => 'CEO returned',
                      final other => '$other',
                    },
                    _text(s['byName']),
                    if (_text(s['comment']) != '-') _text(s['comment']),
                  ].join(' · '),
                  style: AppTextStyles.tableData,
                ),
              if (maps('steps').isEmpty) const Text('-'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _notice(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: AppTextStyles.tableData.copyWith(
        color: const Color(0xFFB42318),
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _field(String label, String? value, {Widget? child}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: AppTextStyles.fieldLabel),
      const SizedBox(height: 4),
      child ?? Text(value ?? '-', style: AppTextStyles.tableData),
    ],
  );
}
