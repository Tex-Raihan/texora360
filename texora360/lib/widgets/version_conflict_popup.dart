import 'package:flutter/material.dart';

import '../services/version_conflict.dart';
import 'confirmation_popup.dart';

/// Tells the user, in the application's standard message popup, that someone
/// else already updated what they were editing and that their change was not
/// saved. Call it from the `on VersionConflictException` branch of a save,
/// then refresh the page's state from [VersionConflictException.record].
///
/// ```dart
/// try {
///   await api.patchCostSheet(id, changes, version: sheet.version);
/// } on VersionConflictException catch (e) {
///   await showVersionConflictPopup(context, e);
///   setState(() => sheet = CostSheetDetail.fromJson(e.record!));
/// }
/// ```
Future<void> showVersionConflictPopup(
  BuildContext context,
  VersionConflictException conflict,
) {
  return showMessagePopup(
    context,
    title: 'Already Updated',
    message: conflict.friendlyMessage,
  );
}
