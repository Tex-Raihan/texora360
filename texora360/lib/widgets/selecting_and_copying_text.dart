import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Wrap a page, a dialog or the whole app once, and every text inside it can
/// be selected and copied: plain Text, SelectableOverflowText, table cells,
/// labels, headings. Ctrl+A / Ctrl+C work too.
///
/// ```dart
/// PageLayout(
///   content: AppSelectionArea(child: ...),
/// )
/// ```
///
/// Safe to use more than once: inside another AppSelectionArea (or a
/// SelectableTextGroup) it adds nothing, so the selection never splits.
class AppSelectionArea extends StatelessWidget {
  final Widget child;

  const AppSelectionArea({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (SelectableTextGroup._isInside(context)) return child;
    return SelectableTextGroup(child: child);
  }
}

/// A one-line text that is never cut off with "…" and can be selected and
/// copied in full with the mouse, even when it is wider than its box.
///
/// - It holds the whole text in a sideways scroller; while a selection is
///   dragged (button held) past the box's edge, the text scrolls along under
///   the cursor until all of it is selected.
/// - Ctrl+C (Cmd+C on a Mac) copies the selected text.
/// - A click anywhere outside the box clears its selection.
/// - It is a [SelectionArea] of its own, so a drag inside it never runs into
///   the text of other cells or rows of a page-wide / table-wide selection.
///
/// Use it for table cells and fields whose text can overflow:
///
/// ```dart
/// SelectableOverflowText(
///   row.itemName,
///   style: AppTextStyles.forecastTableCell,
/// )
/// ```
///
/// Notes for using it:
/// - Don't put it where an ancestor must react to a click on the text (an
///   `InkWell` row, a link): its selection area takes the click. Wrap the
///   clickable text in a plain `Text` instead (see the USN code cell of the
///   cost sheet), or use [ClickNotDrag].
/// - Don't lay it out inside a widget that measures intrinsic sizes only
///   through `LayoutBuilder`; it has none itself, so `IntrinsicHeight` rows
///   are fine.
/// - Short text keeps the alignment its parent gives it (centre it with the
///   cell, or wrap it in an `Align`); the scroller only takes the text's
///   width, up to the box's.
class SelectableOverflowText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final TextAlign textAlign;

  /// Shows the full text in a hover tooltip when it is wider than its box
  /// (the same dark tooltip as OverflowTooltipText). On by default, so any
  /// text cut short anywhere can be read in full; pass false to switch it
  /// off. It also stays off when a Tooltip of the caller's own already
  /// wraps this text, so the two never stack.
  final bool tooltip;

  const SelectableOverflowText(
    this.text, {
    super.key,
    this.style,
    this.textAlign = TextAlign.left,
    this.tooltip = true,
  });

  @override
  State<SelectableOverflowText> createState() => _SelectableOverflowTextState();
}

