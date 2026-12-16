import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:texora360/utility/responsive.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'search_widget.dart';

/// Solid "primary" action button, e.g. "+ Add Order". Defaults to
/// [AppColors.buttonBg]; pass [backgroundColor] for variants like a selected
/// filter chip. Pass [width]/[borderRadius]/[padding] for a fixed-size
/// variant like "Add Now" — left null to hug the label as usual.
class PrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Widget? iconWidget;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderWidth;
  final double? width;
  final double? height;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final bool iconLeading;
  final bool useSubmitTextStyle;
  final double? fontSize;
  final FontWeight? fontWeight;
  final double iconSize;
  final bool expandForText;

  const PrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.iconWidget,
    this.onPressed,
    this.backgroundColor,
    this.borderColor,
    this.borderWidth = 1,
    this.width,
    this.height,
    this.borderRadius = 8,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.iconLeading = false,
    this.useSubmitTextStyle = false,
    this.fontSize,
    this.fontWeight,
    this.iconSize = 16,
    this.expandForText = false,
  });

  /// The fixed-size "Add Now" confirm button used across the order-book
  /// forms and its dialogs — 155×46 (hug), 6px radius, 20/13.5 padding.
  const PrimaryButton.addNow({
    super.key,
    this.onPressed,
    this.fontSize,
    this.fontWeight,
    this.expandForText = false,
  }) : label = 'Add Now',
       icon = null,
       iconWidget = null,
       backgroundColor = null,
       borderColor = null,
       borderWidth = 1,
       width = 155,
       height = 46,
       borderRadius = 6,
       padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 13.5),
       iconLeading = false,
       useSubmitTextStyle = false,
       iconSize = 16;

  /// Fixed-size submit button used by cost-sheet approval actions.
  const PrimaryButton.submitToApproval({super.key, this.onPressed})
    : label = 'Submit',
      icon = null,
      iconWidget = null,
      backgroundColor = null,
      borderColor = null,
      borderWidth = 1,
      width = 140,
      height = 46,
      borderRadius = 6,
      padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 13.5),
      iconLeading = false,
      useSubmitTextStyle = true,
      fontSize = null,
      fontWeight = null,
      iconSize = 16,
      expandForText = false;

  @override
  Widget build(BuildContext context) {
    return _ButtonBase(
      backgroundColor: backgroundColor ?? AppColors.buttonBg,
      borderColor: borderColor,
      borderWidth: borderWidth,
      borderRadius: borderRadius,
      width: width,
      height: height,
      padding: padding,
      textStyle: useSubmitTextStyle
          ? AppTextStyles.buttonPrimary.copyWith(
              fontSize: fontSize ?? 16, // ← fontSize respect
              fontWeight: fontWeight ?? FontWeight.w500, // ← fontWeight respect
              height: 1.2,
            )
          : AppTextStyles.buttonPrimary.copyWith(
              fontSize: fontSize,
              fontWeight: fontWeight,
            ),
      icon: icon,
      iconWidget: iconWidget,
      iconColor: Colors.white,
      iconLeading: iconLeading,
      iconSize: iconSize,
      label: label,
      onPressed: onPressed,
      expandForText: expandForText,
    );
  }
}

