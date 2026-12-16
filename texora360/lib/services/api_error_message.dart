/// Reads the human-readable message out of a non-2xx JSON body, accepting
/// both error shapes backend2 sends: the older ad-hoc `{"error": "..."}`
/// and httpx.Fail's envelope `{"error": {"code": "...", "message":
/// "..."}}` (backend2/internal/platform/httpx/httpx.go), which newer
/// handlers use. Returns null when neither is present, so callers can fall
/// back to their own default text.
///
/// Reading `error` as a plain String is what made every response from a
/// httpx.Fail handler blow up with "Instance of '_JsonMap' is not a
/// subtype of type 'String?'" instead of surfacing the API's own message.
library;

String? errorMessageFromBody(Map<String, dynamic> decoded) {
  final error = decoded['error'];
  if (error is String) return error.isEmpty ? null : error;
  if (error is Map<String, dynamic>) {
    final message = error['message'];
    if (message is String && message.isNotEmpty) return message;
    final code = error['code'];
    if (code is String && code.isNotEmpty) return code;
  }
  return null;
}
