import 'package:flutter/material.dart';

import '../../../services/fetchapi.dart';
import 'uns_status_popup.dart';

/// Makes a USN clickable: a tap opens the USN popup for [itemId] (its fields
/// by category), without "Add query" — only the USN Pool page offers that.
///
/// Wrap the USN text with it; the text keeps its own style and selection.
/// A [itemId] of 0 (a row with no item behind it) is not clickable.
class UsnLink extends StatelessWidget {
  const UsnLink({
    super.key,
    required this.itemId,
    required this.child,
    this.csNumber = '',
    this.usn = '',
    this.api,
  });

  final int itemId;
  final String csNumber;
  final String usn;
  final Widget child;

  /// Injectable for tests; defaults to a fresh [FetchApi].
  final FetchApi? api;

  @override
  Widget build(BuildContext context) {
    if (itemId == 0) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: DefaultSelectionStyle.merge(
        mouseCursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showUsnPopup(
            context,
            api: api ?? FetchApi(),
            itemId: itemId,
            csNumber: csNumber,
            usn: usn,
          ),
          child: child,
        ),
      ),
    );
  }
}
