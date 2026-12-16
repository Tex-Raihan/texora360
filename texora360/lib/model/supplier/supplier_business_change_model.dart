import '../buyer/buyer_json_helpers.dart';
import 'supplier_model.dart';

/// A supplier's own request, from the portal Profile, to add, edit or delete
/// one Business Configuration row — mirrors backend2's
/// SupplierBusinessConfigChange. It goes Source → Audit → CEO; only the
/// CEO's approval changes the live rows, so bids keep matching the last
/// approved ones until then.
class SupplierBusinessConfigChange {
  final int id;
  final int supplierId;

  /// The live row an edit or delete is about; null for an add (until the
  /// CEO approves it).
  final int? configId;

  /// [supplierBusinessChangeAdd], [supplierBusinessChangeEdit] or
  /// [supplierBusinessChangeDelete].
  final String action;

  /// The proposed row (for a delete, the row being deleted).
  final SupplierBusinessConfig proposed;

  /// The live row as it was when the change was requested (edit/delete).
  final SupplierBusinessConfig? before;

  final String status;
  final String rejectionReason;
  final DateTime? decidedAt;
  final String requestedByName;
  final DateTime? requestedAt;
  final List<SupplierBusinessChangeStep> steps;

  const SupplierBusinessConfigChange({
    this.id = 0,
    this.supplierId = 0,
    this.configId,
    this.action = supplierBusinessChangeAdd,
    this.proposed = const SupplierBusinessConfig(),
    this.before,
    this.status = '',
    this.rejectionReason = '',
    this.decidedAt,
    this.requestedByName = '',
    this.requestedAt,
    this.steps = const [],
  });

  factory SupplierBusinessConfigChange.fromJson(Map<String, dynamic> json) {
    final before = json['before'];
    final configId = buyerIntFrom(json['configId']);
    return SupplierBusinessConfigChange(
      id: buyerIntFrom(json['id']),
      supplierId: buyerIntFrom(json['supplierId']),
      configId: configId == 0 ? null : configId,
      action: json['action'] as String? ?? supplierBusinessChangeAdd,
      proposed: SupplierBusinessConfig.fromJson(json),
      before: before is Map<String, dynamic>
          ? SupplierBusinessConfig.fromJson(before)
          : null,
      status: json['status'] as String? ?? '',
      rejectionReason: json['rejectionReason'] as String? ?? '',
      decidedAt: buyerParseDateTime(json['decidedAt']),
      requestedByName: json['createdByName'] as String? ?? '',
      requestedAt: buyerParseDateTime(json['created_at']),
      steps: [
        for (final s in json['steps'] as List? ?? const [])
          if (s is Map<String, dynamic>) SupplierBusinessChangeStep.fromJson(s),
      ],
    );
  }

  /// Still waiting on Source, Audit or the CEO.
  bool get isOpen => supplierBusinessChangeOpenStatuses.contains(status);

  /// Rejected and not yet hidden by the supplier.
  bool get isRejected => status == supplierBusinessChangeRejected;

  /// Who acts next: "Source", "Audit" or "CEO"; '' once decided.
  String get waitingOn => switch (status) {
    supplierBusinessChangePendingSource => 'Source',
    supplierBusinessChangePendingAudit => 'Audit',
    supplierBusinessChangePendingCeo => 'CEO',
    _ => '',
  };

  /// The status as the tables show it: "Pending Source", "Deletion –
  /// Pending CEO", "Approved", "Rejected"…
  String get statusLabel {
    if (isOpen) {
      final pending = 'Pending $waitingOn';
      return action == supplierBusinessChangeDelete
          ? 'Deletion – $pending'
          : pending;
    }
    return switch (status) {
      supplierBusinessChangeApproved => 'Approved',
      supplierBusinessChangeRejected => 'Rejected',
      supplierBusinessChangeDismissed => 'Rejected',
      supplierBusinessChangeWithdrawn => 'Withdrawn',
      _ => status,
    };
  }

  /// "Add", "Edit" or "Delete".
  String get actionLabel => switch (action) {
    supplierBusinessChangeEdit => 'Edit',
    supplierBusinessChangeDelete => 'Delete',
    _ => 'Add',
  };
}

/// One step of a change's trail.
class SupplierBusinessChangeStep {
  final String action;
  final String fromStatus;
  final String toStatus;
  final String comment;
  final String byName;
  final String byRole;
  final DateTime? at;

  const SupplierBusinessChangeStep({
    this.action = '',
    this.fromStatus = '',
    this.toStatus = '',
    this.comment = '',
    this.byName = '',
    this.byRole = '',
    this.at,
  });

