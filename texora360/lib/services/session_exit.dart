/// Non-web implementation — see session_exit_web.dart for the web one.
///
/// On desktop there is no HTML login page to leave the app for, so signing
/// out stays inside the app and [Session.signOut] falls back to routing to
/// [LoginPage] (/dev/login).
library;

/// Returns false: nothing was navigated, the caller should route in-app.
Future<bool> leaveForLoginPage([String? url]) async => false;
