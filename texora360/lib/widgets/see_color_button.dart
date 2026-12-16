import 'package:flutter/material.dart';
import '../data/mock_order_form_options.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'confirmation_popup.dart';

/// "☰ SEE COLOR" pill for [LabeledTextField.suffix] on a PO Breakdown bar's
/// "Color" field, e.g. [AddPoPage] and [ConvertCostingPage] — opens a popup
/// listing [mockColorPalette], each entry renameable (blue pencil) or
/// removable (red trash).
class SeeColorButton extends StatefulWidget {
  // Controlled mode: when [colors] is given (e.g. new_order_page.dart's
  // entered-colours list), the popup shows exactly that list and rename/
  // delete are reported back via [onRename]/[onDelete] instead of being
  // held internally — so entries typed into the "Color" field above show
  // up here rather than in a separate list outside the field. Leaving
  // [colors] null keeps the old standalone behaviour (its own editable
  // copy of [mockColorPalette]), unchanged for every other caller.
  final List<String>? colors;
  final ValueChanged<int>? onDelete;
  final void Function(int index, String newName)? onRename;

  /// Compact sizing for laptop screens (smaller button and popup). Defaults
  /// to false, which keeps the original desktop/tablet/mobile look for every
  /// existing caller.
  final bool compact;

  /// When true (controlled mode), deleting a colour first asks for YES/NO
  /// confirmation — used where removing a colour also wipes it from the PO
  /// table below.
  final bool confirmDelete;

  const SeeColorButton({
    super.key,
    this.colors,
    this.onDelete,
    this.onRename,
    this.compact = false,
    this.confirmDelete = false,
  });

  @override
  State<SeeColorButton> createState() => _SeeColorButtonState();
}

class _SeeColorButtonState extends State<SeeColorButton> {
  final LayerLink _link = LayerLink();
  List<String>? _standaloneColors;
  OverlayEntry? _entry;
  bool _confirming = false;

  bool get _isControlled => widget.colors != null;
  List<String> get _colors => widget.colors ?? _standaloneColors!;

  @override
  void initState() {
    super.initState();
    if (!_isControlled) _standaloneColors = List.of(mockColorPalette);
  }