class _SelectableOverflowTextState extends State<SelectableOverflowText>
    implements _SelectAllEntry {
  final _area = GlobalKey<SelectionAreaState>();

  // What is selected in this box, for Ctrl+C: the box is a SelectionArea of
  // its own inside any page-wide one, and the keyboard focus can end up on
  // the outer one, whose copy would then find nothing selected.
  String _selected = '';

  // Inside a group the text scrolls along by hand while a selection is
  // dragged past its edge (the group's own area does not do it); the
  // registry follows the pointer and calls [scrollBy].
  final _scroll = ScrollController();

  @override
  Object? get groupKey => mounted
      ? context.findAncestorStateOfType<_SelectableTextGroupState>()
      : null;

  @override
  Rect? get globalRect {
    final box = mounted ? context.findRenderObject() : null;
    if (ownsArea || box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  void scrollBy(double delta) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target != position.pixels) position.jumpTo(target);
  }

  bool _onKey(KeyEvent event) {
    if (!_SelectAllRegistry.allSelected &&
        event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyC &&
        (HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed) &&
        _selected.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: _selected));
    }
    return false;
  }

  // The Ctrl+C handler is only attached while this box has a selection: a
  // page holds hundreds of these, and an always-on handler made every
  // keystroke anywhere run through all of them.
  bool _keyHandlerOn = false;

  void _onSelectionChanged(String selected) {
    _selected = selected;
    final want = _selected.isNotEmpty;
    if (want == _keyHandlerOn) return;
    _keyHandlerOn = want;
    if (want) {
      HardwareKeyboard.instance.addHandler(_onKey);
    } else {
      HardwareKeyboard.instance.removeHandler(_onKey);
    }
  }

  @override
  void initState() {
    super.initState();
    _SelectAllRegistry.register(this);
  }

  @override
  void dispose() {
    if (_keyHandlerOn) HardwareKeyboard.instance.removeHandler(_onKey);
    _SelectAllRegistry.unregister(this);
    _scroll.dispose();
    super.dispose();
  }

  // The full text, so Ctrl+A then Ctrl+C copies all of it, even the part
  // that is scrolled out of sight.
  @override
  String? get copyText => widget.text;

  @override
  bool get ownsArea => !SelectableTextGroup._isInside(context);

  // The SelectionArea (the costly part) is only built once the pointer has
  // reached the text: a page of hundreds of these stays light until a box is
  // actually used. A mouse always hovers before it presses, so selecting works
  // as before; Ctrl+A wakes the box itself (see [selectAll]).
  bool _armed = false;

  void _arm() {
    if (_armed || !mounted) return;
    setState(() => _armed = true);
  }

  @override
  void selectAll() {
    if (_armed) {
      _area.currentState?.selectableRegion.selectAll();
      return;
    }
    _arm();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _area.currentState?.selectableRegion.selectAll(),
    );
  }

  @override
  void clearSelection() {
    _selected = '';
    _area.currentState?.selectableRegion.clearSelection();
  }

  @override
  BuildContext? get entryContext => mounted ? context : null;

  @override
  Widget build(BuildContext context) {
    final box = _buildBox(context);
    if (!widget.tooltip) return box;
    // A caller that already wraps the text in its own Tooltip keeps that
    // one; a second would show on top of it.
    if (context.findAncestorWidgetOfExactType<Tooltip>() != null) return box;
    // No LayoutBuilder here: this text sits in IntrinsicHeight rows (the
    // groups table), and a LayoutBuilder cannot answer intrinsic sizes — it
    // broke the layout. Whether the text is clipped is measured when the
    // mouse enters instead, before the tooltip's delay runs out.
    // Always a Tooltip (empty message while the text fits).
    return Tooltip(
      message: _clipped ? widget.text : '',
      waitDuration: const Duration(milliseconds: 300),
      constraints: const BoxConstraints(maxWidth: 360),
      child: MouseRegion(onEnter: (_) => _measureClipped(), child: box),
    );
  }

  bool _clipped = false;

  /// Whether the text is wider than the box it is drawn in.
  void _measureClipped() {
    final render = context.findRenderObject();
    if (render is! RenderBox || !render.hasSize) return;
    final painter = TextPainter(
      text: TextSpan(
        text: widget.text,
        style: DefaultTextStyle.of(context).style.merge(widget.style),
      ),
      maxLines: 1,
      textDirection: Directionality.of(context),
    )..layout();
    final clipped = painter.width > render.size.width + 0.5;
    painter.dispose();
    if (clipped != _clipped && mounted) setState(() => _clipped = clipped);
  }

  /// Where the text sits in its box. The plain (not yet armed) text fills the
  /// box and aligns itself by [TextAlign]; the scroller is only as wide as
  /// the text, so without this it would jump to the left edge the moment the
  /// pointer arrives.
  AlignmentGeometry get _boxAlignment => switch (widget.textAlign) {
    TextAlign.center => Alignment.center,
    TextAlign.right || TextAlign.end => Alignment.centerRight,
    _ => Alignment.centerLeft,
  };

  Widget _buildBox(BuildContext context) {
    final scroller = ScrollConfiguration(
      // A mouse drag must select, not scroll: apps that let a mouse drag
      // any scrollable (a custom ScrollBehavior) would otherwise scroll
      // the text instead. Touch / trackpad can still scroll it.
      behavior: ScrollConfiguration.of(context).copyWith(
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
          PointerDeviceKind.trackpad,
        },
        scrollbars: false,
      ),
      child: Align(
        alignment: _boxAlignment,
        // Shrink to the text when the parent leaves room (a surrounding
        // Center / Align then places it); fill, and align by [TextAlign],
        // only when the parent forces the width.
        widthFactor: 1,
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          physics: const ClampingScrollPhysics(),
          child: Text(
            widget.text,
            textAlign: widget.textAlign,
            maxLines: 1,
            softWrap: false,
            style: widget.style,
          ),
        ),
      ),
    );

    // Inside a SelectableTextGroup the text joins the group's selection, so
    // a drag runs on from line to line; the group handles Ctrl+C.
    if (SelectableTextGroup._isInside(context)) return scroller;

    if (!_armed) {
      return MouseRegion(
        onEnter: (_) => _arm(),
        // Plain clipped text, no scroller / gesture detectors yet: those made
        // each box ~40 widgets, and a page holds hundreds. Looks identical.
        child: Listener(
          onPointerDown: (_) => _arm(),
          child: ClipRect(
            child: Text(
              widget.text,
              textAlign: widget.textAlign,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              style: widget.style,
            ),
          ),
        ),
      );
    }

    return TapRegion(
      onTapOutside: (_) {
        // Nothing selected here: skip the work (every box on the page gets
        // this callback on each click).
        if (_selected.isEmpty) return;
        _selected = '';
        _area.currentState?.selectableRegion.clearSelection();
      },
      child: SelectionArea(
        key: _area,
        onSelectionChanged: (content) =>
            _onSelectionChanged(content?.plainText ?? ''),
        child: scroller,
      ),
    );
  }
}

