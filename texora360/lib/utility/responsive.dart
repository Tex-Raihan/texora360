import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

enum DeviceType { mobile, tablet, laptop, desktop }

/// Fixed-size box model for an action button.
class ButtonSpec {
  final double width;
  final double height;
  final double borderRadius;
  final double borderWidth;
  final EdgeInsets padding;
  final double gap;
  final double fontSize;
  final FontWeight fontWeight;

  const ButtonSpec({
    required this.width,
    required this.height,
    required this.borderRadius,
    required this.borderWidth,
    required this.padding,
    required this.gap,
    required this.fontSize,
    required this.fontWeight,
  });
}

/// Full sizing/typography spec for one breakpoint.
class ResponsiveSpec {
  final EdgeInsets pagePadding;

  final double sidebarWidth;
  final double sidebarPaddingTop;
  final TextStyle sidebarSectionHeaderStyle;
  final TextStyle sidebarNavItemStyle;

  final TextStyle pageTitleStyle;

  final ButtonSpec actionButton;

  final TextStyle tableHeaderStyle;
  final TextStyle tableDataStyle;

  const ResponsiveSpec({
    required this.pagePadding,
    required this.sidebarWidth,
    required this.sidebarPaddingTop,
    required this.sidebarSectionHeaderStyle,
    required this.sidebarNavItemStyle,
    required this.pageTitleStyle,
    required this.actionButton,
    required this.tableHeaderStyle,
    required this.tableDataStyle,
  });
}

class Responsive {
  static final TextStyle _base = GoogleFonts.inter(
    color: const Color(0xFF191919),
  );

  /// Last width that still gets the compact laptop design.
  ///
  /// The desktop design needs a full-size quarter card (140px donut + 12px
  /// padding either side = 164px) four across inside a half-width chart
  /// column, which only fits from about 1812px of screen: below that the
  /// Capacity Trend cards overflowed their row between 1441 and ~1810.
  /// The laptop design therefore runs up to 1820 and desktop starts above
  /// it. (Page-local `width < 1441` checks — order book, TNA, filters —
  /// are deliberately untouched and still switch at 1440.)
  static const double laptopMaxWidth = 1820;

  // ── Breakpoints ──
  // mobile   : width <  600
  // tablet   : 600  <= width <  1024
  // laptop   : 1024 <= width <= 1820   (1820 itself counts as laptop)
  // desktop  : width >  1820
  static DeviceType getDeviceType(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;

    if (width < 600) {
      return DeviceType.mobile;
    } else if (width < 1024) {
      return DeviceType.tablet;
    } else if (width <= laptopMaxWidth) {
      return DeviceType.laptop;
    } else {
      return DeviceType.desktop;
    }
  }

  static bool isMobile(BuildContext context) =>
      getDeviceType(context) == DeviceType.mobile;

  static bool isTablet(BuildContext context) =>
      getDeviceType(context) == DeviceType.tablet;

  static bool isLaptop(BuildContext context) =>
      getDeviceType(context) == DeviceType.laptop;

  static bool isDesktop(BuildContext context) =>
      getDeviceType(context) == DeviceType.desktop;

  // 🆕 ADDED: "compact table" range — used by the 4 table-typography
  //    helpers below. 1024 ≤ width < 1920 → compact 10px look.
  static bool _isCompactTableWidth(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= 1024 && w < 1920;
  }

  // ── Per-breakpoint specs ──

