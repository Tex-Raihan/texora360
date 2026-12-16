import 'package:flutter/material.dart';
import 'package:texora360/utility/responsive.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

const double _menuWidth = 184;

/// Horizontal offset of a [panelWidth]-wide menu opened under [trigger]: 0
/// (left edges aligned) when it fits before the right edge of the overlay it
/// is drawn in, otherwise it is right-aligned to the trigger. Measured on the
/// overlay itself, so it holds in any window or responsive size.
double _menuDx(BuildContext context, RenderBox trigger, double panelWidth) {
  const margin = 16.0;
  final overlayBox =
      Overlay.of(context).context.findRenderObject() as RenderBox;
  final left = trigger.localToGlobal(Offset.zero, ancestor: overlayBox).dx;
  if (left + panelWidth <= overlayBox.size.width - margin) return 0;
  // Right-align to the trigger, but never past the left edge.
  final dx = -(panelWidth - trigger.size.width);
  return left + dx < margin ? margin - left : dx;
}

/// The action chosen from a row's "..." menu.
enum RowAction { viewPo, addPo, edit, repeatOrder, delete }

/// One entry of a custom "..." menu (see [RowActionMenuButton.items]).
class RowMenuItem {
  final String label;
  final Widget icon;
  final Color? color;
  final VoidCallback onTap;

  const RowMenuItem({
    required this.label,
    required this.icon,
    this.color,
    required this.onTap,
  });
}

void _noRowAction(RowAction _) {}

/// Actions available from an Order Projection row.
enum ProjectionRowAction { edit, confirmOrder, cancel }

/// Order Projection's 173×139 row-action popup.
class ProjectionRowActionMenuButton extends StatefulWidget {
  final ValueChanged<ProjectionRowAction> onSelected;

  const ProjectionRowActionMenuButton({super.key, required this.onSelected});

  @override
  State<ProjectionRowActionMenuButton> createState() =>
      _ProjectionRowActionMenuButtonState();
}