/// Makes every text below it selectable line by line: one drag runs from line
/// to line (a title, a label, its value, the next row…) and Ctrl+C copies all
/// of it. A [SelectableOverflowText] inside keeps its full text, even the
/// part that is scrolled out of sight.
///
/// Without a group each [SelectableOverflowText] is a selection of its own,
/// so a drag stops at its edge.
///
/// ```dart
/// SelectableTextGroup(
///   child: Column(children: [
///     SelectableOverflowText('Contact Person:'),
///     SelectableOverflowText(buyer.contactPersonName),
///   ]),
/// )
/// ```
///
/// Notes for using it:
/// - Plain `Text` inside the group is selectable with it too.
/// - A widget below it that opens its own `SelectionArea` (e.g. a table
///   with text selection on) keeps a separate selection inside it.
/// - Buttons, links and fields inside it still take their clicks.
/// - A mouse drag inside it selects instead of scrolling (touch, trackpad
///   and scrollbars still scroll).
class SelectableTextGroup extends StatefulWidget {
  final Widget child;

  const SelectableTextGroup({super.key, required this.child});

  static bool _isInside(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<_SelectableTextGroupScope>()
          ?.active ??
      false;
static bool isInside(BuildContext context) => _isInside(context);
  @override
  State<SelectableTextGroup> createState() => _SelectableTextGroupState();
}

class _SelectableTextGroupState extends State<SelectableTextGroup>
    implements _SelectAllEntry {
  final _area = GlobalKey<SelectionAreaState>();

  // What the group's area has selected right now. After a Ctrl+A this is the
  // text of every plain Text / label in the group, which the registry copies
  // together with the full text of the standalone overflow texts.
  String _selected = '';

  @override
  void initState() {
    super.initState();
    _SelectAllRegistry.register(this);
  }

  @override
  void dispose() {
    _SelectAllRegistry.unregister(this);
    super.dispose();
  }

  @override
  String? get copyText => _selected.isEmpty ? null : _selected;

  @override
  Rect? get globalRect => null;

  @override
  Object? get groupKey => null;

  @override
  void scrollBy(double delta) {}

  @override
  bool get ownsArea => true;

  @override
  void selectAll() => _area.currentState?.selectableRegion.selectAll();

  @override
  void clearSelection() {
    _selected = '';
    _area.currentState?.selectableRegion.clearSelection();
  }

  @override
  BuildContext? get entryContext => mounted ? context : null;

  @override
  Widget build(BuildContext context) {
    // A click outside the group clears its highlight.
    return TapRegion(
      onTapOutside: (_) {
        if (_selected.isEmpty) return;
        _selected = '';
        _area.currentState?.selectableRegion.clearSelection();
      },
      child: _buildArea(context),
    );
  }

  Widget _buildArea(BuildContext context) {
    return SelectionArea(
      key: _area,
      onSelectionChanged: (content) => _selected = content?.plainText ?? '',
      // The app lets a mouse drag any scrollable (AppScrollBehavior in
      // main.dart), so a drag over the page would scroll it instead of
      // selecting. Inside the group a mouse drag selects; touch / trackpad
      // / the scrollbar still scroll.
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {
            PointerDeviceKind.touch,
            PointerDeviceKind.stylus,
            PointerDeviceKind.trackpad,
          },
        ),
        child: _SelectableTextGroupScope(child: widget.child),
      ),
    );
  }
}

