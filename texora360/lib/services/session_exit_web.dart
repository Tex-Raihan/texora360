/// Web implementation — see session_exit.dart for the non-web one.
library;

import 'package:web/web.dart' as web;

/// Leaves the Flutter app entirely and loads web/auth/login.html, the one
/// sign-in screen the web build uses (web/index.html's auth gate sends
/// unauthenticated visitors to the same place on a cold start).
///
/// A full document navigation rather than a router push, so the app's state
/// is torn down with the session — and `replace` rather than `assign` so the
/// back button can't return to a signed-out app shell.
///
/// [url], when given, is an absolute path to load instead (the supplier
/// portal's own login page).
Future<bool> leaveForLoginPage([String? url]) async {
  if (url != null) {
    web.window.location.replace(url);
    return true;
  }
  final base = web.window.location.pathname;
  // Resolve against the deploy's base path (`flutter build web --base-href`),
  // so this works when the app isn't served from the domain root.
  final root = base.endsWith('/')
      ? base
      : base.substring(0, base.lastIndexOf('/') + 1);
  web.window.location.replace('${root}auth/login.html');
  return true;
}