/// Light-gray "secondary" action button, e.g. "Export", "Draft List". Pass
/// [outlined] for a white-fill/bordered variant (e.g. "Save as Draft") and
/// [iconLeading] to place the icon before the label instead of after it.
class SecondaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Widget? iconWidget;
  final VoidCallback? onPressed;
  final bool outlined;
  final bool iconLeading;
  final Color? borderColor;
  final double borderWidth;
  final Color? backgroundColor;
  final Color? textColor;
  final double? width;
  final double? height;
  final double? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double? fontSize;
  final FontWeight? fontWeight;
  final double iconSize;
  final double iconSpacing;
  final bool expandForText;

  const SecondaryButton({
    super.key,
    required this.label,
    this.icon,
    this.iconWidget,
    this.onPressed,
    this.outlined = false,
    this.iconLeading = false,
    this.borderColor,
    this.borderWidth = 1,
    this.backgroundColor,
    this.textColor,
    this.width,
    this.height,
    this.borderRadius,
    this.padding,
    this.fontSize,
    this.fontWeight,
    this.iconSize = 16,
    this.iconSpacing = 8,
    this.expandForText = false,
  });

  @override
  Widget build(BuildContext context) {
    return _ButtonBase(
      backgroundColor:
          backgroundColor ??
          (outlined
              ? AppColors.secondaryOutlinedBg
              : AppColors.sizeSubHeaderBg),
      borderColor:
          borderColor ??
          (outlined
              ? AppColors.secondaryOutlinedBorder
              : AppColors.filterButtonBorder),
      borderWidth: borderWidth,
      borderRadius: borderRadius ?? (outlined ? 6 : 8),
      width: width ?? (outlined ? 140 : null),
      height: height ?? (outlined ? 46 : null),
      padding:
          padding ??
          (outlined
              ? const EdgeInsets.symmetric(horizontal: 20, vertical: 13.5)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
      textStyle: AppTextStyles.buttonSecondary.copyWith(
        color: textColor ?? AppColors.textPrimary,
        fontSize: fontSize,
        fontWeight: fontWeight,
      ),
      icon: icon,
      iconWidget: iconWidget,
      iconColor: textColor ?? AppColors.textPrimary,
      iconLeading: iconLeading,
      iconSize: iconSize,
      iconSpacing: iconSpacing,
      label: label,
      onPressed: onPressed,
      expandForText: expandForText,
    );
  }
}

/// Paired form actions for saving a draft or adding the order immediately.
/// The pair keeps its content size so sibling header actions remain visible.
class SaveDraftAndAddNowButtons extends StatelessWidget {
  final VoidCallback? onSaveDraft;
  final VoidCallback? onAddNow;
  final String primaryLabel;
  final double fontSize;
  final FontWeight fontWeight;

  const SaveDraftAndAddNowButtons({
    super.key,
    required this.onSaveDraft,
    required this.onAddNow,
    this.primaryLabel = 'Add Now',
    this.fontSize = 16,
    this.fontWeight = FontWeight.w500,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // Laptop matches the order book header buttons: 34px tall, 12px font,
    // 4px radius. Desktop, tablet and mobile keep the original 46px sizing.
    final double buttonHeight = isLaptop ? 34 : 46;
    final double buttonFontSize = isLaptop ? 12 : fontSize;
    final double buttonRadius = isLaptop ? 4 : 6;
    final double draftWidth = isLaptop ? 110 : 170;
    final double primaryWidth = isLaptop ? 100 : 155;
    final double draftIconSize = isLaptop ? 14 : 20;
    final EdgeInsets buttonPadding = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 8, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 20);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SecondaryButton(
          label: 'Save as Draft',
          iconWidget: Image.asset(
            'assets/icons/save.png',
            width: draftIconSize,
            height: draftIconSize,
          ),
          iconLeading: true,
          iconSpacing: isLaptop ? 6 : 8,
          outlined: true,
          width: draftWidth,
          height: buttonHeight,
          borderRadius: buttonRadius,
          padding: buttonPadding,
          backgroundColor: Colors.transparent,
          fontSize: buttonFontSize,
          fontWeight: fontWeight,
          expandForText: true,
          onPressed: onSaveDraft,
        ),
        SizedBox(width: isLaptop ? 6 : 8),
        PrimaryButton(
          label: primaryLabel,
          width: primaryWidth,
          height: buttonHeight,
          borderRadius: buttonRadius,
          padding: buttonPadding,
          fontSize: buttonFontSize,
          fontWeight: fontWeight,
          expandForText: true,
          onPressed: onAddNow,
        ),
      ],
    );
  }
}

