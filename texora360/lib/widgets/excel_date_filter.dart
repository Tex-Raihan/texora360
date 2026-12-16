import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'excel_date_filter_value.dart';

export 'excel_date_filter_value.dart';

// An Excel-style date AutoFilter for a page header (the Procurement
// Dashboard's "Select date"). Like Excel's, its panel has:
//   • Clear Filter From "Date"
//   • Date Filters ▸  Equals… Before… After… Between… · Tomorrow / Today /
//     Yesterday · Next / This / Last Week, Month, Quarter, Year · Year to
//     Date · All Dates in the Period ▸ (Quarter 1-4, January-December) ·
//     Custom Filter… (two conditions, And / Or)
//   • a search box over the days' year, month name and day
//   • a (Select All) › Year › Month › Day checkbox tree of the days that
//     exist in the data, with tristate parents and "(Blanks)"
//   • OK / Cancel.
// Everything ticked means no filter: onChanged gets null.

const double _panelWidth = 300;
const double _treeHeight = 250;

/// Builds the button that opens the panel. [label] is "Select date" or the
/// active filter; [active] is whether a filter is set.
typedef ExcelDateFilterTriggerBuilder =
    Widget Function(
      BuildContext context,
      String label,
      bool active,
      VoidCallback onPressed,
    );

class ExcelDateFilterButton extends StatefulWidget {
  /// The days that exist in the data, the tree's leaves.
  final List<DateTime> available;

  /// Whether some record has no date: the tree then lists "(Blanks)".
  final bool hasBlanks;

  /// The current filter; null for none.
  final ExcelDateFilterValue? value;
  final ValueChanged<ExcelDateFilterValue?> onChanged;
  final ExcelDateFilterTriggerBuilder builder;

  /// Text of the button when no filter is set.
  final String placeholder;

  /// Today, for the relative rules; tests pin it.
  final DateTime? today;

  const ExcelDateFilterButton({
    super.key,
    required this.available,
    required this.hasBlanks,
    required this.value,
    required this.onChanged,
    required this.builder,
    this.placeholder = 'Select date',
    this.today,
  });

  @override
  State<ExcelDateFilterButton> createState() => _ExcelDateFilterButtonState();
}

