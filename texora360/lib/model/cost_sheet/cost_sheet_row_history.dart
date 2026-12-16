/// One cost sheet row's History — what the History pane of a line's popup
/// lists. For a Revision Log row that is who raised it, who changed each
/// field, who submitted it, who passed, approved or sent it back, and who
/// removed it; for any other line, who changed what.
///
/// It is read from the sheet's activity log (GET /cost-sheets/:id/activities):
/// every write records its leaf changes at paths like
/// `items[id=812].price`, `items[id=812].revisionStatus` or
/// `orderRevisions[id=5].status`, and this picks out the ones about one row.
library;

import '../../models/item_detail_comment_model.dart';
import '../status/statusmap.dart';
import 'cost_sheet_activity_model.dart';
import 'revision_log_update_order_model.dart';

/// Which table a row lives in, as the activity log names its array.
enum CostSheetRowTable {
  /// Item lines, item Revision Log rows included.
  items('items', 'revisionStatus'),

  /// Operational Breakdown rows, Revision Log ones included.
  itemSets('itemSets', 'revisionStatus'),

  /// "Update Order Information" (FOB / SMV) Revision Log rows.
  orderRevisions('orderRevisions', 'status');

  /// The array name in a change path.
  final String array;

  /// The field that carries the row's approval status.
  final String statusField;

  const CostSheetRowTable(this.array, this.statusField);
}

/// Captions for the fields people edit; any other field is spelled out
/// from its name ("shipmentDate" → "Shipment Date").
const Map<String, String> _labels = {
  'itemName': 'Item Name',
  'itemType': 'Type',
  'description': 'Description',
  'source': 'Source',
  'gsm': 'GSM',
  'um': 'Unit',
  'yy': 'Consumption',
  'wastage': 'Wastage',
  'price': 'Price',
  'quantity': 'Quantity',
  'qty': 'Quantity',
  'totalQty': 'Total Qty',
  'yarnCount': 'Yarn Count',
  'loopLength': 'Loop Length',
  'gauge': 'Gauge',
  'shrinkageLength': 'Shrinkage Length',
  'shrinkageWidth': 'Shrinkage Width',
  'finishType': 'Finish Type',
  'developSupplier': 'Developer Supplier',
  'status': 'Status',
  'reason': 'Reason',
  'comment': 'Comment',
  'changeType': 'Change Type',
  'revisionType': 'Revision Type',
  'currentFob': 'Current FOB',
  'latestFob': 'New FOB',
  'currentSmv': 'Current SMV',
  'latestSmv': 'New SMV',
  'setSMV': 'SMV',
  'setMC': 'MC / Line',
  'targetPercent': 'Efficiency',
};

/// Bookkeeping columns every save touches — never worth a line.
const Set<String> _noise = {
  'id',
  'version',
  'created_at',
  'updated_at',
  'deleted_at',
  'createdAt',
  'updatedAt',
  'createdByName',
  'createdByRole',
  'updatedByName',
  'updatedByRole',
  'changeReason',
  'ouId',
  'ouName',
  'ouGid',
  'costSheetId',
  'orderBookId',
  'visibility',
  'revision',
};

/// Fields shown with a $.
const Set<String> _money = {'price', 'currentFob', 'latestFob', 'value'};

