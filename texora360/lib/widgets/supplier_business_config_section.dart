import 'package:flutter/material.dart';

import '../data/supplier_business_options.dart';
import '../model/supplier/supplier_business_change_model.dart';
import '../model/supplier/supplier_model.dart';
import 'supplier_details_table_section.dart';

// The Business Configuration table of the staff Supplier Details page and
// the portal Profile, with each row's approval status, and the change
// history dialog both open.

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "03 Dec 2026, 11:40 AM" (local time), or "—".
String supplierBusinessDateTime(DateTime? date) {
  if (date == null) return '—';
  final d = date.toLocal();
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  final period = d.hour < 12 ? 'AM' : 'PM';
  return '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} '
      '${d.year}, ${hour.toString().padLeft(2, '0')}:$minute $period';
}

/// 12000 -> "12,000".
String _thousands(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

/// One line for a row: "Stitching Trims · Zipper · Metal · 45,000 Piece (PC)".
String supplierBusinessConfigSummary(SupplierBusinessConfig c) {
  final parts = [
    supplierItemCategoryLabel(c.itemCategory),
    c.itemSubCategory.isEmpty ? c.itemName : c.itemSubCategory,
    c.itemType.isEmpty ? supplierAnyItemType : c.itemType,
    if (c.monthlyCapacityQty > 0)
      '${_thousands(c.monthlyCapacityQty)}${c.unit.isEmpty ? '' : ' ${c.unit}'}',
  ];
  return parts.where((p) => p.trim().isNotEmpty).join(' · ');
}

/// The colours of a status pill.
({Color background, Color text}) supplierBusinessStatusColors(String label) {
  if (label == 'Approved') {
    return (background: const Color(0xFFE7F6EC), text: const Color(0xFF1E7B3C));
  }
  if (label == 'Rejected') {
    return (background: const Color(0xFFFDECEC), text: const Color(0xFFC62828));
  }
  if (label == 'Withdrawn') {
    return (background: const Color(0xFFF1F3F5), text: const Color(0xFF6B7280));
  }
  return (background: const Color(0xFFFFF4E0), text: const Color(0xFFB26A00));
}

/// A small rounded status label.
class SupplierBusinessStatusPill extends StatelessWidget {
  final String label;
  const SupplierBusinessStatusPill(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final colors = supplierBusinessStatusColors(label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: colors.text,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  final String value;
  final bool muted;
  const _Cell(this.value, {this.muted = false});

  @override
  Widget build(BuildContext context) => Text(
    value.isEmpty ? '-' : value,
    textAlign: TextAlign.center,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: 12,
      color: muted ? const Color(0xFF9CA3AF) : const Color(0xFF3E3E3E),
      decoration: muted ? TextDecoration.lineThrough : null,
    ),
  );
}

/// The Business Configuration table: one row per [rows] entry (see
/// supplierBusinessConfigView), with its status — hover it for the
/// rejection reason or the values an edit replaces — and, when
/// [actionBuilder] is set, an Action column.
class SupplierBusinessConfigSection extends StatelessWidget {
  final List<SupplierBusinessViewRow> rows;
  final List<Widget> headerActions;
  final Widget Function(SupplierBusinessViewRow row)? actionBuilder;

  const SupplierBusinessConfigSection({
    super.key,
    required this.rows,
    this.headerActions = const [],
    this.actionBuilder,
  });

  String _tooltip(SupplierBusinessViewRow row) {
    final change = row.change;
    if (change == null) return '';
    final requested =
        '${row.statusLabel}\nRequested by ${change.requestedByName.isEmpty ? 'the supplier' : change.requestedByName}'
        ' on ${supplierBusinessDateTime(change.requestedAt)}';
    switch (row.state) {
      case SupplierBusinessRowState.pending:
        final previous = row.previous;
        return previous == null
            ? requested
            : '$requested\nCurrently: ${supplierBusinessConfigSummary(previous)}';
      case SupplierBusinessRowState.rejected:
        final asked = change.action == supplierBusinessChangeDelete
            ? 'Asked to delete this row'
            : 'Asked for: ${supplierBusinessConfigSummary(change.proposed)}';
        return 'Rejected: ${change.rejectionReason}\n$asked';
      case SupplierBusinessRowState.approved:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final withAction = actionBuilder != null;
    return SupplierDetailsTableSection(
      title: 'Business Configuration',
      iconAsset: 'assets/icons/business_config.png',
      headerActions: headerActions,
      columns: [
        '#',
        'Item Category',
        'Item sub-category',
        'Item Type',
        'Monthly Capacity QTY',
        'Unit',
        'Status',
        if (withAction) 'Action',
      ],
      columnWidths: {
        0: const FlexColumnWidth(.35),
        1: const FlexColumnWidth(1.5),
        2: const FlexColumnWidth(1.8),
        3: const FlexColumnWidth(1.4),
        4: const FlexColumnWidth(1.5),
        5: const FlexColumnWidth(1.1),
        6: const FlexColumnWidth(1.6),
        if (withAction) 7: const FlexColumnWidth(1.4),
      },
      rows: [
        for (var i = 0; i < rows.length; i++)
          _row(i + 1, rows[i]),
      ],
    );
  }

  List<Widget> _row(int index, SupplierBusinessViewRow row) {
    final v = row.values;
    // A row asked to be deleted reads struck through until it is decided.
    final muted =
        row.state == SupplierBusinessRowState.pending &&
        row.change?.action == supplierBusinessChangeDelete;
    final tooltip = _tooltip(row);
    final status = SupplierBusinessStatusPill(row.statusLabel);
    return [
      _Cell('$index'),
      _Cell(supplierItemCategoryLabel(v.itemCategory), muted: muted),
      _Cell(v.itemSubCategory.isEmpty ? v.itemName : v.itemSubCategory, muted: muted),
      // Empty: every type of the sub-category.
      _Cell(v.itemType.isEmpty ? supplierAnyItemType : v.itemType, muted: muted),
      _Cell(_thousands(v.monthlyCapacityQty), muted: muted),
      _Cell(v.unit, muted: muted),
      tooltip.isEmpty ? status : Tooltip(message: tooltip, child: status),
      if (actionBuilder != null) actionBuilder!(row),
    ];
  }
}

/// Opens the change history of a supplier's Business Configuration: every
/// change, newest first, with who requested, approved or rejected it and
/// when.
Future<void> showSupplierBusinessHistoryDialog(
  BuildContext context,
  List<SupplierBusinessConfigChange> changes,
) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    backgroundColor: Colors.white,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720, maxHeight: 640),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Business Configuration History',
                    style: TextStyle(
                      color: Color(0xFF2F2F2F),
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (changes.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(
                    'No changes requested yet.',
                    style: TextStyle(color: Color(0xFF6B7280), fontSize: 13),
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: changes.length,
                  separatorBuilder: (_, _) => const Divider(height: 24),
                  itemBuilder: (_, i) => _HistoryEntry(changes[i]),
                ),
              ),
          ],
        ),
      ),
    ),
  ),
);

