/// Supplies the current user's auth token/id to [BaseModel]/[SyncHelper]
/// without the package depending on the host app's session/auth module.
abstract class TokenProvider {
  /// The bearer token for the currently signed-in user, or null if signed out.
  Future<String?> currentToken();

  /// The currently signed-in user's id, or null if signed out.
  Future<String?> currentUserId();
}
