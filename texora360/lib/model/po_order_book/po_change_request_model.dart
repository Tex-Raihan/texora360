import 'dart:convert';

import 'po_order_book_json_helpers.dart';
import 'po_order_book_model.dart';
import 'po_order_book_summary_model.dart';

/// An edit request on an Approved PO — mirrors backend2
/// models.PoChangeRequest. Qty, PO FOB, PO number and cancellation need
/// Audit's approval; until then the PO keeps its approved figures and shows
/// as Edit Requested.
class PoChangeRequest {
  final int id;
  final int poId;
  final int orderBookId;

  /// One or more of [PoChangeType].
  final List<String> changeTypes;
  final String newPoNumber;
  final double newPoFob;
  final List<PoOrderBookMatrixEntry> newMatrix;
  final int newPoQty;
  final double newPoValue;
  final bool cancel;

  /// {field: {old, new}} — what the approval screen shows.
  final Map<String, ({dynamic old, dynamic next})> fieldDiffs;
  final String reason;
  final List<String> warnings;

  /// [PoChangeRequestStatus] code.
  final String status;
  final String requestedByName;
  final DateTime? requestedAt;
  final String decidedByName;
  final DateTime? decidedAt;
  final String decisionComment;
  final int? resultPoId;

  // Filled on the Audit queue (GET /po-orderbook/approvals) only.
  final String poNumber;
  final String buyerName;
  final String orderNo;
  final String styleNum;
  final int currentQty;
  final double currentFob;
  final double currentValue;

  const PoChangeRequest({
    this.id = 0,
    this.poId = 0,
    this.orderBookId = 0,
    this.changeTypes = const [],
    this.newPoNumber = '',
    this.newPoFob = 0,
    this.newMatrix = const [],
    this.newPoQty = 0,
    this.newPoValue = 0,
    this.cancel = false,
    this.fieldDiffs = const {},
    this.reason = '',
    this.warnings = const [],
    this.status = '',
    this.requestedByName = '',
    this.requestedAt,
    this.decidedByName = '',
    this.decidedAt,
    this.decisionComment = '',
    this.resultPoId,
    this.poNumber = '',
    this.buyerName = '',
    this.orderNo = '',
    this.styleNum = '',
    this.currentQty = 0,
    this.currentFob = 0,
    this.currentValue = 0,
  });

  /// The request in a few words: "Qty 1000 → 1200; FOB 2.5 → 2.8".
  String get summary {
    if (cancel) return 'Cancel PO';
    final parts = <String>[];
    String fmt(dynamic v) => v is num
        ? (v == v.roundToDouble() ? v.toInt().toString() : v.toString())
        : '$v';
    for (final key in const ['poNumber', 'poQty', 'poFob', 'poValue']) {
      final d = fieldDiffs[key];
      if (d == null) continue;
      final label = switch (key) {
        'poNumber' => 'PO No',
        'poQty' => 'Qty',
        'poFob' => 'FOB',
        _ => 'Value',
      };
      parts.add('$label ${fmt(d.old)} → ${fmt(d.next)}');
    }
    return parts.join('; ');
  }

  factory PoChangeRequest.fromJson(Map<String, dynamic> json) {
    List<String> strings(dynamic v) {
      if (v is String && v.isNotEmpty) {
        try {
          v = jsonDecode(v);
        } catch (_) {
          return const [];
        }
      }
      return v is List
          ? [
              for (final e in v)
                if (e is String) e,
            ]
          : const [];
    }

    final rawDiffs = json['fieldDiffs'];
    final diffs = <String, ({dynamic old, dynamic next})>{};
    if (rawDiffs is Map) {
      rawDiffs.forEach((k, v) {
        if (v is Map) diffs['$k'] = (old: v['old'], next: v['new']);
      });
    }
    final rawMatrix = json['newMatrix'];
    final resultId = poOrderBookIntFrom(json['resultPoId']);
    return PoChangeRequest(
      id: poOrderBookIntFrom(json['id']),
      poId: poOrderBookIntFrom(json['poId']),
      orderBookId: poOrderBookIntFrom(json['orderBookId']),
      changeTypes: strings(json['changeTypes']),
      newPoNumber: json['newPoNumber'] as String? ?? '',
      newPoFob: poOrderBookDoubleFrom(json['newPoFob']),
      newMatrix: rawMatrix is List
          ? [
              for (final e in rawMatrix)
                if (e is Map<String, dynamic>)
                  PoOrderBookMatrixEntry.fromJson(e),
            ]
          : const [],
      newPoQty: poOrderBookIntFrom(json['newPoQty']),
      newPoValue: poOrderBookDoubleFrom(json['newPoValue']),
      cancel: json['cancel'] as bool? ?? false,
      fieldDiffs: diffs,
      reason: json['reason'] as String? ?? '',
      warnings: strings(json['warnings']),
      status: json['status'] as String? ?? '',
      requestedByName: json['requestedByName'] as String? ?? '',
      requestedAt: poOrderBookParseDateTime(json['requestedAt']),
      decidedByName: json['decidedByName'] as String? ?? '',
      decidedAt: poOrderBookParseDateTime(json['decidedAt']),
      decisionComment: json['decisionComment'] as String? ?? '',
      resultPoId: resultId == 0 ? null : resultId,
      poNumber: json['poNumber'] as String? ?? '',
      buyerName: json['buyerName'] as String? ?? '',
      orderNo: json['orderNo'] as String? ?? '',
      styleNum: json['styleNum'] as String? ?? '',
      currentQty: poOrderBookIntFrom(json['currentQty']),
      currentFob: poOrderBookDoubleFrom(json['currentFob']),
      currentValue: poOrderBookDoubleFrom(json['currentValue']),
    );
  }
}

