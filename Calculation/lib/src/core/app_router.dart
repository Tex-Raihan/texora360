import 'package:flutter/widgets.dart';

/// Minimal navigation surface [SyncHelper.saveModel] needs to go to a
/// "success route" after saving. The host app supplies an implementation
/// wrapping its own router (e.g. go_router's `context.go`).
abstract class AppRouter {
  void go(BuildContext context, String location);
}