/// The History pane's entries for row [rowId] of [table], newest first
/// (the order [activities] come in). [formatDate] formats each write's
/// time the way the pane shows it.
List<HistoryEntry> costSheetRowHistory(
  CostSheetRowTable table,
  int rowId,
  List<CostSheetActivity> activities, {
  required String Function(DateTime) formatDate,
}) {
  // `items[id=812]` anywhere in the path (a full save nests it under
  // `costSheet.`), followed by the field, or nothing for the row itself.
  final row = RegExp(
    '(?:^|\\.)${RegExp.escape(table.array)}\\[id=$rowId\\](?:\\.(.*))?\$',
  );
  final out = <HistoryEntry>[];
  for (final activity in activities) {
    if (activity.action == 'comment' || activity.action == 'message') {
      continue;
    }
    final leaves = <(String, ActivityChange)>[];
    for (final change in activity.changes) {
      final m = row.firstMatch(change.path);
      if (m != null) leaves.add((m.group(1) ?? '', change));
    }
    if (leaves.isEmpty) continue;

    final author = activity.actorName.trim().isEmpty
        ? 'Someone'
        : activity.actorRole.trim().isEmpty
        ? activity.actorName.trim()
        : '${activity.actorName.trim()} (${activity.actorRole.trim()})';
    final when = activity.createdAt == null
        ? ''
        : formatDate(activity.createdAt!);
    HistoryEntry entry(String text) =>
        HistoryEntry(authorName: author, change: text, when: when);

    Object? newValue(String field) {
      for (final (f, c) in leaves) {
        if (f == field) return c.newValue;
      }
      return null;
    }

    final isRevision =
        table == CostSheetRowTable.orderRevisions ||
        newValue('revision') == true ||
        leaves.any((l) => l.$1 == 'revisionStatus');
    final noun = isRevision ? 'revision' : 'line';

    // Removed: hidden (how every cost sheet row is deleted) or every leaf
    // gone.
    final hidden = leaves.any(
      (l) => l.$1 == 'visibility' && l.$2.newValue == false,
    );
    if (hidden || leaves.every((l) => l.$2.action == 'removed')) {
      out.add(entry('Removed this $noun'));
      continue;
    }

    // Raised / added: every leaf new. Says what it was raised with, and
    // whether it went straight to Audit in the same save.
    if (leaves.every((l) => l.$2.action == 'added')) {
      final status = '${newValue(table.statusField) ?? ''}';
      final submitted = _statusMove(table, status);
      if (submitted != null && status != _draftStatus(table)) {
        out.add(entry('$submitted ($status)'));
      }
      final summary = [
        for (final f in const [
          'changeType',
          'revisionType',
          'itemName',
          'price',
          'quantity',
          'wastage',
          'latestFob',
          'latestSmv',
          'reason',
        ])
          if (newValue(f) != null && '${newValue(f)}'.trim().isNotEmpty)
            '${_label(f)} '
                '${f == 'changeType' ? RevisionOrderChangeType.label('${newValue(f)}') : _value(f, newValue(f))}',
      ];
      out.add(
        entry(
          isRevision
              ? 'Raised this revision'
                    '${summary.isEmpty ? '' : ' — ${summary.join(', ')}'}'
              : 'Added this line'
                    '${summary.isEmpty ? '' : ' — ${summary.join(', ')}'}',
        ),
      );
      continue;
    }

    // An edit and/or a status move: one line each. The status move comes
    // first — it is the headline of an approver's write.
    final lines = <String>[];
    for (final (field, change) in leaves) {
      if (field != table.statusField || change.action == 'removed') continue;
      final from = '${change.oldValue ?? ''}';
      final to = '${change.newValue ?? ''}';
      lines.add(
        '${_statusMove(table, to) ?? 'Changed Status'} '
        '(${from.isEmpty ? '—' : from} → $to)',
      );
    }
    for (final (field, change) in leaves) {
      if (field.isEmpty || field == table.statusField) continue;
      final leaf = field.split('.').last.replaceAll(RegExp(r'\[.*$'), '');
      if (_noise.contains(leaf)) continue;
      final label = _label(leaf);
      lines.add(switch (change.action) {
        'added' => 'Set $label to ${_value(leaf, change.newValue)}',
        'removed' => 'Cleared $label (was ${_value(leaf, change.oldValue)})',
        _ =>
          'Change $label ${_value(leaf, change.oldValue)} To '
              '${_value(leaf, change.newValue)}',
      });
    }
    out.addAll(lines.map(entry));
  }
  return out;
}

String _draftStatus(CostSheetRowTable table) =>
    table == CostSheetRowTable.orderRevisions
    ? RevisionOrderStatus.draft
    : CostSheetRevisionStatus.raised;

/// What reaching [status] means for the row, or null for a status that is
/// not a step of the Revision Log flow.
String? _statusMove(CostSheetRowTable table, String status) {
  if (table == CostSheetRowTable.orderRevisions) {
    return switch (status) {
      RevisionOrderStatus.draft => 'Saved as draft',
      RevisionOrderStatus.audit => 'Submitted to Audit',
      RevisionOrderStatus.resendAudit => 'Resubmitted to Audit',
      RevisionOrderStatus.ceo => 'Approved by Audit, sent to CEO',
      RevisionOrderStatus.resendCeo => 'Resubmitted to CEO',
      RevisionOrderStatus.auditSentBack => 'Sent back by Audit',
      RevisionOrderStatus.ceoSentBack => 'Sent back by CEO',
      RevisionOrderStatus.approved => 'Approved by CEO',
      _ => null,
    };
  }
  return switch (status) {
    CostSheetRevisionStatus.raised => 'Moved back to raised',
    CostSheetRevisionStatus.submitted => 'Submitted to Audit',
    CostSheetRevisionStatus.ceo => 'Approved by Audit, sent to CEO',
    CostSheetRevisionStatus.rejected => 'Sent back',
    CostSheetRevisionStatus.approved => 'Approved',
    _ => null,
  };
}

String _label(String field) {
  final known = _labels[field];
  if (known != null) return known;
  final spaced = field
      .replaceAll('_', ' ')
      .replaceAllMapped(RegExp(r'(?<=[a-z0-9])([A-Z])'), (m) => ' ${m[1]}');
  return spaced.isEmpty ? field : spaced[0].toUpperCase() + spaced.substring(1);
}

/// A recorded value: whole numbers without decimals, money with $, wastage
/// with %, long text cut short, "—" for nothing.
String _value(String field, Object? value) {
  if (value == null || '$value'.isEmpty) return '—';
  if (value is Map || value is List) return '(changed)';
  if (value is bool) return value ? 'Yes' : 'No';
  if (value is num) {
    final text = value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : '$value';
    if (_money.contains(field)) return '\$$text';
    if (field == 'wastage') return '$text%';
    return text;
  }
  final text = '$value';
  // The comment Audit / the CEO enter when sending a row back is the
  // reason for it, so it is shown in full.
  if (field == 'comment') return text;
  return text.length > 80 ? '${text.substring(0, 80)}…' : text;
}
