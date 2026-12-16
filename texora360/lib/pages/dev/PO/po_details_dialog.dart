import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:texora360/model/po_order_book/po_order_book_model.dart';
import 'package:texora360/model/po_order_book/po_order_book_summary_model.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/utility/colour_swatch.dart';
import 'package:texora360/widgets/attachment_viewer.dart';
import 'package:texora360/widgets/po_workflow_widgets.dart';

// ---------------------------------------------------------------------------
// Design tokens (Figma "PO Details")
// ---------------------------------------------------------------------------
const _kPanelBg = Color(0xFFF5F5F5); // dialog background
const _kGreyBg = Color(0xFFF2F2F2); // info strip + table padding
const _kBorder = Color(0x0D000000); // #0000000D
const _kHeaderBg = Color(0xFFFAFAFA); // total row
const _kText = Color(0xFF1F2937);
const _kMuted = Color(0xFF6B7280);
const _kLink = Color(0xFF1A73E8);
const _kDanger = Color(0xFFE53935);

const _kDialogWidth = 1586.0;
const _kRowH = 44.0;
const _kSlW = 58.0;
const _kColorW = 160.0;
const _kActionW = 110.0;

/// [onDelete] is optional: when it is null the Action column is hidden
/// (view only). Pass a callback to show the red delete icon per row.
Future<void> showPoDetailsDialog(
  BuildContext context,
  PoOrderBookSummary po, {
  VoidCallback? onDelete,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      final size = MediaQuery.sizeOf(ctx);
      return Dialog(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(24),
        child: Container(
          width: math.min(_kDialogWidth, size.width - 48),
          constraints: BoxConstraints(maxHeight: size.height - 48),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _kPanelBg,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                offset: Offset(0, 1),
                blurRadius: 4,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TopBar(po: po, onClose: () => Navigator.of(ctx).pop()),
              const SizedBox(height: 16),
              Flexible(
                child: SingleChildScrollView(
                  child: _Body(po: po, onDelete: onDelete),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

// ---------------------------------------------------------------------------
// Top bar: "PO Details" + status pill + close
// ---------------------------------------------------------------------------
class _TopBar extends StatelessWidget {
  final PoOrderBookSummary po;
  final VoidCallback onClose;
  const _TopBar({required this.po, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final status = po.status;
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'PO Details',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: _kText,
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: poStatusAccent(status),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  PoStatus.label(status),
                  maxLines: 1,
                  softWrap: false,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          IconButton(
            onPressed: onClose,
            tooltip: 'Close',
            splashRadius: 18,
            icon: const Icon(Icons.close, size: 22, color: _kText),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Body card: info strip + table
// ---------------------------------------------------------------------------
class _Body extends StatelessWidget {
  final PoOrderBookSummary po;
  final VoidCallback? onDelete;
  const _Body({required this.po, this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _InfoStrip(po: po),
          const SizedBox(height: 16),
          _TableCard(data: _TableData.from(po), onDelete: onDelete),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Info strip: height 87, padding 16, radius 8, #F2F2F2
// ---------------------------------------------------------------------------
class _InfoStrip extends StatelessWidget {
  final PoOrderBookSummary po;
  const _InfoStrip({required this.po});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 87),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kGreyBg,
        borderRadius: BorderRadius.circular(8),
      ),
      // Full width, so spaceBetween spreads the items across the strip.
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.start,
          spacing: 24,
          runSpacing: 12,
          children: [
            _InfoItem('PO Number:', po.poNumber.isEmpty ? '—' : po.poNumber),
            _InfoItem('Destination:',
                po.destination.isEmpty ? '—' : po.destination),
            _InfoItem('PCD Date:', _formatDate(po.pcd)),
            _InfoItem('Ship Date:', _formatDate(po.shipDate)),
            _FileItem(
              label: 'PO Sheet:',
              title: 'PO sheet',
              fileName: 'PO Sheet.xlsx',
              url: po.poSheet,
              isPdf: false,
            ),
            _InfoItem(
              'Sales Contract Number:',
              po.salesContractNumber.isEmpty ? '—' : po.salesContractNumber,
            ),
            _FileItem(
              label: 'Sales Contract:',
              title: 'Sales contract',
              fileName: 'Sales Contract.pdf',
              url: po.salesContract,
              isPdf: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoItem extends StatelessWidget {
  final String label;
  final String value;
  const _InfoItem(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: _kMuted)),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: _kText,
          ),
        ),
      ],
    );
  }
}

/// File chip: [icon] name | download-style icon. Tapping opens the viewer.
/// The file size ("2 MB") isn't known here, so it is not shown.
class _FileItem extends StatelessWidget {
  final String label;
  final String title; // shown in the attachment viewer
  final String fileName;
  final String url;
  final bool isPdf;
  const _FileItem({
    required this.label,
    required this.title,
    required this.fileName,
    required this.url,
    required this.isPdf,
  });

  @override
  Widget build(BuildContext context) {
    final hasFile = url.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: _kMuted)),
        const SizedBox(height: 6),
        if (!hasFile)
          const Text(
            '—',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: _kText,
            ),
          )
        else
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => showAttachmentViewer(context, url: url, title: title),
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: _kBorder),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isPdf ? Icons.picture_as_pdf : Icons.table_chart,
                    size: 18,
                    color:
                        isPdf ? _kDanger : const Color(0xFF2E9E5B),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    fileName,
                    style: const TextStyle(fontSize: 11, color: _kLink),
                  ),
                  Container(
                    width: 1,
                    height: 12,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: const Color(0x1F000000),
                  ),
                  // Swap to Icons.visibility_outlined if you'd rather not
                  // suggest a download (the tap opens the in-app viewer).
                  const Icon(Icons.file_download_outlined,
                      size: 16, color: _kLink),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Table data (colour rows x sizes)
// ---------------------------------------------------------------------------
class _ColourRow {
  final String name;
  final Color swatch;
  final Map<String, int> qty;
  final int orderQty;
  const _ColourRow({
    required this.name,
    required this.swatch,
    required this.qty,
    required this.orderQty,
  });
}

class _TableData {
  final List<String> sizes;
  final List<_ColourRow> rows;
  const _TableData(this.sizes, this.rows);

  factory _TableData.from(PoOrderBookSummary po) {
    final sizes = <String>[];
    final byColour = <String, List<PoOrderBookMatrixEntry>>{};
    for (final entry in po.matrix) {
      if (entry.size.isNotEmpty && !sizes.contains(entry.size)) {
        sizes.add(entry.size);
      }
      byColour.putIfAbsent(entry.rowKey, () => []).add(entry);
    }
    final rows = byColour.values.map((entries) {
      final colour = entries.first.colour;
      return _ColourRow(
        name: colour.isEmpty ? '—' : colour,
        swatch: colourSwatchFor(colour),
        qty: {for (final e in entries) e.size: e.qty},
        orderQty: entries.first.orderQty,
      );
    }).toList();
    return _TableData(sizes, rows);
  }

  int sizeTotal(String size) =>
      rows.fold(0, (sum, r) => sum + (r.qty[size] ?? 0));
  int get grandTotal => rows.fold(0, (sum, r) => sum + r.orderQty);
}

// ---------------------------------------------------------------------------
// Table card: #F2F2F2, padding 16, radius 6  →  white table, radius 8
// ---------------------------------------------------------------------------
class _TableCard extends StatelessWidget {
  final _TableData data;
  final VoidCallback? onDelete;
  const _TableCard({required this.data, this.onDelete});

  bool get _showAction => onDelete != null;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kGreyBg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _headerRow(),
            if (data.rows.isEmpty)
              Container(
                height: _kRowH,
                alignment: Alignment.center,
                child: const Text(
                  'No colour rows',
                  style: TextStyle(fontSize: 13, color: _kMuted),
                ),
              )
            else
              for (var i = 0; i < data.rows.length; i++) _dataRow(i),
            _totalRow(),
          ],
        ),
      ),
    );
  }

  Widget _headerRow() {
    return Container(
      height: _kRowH,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        children: [
          _cell(width: _kSlW, left: false, child: _head('SL')),
          _cell(width: _kColorW, child: _head('Color')),
          for (final s in data.sizes) _cell(child: _head(s)),
          _cell(child: _head('Order Qty')),
          if (_showAction) _cell(width: _kActionW, child: _head('Action')),
        ],
      ),
    );
  }

  Widget _dataRow(int i) {
    final r = data.rows[i];
    return Container(
      height: _kRowH,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        children: [
          _cell(width: _kSlW, left: false, child: _body('${i + 1}')),
          _cell(
            width: _kColorW,
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: r.swatch,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: const Color(0x1F000000)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    r.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: _kText),
                  ),
                ),
              ],
            ),
          ),
          for (final s in data.sizes)
            _cell(child: _body(r.qty.containsKey(s) ? '${r.qty[s]}' : '—')),
          _cell(child: _body('${r.orderQty}')),
          if (_showAction)
            _cell(
              width: _kActionW,
              child: IconButton(
                onPressed: onDelete,
                tooltip: 'Delete',
                splashRadius: 16,
                icon: const Icon(Icons.delete_outline,
                    size: 20, color: _kDanger),
              ),
            ),
        ],
      ),
    );
  }

  Widget _totalRow() {
    return Container(
      height: _kRowH,
      color: _kHeaderBg,
      child: Row(
        children: [
          // "Total" is centred across the SL + Color columns.
          const SizedBox(
            width: _kSlW + _kColorW,
            child: Center(
              child: Text(
                'Total',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _kText,
                ),
              ),
            ),
          ),
          for (final s in data.sizes)
            Expanded(
              child: Center(
                  child: _body('${data.sizeTotal(s)}', bold: true)),
            ),
          Expanded(
            child: Center(child: _body('${data.grandTotal}', bold: true)),
          ),
          if (_showAction) const SizedBox(width: _kActionW),
        ],
      ),
    );
  }

  Widget _head(String text) => Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: _kText,
        ),
      );

  Widget _body(String text, {bool bold = false}) => Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: bold ? FontWeight.w600 : FontWeight.normal,
          color: _kText,
        ),
      );

  /// One cell: fixed [width], or an equal share of the remaining width,
  /// with a 1px divider on its left edge.
  Widget _cell({
    required Widget child,
    double? width,
    bool left = true,
    Alignment alignment = Alignment.center,
  }) {
    final cell = Container(
      height: _kRowH,
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: left ? const Border(left: BorderSide(color: _kBorder)) : null,
      ),
      child: child,
    );
    return width != null
        ? SizedBox(width: width, child: cell)
        : Expanded(child: cell);
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _formatDate(String value) {
  final d = DateTime.tryParse(value);
  if (d == null) return value.isEmpty ? '—' : value;
  return '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]}, ${d.year}';
}