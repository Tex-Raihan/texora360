import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Persists the access/refresh token pair backend2's /login and /refresh
/// endpoints issue (backend2/controllers/auth.go), plus the minimal
/// identity claims returned alongside them. [FetchApi]/[AuthApi] attach
/// `Authorization: Bearer <token>` to every request from [accessToken], and
/// routes.dart's redirect guard uses [isSignedIn] to decide whether a
/// session exists at all.
class AuthStorage {
  static const _accessTokenKey = 'auth_access_token';
  static const _refreshTokenKey = 'auth_refresh_token';
  static const _roleKey = 'auth_role';
  static const _nameKey = 'auth_name';
  // The role's switched-on permission codes (see PermissionService). Also
  // written by web/auth/auth.js's saveSession, so keep the key in step.
  static const _permissionsKey = 'auth_permissions';

  static Future<void> save({
    required String accessToken,
    required String refreshToken,
    String? role,
    String? name,
    List<String>? permissions,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accessTokenKey, accessToken);
    await prefs.setString(_refreshTokenKey, refreshToken);
    if (role != null) await prefs.setString(_roleKey, role);
    if (name != null) await prefs.setString(_nameKey, name);
    if (permissions != null) await savePermissions(permissions);
  }

  static Future<void> savePermissions(List<String> permissions) async =>
      (await SharedPreferences.getInstance()).setStringList(
        _permissionsKey,
        permissions,
      );

  static Future<String?> get accessToken async =>
      (await SharedPreferences.getInstance()).getString(_accessTokenKey);

  static Future<String?> get refreshToken async =>
      (await SharedPreferences.getInstance()).getString(_refreshTokenKey);

  static Future<String?> get role async =>
      (await SharedPreferences.getInstance()).getString(_roleKey);

  static Future<String?> get name async =>
      (await SharedPreferences.getInstance()).getString(_nameKey);

  /// Numeric user id carried by backend2 in the access-token `uid` claim.
  /// Used for presentation decisions such as aligning the signed-in user's
  /// chat bubbles; authorization still happens exclusively on the server.
  static Future<int?> get userId async {
    final token = await accessToken;
    if (token == null) return null;
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      final value = payload is Map<String, dynamic> ? payload['uid'] : null;
      return value is num ? value.toInt() : int.tryParse('$value');
    } catch (_) {
      return null;
    }
  }

  /// Empty when none were stored (e.g. a session from before permissions
  /// were sent) — PermissionService refreshes them from GET /me.
  static Future<List<String>> get permissions async =>
      (await SharedPreferences.getInstance()).getStringList(_permissionsKey) ??
      const [];

  static Future<bool> get isSignedIn async => (await accessToken) != null;

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accessTokenKey);
    await prefs.remove(_refreshTokenKey);
    await prefs.remove(_roleKey);
    await prefs.remove(_nameKey);
    await prefs.remove(_permissionsKey);
  }
}
