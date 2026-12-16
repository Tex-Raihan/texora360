import '../status/statusmap.dart';
import 'po_order_book_json_helpers.dart';

/// One replaced PO sheet / sales contract — an entry of
/// `PoOrderBook.attachmentHistory` (backend2 models.PoAttachmentVersion).
/// Kept so an old file stays viewable after a new one replaces it.
class PoAttachmentVersion {
  /// 'poSheet' or 'salesContract'.
  final String field;
  final String url;
  final DateTime? replacedAt;
  final String replacedByName;

  const PoAttachmentVersion({
    this.field = '',
    this.url = '',
    this.replacedAt,
    this.replacedByName = '',
  });

  String get fieldLabel =>
      field == 'salesContract' ? 'Sales Contract' : 'PO Sheet';

  factory PoAttachmentVersion.fromJson(Map<String, dynamic> json) =>
      PoAttachmentVersion(
        field: json['field'] as String? ?? '',
        url: json['url'] as String? ?? '',
        replacedAt: poOrderBookParseDateTime(json['replacedAt']),
        replacedByName: json['replacedByName'] as String? ?? '',
      );
}

/// A PO's approval state and its server-computed figures — the read-only
/// part of backend2's PoOrderBook (models/po_status.go): the server works
/// these out or stamps them, and never takes them from a request body.
class PoWorkflow {
  /// [PoStatus] code. Empty only on a PO not saved yet.
  final String status;

  /// PO qty (each colour row's order qty once) and PO value = qty × PO FOB,
  /// as the server last computed them.
  final int poQty;
  final double poValue;

  final String submittedByName;
  final DateTime? submittedAt;

  /// Audit's approval, which sent the PO on to the CEO; [approvedByName] is
  /// then the CEO's final approval.
  final String auditApprovedByName;
  final DateTime? auditApprovedAt;
  final String approvedByName;
  final DateTime? approvedAt;
  final String rejectedByName;
  final DateTime? rejectedAt;

  /// Audit's comment on its last decision (the rejection reason, or a note
  /// on an approval).
  final String decisionComment;

  /// The two records of an approved PO number change.
  final int? supersedesPoId;
  final int? supersededByPoId;

  /// Who uploaded the AI Extract source file, and when.
  final String uploadedByName;
  final DateTime? uploadedAt;

  final List<PoAttachmentVersion> attachmentHistory;

  final String createdByName;
  final String updatedByName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const PoWorkflow({
    this.status = '',
    this.poQty = 0,
    this.poValue = 0,
    this.submittedByName = '',
    this.submittedAt,
    this.auditApprovedByName = '',
    this.auditApprovedAt,
    this.approvedByName = '',
    this.approvedAt,
    this.rejectedByName = '',
    this.rejectedAt,
    this.decisionComment = '',
    this.supersedesPoId,
    this.supersededByPoId,
    this.uploadedByName = '',
    this.uploadedAt,
    this.attachmentHistory = const [],
    this.createdByName = '',
    this.updatedByName = '',
    this.createdAt,
    this.updatedAt,
  });

  /// The status to act on: a saved row with no status is read as Approved,
  /// like the server does; an unsaved PO is a Draft.
  String get effectiveStatus => status.isEmpty ? PoStatus.draft : status;

  factory PoWorkflow.fromJson(Map<String, dynamic> json) {
    int? optionalId(dynamic v) {
      final id = poOrderBookIntFrom(v);
      return id == 0 ? null : id;
    }

    final rawHistory = json['attachmentHistory'];
    return PoWorkflow(
      status: json['status'] as String? ?? '',
      poQty: poOrderBookIntFrom(json['poQty']),
      poValue: poOrderBookDoubleFrom(json['poValue']),
      submittedByName: json['submittedByName'] as String? ?? '',
      submittedAt: poOrderBookParseDateTime(json['submittedAt']),
      auditApprovedByName: json['auditApprovedByName'] as String? ?? '',
      auditApprovedAt: poOrderBookParseDateTime(json['auditApprovedAt']),
      approvedByName: json['approvedByName'] as String? ?? '',
      approvedAt: poOrderBookParseDateTime(json['approvedAt']),
      rejectedByName: json['rejectedByName'] as String? ?? '',
      rejectedAt: poOrderBookParseDateTime(json['rejectedAt']),
      decisionComment: json['decisionComment'] as String? ?? '',
      supersedesPoId: optionalId(json['supersedesPoId']),
      supersededByPoId: optionalId(json['supersededByPoId']),
      uploadedByName: json['uploadedByName'] as String? ?? '',
      uploadedAt: poOrderBookParseDateTime(json['uploadedAt']),
      attachmentHistory: rawHistory is List
          ? [
              for (final e in rawHistory)
                if (e is Map<String, dynamic>) PoAttachmentVersion.fromJson(e),
            ]
          : const [],
      createdByName: json['createdByName'] as String? ?? '',
      updatedByName: json['updatedByName'] as String? ?? '',
      createdAt: poOrderBookParseDateTime(json['created_at']),
      updatedAt: poOrderBookParseDateTime(json['updated_at']),
    );
  }
}

/// Reads `aiFields` (a JSON array of field names) into a set.
Set<String> poAiFieldsFrom(dynamic value) => value is List
    ? {
        for (final e in value)
          if (e is String && e.isNotEmpty) e,
      }
    : const {};
