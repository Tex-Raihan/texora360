import 'package:flutter/material.dart';
import 'package:texora360/utility/responsive.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

class FilterDropdownWidget extends StatelessWidget {
  final String label;
  final List<String> options;
  final ValueChanged<String>? onSelected;
  final String trailingAsset;
  final Widget? trailing;
  final double trailingIconSize;
  final double? trailingGap;
  final double? trailingIconWidth;
  final double? trailingIconHeight;
  final Color? trailingIconColor;
  final VoidCallback? onTap;
  final double? width;
  final double? menuWidth;
  final double height;
  final EdgeInsetsGeometry padding;
  final Widget? leading;
  final Color backgroundColor;
  final Color borderColor;
  final double borderRadius;
  final TextStyle? labelStyle;
  final Color? textColor;
  final bool centerContent;
  final bool searchable;

  /// Makes the label (the picked value or the hint) selectable and copyable
  /// by dragging, while a plain click still opens the menu.
  final bool selectableLabel;

  /// Forces the searchable menu to drop below the field even where the space
  /// underneath is tight — it shrinks and scrolls instead of flipping up.
  /// Used by in-table cells, where a menu opening upward covers the rows and
  /// the column header the user is reading.
  final bool forceOpenBelow;

  final TextStyle? optionStyle;
  final double? optionHeight;

  /// Caps the searchable menu's option list (the search box sits above it);
  /// the rest of the options scroll. Null keeps the default cap.
  final double? menuListMaxHeight;

  /// Widens the searchable menu past the field to fit its longest option,
  /// so options read in full instead of ending in "…" (Add Stitching
  /// Trim's Category, in a narrow table cell). Capped at the screen width.
  final bool fitMenuToOptions;

  /// Searchable menu: the text shown (and searched) for an option, when it
  /// should say more than the value picking it returns. Null shows the
  /// option itself.
  final String Function(String option)? optionLabel;

  /// Turns the searchable menu into a multi-select one: every option carries a
  /// checkbox, the menu stays open while several are ticked, and each tick
  /// reports the full selection through [onSelectionChanged]. Null keeps the
  /// normal single-pick behaviour.
  final List<String>? selectedValues;

  /// Called on every tick with the full selection. Required for multi-select.
  final ValueChanged<List<String>>? onSelectionChanged;

  /// Searchable single-pick menu: shows a Clear button beside the search box
  /// that closes the menu and calls this. Null shows no button.
  final VoidCallback? onClear;

  /// Searchable menu: widens it past the field by this much, and drops it
  /// this far lower — for a field with a button beside it (Add Fabric's Dye
  /// Type), so the menu spans the whole cell and clears its bottom line.
  final double menuExtraWidth;
  final double menuExtraDrop;

  /// Keeps the arrow right after the label instead of at the field's far
  /// edge.
  final bool arrowNextToLabel;

  /// Searchable single-pick menu: also takes a value that isn't an option.
  /// Typing one into the search box offers it as Add "…", reported through
  /// [onSelected] like a pick; the menu opens even with no [options].
  final bool allowTyped;

  bool get _isMultiSelect => selectedValues != null;

  // A click on a selectable label can reach both the label's own click
  // catcher and the field's tap; only the first one opens the menu. The
  // 300 ms guard is kept per dropdown (keyed by its element), so a click on
  // one dropdown never swallows a click on another one.
  static final Expando<DateTime> _lastOpen = Expando<DateTime>();
  static bool _alreadyOpening(BuildContext context) {
    final now = DateTime.now();
    final last = _lastOpen[context];
    if (last != null &&
        now.difference(last) < const Duration(milliseconds: 300)) {
      return true;
    }
    _lastOpen[context] = now;
    return false;
  }

