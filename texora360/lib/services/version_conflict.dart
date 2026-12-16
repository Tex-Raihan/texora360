import 'dart:convert';

/// Thrown when backend2 rejects a write with `409 version_conflict`: someone
/// else changed the same record (or the same field) after this client loaded
/// it, so nothing was saved. Carries what the UI needs to say so politely and
/// to refresh itself — [record] is the latest stored record, exactly as the
/// matching GET would return it.
///
/// A write that touched only *other* fields than the newer changes is not a
/// conflict: the server merges it and answers 200 (see
/// FetchApi.lastWriteMerged).
class VersionConflictException implements Exception {
  /// The server's own sentence ("Alice already updated this record (qty) …").
  final String message;

  /// The version the stored record is at now, and the one this client held.
  final int currentVersion;
  final int yourVersion;

  /// JSON field names that clash (empty for a whole-record write).
  final List<String> fields;

  /// Who made the clashing change, and when. Either may be empty/null.
  final String updatedBy;
  final DateTime? updatedAt;

  /// Set when the conflict is about one child row of the record (a cost sheet
  /// line item, an operational-breakdown row): its kind and id.
  final String? rowResource;
  final int? rowId;

  /// The latest record; null if the server could not attach it.
  final Map<String, dynamic>? record;

  const VersionConflictException({
    required this.message,
    this.currentVersion = 0,
    this.yourVersion = 0,
    this.fields = const [],
    this.updatedBy = '',
    this.updatedAt,
    this.rowResource,
    this.rowId,
    this.record,
  });

  /// Parses a non-2xx response; null unless it is a version conflict.
  static VersionConflictException? tryParse(int statusCode, String body) {
    if (statusCode != 409 || body.isEmpty) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    final error = decoded['error'];
    if (error is! Map<String, dynamic> || error['code'] != 'version_conflict') {
      return null;
    }
    final details = decoded['details'];
    final d = details is Map<String, dynamic>
        ? details
        : const <String, dynamic>{};
    final row = d['row'];
    final record = d['record'];
    return VersionConflictException(
      message: error['message'] as String? ?? '',
      currentVersion: (d['currentVersion'] as num?)?.toInt() ?? 0,
      yourVersion: (d['yourVersion'] as num?)?.toInt() ?? 0,
      fields: ((d['fields'] as List?) ?? const []).map((e) => '$e').toList(),
      updatedBy: d['updatedBy'] as String? ?? '',
      updatedAt: DateTime.tryParse(d['updatedAt'] as String? ?? ''),
      rowResource: row is Map<String, dynamic>
          ? row['resource'] as String?
          : null,
      rowId: row is Map<String, dynamic> ? (row['id'] as num?)?.toInt() : null,
      record: record is Map<String, dynamic> ? record : null,
    );
  }

  /// The clashing fields as readable labels ("buyerName" -> "Buyer name").
  List<String> get fieldLabels =>
      fields.where((f) => f != '*').map(humanizeFieldName).toList();

  /// A sentence for a popup: who, what, and that the page has been refreshed.
  String get friendlyMessage {
    final who = updatedBy.isNotEmpty ? updatedBy : 'Someone else';
    final what = rowResource == null ? 'this record' : 'one of these rows';
    final labels = fieldLabels;
    final fieldText = labels.isEmpty ? '' : ' (${labels.join(', ')})';
    return '$who already updated $what$fieldText.\n\n'
        'Your change was not saved. The page now shows the latest data, '
        'so please review it and apply your change again if it is still needed.';
  }

  @override
  String toString() => 'VersionConflictException: $message';
}

/// Turns a JSON field name into a label: `buyerName` -> `Buyer name`,
/// `setSMV` -> `Set SMV`.
String humanizeFieldName(String key) {
  if (key.isEmpty) return key;
  final words = key
      .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}')
      .replaceAll('_', ' ')
      .trim()
      .split(RegExp(r'\s+'))
      // Keep acronyms (SMV, FOB) as they are; lower-case the rest.
      .map((w) => w.length > 1 && w == w.toUpperCase() ? w : w.toLowerCase());
  final text = words.join(' ');
  return text[0].toUpperCase() + text.substring(1);
}
