import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../model/list_query/list_query.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text_styles.dart';

/// The filter icon of a server-filtered column and its Excel-style popup:
/// Sort A→Z / Z→A, then — from the server, over every row and under every
/// other filter — the column's values with counts ("Sainsbury (54)"),
/// "(Blanks)", search, Select all / Clear; number columns add Greater than
/// / Less than / Between, date columns group days by Year → Month and add
/// a Between range. Apply hands back the column's [ListFilter], or null
/// when it no longer narrows anything.
class ServerColumnFilterButton extends StatefulWidget {
  const ServerColumnFilterButton({
    super.key,
    required this.column,
    required this.filter,
    required this.sorted,
    required this.loadValues,
    required this.onSort,
    required this.onApply,
    required this.onClear,
    this.iconColor,
    this.showCounts = true,
  });

  /// The column's key.
  final String column;

  /// Its active filter, if any.
  final ListFilter? filter;

  /// The list is sorted on this column.
  final bool sorted;

  /// Fetches the column's value list; valueSearch narrows it on the server.
  final Future<ColumnValues> Function(String valueSearch) loadValues;
  final ValueChanged<bool> onSort;
  final ValueChanged<ListFilter?> onApply;
  final VoidCallback onClear;
  final Color? iconColor;

  /// See [ServerFilterPanel.showCounts].
  final bool showCounts;

  @override
  State<ServerColumnFilterButton> createState() =>
      _ServerColumnFilterButtonState();
}

class _ServerColumnFilterButtonState extends State<ServerColumnFilterButton> {
  final LayerLink _link = LayerLink();

  // An OverlayPortal, not an OverlayEntry inserted on top of the Overlay:
  // a manual entry stays above every route pushed after it, so the panel's
  // own condition DropdownButton menu and showDatePicker dialog opened
  // *underneath* the panel and its tap-to-close barrier — clicking the
  // dropdown appeared to do nothing. A portal's child is painted with the
  // page's route, so routes the panel pushes land on top of it.
  final OverlayPortalController _portal = OverlayPortalController();
  double _panelWidth = 290;
  double _panelMaxHeight = 520;
  double _dx = 0;
  double _dy = 0;
  bool _openUpward = false;

  bool get _isLaptop {
    final width = MediaQuery.sizeOf(context).width;
    return width >= 1024 && width < 1441;
  }

  void _toggle() => _portal.isShowing ? _close() : _open();

  void _open() {
    final box = context.findRenderObject() as RenderBox;
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox;
    final pos = box.localToGlobal(Offset.zero, ancestor: overlayBox);
    final overlayWidth = overlayBox.size.width;
    final overlayHeight = overlayBox.size.height;

    final preferredWidth = _isLaptop || overlayWidth < 1024 ? 260.0 : 290.0;
    _panelWidth = math.min(preferredWidth, math.max(200.0, overlayWidth - 24.0));

    final leftward = pos.dx + _panelWidth > overlayWidth - 12.0;
    final desiredLeft =
        leftward ? pos.dx + box.size.width - _panelWidth : pos.dx;
    final maxLeft = math.max(12.0, overlayWidth - _panelWidth - 12.0);
    final clampedLeft = desiredLeft.clamp(12.0, maxLeft);
    _dx = clampedLeft - pos.dx;

    final spaceBelow = overlayHeight - (pos.dy + box.size.height + 4) - 12.0;
    final spaceAbove = pos.dy - 12.0;
    _openUpward = spaceBelow < 260.0 && spaceAbove > spaceBelow;
    final availableHeight = _openUpward ? spaceAbove : spaceBelow;
    _panelMaxHeight = availableHeight.clamp(220.0, 520.0);
    _dy = _openUpward ? -4.0 : 4.0;
    _portal.show();
  }

  void _close() {
    if (_portal.isShowing) _portal.hide();
  }