  factory SupplierBusinessChangeStep.fromJson(Map<String, dynamic> json) =>
      SupplierBusinessChangeStep(
        action: json['action'] as String? ?? '',
        fromStatus: json['fromStatus'] as String? ?? '',
        toStatus: json['toStatus'] as String? ?? '',
        comment: json['comment'] as String? ?? '',
        byName: json['byName'] as String? ?? '',
        byRole: json['byRole'] as String? ?? '',
        at: buyerParseDateTime(json['at']),
      );

  /// What happened, for the history: "Requested", "Approved by Audit"…
  String get label => switch (action) {
    'requested' => 'Requested',
    'source_approved' => 'Approved by Source',
    'audit_approved' => 'Approved by Audit',
    'ceo_approved' => 'Approved by CEO',
    'rejected' => 'Rejected',
    'withdrawn' => 'Withdrawn',
    'dismissed' => 'Dismissed',
    _ => action,
  };
}

const String supplierBusinessChangeAdd = 'add';
const String supplierBusinessChangeEdit = 'edit';
const String supplierBusinessChangeDelete = 'delete';

const String supplierBusinessChangePendingSource = 'pending_source';
const String supplierBusinessChangePendingAudit = 'pending_audit';
const String supplierBusinessChangePendingCeo = 'pending_ceo';
const String supplierBusinessChangeApproved = 'approved';
const String supplierBusinessChangeRejected = 'rejected';
const String supplierBusinessChangeWithdrawn = 'withdrawn';
const String supplierBusinessChangeDismissed = 'dismissed';

const List<String> supplierBusinessChangeOpenStatuses = [
  supplierBusinessChangePendingSource,
  supplierBusinessChangePendingAudit,
  supplierBusinessChangePendingCeo,
];

/// How a Business Configuration row stands.
enum SupplierBusinessRowState { approved, pending, rejected }

/// One row of the Business Configuration table: a live row, or a change
/// waiting on it, as [supplierBusinessConfigView] merges them.
class SupplierBusinessViewRow {
  /// What the row shows: the proposed values of an open add or edit, the
  /// live row otherwise.
  final SupplierBusinessConfig values;

  /// The live row (null for an add not yet approved).
  final SupplierBusinessConfig? live;

  /// The open or rejected change on this row, if any.
  final SupplierBusinessConfigChange? change;

  final SupplierBusinessRowState state;

  const SupplierBusinessViewRow({
    required this.values,
    required this.state,
    this.live,
    this.change,
  });

  /// "Approved", "Pending Source", "Deletion – Pending Audit", "Rejected".
  String get statusLabel => change == null || state == SupplierBusinessRowState.approved
      ? 'Approved'
      : change!.statusLabel;

  /// The rejection reason, when rejected.
  String get reason => state == SupplierBusinessRowState.rejected
      ? change?.rejectionReason ?? ''
      : '';

  /// The live values an open edit would replace.
  SupplierBusinessConfig? get previous =>
      change?.action == supplierBusinessChangeEdit && change!.isOpen ? live : null;
}

/// The Business Configuration table's rows: every live row — with the
/// values its open edit proposes, or marked for deletion, or rejected — then
/// the open and rejected adds. [changes] come newest first (as both GETs
/// return them); only the newest change of a row counts, so a withdrawn or
/// dismissed one leaves the row plainly approved.
List<SupplierBusinessViewRow> supplierBusinessConfigView(
  List<SupplierBusinessConfig> configs,
  List<SupplierBusinessConfigChange> changes,
) {
  final latestByRow = <int, SupplierBusinessConfigChange>{};
  for (final c in changes) {
    final id = c.configId;
    if (id != null && c.action != supplierBusinessChangeAdd) {
      latestByRow.putIfAbsent(id, () => c);
    }
  }

  final rows = <SupplierBusinessViewRow>[];
  for (final config in configs) {
    final c = latestByRow[config.meta.id];
    if (c != null && c.isOpen) {
      rows.add(
        SupplierBusinessViewRow(
          values: c.action == supplierBusinessChangeEdit ? c.proposed : config,
          live: config,
          change: c,
          state: SupplierBusinessRowState.pending,
        ),
      );
    } else if (c != null && c.isRejected) {
      rows.add(
        SupplierBusinessViewRow(
          values: config,
          live: config,
          change: c,
          state: SupplierBusinessRowState.rejected,
        ),
      );
    } else {
      rows.add(
        SupplierBusinessViewRow(
          values: config,
          live: config,
          state: SupplierBusinessRowState.approved,
        ),
      );
    }
  }

  for (final c in changes.reversed) {
    if (c.action != supplierBusinessChangeAdd) continue;
    if (c.isOpen) {
      rows.add(
        SupplierBusinessViewRow(
          values: c.proposed,
          change: c,
          state: SupplierBusinessRowState.pending,
        ),
      );
    } else if (c.isRejected) {
      rows.add(
        SupplierBusinessViewRow(
          values: c.proposed,
          change: c,
          state: SupplierBusinessRowState.rejected,
        ),
      );
    }
  }
  return rows;
}
