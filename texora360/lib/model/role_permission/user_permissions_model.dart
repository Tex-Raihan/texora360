import 'app_user_model.dart';
import 'role_model.dart';

/// One user's permissions as backend2 returns them
/// (GET /users/:id/permissions): what their role switches on, and the codes
/// set differently for this user alone.
class UserPermissions {
  final AppUser user;

  /// Every catalog code with whether the user's role switches it on.
  final List<RolePermissionSelection> rolePermissions;

  /// The codes this user has differently from the role.
  final List<RolePermissionSelection> overrides;

  const UserPermissions({
    required this.user,
    this.rolePermissions = const [],
    this.overrides = const [],
  });

  factory UserPermissions.fromJson(Map<String, dynamic> json) {
    List<RolePermissionSelection> list(Object? raw) => raw is List
        ? raw
              .map(
                (e) =>
                    RolePermissionSelection.fromJson(e as Map<String, dynamic>),
              )
              .toList()
        : const [];
    return UserPermissions(
      user: AppUser.fromJson(json['user'] as Map<String, dynamic>? ?? const {}),
      rolePermissions: list(json['rolePermissions']),
      overrides: list(json['overrides']),
    );
  }

  /// Code -> on, for the role.
  Map<String, bool> get roleValues => {
    for (final p in rolePermissions) p.code: p.value,
  };

  /// The codes switched on for this user: the role's, with the overrides.
  Set<String> get effectiveCodes {
    final on = roleValues;
    for (final o in overrides) {
      on[o.code] = o.value;
    }
    return {
      for (final e in on.entries)
        if (e.value) e.key,
    };
  }
}