class _HistoryEntry extends StatelessWidget {
  final SupplierBusinessConfigChange change;
  const _HistoryEntry(this.change);

  @override
  Widget build(BuildContext context) {
    final before = change.before;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${change.actionLabel}: ${supplierBusinessConfigSummary(change.proposed)}',
                style: const TextStyle(
                  color: Color(0xFF2F2F2F),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SupplierBusinessStatusPill(change.statusLabel),
          ],
        ),
        if (change.action == supplierBusinessChangeEdit && before != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Was: ${supplierBusinessConfigSummary(before)}',
              style: const TextStyle(color: Color(0xFF6B7280), fontSize: 12),
            ),
          ),
        const SizedBox(height: 8),
        for (final step in change.steps)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 5, right: 8),
                  child: Icon(Icons.circle, size: 6, color: Color(0xFF9CA3AF)),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: const TextStyle(
                        color: Color(0xFF3E3E3E),
                        fontSize: 12,
                      ),
                      children: [
                        TextSpan(
                          text: step.label,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        TextSpan(
                          text:
                              ' — ${step.byName.isEmpty ? 'Unknown' : step.byName}'
                              '${step.byRole.isEmpty ? '' : ' (${step.byRole})'}'
                              ' · ${supplierBusinessDateTime(step.at)}',
                        ),
                        if (step.comment.isNotEmpty)
                          TextSpan(
                            text: '\n“${step.comment}”',
                            style: const TextStyle(color: Color(0xFF6B7280)),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