/// Search and actions shown in the Order Book header.
///
/// Two size modes:
/// - [compact] = true  → 1440 design (Search 300×36, buttons 37h, radius 4, gap 8)
/// - [compact] = false → default (Search 438×46, buttons 46h, radius 6, gap 10)
class OrderBookActionButtons extends StatelessWidget {
  final VoidCallback? onExport;

  /// "Template" — downloads the Order Book Excel template the
  /// Export button imports. Only shown when set.
  final VoidCallback? onDownloadTemplate;
  final VoidCallback? onDraftList;
  final VoidCallback? onAddPo;
  final ValueChanged<AddOrderAction> onAddOrderSelected;
  final String? addOrderMenuHint;
  final bool compact;
  final ValueChanged<String>? onSearchChanged;

  /// The search box's text, so the page can clear it ("Clear filters").
  final TextEditingController? searchController;

  const OrderBookActionButtons({
    super.key,
    this.onExport,
    this.onDownloadTemplate,
    this.onDraftList,
    this.onAddPo,
    required this.onAddOrderSelected,
    this.addOrderMenuHint,
    this.compact = false,
    this.onSearchChanged,
    this.searchController,
  });

  @override
  Widget build(BuildContext context) {
    final gap = compact ? 6.0 : 10.0;
    final btnH = compact ? 34.0 : 46.0;
    final btnRadius = compact ? 4.0 : 6.0;
    final btnFont = compact ? 12.0 : 16.0;
    final btnPad = compact
        ? const EdgeInsets.symmetric(horizontal: 8, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 12);

    // Reduced widths — compact mode is now meaningfully narrower than
    // normal mode across every button, not just some of them.
    final exportW = compact ? 86.0 : 114.0;
    final templateW = compact ? 96.0 : 130.0;
    final draftW = compact ? 86.0 : 114.0;
    final addPoW = compact ? 96.0 : 114.0; // was 130 in compact — bug fixed

    final children = <Widget>[
      SearchWidget(
        compact: compact,
        width: compact ? 180.0 : 250.0,
        controller: searchController,
        onChanged: onSearchChanged,
      ),
      SecondaryButton(
        label: 'Import',
        fontSize: btnFont,
        // The download icon turned upside down: Import uploads a sheet,
        // so its arrow points up, the opposite of a download.
        iconWidget: RotatedBox(
          quarterTurns: 2,
          child: Icon(
            Icons.file_download_outlined,
            size: compact ? 14 : 18,
            color: const Color(0xFF2F2F2F),
          ),
        ),
        backgroundColor: const Color(0xFFEEEEEE),
        borderColor: const Color(0x1A191919),
        width: exportW,
        height: btnH,
        borderRadius: btnRadius,
        borderWidth: 1,
        padding: btnPad,
        onPressed: onExport,
      ),
      if (onDownloadTemplate != null)
        SecondaryButton(
          label: 'Template',
          fontSize: btnFont,
          iconWidget: Icon(
            Icons.description_outlined,
            size: compact ? 14 : 18,
            color: const Color(0xFF2F2F2F),
          ),
          backgroundColor: const Color(0xFFEEEEEE),
          borderColor: const Color(0x1A191919),
          width: templateW,
          height: btnH,
          borderRadius: btnRadius,
          borderWidth: 1,
          padding: btnPad,
          onPressed: onDownloadTemplate,
        ),
      SecondaryButton(
        label: 'Draft List',
        fontSize: btnFont,
        backgroundColor: const Color(0x1A191919),
        borderColor: const Color(0x1A191919),
        width: draftW,
        height: btnH,
        borderRadius: btnRadius,
        borderWidth: 1,
        padding: btnPad,
        onPressed: onDraftList,
      ),
      SecondaryButton(
        label: 'Add PO',
        fontSize: btnFont,
        iconWidget: Icon(
          Icons.add,
          size: compact ? 15 : 20,
          color: AppColors.textPrimary,
        ),
        iconLeading: true,
        backgroundColor: const Color(0x4D000000),
        borderColor: const Color(0x1A191919),
        width: addPoW,
        height: btnH,
        borderRadius: btnRadius,
        borderWidth: 1,
        padding: btnPad,
        onPressed: onAddPo,
      ),
      _AddOrderMenuButton(
        hint: addOrderMenuHint,
        onSelected: onAddOrderSelected,
        compact: compact,
      ),
    ];

    return Wrap(
      spacing: gap,
      runSpacing: gap,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
  }
}

/// The option chosen from the "+ Add Order" menu.
enum AddOrderAction { newOrder, repeatOrder, devToConvertCosting }

/// Public wrapper kept for older callers (e.g. widgets.dart previews) that
/// don't need the [compact] variant. Delegates to [_AddOrderMenuButton].
class AddOrderMenuButton extends StatelessWidget {
  final ValueChanged<AddOrderAction> onSelected;
  final String? hint;

