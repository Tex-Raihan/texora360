import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../model/permission/permission_codes.dart';
import '../models/nav_item.dart';
import '../services/permission_service.dart';
import '../services/session.dart';
import '../theme/app_text_styles.dart';

/// Whether the signed-in user's role has [code] (see PermissionService).
bool canDo(BuildContext context, String code) =>
    context.read<PermissionService>().can(code);

/// Like [canDo], but false instead of throwing when no PermissionService is
/// provided (pages built in isolation, e.g. in tests).
bool canDoOrFalse(BuildContext context, String code) =>
    context.read<PermissionService?>()?.can(code) ?? false;

/// For an action: true when the role has [code]; otherwise shows the "no
/// permission" popup and returns false.
///
///     if (!await ensurePermission(context, PermissionCodes.obCreateOrder)) {
///       return;
///     }
Future<bool> ensurePermission(BuildContext context, String code) async {
  if (canDo(context, code)) return true;
  await showPermissionDeniedDialog(context, code);
  return false;
}

/// The popup shown when the role lacks [code], naming the permission as the
/// Role Permission page words it.
Future<void> showPermissionDeniedDialog(BuildContext context, String code) {
  final name = permissionCodeNames[code];
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('No permission', style: AppTextStyles.pageTitle),
      content: Text(
        name == null
            ? "You don't have permission to do this ($code)."
            : "You don't have permission to do this.\n\n$name",
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

/// Wraps a page its route opens: shows [child] when the role has [code];
/// otherwise shows the "no permission" popup and leaves for the first page
/// the role may open ([firstAllowedRoute]) — so a page hidden from the
/// sidebar can't be reached by URL or link either. The Dashboard is where
/// the app starts rather than a page the user asked for, so a role without
/// it is taken to its first page without the popup. A role that may open
/// no page at all gets a notice with a Log out button.
class PermissionGate extends StatefulWidget {
  const PermissionGate({
    super.key,
    required this.code,
    this.orCodes = const [],
    required this.child,
  });

  final String code;

  /// Other codes any one of which also opens the page (e.g. the PO approval
  /// queue, which Audit and the CEO each open with their own code).
  final List<String> orCodes;
  final Widget child;

  @override
  State<PermissionGate> createState() => _PermissionGateState();
}

class _PermissionGateState extends State<PermissionGate> {
  bool _handled = false;

  @override
  Widget build(BuildContext context) {
    final permissions = context.watch<PermissionService>();
    if (!permissions.ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (permissions.can(widget.code) || permissions.canAny(widget.orCodes)) {
      _handled = false;
      return widget.child;
    }
    final target = firstAllowedRoute(permissions.can);
    final here = GoRouterState.of(context).uri.path;
    final canLeave = target != null && target != here;
    final quiet = widget.code == PermissionCodes.dashViewPage && canLeave;
    if (!_handled) {
      _handled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        if (!quiet) await showPermissionDeniedDialog(this.context, widget.code);
        if (mounted && canLeave) this.context.go(target);
      });
    }
    if (quiet) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              target == null
                  ? 'No pages are assigned to your role. '
                        'Please contact your administrator.'
                  : "You don't have permission to open this page.",
              style: AppTextStyles.pageTitle,
              textAlign: TextAlign.center,
            ),
            if (target == null) ...[
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => Session.signOut(context),
                child: const Text('Log out'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