  @override
  void didUpdateWidget(covariant SeeColorButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The controlled list can change (a new color typed + Entered) while
    // the popup is already open — force the overlay to re-read it. Deferred
    // to a post-frame callback since didUpdateWidget runs during the
    // parent's build phase, and markNeedsBuild() on the overlay entry
    // can't be called synchronously from inside another widget's build.
    if (_entry != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _entry?.markNeedsBuild();
      });
    }
  }

  void _toggle() => _entry == null ? _open() : _close();

  void _open() {
    _entry = OverlayEntry(
      // Closes on a tap anywhere outside the list (TapRegion), without
      // claiming that tap: a full-screen tap catcher here used to win the
      // gesture arena, so the first click on a button under it (e.g.
      // "Add PO Breakdown") only closed the list. The pill shares the
      // group, so tapping it still toggles instead of close-then-reopen.
      builder: (context) => Stack(
        children: [
          CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomLeft,
            followerAnchor: Alignment.topLeft,
            offset: Offset(0, widget.compact ? 6 : 8),
            child: TapRegion(
              groupId: this,
              onTapOutside: (_) => _close(),
              child: StatefulBuilder(
                builder: (context, setPanelState) => _ColorPalettePanel(
                  colors: _colors,
                  compact: widget.compact,
                  onEdit: (index) => _renameColor(index),
                  onDelete: (index) => _deleteColor(index, setPanelState),
                ),
              ),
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

  Future<void> _deleteColor(int index, StateSetter setPanelState) async {
    if (_isControlled) {
      if (widget.confirmDelete) {
        // One popup at a time — a second tap/event while it's open must not
        // stack another dialog behind the first.
        if (_confirming) return;
        _confirming = true;
        final name = _colors[index];
        // Close the colour list first (like rename does): its full-screen
        // tap catcher sits in the same overlay as the dialog and swallowed
        // the first click on YES/NO.
        _close();
        final bool? confirmed;
        try {
          confirmed = await showConfirmationPopup(
            context,
            message: 'Are you sure you want to delete "$name" color?',
          );
        } finally {
          _confirming = false;
        }
        if (confirmed == true && mounted) widget.onDelete?.call(index);
        return;
      }
      widget.onDelete?.call(index);
      setPanelState(() {});
    } else {
      setPanelState(() => _standaloneColors!.removeAt(index));
    }
  }

  Future<void> _renameColor(int index) async {
    final controller = TextEditingController(text: _colors[index]);
    _close();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename color'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final trimmed = result?.trim();
    if (trimmed == null || trimmed.isEmpty) return;
    if (_isControlled) {
      widget.onRename?.call(index, trimmed);
    } else if (mounted) {
      setState(() => _standaloneColors![index] = trimmed);
    }
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;

    return CompositedTransformTarget(
      link: _link,
      child: TapRegion(
        groupId: this,
        child: InkWell(
          borderRadius: BorderRadius.circular(compact ? 4 : 6),
          onTap: _toggle,
          child: Container(
            height: compact ? 26 : 32,
            padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10),
            decoration: BoxDecoration(
              color: AppColors.uploadBarBg,
              borderRadius: BorderRadius.circular(compact ? 4 : 6),
              border: Border.all(color: AppColors.uploadBarBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/icons/list.png',
                  width: compact ? 12 : 14,
                  height: compact ? 12 : 14,
                ),
                SizedBox(width: compact ? 4 : 6),
                Text(
                  'SEE COLOR',
                  style: AppTextStyles.buttonSecondary.copyWith(
                    color: AppColors.primary,
                    fontSize: compact ? 10 : 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The color-name list opened by [SeeColorButton]: a floating card of rows,
/// each with a rename (blue) and delete (red) square icon button.
class _ColorPalettePanel extends StatelessWidget {
  final List<String> colors;
  final bool compact;
  final ValueChanged<int> onEdit;
  final ValueChanged<int> onDelete;

  const _ColorPalettePanel({
    required this.colors,
    required this.onEdit,
    required this.onDelete,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        width: compact ? 190 : 230,
        constraints: BoxConstraints(maxHeight: compact ? 300 : 360),
        padding: EdgeInsets.all(compact ? 6 : 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(compact ? 8 : 10),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: colors.isEmpty
            ? Padding(
                padding: EdgeInsets.all(compact ? 8 : 12),
                child: Text(
                  'No colors yet',
                  style: AppTextStyles.dropdownLabel.copyWith(
                    fontSize: compact ? 12 : null,
                  ),
                ),
              )
            : ListView.separated(
                shrinkWrap: true,
                itemCount: colors.length,
                separatorBuilder: (context, index) =>
                    SizedBox(height: compact ? 4 : 6),
                itemBuilder: (context, index) => _PaletteColorRow(
                  colorName: colors[index],
                  compact: compact,
                  onEdit: () => onEdit(index),
                  onDelete: () => onDelete(index),
                ),
              ),
      ),
    );
  }
}

class _PaletteColorRow extends StatefulWidget {
  final String colorName;
  final bool compact;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _PaletteColorRow({
    required this.colorName,
    required this.onEdit,
    required this.onDelete,
    this.compact = false,
  });

  @override
  State<_PaletteColorRow> createState() => _PaletteColorRowState();
}

class _PaletteColorRowState extends State<_PaletteColorRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: compact ? 34 : 44,
        padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12),
        decoration: BoxDecoration(
          color: _hovered ? AppColors.uploadBarBg : AppColors.dropdownBg,
          borderRadius: BorderRadius.circular(compact ? 4 : 6),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                widget.colorName,
                style: AppTextStyles.dropdownLabel.copyWith(
                  color: const Color(0xFF000000),
                  fontWeight: FontWeight.w500,
                  fontSize: compact ? 12 : null,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            _squareIconButton(
              color: AppColors.primary,
              asset: 'assets/icons/edit.png',
              onTap: widget.onEdit,
            ),
            SizedBox(width: compact ? 6 : 8),
            _squareIconButton(
              color: AppColors.logoutRed,
              asset: 'assets/icons/delete.png',
              onTap: widget.onDelete,
            ),
          ],
        ),
      ),
    );
  }

  Widget _squareIconButton({
    required Color color,
    required String asset,
    required VoidCallback onTap,
  }) {
    final compact = widget.compact;
    final boxSize = compact ? 24.0 : 28.0;
    final iconSize = compact ? 12.0 : 15.0;

    return InkWell(
      borderRadius: BorderRadius.circular(compact ? 4 : 6),
      onTap: onTap,
      child: Container(
        width: boxSize,
        height: boxSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(compact ? 4 : 6),
        ),
        child: Image.asset(
          asset,
          width: iconSize,
          height: iconSize,
          color: Colors.white,
        ),
      ),
    );
  }
}