  const FilterDropdownWidget({
    super.key,
    required this.label,
    this.options = const [],
    this.onSelected,
    this.trailingAsset = 'assets/icons/below_icon.png',
    this.trailing,
    this.trailingIconSize = 12,
    this.trailingGap,
    this.trailingIconWidth,
    this.trailingIconHeight,
    this.trailingIconColor,
    this.onTap,
    this.width = 180,
    this.menuWidth,
    this.height = 45,
    this.padding = const EdgeInsets.only(
      top: 13.5,
      right: 16,
      bottom: 13.5,
      left: 16,
    ),
    this.leading,
    this.backgroundColor = AppColors.dropdownBg,
    this.borderColor = AppColors.dropdownBorder,
    this.borderRadius = 6,
    this.labelStyle,
    this.textColor,
    this.centerContent = false,
    this.searchable = false,
    this.selectableLabel = false,
    this.forceOpenBelow = false,
    this.optionStyle,
    this.optionHeight,
    this.menuListMaxHeight,
    this.fitMenuToOptions = false,
    this.optionLabel,
    this.selectedValues,
    this.onSelectionChanged,
    this.onClear,
    this.menuExtraWidth = 0,
    this.menuExtraDrop = 0,
    this.arrowNextToLabel = false,
    this.allowTyped = false,
  }) : assert(!allowTyped || (searchable && selectedValues == null));

  TextStyle _resolvedOptionStyle(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    return optionStyle ??
        AppTextStyles.dropdownLabel.copyWith(
          fontSize: isLaptop ? 12 : 14,
          color: textColor,
        );
  }

  double _resolvedOptionHeight(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    return optionHeight ?? (isLaptop ? 32.0 : kMinInteractiveDimension);
  }

  Future<void> _openMenu(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final bottomLeft = box.localToGlobal(
      Offset(0, box.size.height),
      ancestor: overlay,
    );
    final resolvedMenuWidth = menuWidth ?? box.size.width;

    final position = RelativeRect.fromLTRB(
      bottomLeft.dx,
      bottomLeft.dy,
      overlay.size.width - bottomLeft.dx - resolvedMenuWidth,
      0.0,
    );

    final resolvedStyle = _resolvedOptionStyle(context);
    final resolvedHeight = _resolvedOptionHeight(context);

    final picked = await showMenu<String>(
      context: context,
      position: position,
      constraints: BoxConstraints(
        minWidth: resolvedMenuWidth,
        maxWidth: resolvedMenuWidth,
      ),
      items: [
        for (final option in options)
          PopupMenuItem<String>(
            value: option,
            height: resolvedHeight,
            child: Text(option, style: resolvedStyle),
          ),
      ],
    );

    if (picked != null) {
      onSelected?.call(picked);
    }
  }

  static const double _searchHeaderHeight = 64;
  static const double _searchListMaxHeight = 192;

