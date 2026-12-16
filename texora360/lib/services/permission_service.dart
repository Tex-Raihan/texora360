import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'auth_storage.dart';
import 'fetchapi.dart';

/// What the signed-in user's role may do: the permission codes switched on
/// for it on the Role Permission page (backend2 rbac.EffectivePermissionCodes
/// — ADMIN gets every code). Pages and actions ask [can] with a
/// [PermissionCodes] constant (lib/model/permission/permission_codes.dart);
/// for an action, `ensurePermission` (lib/widgets/permission_guard.dart) also
/// shows the "no permission" popup.
///
/// Provided once at the app root (main.dart). The codes come with /login and
/// /refresh (stored by AuthStorage); [start] loads them and then re-reads
/// them from GET /me, so a role edited since the last login applies as soon
/// as the app opens.
class PermissionService extends ChangeNotifier {
  /// The app's PermissionService, or null where none is provided (a widget
  /// test that pumps one page on its own) — for shared widgets like the
  /// sidebar, which then show everything rather than fail.
  static PermissionService? maybeOf(BuildContext context, {bool listen = true}) {
    try {
      return Provider.of<PermissionService>(context, listen: listen);
    } on ProviderNotFoundException {
      return null;
    }
  }

  Set<String> _codes = const {};
  bool _ready = false;

  /// False until [start] has loaded the stored codes and tried a refresh —
  /// page guards wait for it rather than briefly treating everything as
  /// denied.
  bool get ready => _ready;

  bool can(String code) => _codes.contains(code);

  bool canAny(Iterable<String> codes) => codes.any(_codes.contains);

  Future<void> start() async {
    await load();
    await refresh();
    _ready = true;
    notifyListeners();
  }

  /// Takes the codes AuthStorage holds — call after a sign-in stores new
  /// ones.
  Future<void> load() async {
    _codes = (await AuthStorage.permissions).toSet();
    notifyListeners();
  }

  /// Re-reads the codes from GET /me and stores them. Keeps the current ones
  /// when signed out or the request fails.
  Future<void> refresh() async {
    if (!await AuthStorage.isSignedIn) return;
    final api = FetchApi();
    try {
      final codes = await api.fetchMyPermissions();
      if (codes == null) return;
      await AuthStorage.savePermissions(codes);
      _codes = codes.toSet();
      notifyListeners();
    } catch (_) {
      // Offline or server error: the stored codes stay in effect.
    } finally {
      api.close();
    }
  }

  /// Sign-out: nothing is permitted until the next sign-in.
  void clear() {
    _codes = const {};
    notifyListeners();
  }
}
