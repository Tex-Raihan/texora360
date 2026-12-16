import 'package:flutter/material.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import '../utility/responsive.dart'; // 🆕 ADDED

/// "Factory" (or any label) dropdown button — custom-sized to spec
/// (125×46, 6px radius), independent of [SecondaryButton]'s sizing.
///
/// Laptop (1024-1440) → 100×37, radius 4, 12px label, tighter arrow.
/// Other breakpoints → original 125×46, radius 6, 14px label.
class FactoryDropdownButton extends StatelessWidget {
  final String label;
  final List<String> options;
  final ValueChanged<String> onSelected;
  final double? buttonWidth;
  final double? laptopButtonWidth;

  const FactoryDropdownButton({
    super.key,
    required this.label,
    required this.options,
    required this.onSelected,
    this.buttonWidth,
    this.laptopButtonWidth,
  });

  @override
  Widget build(BuildContext context) {
    // 🆕 laptop → 100×37, radius 4, tighter arrow offset; others → original.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // An explicit width is a desktop design override. Laptop controls keep
    // Capacity Board's compact 100px width so the top bar remains usable.
    final width = isLaptop
        ? (laptopButtonWidth ?? 100.0)
        : (buttonWidth ?? 125.0);
    final height = isLaptop ? 37.0 : 46.0;
    final radius = isLaptop ? 4.0 : 6.0;
    final fontSize = isLaptop ? 12.0 : null; // null → uses default 14
    final arrowOffsetY = isLaptop ? -4.0 : -6.0;
    final arrowSize = isLaptop ? 24.0 : 30.0;
    final arrowBoxSize = isLaptop ? 14.0 : 18.0;

    return PopupMenuButton<String>(
      onSelected: onSelected,
      offset: Offset(0, isLaptop ? 40 : 48),
      itemBuilder: (context) => options
          .map(
            (option) => PopupMenuItem<String>(
              value: option,
              height: isLaptop ? 32 : 48, // 🆕 item height
              padding: EdgeInsets.symmetric(
                horizontal: isLaptop ? 12 : 16, // 🆕 item padding
              ),
              child: Text(
                option,
                style: TextStyle(
                  fontSize: isLaptop ? 12 : 14, // 🆕 font size
                  fontWeight: FontWeight.w400,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          )
          .toList(),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFEEEEEE),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: const Color(0x1A191919), width: 1),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              label,
              style: fontSize == null
                  ? AppTextStyles.buttonSecondary
                  : AppTextStyles.buttonSecondary.copyWith(fontSize: fontSize),
              maxLines: 1,
            ),
            const SizedBox(width: 2),
            Transform.translate(
              offset: Offset(0, arrowOffsetY),
              child: SizedBox(
                width: arrowBoxSize,
                height: arrowBoxSize,
                child: Icon(
                  Icons.arrow_drop_down,
                  size: arrowSize,
                  color: const Color(0xFF2F2F2F),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One option of a [MultiSelectDropdownButton].
class MultiSelectOption {
  final int id;
  final String label;

  const MultiSelectOption({required this.id, required this.label});
}

/// A [FactoryDropdownButton]-styled button that opens a checkbox list —
/// several options at once. Ticks are staged in the panel and emitted once
/// by Apply ([onApply]), so picking five options is one change, not five.
/// The panel has Select all / Clear and, for long lists, a search box.
///
/// [label] is what the button shows (the caller summarises the selection,
/// e.g. "Factory", "GEAL" or "3 Factories"); [selected] the applied ids.
class MultiSelectDropdownButton extends StatefulWidget {
  final String label;
  final List<MultiSelectOption> options;
  final Set<int> selected;
  final ValueChanged<Set<int>> onApply;

  /// Shown in the search box, e.g. "Search buyers".
  final String searchHint;

  /// Lists longer than this get a search box.
  final int searchThreshold;

  const MultiSelectDropdownButton({
    super.key,
    required this.label,
    required this.options,
    required this.selected,
    required this.onApply,
    this.searchHint = 'Search',
    this.searchThreshold = 8,
  });

  @override
  State<MultiSelectDropdownButton> createState() =>
      _MultiSelectDropdownButtonState();
}

class _MultiSelectDropdownButtonState extends State<MultiSelectDropdownButton> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;

  bool get _isOpen => _entry != null;

  void _open() {
    _close();
    final button = context.findRenderObject() as RenderBox;
    final overlay = Overlay.of(context);
    final overlayBox = overlay.context.findRenderObject() as RenderBox;
    final origin = button.localToGlobal(Offset.zero, ancestor: overlayBox);
    final isLaptop = Responsive.isLaptop(context);
    final menuWidth = (overlayBox.size.width - 24).clamp(
      1.0,
      isLaptop ? 240.0 : 280.0,
    );
    final maxLeft = (overlayBox.size.width - menuWidth - 12).clamp(
      0.0,
      double.infinity,
    );
    var left = origin.dx;
    if (left + menuWidth > overlayBox.size.width - 12) {
      left = origin.dx + button.size.width - menuWidth;
    }
    left = left.clamp(0.0, maxLeft);
    final below = overlayBox.size.height - origin.dy - button.size.height - 16;
    final above = origin.dy - 16;
    final openAbove = below < 180 && above > below;
    final menuMaxHeight = (openAbove ? above : below).clamp(
      1.0,
      isLaptop ? 340.0 : 420.0,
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
          Positioned(
            width: menuWidth,
            child: CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              targetAnchor: openAbove
                  ? Alignment.topLeft
                  : Alignment.bottomLeft,
              followerAnchor: openAbove
                  ? Alignment.bottomLeft
                  : Alignment.topLeft,
              offset: Offset(left - origin.dx, openAbove ? -4 : 4),
              child: _MultiSelectPanel(
                width: menuWidth,
                maxHeight: menuMaxHeight,
                options: widget.options,
                initial: widget.selected,
                searchHint: widget.searchHint,
                showSearch: widget.options.length > widget.searchThreshold,
                onCancel: _close,
                onApply: (ids) {
                  _close();
                  widget.onApply(ids);
                },
              ),
            ),
          ),
        ],
      ),
    );
    overlay.insert(_entry!);
    setState(() {});
  }

  void _close() {
    _entry?.remove();
    _entry = null;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final minWidth = isLaptop ? 100.0 : 125.0;
    final height = isLaptop ? 37.0 : 46.0;
    final radius = isLaptop ? 4.0 : 6.0;
    final fontSize = isLaptop ? 12.0 : null; // null → uses default 14
    final arrowOffsetY = isLaptop ? -4.0 : -6.0;
    final arrowSize = isLaptop ? 24.0 : 30.0;
    final arrowBoxSize = isLaptop ? 14.0 : 18.0;
    final hasSelection = widget.selected.isNotEmpty;

    return CompositedTransformTarget(
      link: _link,
      child: InkWell(
        onTap: _isOpen ? _close : _open,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          constraints: BoxConstraints(
            minWidth: minWidth,
            maxWidth: isLaptop ? 160 : 200,
          ),
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: hasSelection
                ? const Color(0x1A2084FF)
                : const Color(0xFFEEEEEE),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: hasSelection
                  ? AppColors.uploadFieldBorder
                  : const Color(0x1A191919),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  widget.label,
                  style: fontSize == null
                      ? AppTextStyles.buttonSecondary
                      : AppTextStyles.buttonSecondary.copyWith(
                          fontSize: fontSize,
                        ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 2),
              Transform.translate(
                offset: Offset(0, arrowOffsetY),
                child: SizedBox(
                  width: arrowBoxSize,
                  height: arrowBoxSize,
                  child: Icon(
                    _isOpen ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                    size: arrowSize,
                    color: const Color(0xFF2F2F2F),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MultiSelectPanel extends StatefulWidget {
  final List<MultiSelectOption> options;
  final Set<int> initial;
  final String searchHint;
  final bool showSearch;
  final VoidCallback onCancel;
  final ValueChanged<Set<int>> onApply;
  final double? width;
  final double? maxHeight;

  const _MultiSelectPanel({
    required this.options,
    required this.initial,
    required this.searchHint,
    required this.showSearch,
    required this.onCancel,
    required this.onApply,
    this.width,
    this.maxHeight,
  });

  @override
  State<_MultiSelectPanel> createState() => _MultiSelectPanelState();
}

class _MultiSelectPanelState extends State<_MultiSelectPanel> {
  late final Set<int> _picked = {...widget.initial};
  String _query = '';

  List<MultiSelectOption> get _visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.options;
    return [
      for (final o in widget.options)
        if (o.label.toLowerCase().contains(q)) o,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final fontSize = isLaptop ? 12.0 : 14.0;
    final textStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      color: AppColors.textPrimary,
    );
    final linkStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w600,
      color: AppColors.primary,
    );
    final visible = _visible;

    return Material(
      color: Colors.white,
      elevation: 6,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints.tightFor(
          width: widget.width ?? (isLaptop ? 240 : 280),
        ).copyWith(maxHeight: widget.maxHeight ?? (isLaptop ? 340 : 420)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showSearch)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                child: TextField(
                  autofocus: true,
                  style: textStyle,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: widget.searchHint,
                    prefixIcon: const Icon(Icons.search, size: 18),
                    prefixIconConstraints: const BoxConstraints(minWidth: 32),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => setState(
                      () => _picked.addAll(visible.map((o) => o.id)),
                    ),
                    child: Text('Select all', style: linkStyle),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => setState(_picked.clear),
                    child: Text('Clear', style: linkStyle),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            Flexible(
              child: visible.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'No matches',
                        style: textStyle.copyWith(
                          color: AppColors.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: [
                        for (final o in visible)
                          InkWell(
                            onTap: () => setState(() {
                              if (!_picked.remove(o.id)) _picked.add(o.id);
                            }),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: isLaptop ? 0 : 2,
                              ),
                              child: Row(
                                children: [
                                  Checkbox(
                                    value: _picked.contains(o.id),
                                    activeColor: AppColors.primary,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (v) => setState(() {
                                      if (v == true) {
                                        _picked.add(o.id);
                                      } else {
                                        _picked.remove(o.id);
                                      }
                                    }),
                                  ),
                                  Expanded(
                                    child: Text(
                                      o.label,
                                      style: textStyle,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            const Divider(height: 1, color: AppColors.border),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: widget.onCancel,
                    child: Text(
                      'Cancel',
                      style: textStyle.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 6),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => widget.onApply({..._picked}),
                    child: Text(
                      _picked.isEmpty
                          ? 'Apply (all)'
                          : 'Apply (${_picked.length})',
                      style: TextStyle(
                        fontSize: fontSize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Non-interactive, same-styled stand-in for [FactoryDropdownButton].
class FactoryDropdownDisplay extends StatelessWidget {
  final String label;

  const FactoryDropdownDisplay({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    // 🆕 laptop → 100×37, radius 4, 12px label; others → original.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final width = isLaptop ? 100.0 : 125.0;
    final height = isLaptop ? 37.0 : 46.0;
    final radius = isLaptop ? 4.0 : 6.0;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFEEEEEE),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0x1A191919), width: 1),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            style: isLaptop
                ? AppTextStyles.buttonSecondary.copyWith(fontSize: 12)
                : AppTextStyles.buttonSecondary,
            maxLines: 1,
          ),
        ],
      ),
    );
  }
}