  Future<void> _openSearchableMenu(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;

    final resolvedHeight = _resolvedOptionHeight(context);
    final resolvedStyle = _resolvedOptionStyle(context);
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // The Clear link under the search box adds a line to the header.
    final searchHeaderHeight =
        (isLaptop ? 48.0 : _searchHeaderHeight) + (onClear == null ? 0 : 20);
    final searchListMaxHeight =
        menuListMaxHeight ?? (isLaptop ? 160.0 : _searchListMaxHeight);

    final estimatedHeight =
        searchHeaderHeight +
        // Plus the Add "…" row of a menu that takes typed values.
        ((options.length + (allowTyped ? 1 : 0)) * resolvedHeight)
            .clamp(resolvedHeight, searchListMaxHeight)
            .toDouble();

    // A field near the bottom of the viewport has no room under it for the
    // menu, and the barrier blocks scrolling once the menu is open — so when
    // it must drop downward, scroll the field up first and make the space.
    if (forceOpenBelow) {
      final fieldBottom = box
          .localToGlobal(Offset(0, box.size.height), ancestor: overlay)
          .dy;
      // The nearest Scrollable around a table cell is the table's horizontal
      // one, which cannot make vertical room — ask for the vertical page
      // scroller explicitly.
      final scrollable = Scrollable.maybeOf(context, axis: Axis.vertical);
      if (scrollable != null &&
          overlay.size.height - fieldBottom - 8 < estimatedHeight) {
        await scrollable.position.ensureVisible(
          box,
          alignment: 0.25,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
        if (!context.mounted) return;
        // `box` and `overlay` are the same render objects; the offsets below
        // are resolved after the scroll settles, so they pick up new position.
      }
    }

    final fieldTopLeft = box.localToGlobal(
      Offset(0, box.size.height),
      ancestor: overlay,
    );
    final fieldTop = box.localToGlobal(Offset.zero, ancestor: overlay).dy;

    final availableBelow = overlay.size.height - fieldTopLeft.dy - 8;
    // `forceOpenBelow` still gives way when the page could not scroll far
    // enough (already at its end) and there is genuinely more room above —
    // a clipped 80px menu helps nobody.
    final openBelow = forceOpenBelow
        ? (availableBelow >= 120 || availableBelow >= fieldTop)
        : availableBelow >= 160;
    final availableHeight = openBelow ? availableBelow : fieldTop - 8;
    final menuHeight = estimatedHeight
        .clamp(80.0, availableHeight < 80 ? 80.0 : availableHeight)
        .toDouble();
    // Keep the whole menu on screen when the field sits so low that even
    // after scrolling there is less room beneath it than the menu needs.
    final maxMenuTop = (overlay.size.height - menuHeight - 8) < 8.0
        ? 8.0
        : overlay.size.height - menuHeight - 8;
    final menuTop = openBelow
        ? (fieldTopLeft.dy + 2 + menuExtraDrop)
              .clamp(8.0, maxMenuTop)
              .toDouble()
        : (fieldTop - menuHeight - 2)
              .clamp(8.0, overlay.size.height)
              .toDouble();
    var wanted = box.size.width + menuExtraWidth;
    if (menuWidth != null && menuWidth! > wanted) wanted = menuWidth!;
    if (fitMenuToOptions) {
      // Each option sits between the list's horizontal padding; leave a
      // little more for the scrollbar.
      final padding = (isLaptop ? 12.0 : 16.0) * 2 + 12;
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      );
      for (final option in options) {
        painter.text = TextSpan(
          text: optionLabel?.call(option) ?? option,
          style: resolvedStyle,
        );
        painter.layout();
        if (painter.width + padding > wanted) wanted = painter.width + padding;
      }
      painter.dispose();
    }
    final openWidth = wanted.clamp(80.0, overlay.size.width - 16).toDouble();
    final menuLeft = fieldTopLeft.dx
        .clamp(8.0, overlay.size.width - openWidth - 8)
        .toDouble();

    // Multi-select: ticks only update the menu itself (cheap); the owner — a
    // whole page that rebuilds on setState — is told once, when the menu closes.
    List<String>? latestSelection;
    final picked = await showGeneralDialog<String>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 120),
      transitionBuilder: (context, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (context, _, _) => Stack(
        children: [
          Positioned(
            left: menuLeft,
            top: menuTop,
            width: openWidth,
            height: menuHeight,
            child: Material(
              color: const Color(0xFFF9FAFB),
              elevation: 8,
              borderRadius: BorderRadius.circular(4),
              clipBehavior: Clip.antiAlias,
              child: _SearchableOptionsMenuList(
                options: options,
                optionLabel: optionLabel,
                optionStyle: resolvedStyle,
                optionHeight: resolvedHeight,
                selectedValues: selectedValues,
                onSelectionChanged: (v) => latestSelection = v,
                allowTyped: allowTyped,
                onClear: onClear == null
                    ? null
                    : () {
                        Navigator.of(context).pop();
                        onClear!();
                      },
              ),
            ),
          ),
        ],
      ),
    );
    if (latestSelection != null) onSelectionChanged?.call(latestSelection!);
    if (picked != null) onSelected?.call(picked);
  }

  @override
  Widget build(BuildContext context) {
    final bool isLaptop = Responsive.isLaptop(context);
    final double resolvedTrailingSize = isLaptop ? 10 : trailingIconSize;
    final double resolvedTrailingWidth =
        trailingIconWidth ?? resolvedTrailingSize;
    final double resolvedTrailingHeight =
        trailingIconHeight ?? resolvedTrailingSize;
    Widget labelFor(VoidCallback? click) {
      final text = Text(
        label,
        style: (labelStyle ?? AppTextStyles.dropdownLabel).copyWith(
          color: textColor,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
      return selectableLabel
          ? SelectableClickLabel(onClick: click, child: text)
          : text;
    }

    final trailingWidget =
        trailing ??
        (trailingIconColor == null
            ? ColorFiltered(
                colorFilter: const ColorFilter.mode(
                  Color(0xFF2F2F2F),
                  BlendMode.srcIn,
                ),
                child: Image.asset(
                  trailingAsset,
                  width: resolvedTrailingWidth,
                  height: resolvedTrailingHeight,
                ),
              )
            : Image.asset(
                trailingAsset,
                width: resolvedTrailingWidth,
                height: resolvedTrailingHeight,
                color: trailingIconColor,
              ));

    Widget chromeFor(VoidCallback? click) => Container(
      width: width,
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor),
      ),
      child: centerContent
          ? Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 6)],
                  labelFor(click),
                  SizedBox(width: trailingGap ?? (isLaptop ? 2 : 4)),
                  trailingWidget,
                ],
              ),
            )
          : Row(
              mainAxisAlignment: arrowNextToLabel
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.spaceBetween,
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 6)],
                arrowNextToLabel
                    ? Flexible(child: labelFor(click))
                    : Expanded(child: labelFor(click)),
                SizedBox(width: trailingGap ?? (isLaptop ? 2 : 4)),
                trailingWidget,
              ],
            ),
    );

    if (options.isEmpty && !allowTyped) {
      if (onTap == null) {
        return chromeFor(null);
      }

      void tap() {
        if (!_alreadyOpening(context)) onTap!();
      }

      return InkWell(
        borderRadius: BorderRadius.circular(borderRadius),
        onTap: tap,
        child: chromeFor(tap),
      );
    }

    return Builder(
      builder: (context) {
        void open() {
          if (_alreadyOpening(context)) return;
          searchable || _isMultiSelect
              ? _openSearchableMenu(context)
              : _openMenu(context);
        }

        return InkWell(
          borderRadius: BorderRadius.circular(borderRadius),
          onTap: open,
          child: chromeFor(open),
        );
      },
    );
  }
}

