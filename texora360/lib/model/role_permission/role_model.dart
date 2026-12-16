/// One template choice stored on a role: [code] is the
/// RolePermissionTemplate code (e.g. `cs_view_all`), [value] whether the role
/// has it.
class RolePermissionSelection {
  final String code;
  final bool value;

  const RolePermissionSelection({required this.code, required this.value});

  factory RolePermissionSelection.fromJson(Map<String, dynamic> json) {
    return RolePermissionSelection(
      code: json['code'] as String? ?? '',
      value: json['value'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {'code': code, 'value': value};
}

/// A row of the backend `roles` table.
///
/// [permissions] is empty for a role that was never configured; the server
/// stores the whole template catalog (true and false) once it is saved.
class Role {
  final int id;

  /// The record version as loaded; sent back as `If-Match` on edit/delete.
  final int version;
  final String name;
  final String description;
  final List<RolePermissionSelection> permissions;

  const Role({
    this.id = 0,
    this.version = 1,
    required this.name,
    this.description = '',
    this.permissions = const [],
  });

  factory Role.fromJson(Map<String, dynamic> json) {
    final raw = json['permissions'];
    return Role(
      id: (json['id'] as num?)?.toInt() ?? 0,
      version: (json['version'] as num?)?.toInt() ?? 1,
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      permissions: raw is List
          ? raw
                .map(
                  (e) => RolePermissionSelection.fromJson(
                    e as Map<String, dynamic>,
                  ),
                )
                .toList()
          : const [],
    );
  }

  /// Number of permissions the role has switched on.
  int get enabledCount => permissions.where((p) => p.value).length;
}
