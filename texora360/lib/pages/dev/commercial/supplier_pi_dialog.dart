import 'package:flutter/material.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/universalfileuploder&downloder/universal_file_downloder.dart';
import 'package:texora360/widgets/selecting_and_copying_text.dart';

/// A submitted PI (backend2 GET /supplier-pis/:id), from the supplier's portal
/// or entered by staff, read-only: its items, charges, documents, terms and
/// remarks.
Future<void> showSupplierPiDialog(BuildContext context, FetchApi api, int id) =>
    showDialog<void>(
      context: context,
      builder: (_) => _SupplierPiDialog(pi: api.fetchSupplierPi(id)),
    );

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
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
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
        Wrap(
          spacing: 24,
          runSpacing: 12,
          children: [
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
      ],
    );
  }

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
