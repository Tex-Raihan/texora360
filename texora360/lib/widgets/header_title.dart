import 'package:flutter/material.dart';
import '../theme/app_text_styles.dart';
import '../utility/responsive.dart';
import 'selecting_and_copying_text.dart';

/// Large "Header 1" page title, e.g. "Order Book".
///
/// Laptop (1024-1440) → 16px w600.
/// Other breakpoints → uses the breakpoint's pageTitleStyle
///   (mobile/tablet/desktop = 24px w600).
///
/// All screens that use HeaderTitle pick up the same laptop override,
/// so the Order Book, Dropped Orders, Buyer, TNA, etc. headers stay
/// consistent. Desktop and other breakpoints keep their original size.
class HeaderTitle extends StatelessWidget {
  final String title;

  /// Draws the title with [SelectableOverflowText], so it can be selected and
  /// copied. Off by default; a page opts in.
  final bool selectable;

  const HeaderTitle({super.key, required this.title, this.selectable = false});

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final responsive = Responsive.pageTitleStyle(context);

    final style = AppTextStyles.pageTitle.copyWith(
      // 🆕 laptop → 16px; others → responsive default (24px).
      fontSize: isLaptop ? 16 : responsive.fontSize,
      fontWeight: isLaptop ? FontWeight.w600 : responsive.fontWeight,
    );

    return selectable
        ? SelectableOverflowText(title, style: style)
        : Text(title, style: style);
  }
}
