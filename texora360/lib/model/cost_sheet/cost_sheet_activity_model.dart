/// One field-level change inside a [CostSheetActivity] — mirrors
/// backend2's activity.Change: [path] locates the leaf in the saved record
/// (`items[id=812].price`), [action] is `added` / `removed` / `updated`.
class ActivityChange {
  final String path;
  final String field;
  final String action;
  final Object? oldValue;
  final Object? newValue;

  const ActivityChange({
    required this.path,
    required this.field,
    required this.action,
    this.oldValue,
    this.newValue,
  });

  factory ActivityChange.fromJson(Map<String, dynamic> json) => ActivityChange(
    path: json['path'] as String? ?? '',
    field: json['field'] as String? ?? '',
    action: json['action'] as String? ?? '',
    oldValue: json['oldValue'],
    newValue: json['newValue'],
  );
}

/// One recorded write to a cost sheet (GET /cost-sheets/:id/activities):
/// who made it, when, and every field it changed.
class CostSheetActivity {
  final int id;
  final String actorName;

  /// The role the write was made under (users.role), e.g. "Merchandiser".
  final String actorRole;

  /// create / update / patch / delete, or comment / message for a row a
  /// user wrote rather than a change to the sheet.
  final String action;
  final DateTime? createdAt;
  final List<ActivityChange> changes;

  const CostSheetActivity({
    required this.id,
    required this.actorName,
    this.actorRole = '',
    this.action = '',
    this.createdAt,
    this.changes = const [],
  });

  factory CostSheetActivity.fromJson(Map<String, dynamic> json) =>
      CostSheetActivity(
        id: (json['id'] as num?)?.toInt() ?? 0,
        actorName: json['actorName'] as String? ?? '',
        actorRole: json['actorRole'] as String? ?? '',
        action: json['action'] as String? ?? '',
        createdAt: DateTime.tryParse('${json['createdAt'] ?? ''}')?.toLocal(),
        changes: [
          for (final change in (json['changes'] as List? ?? const []))
            if (change is Map<String, dynamic>) ActivityChange.fromJson(change),
        ],
      );
}