class _SearchableOptionsMenuList extends StatefulWidget {
  final List<String> options;
  final String Function(String option)? optionLabel;
  final TextStyle? optionStyle;
  final double? optionHeight;

  /// Non-null puts the list in multi-select mode: checkboxes, and the menu
  /// stays open as options are ticked.
  final List<String>? selectedValues;
  final ValueChanged<List<String>>? onSelectionChanged;

  /// Shows a Clear button beside the search box when set.
  final VoidCallback? onClear;

  /// Offers the typed text as a pick when it isn't an option.
  final bool allowTyped;

  const _SearchableOptionsMenuList({
    required this.options,
    this.optionLabel,
    this.optionStyle,
    this.optionHeight,
    this.selectedValues,
    this.onSelectionChanged,
    this.onClear,
    this.allowTyped = false,
  });

  @override
  State<_SearchableOptionsMenuList> createState() =>
      _SearchableOptionsMenuListState();
}

class _SearchableOptionsMenuListState
    extends State<_SearchableOptionsMenuList> {
  final _searchController = TextEditingController();
  String _query = '';

  /// Multi-select picks, held here so ticking an option rebuilds just this
  /// menu instead of closing it; the owner is told on every tick.
  late final List<String> _selected = [...?widget.selectedValues];

  bool get _isMulti => widget.selectedValues != null;

  static String _collapse(String s) =>
      s.trim().split(RegExp(r'\s+')).join(' ');

  /// The typed text, spaces collapsed.
  String get _typed => _collapse(_query);

  /// The option the typed text already is, ignoring case and spacing.
  String? get _exactOption {
    final typed = _typed.toLowerCase();
    for (final option in widget.options) {
      if (_collapse(option).toLowerCase() == typed) return option;
    }
    return null;
  }

  /// Enter: picks the option the text already is, or adds the text.
  void _submitTyped() {
    if (_typed.isEmpty) return;
    Navigator.of(context).pop(_exactOption ?? _typed);
  }

  void _toggle(String option) {
    setState(() {
      if (_selected.contains(option)) {
        _selected.remove(option);
      } else {
        _selected.add(option);
      }
    });
    widget.onSelectionChanged?.call([..._selected]);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final needle = (widget.allowTyped ? _typed : _query).toLowerCase();
    final filtered = needle.isEmpty
        ? widget.options
        : widget.options
              .where(
                (o) => (widget.optionLabel?.call(o) ?? o)
                    .toLowerCase()
                    .contains(needle),
              )
              .toList();
    final offersTyped =
        widget.allowTyped && _typed.isNotEmpty && _exactOption == null;

    final resolvedOptionStyle =
        widget.optionStyle ??
        AppTextStyles.dropdownLabel.copyWith(
          fontSize: isLaptop ? 12 : 14,
          color: AppColors.textPrimary,
        );

    final resolvedOptionHeight =
        widget.optionHeight ?? (isLaptop ? 32.0 : 48.0);

    final searchTextStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 12 : 14,
    );

    return Container(
      color: const Color(0xFFF9FAFB),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isLaptop ? 10 : 12,
              vertical: isLaptop ? 6 : 8,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                TextField(
                  controller: _searchController,
                  autofocus: true,
                  style: searchTextStyle,
                  decoration: InputDecoration(
                    hintText: widget.allowTyped
                        ? 'Search or type a new one...'
                        : 'Search...',
                    hintStyle: searchTextStyle.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    prefixIcon: Icon(Icons.search, size: isLaptop ? 16 : 18),
                    isDense: true,
                    border: const OutlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFFC0DCFF)),
                    ),
                    enabledBorder: const OutlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFFC0DCFF)),
                    ),
                    focusedBorder: const OutlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFFC0DCFF)),
                    ),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                  onSubmitted: widget.allowTyped
                      ? (_) => _submitTyped()
                      : null,
                ),
                // Same look as the column filter's Clear link, right under
                // the search box.
                if (widget.onClear != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: InkWell(
                      onTap: widget.onClear,
                      borderRadius: BorderRadius.circular(3),
                      child: Text(
                        'Clear',
                        style: AppTextStyles.dropdownLabel.copyWith(
                          fontSize: isLaptop ? 11 : 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (offersTyped)
            InkWell(
              onTap: _submitTyped,
              child: Container(
                height: resolvedOptionHeight,
                alignment: Alignment.centerLeft,
                padding: EdgeInsets.symmetric(horizontal: isLaptop ? 12 : 16),
                child: Text(
                  'Add "$_typed"',
                  style: resolvedOptionStyle.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          Expanded(
            child: filtered.isEmpty && offersTyped
                ? const SizedBox.shrink()
                : filtered.isEmpty
                ? Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: isLaptop ? 12 : 16,
                      horizontal: 12,
                    ),
                    child: Text(
                      widget.allowTyped && needle.isEmpty
                          ? 'Type a name to add it'
                          : 'No matches',
                      style: searchTextStyle,
                    ),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    itemExtent: resolvedOptionHeight,
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final option = filtered[i];
                      return InkWell(
                        onTap: () => _isMulti
                            ? _toggle(option)
                            : Navigator.of(context).pop(option),
                        child: Container(
                          height: resolvedOptionHeight,
                          alignment: Alignment.centerLeft,
                          padding: EdgeInsets.only(
                            left: _isMulti ? 4 : (isLaptop ? 12.0 : 16.0),
                            right: isLaptop ? 12 : 16,
                          ),
                          child: Row(
                            children: [
                              if (_isMulti) ...[
                                SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: Checkbox(
                                    value: _selected.contains(option),
                                    visualDensity: VisualDensity.compact,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    onChanged: (_) => _toggle(option),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: Text(
                                  widget.optionLabel?.call(option) ?? option,
                                  style: resolvedOptionStyle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// A dropdown's label that can be dragged over to select and copy, while a
/// plain click (not a drag) still runs [onClick] (opening the menu). The click
/// is caught by a raw pointer listener, since the selection area's own
/// gestures would otherwise take it; the hand cursor is kept; a click
/// elsewhere clears the highlight.
class SelectableClickLabel extends StatefulWidget {
  final VoidCallback? onClick;
  final Widget child;

  const SelectableClickLabel({required this.onClick, required this.child});

  @override
  State<SelectableClickLabel> createState() => SelectableClickLabelState();
}

class SelectableClickLabelState extends State<SelectableClickLabel> {
  final _area = GlobalKey<SelectionAreaState>();
  Offset? _downAt;

  @override
  Widget build(BuildContext context) {
    return TapRegion(
      onTapOutside: (_) =>
          _area.currentState?.selectableRegion.clearSelection(),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _downAt = e.position,
        onPointerUp: (e) {
          final start = _downAt;
          _downAt = null;
          if (start != null && (e.position - start).distance < 4) {
            widget.onClick?.call();
          }
        },
        child: SelectionArea(
          key: _area,
          child: DefaultSelectionStyle(
            mouseCursor: SystemMouseCursors.click,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
