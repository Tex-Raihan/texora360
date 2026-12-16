import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../model/list_query/list_query.dart';
import '../theme/app_colors.dart';
import '../utility/table_values.dart';
import 'server_table/server_filter_popup.dart';

class ColumnFilterIcon extends StatelessWidget {
  final VoidCallback? onTap;

  const ColumnFilterIcon({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: const Padding(
        padding: EdgeInsets.all(4),
        child: Icon(
          Icons.filter_list_rounded,
          size: 15,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

/// The column filter of a table that holds its rows in memory. It opens the
/// same Excel-style popup as the server-filtered lists
/// ([ServerColumnFilterButton]) — sort, value list with search and Select
/// all / Clear, number columns' Greater than / Less than / Between, date
/// columns' Year → Month → Day tree and After / Before / Between — worked
/// out from [values] here instead of by the server.
///
/// The table still filters on a set of kept values: whatever the popup
/// applies, conditions included, comes back through [onApply] as the
/// [values] it keeps.
class ColumnFilterButton extends StatefulWidget {
  final List<String> values;
  final Set<String>? selected;
  final bool active;
  final ValueChanged<bool> onSort;
  final ValueChanged<Set<String>> onApply;
  final VoidCallback onClear;
  final Color? iconColor;

  const ColumnFilterButton({
    super.key,
    required this.values,
    required this.selected,
    required this.active,
    required this.onSort,
    required this.onApply,
    required this.onClear,
    this.iconColor,
  });

  @override
  State<ColumnFilterButton> createState() => _ColumnFilterButtonState();
}

class _ColumnFilterButtonState extends State<ColumnFilterButton> {
  /// The popup's last Apply and the values it kept: while the table still
  /// keeps exactly those, reopening shows that filter (an "After" condition
  /// stays a condition rather than turning into its ticked days).
  ListFilter? _lastFilter;
  Set<String>? _lastKept;

  LocalColumnValues get _local => LocalColumnValues(widget.values);

  ListFilter? get _filter {
    final selected = widget.selected;
    if (selected == null) return null;
    if (_lastFilter != null && setEquals(_lastKept, selected)) {
      return _lastFilter;
    }
    return _local.filterFor(selected);
  }

  void _apply(ListFilter? filter) {
    final local = _local;
    final kept = local.keep(filter);
    _lastFilter = filter;
    _lastKept = kept;
    widget.onApply(kept);
  }

  @override
  Widget build(BuildContext context) => ServerColumnFilterButton(
    column: LocalColumnValues.column,
    filter: _filter,
    sorted: widget.active,
    showCounts: false,
    loadValues: (_) => SynchronousFuture(_local.columnValues),
    onSort: widget.onSort,
    onApply: _apply,
    onClear: () {
      _lastFilter = null;
      _lastKept = null;
      widget.onClear();
    },
    iconColor: widget.iconColor,
  );
}

/// A column's in-memory [values] as the filter popup's [ColumnValues], and
/// the popup's [ListFilter] back as the values it keeps.
///
/// The column is a number column when every non-blank value reads as a
/// number, a date column when every one reads as a date (see
/// [parseTableNumber] / [parseTableDate]), text otherwise. Date values are
/// offered by day (yyyy-MM-dd), so "20 Oct, 2026" and "2026-10-20 09:30"
/// are the same day; blank-looking values ('', '-', '—') are "(Blanks)".
@visibleForTesting
class LocalColumnValues {
  LocalColumnValues(List<String> values) {
    final distinct = sortTableValues(values);
    final filled = [
      for (final v in distinct)
        if (!isBlank(v)) v,
    ];
    _blanks = {
      for (final v in distinct)
        if (isBlank(v)) v,
    };
    if (filled.isNotEmpty && filled.every((v) => parseTableNumber(v) != null)) {
      type = 'number';
    } else if (filled.isNotEmpty &&
        filled.every((v) => parseTableDate(v) != null)) {
      type = 'date';
    } else {
      type = 'text';
    }
    for (final v in filled) {
      _byKey.putIfAbsent(_keyOf(v), () => {}).add(v);
    }
  }

  static const column = 'value';

  static bool isBlank(String value) {
    final t = value.trim();
    return t.isEmpty || t == '-' || t == '—' || t == '–';
  }

  late final String type;
  late final Set<String> _blanks;

  /// Popup value (a day for dates) → the cell values it stands for.
  final Map<String, Set<String>> _byKey = {};

  String _keyOf(String value) =>
      type == 'date' ? formatListDate(parseTableDate(value)!) : value;

  ColumnValues get columnValues {
    final keys = _byKey.keys.toList();
    if (type == 'date') keys.sort();
    return ColumnValues(
      column: column,
      type: type,
      values: [
        for (final k in keys) ValueCount(value: k, count: _byKey[k]!.length),
        if (_blanks.isNotEmpty)
          ValueCount(value: '', count: _blanks.length, blank: true),
      ],
      truncated: false,
    );
  }

  /// The popup state that keeps exactly [kept].
  ListFilter filterFor(Set<String> kept) => ListFilter(
    column: column,
    values: [
      for (final e in _byKey.entries)
        if (e.value.any(kept.contains)) e.key,
    ],
    blanks: _blanks.any(kept.contains),
  );

  /// The cell values [filter] keeps (all of them for null).
  Set<String> keep(ListFilter? filter) {
    final kept = <String>{};
    for (final e in _byKey.entries) {
      if (filter == null ||
          ((filter.values == null || filter.values!.contains(e.key)) &&
              _meets(filter, e.key))) {
        kept.addAll(e.value);
      }
    }
    if (filter == null || (filter.op == null && filter.values == null)) {
      kept.addAll(_blanks);
    } else if (filter.op == null && filter.blanks) {
      kept.addAll(_blanks);
    }
    return kept;
  }

  /// [key] passes [filter]'s condition (Greater than / After, Less than /
  /// Before, Between both ends included); true without one.
  bool _meets(ListFilter filter, String key) {
    final op = filter.op;
    if (op == null) return true;
    final x = _comparable(key);
    if (x == null) return false;
    int? cmp(Object? bound) {
      final b = bound == null ? null : _comparable('$bound');
      return b == null ? null : x.compareTo(b);
    }

    switch (op) {
      case ListFilterOp.gt:
        final c = cmp(filter.value);
        return c != null && c > 0;
      case ListFilterOp.gte:
        final c = cmp(filter.value);
        return c != null && c >= 0;
      case ListFilterOp.lt:
        final c = cmp(filter.value);
        return c != null && c < 0;
      case ListFilterOp.lte:
        final c = cmp(filter.value);
        return c != null && c <= 0;
      case ListFilterOp.eq:
        return cmp(filter.value) == 0;
      case ListFilterOp.between:
        final lo = cmp(filter.from), hi = cmp(filter.to);
        if (filter.from != null && (lo == null || lo < 0)) return false;
        if (filter.to != null && (hi == null || hi > 0)) return false;
        return true;
    }
  }

  Comparable<Object>? _comparable(String value) =>
      switch (type) {
            'number' => parseTableNumber(value),
            'date' => parseTableDate(value),
            _ => value.toLowerCase(),
          }
          as Comparable<Object>?;
}