  const AddOrderMenuButton({super.key, required this.onSelected, this.hint});

  @override
  Widget build(BuildContext context) {
    return _AddOrderMenuButton(
      onSelected: onSelected,
      hint: hint,
      compact: false,
    );
  }
}

/// The "+ Add Order" trigger: opens a popup anchored under the button with
/// New Order / Repeat Order / Dev to convert costing, each rendered with
/// [SecondaryButton] so the popup matches the rest of the header's button
/// styling.
///
/// [compact] = true renders the 1440-sized 106×37 button; otherwise the
/// default sized button is used.
class _AddOrderMenuButton extends StatefulWidget {
  final ValueChanged<AddOrderAction> onSelected;
  final String? hint;
  final bool compact;

  const _AddOrderMenuButton({
    required this.onSelected,
    this.hint,
    this.compact = false,
  });

  @override
  State<_AddOrderMenuButton> createState() => _AddOrderMenuButtonState();
}

class _AddOrderMenuButtonState extends State<_AddOrderMenuButton> {
  static const double _screenMargin = 16;

  /// The width the three choices need to sit on one line.
  static const double _panelWidth = 460;

  OverlayEntry? _entry;

  void _toggle() => _entry == null ? _open() : _close();

  void _open() {
    _entry = OverlayEntry(builder: _buildMenu);
    Overlay.of(context).insert(_entry!);
  }

  /// The popup under the button, its right edge on the button's right edge so
  /// it opens leftwards and stays on screen. Where the button is too far left
  /// for that, the popup moves right instead (and wraps on a narrow screen).
  Widget _buildMenu(BuildContext overlayContext) {
    // Read here so the popup is placed again when the window is resized.
    MediaQuery.sizeOf(overlayContext);
    final button = context.findRenderObject() as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final corner = button.localToGlobal(
      button.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    final width = overlay.size.width;
    final needed = math.min(_panelWidth, width - _screenMargin * 2);
    final right = math.max(
      _screenMargin,
      math.min(width - corner.dx, width - _screenMargin - needed),
    );

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _close,
          ),
        ),
        Positioned(
          top: corner.dy + 8,
          left: _screenMargin,
          right: right,
          child: Align(
            alignment: Alignment.topRight,
            child: _AddOrderPanel(
              hint: widget.hint,
              compact: widget.compact,
              onSelected: (action) {
                widget.onSelected(action);
                _close();
              },
            ),
          ),
        ),
      ],
    );
  }

  void _close() {
    _entry?.remove();
    _entry = null;
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    return PrimaryButton(
      label: 'Add Order',
      fontSize: compact ? 14 : 16,
      iconWidget: Icon(Icons.add, size: compact ? 16 : 20, color: Colors.white),
      iconLeading: true,
      width: compact ? 106 : null,
      height: compact ? 37 : null,
      borderRadius: compact ? 4 : 6,
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      onPressed: _toggle,
    );
  }
}