  Widget _buildPanel(BuildContext context) => Stack(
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
        targetAnchor: _openUpward ? Alignment.topLeft : Alignment.bottomLeft,
        followerAnchor: _openUpward ? Alignment.bottomLeft : Alignment.topLeft,
        offset: Offset(_dx, _dy),
        child: ServerFilterPanel(
          width: _panelWidth,
          maxHeight: _panelMaxHeight,
          showCounts: widget.showCounts,
          filter: widget.filter,
          loadValues: widget.loadValues,
          onSort: (asc) {
            widget.onSort(asc);
            _close();
          },
          onApply: (f) {
            widget.onApply(f);
            _close();
          },
          onClear: () {
            widget.onClear();
            _close();
          },
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final active = widget.filter != null || widget.sorted;
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _buildPanel,
      child: CompositedTransformTarget(
        link: _link,
        child: Tooltip(
          message: active ? 'Filter on' : 'Filter',
          child: InkWell(
            onTap: _toggle,
            borderRadius: BorderRadius.circular(4),
            child: Container(
              padding: EdgeInsets.all(_isLaptop ? 3 : 4),
              decoration: active
                  ? BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    )
                  : null,
              child: Icon(
                widget.filter != null
                    ? Icons.filter_alt_rounded
                    : Icons.filter_list_rounded,
                size: _isLaptop ? 14 : 15,
                color: active
                    ? AppColors.primary
                    : (widget.iconColor ?? const Color(0xFF3E3E3E)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The popup's body; public so it can be tested on its own.
class ServerFilterPanel extends StatefulWidget {
  const ServerFilterPanel({
    super.key,
    required this.filter,
    required this.loadValues,
    required this.onSort,
    required this.onApply,
    required this.onClear,
    this.width = 290,
    this.maxHeight = 520,
    this.showCounts = true,
  });

  final ListFilter? filter;
  final Future<ColumnValues> Function(String valueSearch) loadValues;
  final ValueChanged<bool> onSort;
  final ValueChanged<ListFilter?> onApply;
  final VoidCallback onClear;
  final double width;
  final double maxHeight;

  /// Show each value's row count ("Esrat (12)"). Off for value lists that
  /// carry no counts (see ColumnFilterButton).
  final bool showCounts;

  @override
  State<ServerFilterPanel> createState() => ServerFilterPanelState();
}

/// Number/date condition choices.
enum _Cond { none, gt, lt, between }

class ServerFilterPanelState extends State<ServerFilterPanel> {
  ColumnValues? _values;
  Object? _error;
  bool _loading = true;

  /// Ticked values (non-blank) and the "(Blanks)" tick.
  Set<String> _ticked = {};
  bool _blanksTicked = true;

  /// The user changed the ticks (so an untouched truncated list keeps
  /// meaning "everything").
  bool _touched = false;

  String _search = '';
  Timer? _searchDebounce;

  _Cond _cond = _Cond.none;
  final _a = TextEditingController();
  final _b = TextEditingController();

  /// Expanded years / months of the date tree ("2026", "2026-01").
  final Set<String> _expanded = {};

  ListFilter? get _initial => widget.filter;

  @override
  void initState() {
    super.initState();
    final f = _initial;
    if (f?.op != null) {
      switch (f!.op!) {
        case ListFilterOp.gt || ListFilterOp.gte:
          _cond = _Cond.gt;
          _a.text = '${f.value ?? ''}';
        case ListFilterOp.lt || ListFilterOp.lte:
          _cond = _Cond.lt;
          _a.text = '${f.value ?? ''}';
        case ListFilterOp.between:
          _cond = _Cond.between;
          _a.text = '${f.from ?? ''}';
          _b.text = '${f.to ?? ''}';
        case ListFilterOp.eq:
          _cond = _Cond.none;
      }
    }
    _load('');
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  Future<void> _load(String valueSearch) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await widget.loadValues(valueSearch);
      if (!mounted) return;
      setState(() {
        final firstLoad = _values == null;
        _values = values;
        _loading = false;
        if (firstLoad) _initTicks(values);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _initTicks(ColumnValues values) {
    final f = _initial;
    if (f?.values != null) {
      _ticked = {...f!.values!};
      _blanksTicked = f.blanks;
      _touched = true;
    } else {
      _ticked = {
        for (final v in values.values)
          if (!v.blank) v.value,
      };
      _blanksTicked = true;
    }
  }

  List<ValueCount> get _all => _values?.values ?? const [];

  List<ValueCount> get _shown {
    if (_search.isEmpty) return _all;
    final q = _search.toLowerCase();
    return _all
        .where(
          (v) => (v.blank ? '(blanks)' : v.value).toLowerCase().contains(q),
        )
        .toList();
  }

  bool get _isNumber => _values?.isNumber ?? false;
  bool get _isDate => _values?.isDate ?? false;

  void _onSearch(String text) {
    setState(() {
      _search = text;
      // Searching ticks exactly the matches, as Excel does.
      _ticked = {
        for (final v in _shown)
          if (!v.blank) v.value,
      };
      _blanksTicked = _shown.any((v) => v.blank);
      _touched = text.isNotEmpty || _touched;
    });
    // A cut-off list: ask the server for the matches.
    if (_values?.truncated ?? false) {
      _searchDebounce?.cancel();
      _searchDebounce = Timer(const Duration(milliseconds: 300), () async {
        await _load(text);
        if (!mounted) return;
        setState(() {
          _ticked = {
            for (final v in _shown)
              if (!v.blank) v.value,
          };
          _blanksTicked = _shown.any((v) => v.blank);
        });
      });
    }
  }

  void _tick(ValueCount v, bool on) {
    setState(() {
      _touched = true;
      if (v.blank) {
        _blanksTicked = on;
      } else if (on) {
        _ticked.add(v.value);
      } else {
        _ticked.remove(v.value);
      }
    });
  }

  void _tickMany(Iterable<ValueCount> values, bool on) {
    setState(() {
      _touched = true;
      for (final v in values) {
        if (v.blank) {
          _blanksTicked = on;
        } else if (on) {
          _ticked.add(v.value);
        } else {
          _ticked.remove(v.value);
        }
      }
    });
  }

  /// The filter the popup's state means, or null when it keeps everything.
  ListFilter? buildFilter(String column) {
    List<String>? values;
    var blanks = false;
    final all = _all;
    final hasBlankEntry = all.any((v) => v.blank);
    final everyValueTicked =
        all.where((v) => !v.blank).every((v) => _ticked.contains(v.value)) &&
        (!hasBlankEntry || _blanksTicked);
    final truncatedUntouched = (_values?.truncated ?? false) && !_touched;
    if (!(everyValueTicked && _search.isEmpty) && !truncatedUntouched) {
      values = _ticked.toList();
      blanks = _blanksTicked && hasBlankEntry;
    }

    ListFilterOp? op;
    Object? value, from, to;
    final a = _parse(_a.text), b = _parse(_b.text);
    switch (_cond) {
      case _Cond.gt when a != null:
        op = ListFilterOp.gt;
        value = a;
      case _Cond.lt when a != null:
        op = ListFilterOp.lt;
        value = a;
      case _Cond.between when a != null || b != null:
        op = ListFilterOp.between;
        from = a;
        to = b;
      default:
    }
    if (values == null && op == null) return null;
    return ListFilter(
      column: column,
      values: values,
      blanks: blanks,
      op: op,
      value: value,
      from: from,
      to: to,
    );
  }

  Object? _parse(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    if (_isNumber) return num.tryParse(t.replaceAll(',', ''));
    if (_isDate) {
      final d = DateTime.tryParse(t);
      return d == null ? null : formatListDate(d);
    }
    return t;
  }

  bool get _conditionValid {
    if (_cond == _Cond.none) return true;
    final a = _a.text.trim(), b = _b.text.trim();
    if (_cond == _Cond.between) {
      return (a.isEmpty || _parse(a) != null) &&
          (b.isEmpty || _parse(b) != null) &&
          (a.isNotEmpty || b.isNotEmpty);
    }
    return _parse(a) != null;
  }

  // ---- UI -----------------------------------------------------------------

  TextStyle get _body => AppTextStyles.tableData.copyWith(fontSize: 12);

  @override
  Widget build(BuildContext context) {
    final column = widget.filter?.column;
    return Material(
      color: Colors.transparent,
      child: Container(
        width: widget.width,
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sortRow(
              _isNumber
                  ? 'Sort smallest to largest'
                  : _isDate
                  ? 'Sort oldest to newest'
                  : 'Sort A to Z',
              true,
            ),
            _sortRow(
              _isNumber
                  ? 'Sort largest to smallest'
                  : _isDate
                  ? 'Sort newest to oldest'
                  : 'Sort Z to A',
              false,
            ),
            const Divider(height: 14, color: AppColors.border),
            if (_isNumber || _isDate) ...[
              _conditionSection(),
              const Divider(height: 14, color: AppColors.border),
            ],
            // The links on the left, the count on the right; on a narrow
            // panel the count moves to its own line rather than overflow.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 4,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _link('Select all', () => _tickMany(_shown, true)),
                    Text(
                      '  -  ',
                      style: _body.copyWith(color: AppColors.textSecondary),
                    ),
                    _link('Clear', () => _tickMany(_shown, false)),
                  ],
                ),
                if (_values != null)
                  Text(
                    '${_all.length}${(_values?.truncated ?? false) ? '+' : ''} values',
                    style: _body.copyWith(color: AppColors.textSecondary),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            _searchBox(),
            const SizedBox(height: 6),
            Flexible(child: _valueList()),
            if (_values?.truncated ?? false)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Showing the first ${_all.length} values — type to search all.',
                  style: _body.copyWith(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _button('Clear', filled: false, onTap: widget.onClear),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _button(
                    'Apply',
                    filled: true,
                    onTap: _values == null || !_conditionValid
                        ? null
                        : () => widget.onApply(
                            buildFilter(column ?? _values!.column),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sortRow(String label, bool ascending) => InkWell(
    onTap: () => widget.onSort(ascending),
    borderRadius: BorderRadius.circular(4),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(
            ascending ? Icons.arrow_upward : Icons.arrow_downward,
            size: 14,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.fieldLabel.copyWith(
                color: Colors.black,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _conditionSection() {
    final hint = _isDate ? 'YYYY-MM-DD' : 'Value';
    final labels = {
      _Cond.none: 'No condition',
      _Cond.gt: _isDate ? 'After' : 'Greater than',
      _Cond.lt: _isDate ? 'Before' : 'Less than',
      _Cond.between: 'Between',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _isDate ? 'Date filter' : 'Number filter',
          style: _body.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        DropdownButtonHideUnderline(
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: AppColors.dropdownBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.dropdownBorder),
            ),
            child: DropdownButton<_Cond>(
              value: _cond,
              isExpanded: true,
              style: _body.copyWith(color: AppColors.textPrimary),
              items: [
                for (final c in _Cond.values)
                  DropdownMenuItem(value: c, child: Text(labels[c]!)),
              ],
              onChanged: (c) => setState(() => _cond = c ?? _Cond.none),
            ),
          ),
        ),
        if (_cond != _Cond.none) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _condField(
                  _a,
                  _cond == _Cond.between ? 'From ($hint)' : hint,
                ),
              ),
              if (_cond == _Cond.between) ...[
                const SizedBox(width: 6),
                Expanded(child: _condField(_b, 'To ($hint)')),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _condField(TextEditingController c, String hint) => SizedBox(
    height: 34,
    child: TextField(
      controller: c,
      onChanged: (_) => setState(() {}),
      style: _body,
      keyboardType: _isNumber
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : TextInputType.datetime,
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: _body.copyWith(color: AppColors.textSecondary, fontSize: 11),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AppColors.dropdownBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: const BorderSide(color: AppColors.dropdownBorder),
        ),
        suffixIcon: _isDate
            ? InkWell(
                onTap: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: DateTime.tryParse(c.text.trim()) ?? now,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(now.year + 10),
                  );
                  if (picked != null) {
                    setState(() => c.text = formatListDate(picked));
                  }
                },
                child: const Icon(Icons.calendar_today, size: 14),
              )
            : null,
        suffixIconConstraints: const BoxConstraints(
          minWidth: 28,
          minHeight: 20,
        ),
      ),
    ),
  );

  Widget _searchBox() => Container(
    height: 34,
    decoration: BoxDecoration(
      color: AppColors.dropdownBg,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: AppColors.dropdownBorder),
    ),
    child: Row(
      children: [
        const SizedBox(width: 8),
        const Icon(Icons.search, size: 18, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Expanded(
          child: TextField(
            onChanged: _onSearch,
            style: _body,
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              hintText: 'Search',
              hintStyle: _body.copyWith(color: AppColors.textSecondary),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _valueList() {
    if (_loading && _values == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Could not load the values.',
                style: _body.copyWith(color: AppColors.textSecondary),
              ),
            ),
            _link('Retry', () => _load(_search)),
          ],
        ),
      );
    }
    final shown = _shown;
    if (shown.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(
          'No values',
          style: _body.copyWith(color: AppColors.textSecondary),
        ),
      );
    }
    final rows = _isDate
        ? _dateTree(shown)
        : [
            for (final v in shown)
              _check(_label(v), _isTicked(v), (on) => _tick(v, on)),
          ];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 220),
      child: Stack(
        children: [
          ListView(shrinkWrap: true, children: rows),
          if (_loading)
            const Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: LinearProgressIndicator(minHeight: 2),
            ),
        ],
      ),
    );
  }

  String _counted(String text, int count) =>
      widget.showCounts ? '$text ($count)' : text;

  String _label(ValueCount v) =>
      widget.showCounts ? v.label : (v.blank ? '(Blanks)' : v.value);

  bool _isTicked(ValueCount v) =>
      v.blank ? _blanksTicked : _ticked.contains(v.value);

  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  /// Days grouped Year → Month, each level ticking all its days.
  List<Widget> _dateTree(List<ValueCount> shown) {
    final byYear = <String, Map<String, List<ValueCount>>>{};
    final blanks = <ValueCount>[];
    for (final v in shown) {
      final d = v.date;
      if (d == null) {
        blanks.add(v);
        continue;
      }
      final y = '${d.year}';
      final m = '$y-${d.month.toString().padLeft(2, '0')}';
      byYear.putIfAbsent(y, () => {}).putIfAbsent(m, () => []).add(v);
    }
    bool? state(Iterable<ValueCount> vs) {
      final on = vs.where(_isTicked).length;
      return on == 0
          ? false
          : on == vs.length
          ? true
          : null;
    }

    int count(Iterable<ValueCount> vs) => vs.fold(0, (a, v) => a + v.count);
    final out = <Widget>[];
    for (final year in byYear.keys.toList()..sort()) {
      final months = byYear[year]!;
      final yearDays = months.values.expand((e) => e).toList();
      out.add(
        _treeRow(
          0,
          year,
          _counted(year, count(yearDays)),
          state(yearDays),
          (on) => _tickMany(yearDays, on),
        ),
      );
      if (!_expanded.contains(year)) continue;
      for (final month in months.keys.toList()..sort()) {
        final days = months[month]!;
        final label = _counted(
          _months[int.parse(month.substring(5)) - 1],
          count(days),
        );
        out.add(
          _treeRow(1, month, label, state(days), (on) => _tickMany(days, on)),
        );
        if (!_expanded.contains(month)) continue;
        for (final d in days) {
          out.add(
            Padding(
              padding: const EdgeInsets.only(left: 40),
              child: _check(
                _counted(d.date!.day.toString().padLeft(2, '0'), d.count),
                _isTicked(d),
                (on) => _tick(d, on),
              ),
            ),
          );
        }
      }
    }
    for (final b in blanks) {
      out.add(_check(_label(b), _isTicked(b), (on) => _tick(b, on)));
    }
    return out;
  }

  Widget _treeRow(
    int depth,
    String key,
    String label,
    bool? checked,
    ValueChanged<bool> onChanged,
  ) {
    final open = _expanded.contains(key);
    return Padding(
      padding: EdgeInsets.only(left: depth * 18.0),
      child: Row(
        children: [
          InkWell(
            onTap: () => setState(
              () => open ? _expanded.remove(key) : _expanded.add(key),
            ),
            child: Icon(
              open ? Icons.arrow_drop_down : Icons.arrow_right,
              size: 20,
              color: AppColors.textPrimary,
            ),
          ),
          Expanded(
            child: _check(
              label,
              checked,
              (on) => onChanged(on),
              tristate: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _check(
    String label,
    bool? checked,
    ValueChanged<bool> onChanged, {
    bool tristate = false,
  }) => InkWell(
    onTap: () => onChanged(!(checked ?? false)),
    borderRadius: BorderRadius.circular(3),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: Transform.scale(
              scale: .75,
              child: Checkbox(
                value: checked,
                tristate: tristate,
                onChanged: (v) => onChanged(v ?? false),
                activeColor: AppColors.primary,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.forecastTableCell.copyWith(
                color: Colors.black,
                fontSize: 12,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _link(String label, VoidCallback onTap) => InkWell(
    onTap: onTap,
    child: Text(
      label,
      style: AppTextStyles.dropdownLabel.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.primary,
        decoration: TextDecoration.underline,
        decorationColor: AppColors.primary,
      ),
    ),
  );

  Widget _button(
    String label, {
    required bool filled,
    required VoidCallback? onTap,
  }) => Material(
    color: filled
        ? (onTap == null ? AppColors.border : AppColors.primary)
        : Colors.transparent,
    borderRadius: BorderRadius.circular(6),
    child: InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: filled ? null : Border.all(color: AppColors.border),
        ),
        child: Text(
          label,
          style: AppTextStyles.buttonSecondary.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: filled ? Colors.white : AppColors.textPrimary,
          ),
        ),
      ),
    ),
  );
}

/// One active filter as a chip's text: "Buyer: Redtape, Next +2",
/// "Qty: > 100", "PCD: 2026-01-01 – 2026-03-31".
String describeListFilter(String label, ListFilter f) {
  final parts = <String>[];
  final values = f.values;
  if (values != null || f.blanks) {
    final shown = [...?values, if (f.blanks) '(Blanks)'];
    if (shown.isEmpty) {
      parts.add('none');
    } else if (shown.length <= 2) {
      parts.add(shown.join(', '));
    } else {
      parts.add('${shown.take(2).join(', ')} +${shown.length - 2}');
    }
  }
  switch (f.op) {
    case ListFilterOp.gt:
      parts.add('> ${f.value}');
    case ListFilterOp.gte:
      parts.add('≥ ${f.value}');
    case ListFilterOp.lt:
      parts.add('< ${f.value}');
    case ListFilterOp.lte:
      parts.add('≤ ${f.value}');
    case ListFilterOp.eq:
      parts.add('= ${f.value}');
    case ListFilterOp.between:
      parts.add('${f.from ?? '…'} – ${f.to ?? '…'}');
    case null:
  }
  return '${label.replaceAll('\n', ' ').trim()}: ${parts.join(' and ')}';
}