class _ExcelDateFilterButtonState extends State<ExcelDateFilterButton> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;

  List<DateTime> get _days =>
      ({for (final d in widget.available) dayOf(d)}.toList()..sort());

  void _toggle() => _entry == null ? _open() : _close();

  void _open() {
    final box = context.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero);
    final screen = MediaQuery.sizeOf(context);
    // Open leftwards when the panel would run off the right edge.
    final dx = origin.dx + _panelWidth > screen.width - 16
        ? box.size.width - _panelWidth
        : 0.0;
    _entry = OverlayEntry(
      builder: (_) => Stack(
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
            offset: Offset(dx, box.size.height + 4),
            child: ExcelDateFilterPanel(
              available: _days,
              hasBlanks: widget.hasBlanks,
              value: widget.value,
              today: widget.today,
              onApply: (v) {
                _close();
                widget.onChanged(v);
              },
              onCancel: _close,
              onCustom: (preset) {
                _close();
                _openCustom(preset);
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

  /// Equals… / Before… / After… / Between… / Custom Filter…: Excel's
  /// Custom AutoFilter dialog, filled in for the item picked.
  Future<void> _openCustom(CustomRule preset) async {
    final rule = await showDialog<CustomRule>(
      context: context,
      builder: (_) => CustomDateFilterDialog(initial: preset, available: _days),
    );
    if (rule != null && mounted) {
      widget.onChanged(ExcelDateFilterValue.rule(rule));
    }
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    final label = v == null ? widget.placeholder : 'Date: ${v.label(_days)}';
    return CompositedTransformTarget(
      link: _link,
      child: widget.builder(context, label, v != null, _toggle),
    );
  }
}

/// The dropdown panel. Public so tests can pump it on its own.
class ExcelDateFilterPanel extends StatefulWidget {
  final List<DateTime> available;
  final bool hasBlanks;
  final ExcelDateFilterValue? value;
  final DateTime? today;
  final ValueChanged<ExcelDateFilterValue?> onApply;
  final VoidCallback onCancel;

  /// A Custom AutoFilter item was picked; the dialog opens with [preset].
  final ValueChanged<CustomRule> onCustom;

  const ExcelDateFilterPanel({
    super.key,
    required this.available,
    required this.hasBlanks,
    required this.value,
    required this.onApply,
    required this.onCancel,
    required this.onCustom,
    this.today,
  });

  @override
  State<ExcelDateFilterPanel> createState() => ExcelDateFilterPanelState();
}

/// The rows of the tree, flattened for the list.
sealed class _Row {
  const _Row();
}

class _SelectAllRow extends _Row {
  const _SelectAllRow();
}

class _SearchAllRow extends _Row {
  const _SearchAllRow();
}

class _AddCurrentRow extends _Row {
  const _AddCurrentRow();
}

class _YearRow extends _Row {
  final int year;
  const _YearRow(this.year);
}

class _MonthRow extends _Row {
  final int year, month;
  const _MonthRow(this.year, this.month);
}

class _DayRow extends _Row {
  final DateTime day;
  const _DayRow(this.day);
}

class _BlankRow extends _Row {
  const _BlankRow();
}

class ExcelDateFilterPanelState extends State<ExcelDateFilterPanel> {
  final MenuController _menu = MenuController();
  final TextEditingController _search = TextEditingController();

  /// The tree's ticks.
  late Set<DateTime> _checked;
  late bool _blankChecked;

  /// The ticks of the search results, while searching.
  Set<DateTime> _searchChecked = {};

  /// "Add current selection to filter" (search mode).
  bool _addToCurrent = false;

  final Set<int> _openYears = {};
  final Set<(int, int)> _openMonths = {};

  String get _query => _search.text.trim().toLowerCase();
  bool get _searching => _query.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final v = widget.value;
    if (v == null) {
      _checked = widget.available.toSet();
      _blankChecked = true;
    } else {
      final r = v.resolve(widget.available, today: widget.today);
      _checked = r.days;
      _blankChecked = r.blanks;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // ── Search ──────────────────────────────────────────────────────────────

  /// Excel matches the text of each level: the year, the month's name, the
  /// day number.
  bool _matches(DateTime d) {
    final q = _query;
    return '${d.year}'.contains(q) ||
        excelMonthNames[d.month - 1].toLowerCase().contains(q) ||
        '${d.day}'.contains(q);
  }

  List<DateTime> get _results => [
    for (final d in widget.available)
      if (_matches(d)) d,
  ];

  void _onSearch(String _) {
    setState(() {
      // As in Excel, every result starts ticked.
      _searchChecked = _results.toSet();
    });
  }

  // ── Tree ────────────────────────────────────────────────────────────────

  Set<DateTime> get _ticks => _searching ? _searchChecked : _checked;
  List<DateTime> get _leaves => _searching ? _results : widget.available;

  bool? _tri(Iterable<DateTime> days, {bool? extra}) {
    var any = false, all = true;
    for (final d in days) {
      if (_ticks.contains(d)) {
        any = true;
      } else {
        all = false;
      }
    }
    if (extra != null) {
      any = any || extra;
      all = all && extra;
    }
    if (all && any) return true;
    return any ? null : false;
  }

  void _setAll(Iterable<DateTime> days, bool on) {
    setState(() {
      final target = _ticks;
      for (final d in days) {
        on ? target.add(d) : target.remove(d);
      }
    });
  }

  Iterable<DateTime> _yearDays(int y) => _leaves.where((d) => d.year == y);
  Iterable<DateTime> _monthDays(int y, int m) =>
      _leaves.where((d) => d.year == y && d.month == m);

  List<_Row> get _rows {
    final rows = <_Row>[
      if (_searching) ...[const _SearchAllRow(), const _AddCurrentRow()],
      if (!_searching) const _SelectAllRow(),
    ];
    final leaves = _leaves;
    final years = {for (final d in leaves) d.year}.toList()..sort();
    for (final y in years) {
      rows.add(_YearRow(y));
      if (!_searching && !_openYears.contains(y)) continue;
      final months = {
        for (final d in leaves)
          if (d.year == y) d.month,
      }.toList()..sort();
      for (final m in months) {
        rows.add(_MonthRow(y, m));
        if (!_searching && !_openMonths.contains((y, m))) continue;
        for (final d in leaves) {
          if (d.year == y && d.month == m) rows.add(_DayRow(d));
        }
      }
    }
    if (!_searching && widget.hasBlanks) rows.add(const _BlankRow());
    return rows;
  }

  bool get _canApply {
    if (_searching) {
      return _searchChecked.isNotEmpty ||
          (_addToCurrent && (_checked.isNotEmpty || _blankChecked));
    }
    return _checked.isNotEmpty || (_blankChecked && widget.hasBlanks);
  }

  void _apply() {
    Set<DateTime> days;
    bool blanks;
    if (_searching) {
      days = _addToCurrent ? {..._checked, ..._searchChecked} : _searchChecked;
      blanks = _addToCurrent && _blankChecked;
    } else {
      days = _checked;
      blanks = _blankChecked;
    }
    final everything =
        days.containsAll(widget.available) && (blanks || !widget.hasBlanks);
    widget.onApply(
      everything
          ? null
          : ExcelDateFilterValue.days(days, blanks: blanks && widget.hasBlanks),
    );
  }

  // ── Date Filters menu ───────────────────────────────────────────────────

  DateTime get _today => dayOf(widget.today ?? DateTime.now());

  /// The menu item the current rule came from, for its tick.
  String? get _activeItem {
    final r = widget.value?.rule;
    return switch (r) {
      null => null,
      PeriodRule(:final period) => period.label,
      QuarterRule() || MonthRule() => r.label,
      CustomRule(:final first, :final second, :final and) =>
        second == null
            ? switch (first.op) {
                DateOperator.equals => 'Equals...',
                DateOperator.before => 'Before...',
                DateOperator.after => 'After...',
                _ => 'Custom Filter...',
              }
            : (and &&
                      first.op == DateOperator.afterOrEqual &&
                      second.op == DateOperator.beforeOrEqual
                  ? 'Between...'
                  : 'Custom Filter...'),
    };
  }

  void _pickRule(DateRule rule) =>
      widget.onApply(ExcelDateFilterValue.rule(rule));

  CustomRule _preset(String item) {
    final existing = widget.value?.rule;
    if (existing is CustomRule && _activeItem == item) return existing;
    final t = _today;
    return switch (item) {
      'Before...' => CustomRule(DateCondition(DateOperator.before, t)),
      'After...' => CustomRule(DateCondition(DateOperator.after, t)),
      'Between...' => CustomRule(
        DateCondition(DateOperator.afterOrEqual, t),
        second: DateCondition(DateOperator.beforeOrEqual, t),
      ),
      _ => CustomRule(DateCondition(DateOperator.equals, t)),
    };
  }

  Widget _menuItem(String label, VoidCallback onPressed) {
    final active = _activeItem == label;
    return MenuItemButton(
      onPressed: onPressed,
      style: _menuStyle,
      leadingIcon: SizedBox(
        width: 16,
        child: active
            ? const Icon(Icons.check, size: 15, color: AppColors.primary)
            : null,
      ),
      child: Text(label, style: _menuText),
    );
  }

  ButtonStyle get _menuStyle => const ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(180, 30)),
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
    visualDensity: VisualDensity.compact,
  );

  TextStyle get _menuText => AppTextStyles.tableData.copyWith(
    fontSize: 12,
    color: AppColors.textPrimary,
  );

  List<Widget> get _menuChildren {
    Widget period(DatePeriod p) =>
        _menuItem(p.label, () => _pickRule(PeriodRule(p)));
    Widget custom(String label) =>
        _menuItem(label, () => widget.onCustom(_preset(label)));
    const divider = Divider(height: 6);
    return [
      custom('Equals...'),
      custom('Before...'),
      custom('After...'),
      custom('Between...'),
      divider,
      period(DatePeriod.tomorrow),
      period(DatePeriod.today),
      period(DatePeriod.yesterday),
      divider,
      period(DatePeriod.nextWeek),
      period(DatePeriod.thisWeek),
      period(DatePeriod.lastWeek),
      divider,
      period(DatePeriod.nextMonth),
      period(DatePeriod.thisMonth),
      period(DatePeriod.lastMonth),
      divider,
      period(DatePeriod.nextQuarter),
      period(DatePeriod.thisQuarter),
      period(DatePeriod.lastQuarter),
      divider,
      period(DatePeriod.nextYear),
      period(DatePeriod.thisYear),
      period(DatePeriod.lastYear),
      divider,
      period(DatePeriod.yearToDate),
      SubmenuButton(
        style: _menuStyle,
        leadingIcon: SizedBox(
          width: 16,
          child:
              (widget.value?.rule is QuarterRule ||
                  widget.value?.rule is MonthRule)
              ? const Icon(Icons.check, size: 15, color: AppColors.primary)
              : null,
        ),
        menuChildren: [
          for (var q = 1; q <= 4; q++)
            _menuItem('Quarter $q', () => _pickRule(QuarterRule(q))),
          divider,
          for (var m = 1; m <= 12; m++)
            _menuItem(excelMonthNames[m - 1], () => _pickRule(MonthRule(m))),
        ],
        child: Text('All Dates in the Period', style: _menuText),
      ),
      divider,
      custom('Custom Filter...'),
    ];
  }

  // ── Build ───────────────────────────────────────────────────────────────

  Widget _action(
    String label, {
    required VoidCallback? onTap,
    Widget? leading,
    Widget? trailing,
  }) {
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: Row(
          children: [
            SizedBox(width: 20, child: leading),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.tableData.copyWith(
                  fontSize: 12,
                  color: enabled
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }

  Widget _check(
    String label,
    bool? value, {
    required ValueChanged<bool> onChanged,
    double indent = 0,
    VoidCallback? onExpand,
    bool expanded = false,
    Key? key,
  }) {
    return InkWell(
      key: key,
      onTap: () => onChanged(value != true),
      child: Padding(
        padding: EdgeInsets.only(left: indent, top: 2, bottom: 2),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              child: onExpand == null
                  ? null
                  : InkWell(
                      onTap: onExpand,
                      child: Icon(
                        expanded ? Icons.remove : Icons.add,
                        size: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
            ),
            SizedBox(
              width: 22,
              height: 22,
              child: Transform.scale(
                scale: .75,
                child: Checkbox(
                  value: value,
                  tristate: true,
                  onChanged: (_) => onChanged(value != true),
                  activeColor: AppColors.primary,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.tableData.copyWith(
                  fontSize: 12,
                  color: Colors.black,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(_Row row) => switch (row) {
    _SelectAllRow() => _check(
      '(Select All)',
      _tri(widget.available, extra: widget.hasBlanks ? _blankChecked : null),
      key: const ValueKey('selectAll'),
      onChanged: (on) {
        _setAll(widget.available, on);
        setState(() => _blankChecked = on);
      },
    ),
    _SearchAllRow() => _check(
      '(Select All Search Results)',
      _tri(_results),
      key: const ValueKey('selectAllResults'),
      onChanged: (on) => _setAll(_results, on),
    ),
    _AddCurrentRow() => _check(
      'Add current selection to filter',
      _addToCurrent,
      key: const ValueKey('addCurrent'),
      onChanged: (on) => setState(() => _addToCurrent = on),
    ),
    _YearRow(:final year) => _check(
      '$year',
      _tri(_yearDays(year)),
      key: ValueKey('year-$year'),
      onChanged: (on) => _setAll(_yearDays(year).toList(), on),
      onExpand: _searching
          ? null
          : () => setState(() {
              _openYears.contains(year)
                  ? _openYears.remove(year)
                  : _openYears.add(year);
            }),
      expanded: _searching || _openYears.contains(year),
    ),
    _MonthRow(:final year, :final month) => _check(
      excelMonthNames[month - 1],
      _tri(_monthDays(year, month)),
      key: ValueKey('month-$year-$month'),
      indent: 18,
      onChanged: (on) => _setAll(_monthDays(year, month).toList(), on),
      onExpand: _searching
          ? null
          : () => setState(() {
              final k = (year, month);
              _openMonths.contains(k)
                  ? _openMonths.remove(k)
                  : _openMonths.add(k);
            }),
      expanded: _searching || _openMonths.contains((year, month)),
    ),
    _DayRow(:final day) => _check(
      '${day.day}'.padLeft(2, '0'),
      _ticks.contains(day),
      key: ValueKey('day-${day.year}-${day.month}-${day.day}'),
      indent: 36,
      onChanged: (on) => _setAll([day], on),
    ),
    _BlankRow() => _check(
      '(Blanks)',
      _blankChecked,
      key: const ValueKey('blanks'),
      onChanged: (on) => setState(() => _blankChecked = on),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final filtered = widget.value != null;
    final rows = _rows;
    return Material(
      color: Colors.transparent,
      child: Container(
        width: _panelWidth,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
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
            _action(
              'Clear Filter From "Date"',
              leading: Icon(
                Icons.filter_alt_off_outlined,
                size: 16,
                color: filtered
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
              ),
              onTap: filtered ? () => widget.onApply(null) : null,
            ),
            MenuAnchor(
              controller: _menu,
              alignmentOffset: const Offset(_panelWidth - 24, -34),
              style: const MenuStyle(
                visualDensity: VisualDensity.compact,
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(vertical: 4),
                ),
              ),
              menuChildren: _menuChildren,
              builder: (context, controller, _) => _action(
                'Date Filters',
                leading: widget.value?.rule != null
                    ? const Icon(
                        Icons.check,
                        size: 16,
                        color: AppColors.primary,
                      )
                    : null,
                trailing: const Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                onTap: () =>
                    controller.isOpen ? controller.close() : controller.open(),
              ),
            ),
            const Divider(height: 12, color: AppColors.border),
            SizedBox(
              height: 34,
              child: TextField(
                key: const ValueKey('dateFilterSearch'),
                controller: _search,
                onChanged: _onSearch,
                style: AppTextStyles.tableData.copyWith(fontSize: 12),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search',
                  hintStyle: AppTextStyles.tableData.copyWith(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                  prefixIcon: const Icon(Icons.search, size: 18),
                  prefixIconConstraints: const BoxConstraints(minWidth: 32),
                  filled: true,
                  fillColor: AppColors.dropdownBg,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: const BorderSide(
                      color: AppColors.dropdownBorder,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: const BorderSide(
                      color: AppColors.dropdownBorder,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              height: _treeHeight,
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(4),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: widget.available.isEmpty && !widget.hasBlanks
                  ? Center(
                      child: Text(
                        'No dates',
                        style: AppTextStyles.tableData.copyWith(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (_, i) => _row(rows[i]),
                    ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                FilledButton(
                  key: const ValueKey('dateFilterOk'),
                  onPressed: _canApply ? _apply : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    minimumSize: const Size(72, 32),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  child: const Text('OK'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  key: const ValueKey('dateFilterCancel'),
                  onPressed: widget.onCancel,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(72, 32),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Excel's Custom AutoFilter for dates: "Show rows where: Date", two
/// conditions joined by And / Or. Pops the [CustomRule], or null on Cancel.
class CustomDateFilterDialog extends StatefulWidget {
  final CustomRule initial;

  /// The data's days, offered under each date field like Excel's list.
  final List<DateTime> available;

  const CustomDateFilterDialog({
    super.key,
    required this.initial,
    required this.available,
  });

  @override
  State<CustomDateFilterDialog> createState() => _CustomDateFilterDialogState();
}

class _CustomDateFilterDialogState extends State<CustomDateFilterDialog> {
  late DateOperator _op1 = widget.initial.first.op;
  late DateTime _date1 = widget.initial.first.date;
  late DateOperator? _op2 = widget.initial.second?.op;
  late DateTime? _date2 = widget.initial.second?.date;
  late bool _and = widget.initial.and;

  Future<DateTime?> _pick(DateTime? initial) => showDatePicker(
    context: context,
    initialDate: initial ?? DateTime.now(),
    firstDate: DateTime(1990),
    lastDate: DateTime(2100),
  );

  Widget _dateField(
    DateTime? value,
    ValueChanged<DateTime> onChanged, {
    required bool enabled,
    required Key key,
  }) {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            key: key,
            onTap: enabled
                ? () async {
                    final d = await _pick(value);
                    if (d != null) onChanged(dayOf(d));
                  }
                : null,
            child: InputDecorator(
              isEmpty: value == null,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
              ),
              child: Text(
                value == null ? '' : formatFilterDay(value),
                style: AppTextStyles.tableData.copyWith(fontSize: 13),
              ),
            ),
          ),
        ),
        if (widget.available.isNotEmpty)
          PopupMenuButton<DateTime>(
            enabled: enabled,
            tooltip: 'Dates in the data',
            icon: const Icon(Icons.arrow_drop_down),
            onSelected: onChanged,
            itemBuilder: (_) => [
              for (final d in widget.available)
                PopupMenuItem(
                  value: d,
                  height: 32,
                  child: Text(formatFilterDay(d)),
                ),
            ],
          ),
      ],
    );
  }

  Widget _opField<T>(
    T value,
    List<DropdownMenuItem<T>> items,
    ValueChanged<T?> onChanged,
    Key key,
  ) => DropdownButtonFormField<T>(
    key: key,
    initialValue: value,
    isDense: true,
    isExpanded: true,
    decoration: const InputDecoration(
      isDense: true,
      border: OutlineInputBorder(),
    ),
    items: items,
    onChanged: onChanged,
  );

  @override
  Widget build(BuildContext context) {
    final ops = [
      for (final o in DateOperator.values)
        DropdownMenuItem(
          value: o,
          child: Text(o.label, style: const TextStyle(fontSize: 13)),
        ),
    ];
    final secondReady = _op2 == null || _date2 != null;
    return AlertDialog(
      title: const Text('Custom AutoFilter', style: TextStyle(fontSize: 16)),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Show rows where: Date'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _opField<DateOperator>(
                    _op1,
                    ops,
                    (v) => setState(() => _op1 = v ?? _op1),
                    const ValueKey('op1'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _dateField(
                    _date1,
                    (d) => setState(() => _date1 = d),
                    enabled: true,
                    key: const ValueKey('date1'),
                  ),
                ),
              ],
            ),
            RadioGroup<bool>(
              groupValue: _and,
              onChanged: (v) => setState(() => _and = v ?? _and),
              child: const Row(
                children: [
                  Radio<bool>(key: ValueKey('and'), value: true),
                  Text('And'),
                  SizedBox(width: 16),
                  Radio<bool>(key: ValueKey('or'), value: false),
                  Text('Or'),
                ],
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: _opField<DateOperator?>(
                    _op2,
                    [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('', style: TextStyle(fontSize: 13)),
                      ),
                      ...[
                        for (final o in DateOperator.values)
                          DropdownMenuItem<DateOperator?>(
                            value: o,
                            child: Text(
                              o.label,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                      ],
                    ],
                    (v) => setState(() => _op2 = v),
                    const ValueKey('op2'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _dateField(
                    _date2,
                    (d) => setState(() => _date2 = d),
                    enabled: _op2 != null,
                    key: const ValueKey('date2'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          key: const ValueKey('customOk'),
          onPressed: secondReady
              ? () => Navigator.of(context).pop(
                  CustomRule(
                    DateCondition(_op1, _date1),
                    second: _op2 == null ? null : DateCondition(_op2!, _date2!),
                    and: _and,
                  ),
                )
              : null,
          child: const Text('OK'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