/// backend2 models.PoChangeType*.
abstract final class PoChangeType {
  static const qtyIncrease = 'qty_increase';
  static const qtyDecrease = 'qty_decrease';
  static const qtyChange = 'qty_change';
  static const poNumber = 'po_number';
  static const fob = 'fob';
  static const cancel = 'cancel';
}

/// A PO waiting for Audit, as the approval queue lists it.
class PoApprovalRow {
  final PoOrderBookSummary po;
  final String orderNo;
  final String styleNum;
  final String factory;
  final double styleFob;
  final String merchant;

  const PoApprovalRow({
    required this.po,
    this.orderNo = '',
    this.styleNum = '',
    this.factory = '',
    this.styleFob = 0,
    this.merchant = '',
  });

  factory PoApprovalRow.fromJson(Map<String, dynamic> json) => PoApprovalRow(
    po: PoOrderBookSummary.fromJson(json),
    orderNo: json['orderNo'] as String? ?? '',
    styleNum: json['styleNum'] as String? ?? '',
    factory: json['factory'] as String? ?? '',
    styleFob: poOrderBookDoubleFrom(json['styleFob']),
    merchant: json['merchant'] as String? ?? '',
  );
}

/// GET /po-orderbook/approvals — Audit's queue.
class PoApprovalQueue {
  final List<PoApprovalRow> pos;
  final List<PoChangeRequest> changeRequests;

  const PoApprovalQueue({this.pos = const [], this.changeRequests = const []});

  factory PoApprovalQueue.fromJson(Map<String, dynamic> json) =>
      PoApprovalQueue(
        pos: [
          for (final e in json['pos'] as List? ?? const [])
            if (e is Map<String, dynamic>) PoApprovalRow.fromJson(e),
        ],
        changeRequests: [
          for (final e in json['changeRequests'] as List? ?? const [])
            if (e is Map<String, dynamic>) PoChangeRequest.fromJson(e),
        ],
      );
}

/// The live PO already holding a PO number (backend2 models.DuplicatePoInfo)
/// — named so the merchant can find its owner when several merchants share
/// a buyer.
class DuplicatePoInfo {
  final String poNumber;
  final int poId;
  final int orderBookId;
  final String orderNo;
  final String styleNum;
  final String buyerName;
  final String status;
  final String createdByName;

  const DuplicatePoInfo({
    this.poNumber = '',
    this.poId = 0,
    this.orderBookId = 0,
    this.orderNo = '',
    this.styleNum = '',
    this.buyerName = '',
    this.status = '',
    this.createdByName = '',
  });

  factory DuplicatePoInfo.fromJson(Map<String, dynamic> json) =>
      DuplicatePoInfo(
        poNumber: json['poNumber'] as String? ?? '',
        poId: poOrderBookIntFrom(json['poId']),
        orderBookId: poOrderBookIntFrom(json['orderBookId']),
        orderNo: json['orderNo'] as String? ?? '',
        styleNum: json['styleNum'] as String? ?? '',
        buyerName: json['buyerName'] as String? ?? '',
        status: json['status'] as String? ?? '',
        createdByName: json['createdByName'] as String? ?? '',
      );

  /// "on G26-144 (style STY-A), created by Asha"
  String get where {
    final order = orderNo.isNotEmpty ? orderNo : 'order #$orderBookId';
    final style = styleNum.isNotEmpty ? ' (style $styleNum)' : '';
    final who = createdByName.isNotEmpty ? createdByName : 'another user';
    return 'on $order$style, created by $who';
  }
}

/// One entry of a PO's activity timeline (GET /activities/poorderbook/:id).
class PoActivityEntry {
  final int id;
  final String action;
  final String message;
  final String actorName;
  final String actorRole;
  final DateTime? createdAt;
  final List<({String path, dynamic old, dynamic next})> changes;

  const PoActivityEntry({
    this.id = 0,
    this.action = '',
    this.message = '',
    this.actorName = '',
    this.actorRole = '',
    this.createdAt,
    this.changes = const [],
  });

  factory PoActivityEntry.fromJson(Map<String, dynamic> json) {
    final raw = json['changes'];
    return PoActivityEntry(
      id: poOrderBookIntFrom(json['id']),
      action: json['action'] as String? ?? '',
      message: json['message'] as String? ?? '',
      actorName: json['actorName'] as String? ?? '',
      actorRole: json['actorRole'] as String? ?? '',
      createdAt: poOrderBookParseDateTime(json['createdAt']),
      changes: raw is List
          ? [
              for (final c in raw)
                if (c is Map)
                  (
                    path: '${c['path'] ?? ''}',
                    old: c['oldValue'],
                    next: c['newValue'],
                  ),
            ]
          : const [],
    );
  }

  /// Short label for the timeline step.
  String get actionLabel => switch (action) {
    'create' => 'Created',
    'update' || 'patch' => 'Modified',
    'delete' => 'Deleted',
    'submit' => 'Submitted',
    'approve' => 'Approved',
    'approved_with_cost_sheet' => 'Approved with cost sheet',
    'reject' => 'Rejected',
    'cancel' => 'Cancelled',
    'edit_request' => 'Edit requested',
    'edit_approved' => 'Edit approved',
    'edit_rejected' => 'Edit rejected',
    'superseded' => 'Superseded',
    'comment' => 'Comment',
    _ => action,
  };
}
