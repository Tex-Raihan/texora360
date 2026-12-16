/// A single HTTP response as seen by [ApiClient] callers.
class ApiResponse {
  final dynamic data;
  final int? statusCode;
  final Map<String, String> headers;

  ApiResponse({required this.data, this.statusCode, this.headers = const {}});

  String? header(String name) => headers[name.toLowerCase()];
}

/// Thrown by [ApiClient] implementations on request failure.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final dynamic response;

  ApiException(this.message, {this.statusCode, this.response});

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Minimal HTTP surface that [BaseModel] and [SyncHelper] need.
///
/// The `calculation` package has no direct dependency on Dio, Flutter's
/// networking stack, or any particular auth scheme — the host app supplies
/// an implementation (see `ApiClientAdapter` in scan_qr_mer) wrapping its
/// own HTTP client.
abstract class ApiClient {
  Future<ApiResponse> get(String path, {Map<String, String>? queryParameters, Map<String, String>? headers});

  Future<ApiResponse> post(String path, {dynamic data, Map<String, String>? headers});

  Future<ApiResponse> put(String path, {dynamic data, Map<String, String>? headers});

  Future<ApiResponse> delete(String path, {Map<String, String>? headers});
}