class _AddOrderPanel extends StatelessWidget {
  final ValueChanged<AddOrderAction> onSelected;
  final String? hint;
  final bool compact;

  const _AddOrderPanel({
    required this.onSelected,
    this.hint,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final gap = compact ? 6.0 : 10.0;
    final btnFont = compact ? 12.0 : 16.0;
    final btnH = compact ? 34.0 : 46.0;
    final btnRadius = compact ? 4.0 : 6.0;
    final btnPad = compact
        ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 12);

    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width - 32,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hint != null) ...[
              _shadowed(
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    hint!,
                    style: AppTextStyles.tableData.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: gap,
              runSpacing: gap,
              alignment: WrapAlignment.center,
              children: [
                _shadowed(
                  SecondaryButton(
                    label: 'New Order',
                    fontSize: btnFont,
                    height: btnH,
                    borderRadius: btnRadius,
                    padding: btnPad,
                    onPressed: () => onSelected(AddOrderAction.newOrder),
                  ),
                ),
                _shadowed(
                  SecondaryButton(
                    label: 'Repeat Order',
                    fontSize: btnFont,
                    height: btnH,
                    borderRadius: btnRadius,
                    padding: btnPad,
                    onPressed: () => onSelected(AddOrderAction.repeatOrder),
                  ),
                ),
                _shadowed(
                  SecondaryButton(
                    label: 'Dev to convert costing',
                    fontSize: btnFont,
                    height: btnH,
                    borderRadius: btnRadius,
                    padding: btnPad,
                    onPressed: () =>
                        onSelected(AddOrderAction.devToConvertCosting),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _shadowed(Widget child) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            offset: const Offset(0, 4),
            blurRadius: 4,
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Text-only "tertiary" button with no fill, e.g. plain links.
class TertiaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const TertiaryButton({super.key, required this.label, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      child: Text(label, style: AppTextStyles.buttonSecondary),
    );
  }
}

class _ButtonBase extends StatelessWidget {
  final Color backgroundColor;
  final Color? borderColor;
  final double borderWidth;
  final double borderRadius;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final TextStyle textStyle;
  final IconData? icon;
  final Widget? iconWidget;
  final Color iconColor;
  final bool iconLeading;
  final double iconSize;
  final double iconSpacing;
  final String label;
  final VoidCallback? onPressed;
  final bool expandForText;

  const _ButtonBase({
    required this.backgroundColor,
    this.borderColor,
    this.borderWidth = 1,
    this.borderRadius = 8,
    this.width,
    this.height,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    required this.textStyle,
    required this.icon,
    this.iconWidget,
    required this.iconColor,
    this.iconLeading = false,
    this.iconSize = 16,
    this.iconSpacing = 8,
    required this.label,
    required this.onPressed,
    this.expandForText = false,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedIcon =
        iconWidget ??
        (icon == null ? null : Icon(icon, size: iconSize, color: iconColor));
    final radius = BorderRadius.circular(borderRadius);

    return Material(
      color: backgroundColor,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onPressed,
        child: Container(
          width: expandForText ? null : width,
          height: height,
          constraints: expandForText
              ? BoxConstraints(minWidth: width ?? 0)
              : null,
          alignment: width != null && !expandForText ? Alignment.center : null,
          decoration: borderColor == null
              ? null
              : BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: borderColor!, width: borderWidth),
                ),
          padding: padding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (resolvedIcon != null && iconLeading) ...[
                resolvedIcon,
                SizedBox(width: iconSpacing),
              ],
              if (expandForText)
                Text(label, style: textStyle, maxLines: 1, softWrap: false)
              else
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: textStyle, maxLines: 1),
                  ),
                ),
              if (resolvedIcon != null && !iconLeading) ...[
                SizedBox(width: iconSpacing),
                resolvedIcon,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