class _ProjectionRowActionMenuButtonState
    extends State<ProjectionRowActionMenuButton> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;

  void _toggle() => _entry == null ? _open() : _close();

  void _open() {
    final renderBox = context.findRenderObject() as RenderBox;
    final dx = _menuDx(
      context,
      renderBox,
      _ProjectionRowActionPanel.widthFor(context),
    );

    _entry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _close,
            ),
          ),
          CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            offset: Offset(dx, renderBox.size.height + 4),
            child: _ProjectionRowActionPanel(
              onSelected: (action) {
                widget.onSelected(action);
                _close();
              },
            ),
          ),
        ],
      ),
    );
    Overlay.of(context).insert(_entry!);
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
    // 🆕 Force full-width + center so the "..." icon sits centered inside
    //    the Action cell, regardless of parent alignment.
    return CompositedTransformTarget(
      link: _link,
      child: SizedBox(
        width: double.infinity,
        child: Align(
          alignment: Alignment.center,
          child: InkWell(
            onTap: _toggle,
            borderRadius: BorderRadius.circular(4),
            child: const SizedBox(
              width: 24,
              height: 24,
              child: Center(
                child: Icon(
                  Icons.more_vert,
                  size: 24,
                  color: Color(0xFF191919),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProjectionRowActionPanel extends StatelessWidget {
  final ValueChanged<ProjectionRowAction> onSelected;

  const _ProjectionRowActionPanel({required this.onSelected});

  /// The panel's width, which depends on the screen size class.
  static double widthFor(BuildContext context) =>
      Responsive.getDeviceType(context) == DeviceType.laptop ? 150 : 173;

  @override
  Widget build(BuildContext context) {
    // 🆕 Laptop (1024-1440) → smaller popup: 150×120, tighter padding,
    //    12px font, 14px icons, 8px gap.
    //    Desktop & other breakpoints → original 173×139, 14px font,
    //    16px icons, 10px gap, 16px item padding.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final double panelWidth = isLaptop ? 150 : 173;
    final double panelHeight = isLaptop ? 120 : 139;
    final double padV = isLaptop ? 10 : 16;
    final double itemPadH = isLaptop ? 12 : 16;
    final double iconSize = isLaptop ? 14 : 16;
    final double iconGap = isLaptop ? 8 : 10;
    final double fontSize = isLaptop ? 12 : 14;
    final double radius = isLaptop ? 4 : 4; // unchanged

    return Material(
      color: Colors.transparent,
      child: Container(
        width: panelWidth,
        height: panelHeight,
        padding: EdgeInsets.symmetric(vertical: padV),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Expanded(
              child: _item(
                ProjectionRowAction.edit,
                Image.asset(
                  'assets/icons/edit.png',
                  width: iconSize,
                  height: iconSize,
                  color: const Color(0xFF000000),
                ),
                'Edit',
                const Color(0xFF000000),
                itemPadH,
                iconGap,
                fontSize,
              ),
            ),
            Expanded(
              child: _item(
                ProjectionRowAction.confirmOrder,
                Icon(
                  Icons.check,
                  size: iconSize,
                  color: const Color(0xFF000000),
                ),
                'Confirm Order',
                const Color(0xFF000000),
                itemPadH,
                iconGap,
                fontSize,
              ),
            ),
            Expanded(
              child: _item(
                ProjectionRowAction.cancel,
                Icon(
                  Icons.close,
                  size: iconSize,
                  color: const Color(0xFFFF0000),
                ),
                'Cancel',
                const Color(0xFFFF0000),
                itemPadH,
                iconGap,
                fontSize,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(
    ProjectionRowAction action,
    Widget icon,
    String label,
    Color color,
    double itemPadH,
    double iconGap,
    double fontSize,
  ) {
    return InkWell(
      onTap: () => onSelected(action),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: itemPadH),
        child: Row(
          children: [
            icon,
            SizedBox(width: iconGap),
            Text(
              label,
              style: AppTextStyles.dropdownLabel.copyWith(
                color: color,
                fontSize: fontSize,
                fontWeight: FontWeight.w400,
                height: 1.2,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The row "..." trigger for Order Book / other tables.
class RowActionMenuButton extends StatefulWidget {
  final ValueChanged<RowAction> onSelected;

  /// Replaces the standard Order Book entries with these (same "..." trigger
  /// and menu look); [onSelected] is not used then.
  final List<RowMenuItem>? items;
  final bool showAddPo;
  final bool showOrderActions;

  /// Adds a "View Details" item above Edit; it reports [RowAction.viewPo].
  final bool showViewDetails;

  const RowActionMenuButton({
    super.key,
    this.onSelected = _noRowAction,
    this.items,
    this.showAddPo = true,
    this.showOrderActions = false,
    this.showViewDetails = false,
  });

  @override
  State<RowActionMenuButton> createState() => _RowActionMenuButtonState();
}

class _RowActionMenuButtonState extends State<RowActionMenuButton> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;

  void _toggle() => _entry == null ? _open() : _close();

  void _open() {
    final renderBox = context.findRenderObject() as RenderBox;
    final dx = _menuDx(context, renderBox, _RowActionPanel.widthFor(context));

    _entry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _close,
            ),
          ),
          CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            offset: Offset(dx, renderBox.size.height + 4),
            child: _RowActionPanel(
              // Each custom entry runs, then the menu closes.
              items: widget.items == null
                  ? null
                  : [
                      for (final item in widget.items!)
                        RowMenuItem(
                          label: item.label,
                          icon: item.icon,
                          color: item.color,
                          onTap: () {
                            item.onTap();
                            _close();
                          },
                        ),
                    ],
              showAddPo: widget.showAddPo,
              showOrderActions: widget.showOrderActions,
              showViewDetails: widget.showViewDetails,
              onSelected: (action) {
                widget.onSelected(action);
                _close();
              },
            ),
          ),
        ],
      ),
    );
    Overlay.of(context).insert(_entry!);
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
    // 🆕 Center-wrap so the "..." icon sits centered inside the whole
    //    cell width.
    return CompositedTransformTarget(
      link: _link,
      child: Center(
        child: InkWell(
          onTap: _toggle,
          borderRadius: BorderRadius.circular(4),
          child: const SizedBox(
            width: 24,
            height: 24,
            child: Center(
              child: Icon(Icons.more_vert, size: 24, color: Color(0xFF191919)),
            ),
          ),
        ),
      ),
    );
  }
}

class _RowActionPanel extends StatelessWidget {
  final ValueChanged<RowAction> onSelected;
  final List<RowMenuItem>? items;
  final bool showAddPo;
  final bool showOrderActions;
  final bool showViewDetails;

  const _RowActionPanel({
    required this.onSelected,
    required this.items,
    required this.showAddPo,
    required this.showOrderActions,
    required this.showViewDetails,
  });

  static bool _isLaptop(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= 1024 && w < 1920;
  }

  /// The panel's width, which depends on the screen size.
  static double widthFor(BuildContext context) =>
      _isLaptop(context) ? 170 : _menuWidth;

  @override
  Widget build(BuildContext context) {
    final isLaptop = _isLaptop(context);

    final double menuWidth = widthFor(context);
    final double padV = isLaptop ? 10 : 16;
    final double gap = isLaptop ? 2 : 4;
    final double iconSize = isLaptop ? 16 : 18;
    final EdgeInsets itemPad = EdgeInsets.symmetric(
      horizontal: isLaptop ? 12 : 16,
      vertical: isLaptop ? 5 : 6,
    );
    final double iconGap = isLaptop ? 8 : 10;
    final double fontSize = isLaptop ? 12 : 14;

    return Material(
      color: Colors.transparent,
      child: Container(
        width: menuWidth,
        padding: EdgeInsets.symmetric(vertical: padV),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // A custom menu (e.g. Launch Bidding's "Submit"): its own entries
            // in the same panel, instead of the Order Book ones below.
            if (items != null)
              for (final entry in items!)
                InkWell(
                  onTap: entry.onTap,
                  child: Padding(
                    padding: itemPad,
                    child: Row(
                      children: [
                        entry.icon,
                        SizedBox(width: iconGap),
                        Text(
                          entry.label,
                          style: AppTextStyles.dropdownLabel.copyWith(
                            color: entry.color ?? AppColors.textPrimary,
                            fontSize: fontSize,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
            else ...[
              if (showOrderActions) ...[
                _item(
                  RowAction.viewPo,
                  Icon(
                    Icons.remove_red_eye_outlined,
                    size: iconSize,
                    color: AppColors.textPrimary,
                  ),
                  'View PO',
                  AppColors.textPrimary,
                  itemPad,
                  iconGap,
                  fontSize,
                ),
                SizedBox(height: gap),
              ],
              if (showViewDetails) ...[
                _item(
                  RowAction.viewPo,
                  Icon(
                    Icons.remove_red_eye_outlined,
                    size: iconSize,
                    color: AppColors.textPrimary,
                  ),
                  'View Details',
                  AppColors.textPrimary,
                  itemPad,
                  iconGap,
                  fontSize,
                ),
                SizedBox(height: gap),
              ],
              _item(
                RowAction.edit,
                Image.asset(
                  'assets/icons/edit.png',
                  width: iconSize,
                  height: iconSize,
                ),
                'Edit',
                AppColors.textPrimary,
                itemPad,
                iconGap,
                fontSize,
              ),
              SizedBox(height: gap),
              if (showAddPo) ...[
                _item(
                  RowAction.addPo,
                  Icon(Icons.add, size: iconSize, color: AppColors.textPrimary),
                  'Add PO',
                  AppColors.textPrimary,
                  itemPad,
                  iconGap,
                  fontSize,
                ),
                SizedBox(height: gap),
              ],
              if (showOrderActions) ...[
                _item(
                  RowAction.repeatOrder,
                  Image.asset(
                    'assets/icons/repeat.png',
                    width: iconSize,
                    height: iconSize,
                    color: AppColors.textPrimary,
                  ),
                  'Repeat Order',
                  AppColors.textPrimary,
                  itemPad,
                  iconGap,
                  fontSize,
                ),
                SizedBox(height: gap),
              ],
              _item(
                RowAction.delete,
                Image.asset(
                  'assets/icons/delete.png',
                  width: iconSize,
                  height: iconSize,
                ),
                'Delete',
                AppColors.logoutRed,
                itemPad,
                iconGap,
                fontSize,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _item(
    RowAction action,
    Widget icon,
    String label,
    Color color,
    EdgeInsets padding,
    double iconGap,
    double fontSize,
  ) {
    return InkWell(
      onTap: () => onSelected(action),
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            icon,
            SizedBox(width: iconGap),
            Text(
              label,
              style: AppTextStyles.dropdownLabel.copyWith(
                color: color,
                fontSize: fontSize,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
