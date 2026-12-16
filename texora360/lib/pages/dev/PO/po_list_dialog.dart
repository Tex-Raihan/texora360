import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:texora360/model/po_order_book/po_order_book_summary_model.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/pages/dev/PO/po_details_dialog.dart';
import 'package:texora360/widgets/po_workflow_widgets.dart';

// ---------------------------------------------------------------------------
// Design tokens (Figma "PO List")
// ---------------------------------------------------------------------------
const _kPanelBg = Color(0xFFF5F5F6); // outer panel behind the white cards
const _kBorder = Color(0x0D000000); // #0000000D
const _kHeaderBg = Color(0xFFFAFAFA);
const _kText = Color(0xFF1F2937);
const _kMuted = Color(0xFF6B7280);
const _kLink = Color(0xFF1A73E8);

const _kDialogWidth = 985.0;
const _kRowHeight = 46.0; // header and data rows
const _kSlWidth = 52.0;
const _kStatusWidth = 150.0;

Future<void> showPoListDialog(
  BuildContext context,
  List<PoOrderBookSummary> pos,
) {
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      final size = MediaQuery.sizeOf(ctx);
      return Dialog(
        backgroundColor: _kPanelBg,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          // 985 wide on desktop; shrinks on a narrow window.
          width: math.min(_kDialogWidth, size.width - 48),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: size.height - 48),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TopBar(onClose: () => Navigator.of(ctx).pop()),
                  const SizedBox(height: 16),
                  Flexible(child: _TableCard(pos: pos)),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

// ---------------------------------------------------------------------------
// Top bar: "PO List" + close
// ---------------------------------------------------------------------------
class _TopBar extends StatelessWidget {
  final VoidCallback onClose;
  const _TopBar({required this.onClose});

  @override
  Widget build(BuildContext context) {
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
          const Text(
            'PO List',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: _kText,
            ),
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
// White card (padding 16) holding the bordered table
// ---------------------------------------------------------------------------
class _TableCard extends StatelessWidget {
  final List<PoOrderBookSummary> pos;
  const _TableCard({required this.pos});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          border: Border.all(color: _kBorder),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _HeaderRow(),
            // Header stays put; only the rows scroll when there are many.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (var i = 0; i < pos.length; i++)
                      _DataRow(
                        po: pos[i],
                        index: i,
                        isLast: i == pos.length - 1,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One table cell: fixed [width], or [flex] share of the remaining width,
/// with the 1px divider on its left edge.
Widget _slot({
  required Widget child,
  double? width,
  int flex = 1,
  bool leftBorder = true,
  Alignment alignment = Alignment.centerLeft,
}) {
  final cell = Container(
    height: _kRowHeight,
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      border: leftBorder
          ? const Border(left: BorderSide(color: _kBorder))
          : null,
    ),
    child: child,
  );
  return width != null
      ? SizedBox(width: width, child: cell)
      : Expanded(flex: flex, child: cell);
}

// ---------------------------------------------------------------------------
// Header
// ---------------------------------------------------------------------------
class _HeaderRow extends StatelessWidget {
  const _HeaderRow();

  Widget _head(String label) => Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: _kText,
        ),
      );

  Widget _filterHead(String label) => Row(
        children: [
          Expanded(child: _head(label)),
          const SizedBox(width: 8),
          // Visual only for now (no column filter is wired to it).
          const Icon(Icons.filter_list, size: 18, color: _kMuted),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      height: _kRowHeight,
      decoration: const BoxDecoration(
        color: _kHeaderBg,
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        children: [
          _slot(
            width: _kSlWidth,
            leftBorder: false,
            alignment: Alignment.center,
            child: _head('SL'),
          ),
          _slot(flex: 2, child: _filterHead('PO Number')),
          _slot(flex: 2, child: _filterHead('Upload Date')),
          _slot(flex: 2, child: _filterHead('Upload by')),
          _slot(width: _kStatusWidth, child: _filterHead('Status')),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Data row
// ---------------------------------------------------------------------------
class _DataRow extends StatelessWidget {
  final PoOrderBookSummary po;
  final int index;
  final bool isLast;
  const _DataRow({
    required this.po,
    required this.index,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: _kRowHeight,
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        children: [
          _slot(
            width: _kSlWidth,
            leftBorder: false,
            alignment: Alignment.center,
            child: Text(
              (index + 1).toString().padLeft(2, '0'),
              style: const TextStyle(fontSize: 13, color: _kText),
            ),
          ),
          _slot(flex: 2, child: _poNumber(context)),
          _slot(flex: 2, child: _uploadDate()),
          _slot(flex: 2, child: _uploadedBy()),
          _slot(width: _kStatusWidth, child: _statusPill()),
        ],
      ),
    );
  }

  // A PO number opens that PO's details.
  Widget _poNumber(BuildContext context) {
    final number = po.poNumber.isEmpty ? '—' : po.poNumber;
    if (po.poNumber.isEmpty) {
      return Text(number, style: const TextStyle(fontSize: 13, color: _kText));
    }
    return InkWell(
      onTap: () => showPoDetailsDialog(context, po),
      child: Text(
        number,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 13,
          color: _kLink,
          decoration: TextDecoration.underline,
          decorationColor: _kLink,
        ),
      ),
    );
  }

  Widget _uploadDate() {
    final t = po.createdAt?.toLocal();
    if (t == null) {
      return const Text('—', style: TextStyle(fontSize: 13, color: _kText));
    }
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${t.day.toString().padLeft(2, '0')} '
          '${_months[t.month - 1]}, ${t.year}',
          style: const TextStyle(fontSize: 13, color: _kText),
        ),
        Text(
          '${h.toString().padLeft(2, '0')}:'
          '${t.minute.toString().padLeft(2, '0')} '
          '${t.hour < 12 ? 'AM' : 'PM'}',
          style: const TextStyle(fontSize: 11, color: _kMuted),
        ),
      ],
    );
  }

  Widget _uploadedBy() {
    if (po.createdByName.isEmpty) {
      return const Text('—', style: TextStyle(fontSize: 13, color: _kText));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          po.createdByName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: _kText),
        ),
        if (po.createdByRole.isNotEmpty)
          Text(
            '• ${po.createdByRole}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: _kMuted),
          ),
      ],
    );
  }

  Widget _statusPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: poStatusAccent(po.status),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        PoStatus.label(po.status),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
      ),
    );
  }
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];