  static ResponsiveSpec get _mobileSpec => ResponsiveSpec(
    pagePadding: const EdgeInsets.all(12),
    sidebarWidth: 300,
    sidebarPaddingTop: 24,
    sidebarSectionHeaderStyle: _base.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.2,
    ),
    sidebarNavItemStyle: _base.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w500,
      height: 1.2,
    ),
    pageTitleStyle: _base.copyWith(fontSize: 24, fontWeight: FontWeight.w600),
    actionButton: const ButtonSpec(
      width: 120,
      height: 46,
      borderRadius: 6,
      borderWidth: 1,
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      gap: 8,
      fontSize: 16,
      fontWeight: FontWeight.w600,
    ),
    tableHeaderStyle: _base.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.2,
    ),
    tableDataStyle: _base.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.2,
    ),
  );

  static ResponsiveSpec get _tabletSpec => ResponsiveSpec(
    pagePadding: const EdgeInsets.all(16),
    sidebarWidth: 300,
    sidebarPaddingTop: 24,
    sidebarSectionHeaderStyle: _base.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.2,
    ),
    sidebarNavItemStyle: _base.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w500,
      height: 1.2,
    ),
    pageTitleStyle: _base.copyWith(fontSize: 24, fontWeight: FontWeight.w600),
    actionButton: const ButtonSpec(
      width: 120,
      height: 46,
      borderRadius: 6,
      borderWidth: 1,
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      gap: 8,
      fontSize: 16,
      fontWeight: FontWeight.w600,
    ),
    tableHeaderStyle: _base.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.2,
    ),
    tableDataStyle: _base.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.2,
    ),
  );

  /// Confirmed from Figma — laptop / 1440 breakpoint (also used up to
  /// [laptopMaxWidth]).
  static ResponsiveSpec get _laptopSpec => ResponsiveSpec(
    pagePadding: const EdgeInsets.all(24),
    sidebarWidth: 250,
    sidebarPaddingTop: 24,
    sidebarSectionHeaderStyle: _base.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.2,
      letterSpacing: 0,
    ),
    sidebarNavItemStyle: _base.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 1.2,
      letterSpacing: 0,
    ),
    pageTitleStyle: _base.copyWith(
      fontSize: 20,
      fontWeight: FontWeight.w600,
      height: 1.2,
      letterSpacing: 0,
    ),
    actionButton: const ButtonSpec(
      width: 120,
      height: 37,
      borderRadius: 4,
      borderWidth: 1,
      padding: EdgeInsets.only(top: 13.5, right: 12, bottom: 13.5, left: 12),
      gap: 8,
      fontSize: 12,
      fontWeight: FontWeight.w500,
    ),
    tableHeaderStyle: _base.copyWith(
      fontSize: 10,
      fontWeight: FontWeight.w500,
      height: 1.2,
      letterSpacing: 0,
    ),
    tableDataStyle: _base.copyWith(
      fontSize: 10,
      fontWeight: FontWeight.w500,
      height: 1.2,
      letterSpacing: 0,
    ),
  );

  static ResponsiveSpec get _desktopSpec => ResponsiveSpec(
    pagePadding: const EdgeInsets.all(24),
    sidebarWidth: 300,
    sidebarPaddingTop: 24,
    sidebarSectionHeaderStyle: _base.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.2,
    ),
    sidebarNavItemStyle: _base.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w500,
      height: 1.2,
    ),
    pageTitleStyle: _base.copyWith(fontSize: 24, fontWeight: FontWeight.w600),
    actionButton: const ButtonSpec(
      width: 120,
      height: 46,
      borderRadius: 6,
      borderWidth: 1,
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      gap: 8,
      fontSize: 16,
      fontWeight: FontWeight.w600,
    ),
    tableHeaderStyle: _base.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.2,
    ),
    tableDataStyle: _base.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      height: 1.2,
    ),
  );

  static ResponsiveSpec specFor(BuildContext context) {
    switch (getDeviceType(context)) {
      case DeviceType.mobile:
        return _mobileSpec;
      case DeviceType.tablet:
        return _tabletSpec;
      case DeviceType.laptop:
        return _laptopSpec;
      case DeviceType.desktop:
        return _desktopSpec;
    }
  }

  // ── Convenience accessors ──

  static EdgeInsets pagePadding(BuildContext context) =>
      specFor(context).pagePadding;

  static double sidebarWidth(BuildContext context) =>
      specFor(context).sidebarWidth;

  static double sidebarPaddingTop(BuildContext context) =>
      specFor(context).sidebarPaddingTop;

  static TextStyle sidebarSectionHeaderStyle(BuildContext context) =>
      specFor(context).sidebarSectionHeaderStyle;

  static TextStyle sidebarNavItemStyle(BuildContext context) =>
      specFor(context).sidebarNavItemStyle;

  static TextStyle pageTitleStyle(BuildContext context) =>
      specFor(context).pageTitleStyle;

  static ButtonSpec actionButtonSpec(BuildContext context) =>
      specFor(context).actionButton;

  static TextStyle tableHeaderStyle(BuildContext context) =>
      specFor(context).tableHeaderStyle;

  static TextStyle tableDataStyle(BuildContext context) =>
      specFor(context).tableDataStyle;

  // ══════════════════════════════════════════════════════════════════
  // Table typography helpers used by universal_table_widget.dart
  //
  // Each takes a BuildContext + a base TextStyle (the "desktop" look).
  // In the compact range (1024 ≤ width < 1920) they return a compact
  // override; outside it they return the base unchanged.
  // ══════════════════════════════════════════════════════════════════

  /// Row cell text (td). Compact → 10 / w500, else base unchanged.
  static TextStyle tableRowText(BuildContext context, TextStyle base) {
    if (!_isCompactTableWidth(context)) return base;
    return base.copyWith(
      fontSize: 10,
      fontWeight: FontWeight.w500,
      height: 1.2,
      letterSpacing: 0,
    );
  }

  /// Header cell text (th). Compact → 10 / w500, else base unchanged.
  static TextStyle tableHeaderText(BuildContext context, TextStyle base) {
    if (!_isCompactTableWidth(context)) return base;
    return base.copyWith(
      fontSize: 10,
      fontWeight: FontWeight.w500,
      height: 1.2,
      letterSpacing: 0,
    );
  }

  /// Header sub-text (e.g. "(Risk Score)"). Compact → 8 / w500.
  static TextStyle tableHeaderSubText(BuildContext context, TextStyle base) {
    if (!_isCompactTableWidth(context)) return base;
    return base.copyWith(
      fontSize: 8,
      fontWeight: FontWeight.w500,
      height: 1.2,
      letterSpacing: 0,
    );
  }

  /// Badge text (Health / Stage / Priority). Compact → 10 / w500.
  static TextStyle tableBadgeText(BuildContext context, TextStyle base) {
    if (!_isCompactTableWidth(context)) return base;
    return base.copyWith(
      fontSize: 10,
      fontWeight: FontWeight.w500,
      height: 1,
      letterSpacing: 0,
    );
  }
}