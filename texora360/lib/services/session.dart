import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../providers/live_events_provider.dart';
import 'auth_api.dart';
import 'auth_storage.dart';
import 'permission_service.dart';
import 'table_filter_store.dart';
// Web leaves the app for web/auth/login.html; every other platform routes
// in-app to LoginPage. See the two implementations for why.
import 'session_exit.dart'
    if (dart.library.js_interop) 'session_exit_web.dart';

/// The one place the app ends a session.
///
/// The sidebar's Logout button used to be an empty `onTap: () {}`, which
/// meant tokens survived in shared_preferences and web/index.html's auth
/// gate kept letting the browser straight back into the app. Everything
/// that has to be forgotten on the way out belongs here, not at the call
/// site.
class Session {
  const Session._();

  /// Revokes the refresh token server-side (best-effort), drops the local
  /// session and any per-user UI state, then shows the sign-in screen.
  ///
  /// Safe to call from a button's onTap: it never throws, because a failed
  /// network call must not leave the user stuck in a half-signed-out app.
  ///
  /// [webLoginUrl] picks a different sign-in page on web (the supplier
  /// portal passes its own); staff sign-outs leave it null.
  static Future<void> signOut(BuildContext context, {String? webLoginUrl}) async {
    final router = GoRouter.of(context);
    // Nothing stays permitted once signed out.
    context.read<PermissionService>().clear();
    // …nor subscribed to the workflow feed (absent from the supplier app).
    context.read<LiveEvents?>()?.stop();
    final authApi = AuthApi();

    try {
      // POST /logout + AuthStorage.clear(); tolerates being offline.
      await authApi.logout();
    } catch (_) {
      // Fall through — the local clear below is what actually signs out.
    } finally {
      authApi.close();
    }

    // Belt and braces: AuthApi.logout() clears storage itself, but if it
    // threw before getting there the token would survive.
    await AuthStorage.clear();

    // Saved table filters/sorts are per-user; TableFilterStore.clearAll's
    // own doc comment asks to be called from exactly here.
    await TableFilterStore.clearAll();

    if (await leaveForLoginPage(webLoginUrl)) return;
    router.go('/dev/login');
  }
}
