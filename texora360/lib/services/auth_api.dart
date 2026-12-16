import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import 'api_error_message.dart';
import 'auth_storage.dart';

/// Thrown when backend2 rejects a login/refresh request.
class AuthException implements Exception {
  final int statusCode;
  final String message;

  /// The message for each rejected field, by its JSON name.
  final Map<String, String> fieldErrors;

  AuthException(this.statusCode, this.message, {this.fieldErrors = const {}});

  @override
  String toString() => 'AuthException($statusCode): $message';
}

/// Talks to backend2's auth endpoints (backend2/controllers/auth.go /
/// backend2/routes/routes.go):
///   POST /login
///   POST /refresh
///   POST /logout
///
/// [FetchApi] (fetchapi.dart) is the one that actually attaches the stored
/// token to business requests and calls [refresh] on a 401 — this class
/// only establishes/renews/ends the session.
class AuthApi {
  AuthApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _jsonHeaders = {'Content-Type': 'application/json'};

  /// POST /login. On success, persists the access/refresh token pair (and
  /// role/name) via [AuthStorage] — throws [AuthException] otherwise
  /// (backend2 sends {"error": "..."} on bad credentials, an unverified
  /// account, etc.), leaving any previously-stored session untouched.
  Future<void> login(String email, String password) async {
    final response = await _client.post(
      apiUri('/login'),
      headers: _jsonHeaders,
      body: jsonEncode({'email': email, 'password': password}),
    );
    final body = _decodeOrThrow(response);
    await AuthStorage.save(
      accessToken: body['token'] as String,
      refreshToken: body['refreshToken'] as String,
      role: body['role'] as String?,
      name: body['name'] as String?,
      permissions: permissionCodesFrom(body),
    );
  }

  /// POST /supplier/register (public) — creates the supplier's login and its
  /// draft application, and emails a 6-digit code. Throws [AuthException]
  /// with backend2's own message (409 email taken, 422 field errors, ...).
  Future<void> supplierRegister({
    required String supplierName,
    required String email,
    required String phoneCountryCode,
    required String phoneNumber,
    required String password,
    required String confirmPassword,
    required bool acceptTerms,
  }) async {
    final response = await _client.post(
      apiUri('/supplier/register'),
      headers: _jsonHeaders,
      body: jsonEncode({
        'supplierName': supplierName,
        'email': email,
        'phoneCountryCode': phoneCountryCode,
        'phoneNumber': phoneNumber,
        'password': password,
        'confirmPassword': confirmPassword,
        'acceptTerms': acceptTerms,
      }),
    );
    _decodeOrThrow(response);
  }

  /// POST /supplier/verify-otp (public). The right code verifies the email
  /// and answers like /login, so the session is stored here and the
  /// supplier can carry on straight to the General Information step.
  Future<void> supplierVerifyOtp(String email, String otp) async {
    final response = await _client.post(
      apiUri('/supplier/verify-otp'),
      headers: _jsonHeaders,
      body: jsonEncode({'email': email, 'otp': otp}),
    );
    final body = _decodeOrThrow(response);
    await AuthStorage.save(
      accessToken: body['token'] as String,
      refreshToken: body['refreshToken'] as String,
      role: body['role'] as String?,
      name: body['name'] as String?,
      permissions: permissionCodesFrom(body),
    );
  }

  /// POST /supplier/resend-otp (public) — a fresh code, at most once a
  /// minute (429 otherwise).
  Future<void> supplierResendOtp(String email) async {
    final response = await _client.post(
      apiUri('/supplier/resend-otp'),
      headers: _jsonHeaders,
      body: jsonEncode({'email': email}),
    );
    _decodeOrThrow(response);
  }

  /// Exchanges the stored refresh token for a new access token, rotating
  /// both (see backend2's RefreshAccessToken). Returns false — and clears
  /// the stored session — if there's no refresh token to use or backend2
  /// rejects it (expired/already-used), so the caller (FetchApi's 401
  /// retry, or routes.dart) knows to send the user back to /dev/login
  /// rather than retry forever.
  Future<bool> refresh() async {
    final refreshToken = await AuthStorage.refreshToken;
    if (refreshToken == null) return false;

    final response = await _client.post(
      apiUri('/refresh'),
      headers: _jsonHeaders,
      body: jsonEncode({'refreshToken': refreshToken}),
    );
    if (response.statusCode != 200) {
      await AuthStorage.clear();
      return false;
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    // /refresh re-reads the role's permissions, so a role edited on the
    // Role Permission page reaches this session too.
    await AuthStorage.save(
      accessToken: body['token'] as String,
      refreshToken: body['refreshToken'] as String,
      role: body['role'] as String?,
      permissions: permissionCodesFrom(body),
    );
    return true;
  }

  /// Revokes the refresh token server-side (best-effort — a network error
  /// here shouldn't block signing out locally) and always clears the local
  /// session.
  Future<void> logout() async {
    final refreshToken = await AuthStorage.refreshToken;
    if (refreshToken != null) {
      try {
        await _client.post(
          apiUri('/logout'),
          headers: _jsonHeaders,
          body: jsonEncode({'refreshToken': refreshToken}),
        );
      } catch (_) {
        // Best-effort — still clear the local session below.
      }
    }
    await AuthStorage.clear();
  }

  Map<String, dynamic> _decodeOrThrow(http.Response response) {
    final hasBody = response.body.isNotEmpty;
    final decoded = hasBody ? jsonDecode(response.body) : null;

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded as Map<String, dynamic>;
    }

    final message =
        (decoded is Map<String, dynamic>
            ? errorMessageFromBody(decoded) ?? _fieldErrorsMessage(decoded)
            : null) ??
        'Request failed';
    final errors = decoded is Map<String, dynamic> ? decoded['errors'] : null;
    throw AuthException(
      response.statusCode,
      message,
      fieldErrors: {
        if (errors is List)
          for (final error in errors)
            if (error is Map<String, dynamic>)
              '${error['field']}': '${error['message']}',
      },
    );
  }

  /// A 422's `{"errors": [{"field", "tag", "message"}, ...]}` as one line.
  String? _fieldErrorsMessage(Map<String, dynamic> decoded) {
    final errors = decoded['errors'];
    if (errors is! List) return null;
    final messages = [
      for (final error in errors)
        if (error is Map<String, dynamic> &&
            (error['message'] as String? ?? '').isNotEmpty)
          error['message'] as String,
    ];
    return messages.isEmpty ? null : messages.join(', ');
  }

  void close() => _client.close();
}

/// The `permissions` code list of a /login, /refresh or /me body, or null
/// when the body has none (an older backend) so stored codes are kept.
List<String>? permissionCodesFrom(Map<String, dynamic> body) {
  final raw = body['permissions'];
  return raw is List ? [for (final code in raw) '$code'] : null;
}
