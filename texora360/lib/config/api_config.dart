// lib/config/api_config.dart
//
// Reads the backend URL from .env (loaded once in main.dart via
// flutter_dotenv): API_BASE_URL locally, STAGING_API_BASE_URL when the web
// build is served from a server (see baseUrl).
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_dotenv/flutter_dotenv.dart';

// Module ID
const String version = 'v0.1';

const String MODULE_ID = 'texora360';
const String MODULE_NAME = 'Texora360';

/// Whether the app runs on this machine: any non-web build (flutter run on
/// a device or desktop), or the web build served from localhost.
bool get _runsLocally {
  if (!kIsWeb) return true;
  final host = Uri.base.host.toLowerCase();
  return host == 'localhost' ||
      host == '0.0.0.0' ||
      host == '::1' ||
      host.startsWith('127.') ||
      host.endsWith('.localhost');
}

/// The backend URL, picked automatically: API_BASE_URL (the local backend)
/// when running locally, STAGING_API_BASE_URL when the web build is served
/// from any other host — so .env needn't be edited before running or
/// deploying. A .env without STAGING_API_BASE_URL uses API_BASE_URL
/// everywhere, as before.
String get baseUrl {
  final staging = _runsLocally
      ? ''
      : (dotenv.maybeGet('STAGING_API_BASE_URL') ?? '').trim();
  final configured = staging.isNotEmpty
      ? staging
      : dotenv.get('API_BASE_URL').trim();
  if (configured.isEmpty) {
    throw StateError('API_BASE_URL is not set in .env');
  }
  return configured.endsWith('/')
      ? configured.substring(0, configured.length - 1)
      : configured;
}

/// [queryParameters] values are a String, or an `Iterable<String>` to repeat
/// the parameter (`?category=A&category=B`), as [Uri.replace] takes them.
Uri apiUri(String path, [Map<String, dynamic>? queryParameters]) {
  return Uri.parse('$baseUrl$path').replace(
    queryParameters:
        (queryParameters == null || queryParameters.isEmpty)
            ? null
            : queryParameters,
  );
}