class _SelectableTextGroupScope extends InheritedWidget {
  /// False under a [SelectableGroupBoundary]: texts there are selections of
  /// their own again, not members of an outer group.
  final bool active;

  const _SelectableTextGroupScope({this.active = true, required super.child});

  @override
  bool updateShouldNotify(_SelectableTextGroupScope oldWidget) =>
      active != oldWidget.active;
}

/// Ends an outer [SelectableTextGroup] for what is below it: every
/// [SelectableOverflowText] inside is its own selection again, so a drag stays
/// in its cell (used for table cells, where one drag must not run on into the
/// other rows).
class SelectableGroupBoundary extends StatelessWidget {
  final Widget child;

  const SelectableGroupBoundary({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      _SelectableTextGroupScope(active: false, child: child);
}

/// One selectable piece that Ctrl+A can reach: a [SelectableOverflowText]
/// (with its text) or a [SelectableTextGroup] (the area that holds it).
abstract class _SelectAllEntry {
  /// The text Ctrl+C copies for it after a Ctrl+A: the full text of a
  /// standalone [SelectableOverflowText], or what a group has selected. Null
  /// when there is nothing to copy.
  String? get copyText;

  /// True when the entry has a selection area of its own; false for an
  /// overflow text inside a group (the group's area covers it).
  bool get ownsArea;
  BuildContext? get entryContext;

  /// Where a scrollable text is on screen (null for anything that is not one).
  Rect? get globalRect;
  void scrollBy(double delta);

  /// The [SelectableTextGroup] a text sits in, so a drag that starts on one
  /// text (a label) can scroll another long one of the same field (its value).
  Object? get groupKey;
  void selectAll();
  void clearSelection();
}

/// Ctrl+A (Cmd+A) selects every selectable text of the page / popup in front
/// at once, and Ctrl+C then copies all of it, in reading order. Each text is
/// still its own selection when dragged; this only adds the "select all".
/// A click anywhere clears the highlight again.
class _SelectAllRegistry {
  static final _entries = <_SelectAllEntry>{};
  static bool _installed = false;
  static bool allSelected = false;

  static void register(_SelectAllEntry entry) {
    _entries.add(entry);
    if (_installed) return;
    _installed = true;
    HardwareKeyboard.instance.addHandler(_onKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  static void unregister(_SelectAllEntry entry) {
    _entries.remove(entry);
    if (_entries.isNotEmpty) return;
    _installed = false;
    allSelected = false;
    _stopDrag();
    HardwareKeyboard.instance.removeHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
  }

  /// The entries on the route in front (a popup hides the page behind it).
  static List<_SelectAllEntry> _current() => [
    for (final entry in _entries)
      if (entry.entryContext case final context?)
        if (ModalRoute.of(context)?.isCurrent ?? true) entry,
  ];

  static bool _typingInAField() {
    final focus = FocusManager.instance.primaryFocus?.context;
    if (focus == null) return false;
    return focus.widget is EditableText ||
        focus.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  static bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final keyboard = HardwareKeyboard.instance;
    if (!(keyboard.isControlPressed || keyboard.isMetaPressed)) return false;

    if (event.logicalKey == LogicalKeyboardKey.keyA) {
      if (_typingInAField()) return false;
      final entries = _current();
      if (entries.isEmpty) return false;
      allSelected = true;
      for (final entry in entries) {
        if (entry.ownsArea) entry.selectAll();
      }
      return false;
    }

    if (event.logicalKey == LogicalKeyboardKey.keyC && allSelected) {
      final text = _allText();
      if (text.isNotEmpty) {
        Clipboard.setData(ClipboardData(text: text));
        // Handled here, so a single area's own copy does not replace it.
        return true;
      }
    }
    return false;
  }

  static void _onPointer(PointerEvent event) {
    _trackDrag(event);
    if (!allSelected || event is! PointerDownEvent) return;
    allSelected = false;
    for (final entry in _entries) {
      entry.clearSelection();
    }
  }

  // A selection dragged past the edge of a text inside a group scrolls that
  // text along. Followed here, on the global pointer, so it does not depend
  // on where the press lands in the widget tree or where the cursor goes.
  static Object? _dragGroup;
  static Offset? _dragPointer;
  static Timer? _dragTimer;

  static void _trackDrag(PointerEvent event) {
    if (event is PointerDownEvent) {
      _stopDrag();
      if (event.kind != PointerDeviceKind.mouse &&
          event.kind != PointerDeviceKind.trackpad) {
        return;
      }
      for (final entry in _current()) {
        if (entry.globalRect?.contains(event.position) ?? false) {
          _dragGroup = entry.groupKey;
        }
      }
      _dragPointer = event.position;
      if (_dragGroup != null) {
        _dragTimer = Timer.periodic(
          const Duration(milliseconds: 16),
          (_) => _dragTick(),
        );
      }
    } else if (event is PointerMoveEvent) {
      _dragPointer = event.position;
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _stopDrag();
    }
  }

  static void _stopDrag() {
    _dragTimer?.cancel();
    _dragTimer = null;
    _dragGroup = null;
  }

  static void _dragTick() {
    final pointer = _dragPointer;
    if (_dragGroup == null || pointer == null) return;
    for (final entry in _current()) {
      final rect = entry.globalRect;
      if (rect == null || entry.groupKey != _dragGroup) continue;
      // The text whose line the cursor is on (a little slack above and below).
      final slack = rect.height / 2;
      if (pointer.dy < rect.top - slack || pointer.dy > rect.bottom + slack) {
        continue;
      }
      if (pointer.dx > rect.right) {
        entry.scrollBy(
          ((pointer.dx - rect.right) / 4 + 2).clamp(2, 40).toDouble(),
        );
      } else if (pointer.dx < rect.left) {
        entry.scrollBy(
          -((rect.left - pointer.dx) / 4 + 2).clamp(2, 40).toDouble(),
        );
      }
    }
  }

  /// Everything Ctrl+A selected, top to bottom and left to right; pieces on
  /// one line are separated by a tab, lines by a newline.
  ///
  /// Only entries with an area of their own count: a group (its selected
  /// text) and a standalone overflow text (its full text). An overflow text
  /// inside a group is already part of the group's text.
  static String _allText() {
    final items = <(Offset, String)>[];
    for (final entry in _current()) {
      if (!entry.ownsArea) continue;
      final text = entry.copyText;
      final box = entry.entryContext?.findRenderObject();
      if (text == null || text.trim().isEmpty) continue;
      if (box is! RenderBox || !box.hasSize) continue;
      items.add((box.localToGlobal(Offset.zero), text));
    }
    items.sort((a, b) {
      final rows = (a.$1.dy / 8).round().compareTo((b.$1.dy / 8).round());
      return rows != 0 ? rows : a.$1.dx.compareTo(b.$1.dx);
    });
    final out = StringBuffer();
    int? row;
    for (final item in items) {
      final itemRow = (item.$1.dy / 8).round();
      if (row != null) out.write(itemRow == row ? '\t' : '\n');
      out.write(item.$2);
      row = itemRow;
    }
    return out.toString();
  }
}

/// Reports a click on [child] without taking part in the gesture arena, so a
/// selection area below it keeps its drags: a press that ends where it began
/// (a click, not a drag-select) calls [onClick]. Use it to keep a click
/// working on text that is also selectable and copyable.
class ClickNotDrag extends StatefulWidget {
  final VoidCallback onClick;
  final Widget child;

  const ClickNotDrag({super.key, required this.onClick, required this.child});

  @override
  State<ClickNotDrag> createState() => _ClickNotDragState();
}

class _ClickNotDragState extends State<ClickNotDrag> {
  Offset? _down;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) => _down = event.position,
    onPointerUp: (event) {
      final down = _down;
      _down = null;
      if (down != null && (event.position - down).distance < 6) {
        widget.onClick();
      }
    },
    onPointerCancel: (_) => _down = null,
    child: widget.child,
  );
}