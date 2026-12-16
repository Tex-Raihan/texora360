// The value behind an Excel-style date AutoFilter (see excel_date_filter.dart):
// either the days ticked in its Year > Month > Day tree, or one of its "Date
// Filters" rules (Today, This Month, Quarter 1, Before 10 Nov, ...). Pure
// Dart, so the rules can be tested on their own.
//
// A value is resolved against the days that exist in the data
// ([resolve]) and sent to backend2 as one `dates` query parameter
// ([toQuery]; backend2/internal/sourcing/datefilter.go reads it).

const List<String> excelMonthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

const List<String> _shortMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// d's calendar day, at local midnight.
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// "10 Nov 2026".
String formatFilterDay(DateTime d) =>
    '${d.day} ${_shortMonths[d.month - 1]} ${d.year}';

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Excel's dynamic periods (Date Filters ▸ Today, This Week, ...). Weeks
/// run Sunday to Saturday, as in Excel; quarters are calendar quarters.
enum DatePeriod {
  tomorrow('Tomorrow'),
  today('Today'),
  yesterday('Yesterday'),
  nextWeek('Next Week'),
  thisWeek('This Week'),
  lastWeek('Last Week'),
  nextMonth('Next Month'),
  thisMonth('This Month'),
  lastMonth('Last Month'),
  nextQuarter('Next Quarter'),
  thisQuarter('This Quarter'),
  lastQuarter('Last Quarter'),
  nextYear('Next Year'),
  thisYear('This Year'),
  lastYear('Last Year'),
  yearToDate('Year to Date');

  const DatePeriod(this.label);
  final String label;

  /// The period's first and last day, relative to [today].
  (DateTime, DateTime) range(DateTime today) {
    final t = dayOf(today);
    DateTime weekStart(int offset) =>
        DateTime(t.year, t.month, t.day - t.weekday % 7 + 7 * offset);
    (DateTime, DateTime) week(int offset) {
      final s = weekStart(offset);
      return (s, DateTime(s.year, s.month, s.day + 6));
    }

    (DateTime, DateTime) month(int offset) => (
      DateTime(t.year, t.month + offset, 1),
      DateTime(t.year, t.month + offset + 1, 0),
    );
    (DateTime, DateTime) quarter(int offset) {
      final first = ((t.month - 1) ~/ 3) * 3 + 1 + 3 * offset;
      return (DateTime(t.year, first, 1), DateTime(t.year, first + 3, 0));
    }

    (DateTime, DateTime) year(int offset) =>
        (DateTime(t.year + offset, 1, 1), DateTime(t.year + offset, 12, 31));
    return switch (this) {
      DatePeriod.tomorrow => (
        DateTime(t.year, t.month, t.day + 1),
        DateTime(t.year, t.month, t.day + 1),
      ),
      DatePeriod.today => (t, t),
      DatePeriod.yesterday => (
        DateTime(t.year, t.month, t.day - 1),
        DateTime(t.year, t.month, t.day - 1),
      ),
      DatePeriod.nextWeek => week(1),
      DatePeriod.thisWeek => week(0),
      DatePeriod.lastWeek => week(-1),
      DatePeriod.nextMonth => month(1),
      DatePeriod.thisMonth => month(0),
      DatePeriod.lastMonth => month(-1),
      DatePeriod.nextQuarter => quarter(1),
      DatePeriod.thisQuarter => quarter(0),
      DatePeriod.lastQuarter => quarter(-1),
      DatePeriod.nextYear => year(1),
      DatePeriod.thisYear => year(0),
      DatePeriod.lastYear => year(-1),
      DatePeriod.yearToDate => (DateTime(t.year, 1, 1), t),
    };
  }
}

/// The comparisons of Excel's Custom AutoFilter for dates.
enum DateOperator {
  equals('equals'),
  notEquals('does not equal'),
  after('is after'),
  afterOrEqual('is after or equal to'),
  before('is before'),
  beforeOrEqual('is before or equal to');

  const DateOperator(this.label);
  final String label;
}

/// One condition of a Custom AutoFilter.
class DateCondition {
  final DateOperator op;
  final DateTime date;

  DateCondition(this.op, DateTime date) : date = dayOf(date);

  /// Whether [day] (null: a blank) passes. A blank passes only "does not
  /// equal", as in Excel.
  bool matches(DateTime? day) {
    if (day == null) return op == DateOperator.notEquals;
    final d = dayOf(day);
    return switch (op) {
      DateOperator.equals => d == date,
      DateOperator.notEquals => d != date,
      DateOperator.after => d.isAfter(date),
      DateOperator.afterOrEqual => !d.isBefore(date),
      DateOperator.before => d.isBefore(date),
      DateOperator.beforeOrEqual => !d.isAfter(date),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is DateCondition && other.op == op && other.date == date;

  @override
  int get hashCode => Object.hash(op, date);
}

/// A rule from the panel's "Date Filters" menu.
sealed class DateRule {
  const DateRule();

  /// Whether [day] (null: a blank) passes, [today] being today.
  bool matches(DateTime? day, DateTime today);

  /// The menu text, also shown on the filter's button.
  String get label;
}

/// Tomorrow, Today, This Week, ..., Year to Date.
class PeriodRule extends DateRule {
  final DatePeriod period;
  const PeriodRule(this.period);

  @override
  bool matches(DateTime? day, DateTime today) {
    if (day == null) return false;
    final (from, to) = period.range(today);
    final d = dayOf(day);
    return !d.isBefore(from) && !d.isAfter(to);
  }

  @override
  String get label => period.label;

  @override
  bool operator ==(Object other) =>
      other is PeriodRule && other.period == period;

  @override
  int get hashCode => period.hashCode;
}

/// All Dates in the Period ▸ Quarter 1-4: that quarter of any year.
class QuarterRule extends DateRule {
  final int quarter; // 1..4
  const QuarterRule(this.quarter);

  @override
  bool matches(DateTime? day, DateTime today) =>
      day != null && (day.month - 1) ~/ 3 + 1 == quarter;

  @override
  String get label => 'Quarter $quarter';

  @override
  bool operator ==(Object other) =>
      other is QuarterRule && other.quarter == quarter;

  @override
  int get hashCode => quarter.hashCode;
}

/// All Dates in the Period ▸ January-December: that month of any year.
class MonthRule extends DateRule {
  final int month; // 1..12
  const MonthRule(this.month);

  @override
  bool matches(DateTime? day, DateTime today) =>
      day != null && day.month == month;

  @override
  String get label => excelMonthNames[month - 1];

  @override
  bool operator ==(Object other) => other is MonthRule && other.month == month;

  @override
  int get hashCode => month.hashCode;
}

/// Equals..., Before..., After..., Between... and Custom Filter...: Excel's
/// Custom AutoFilter, one or two conditions joined by And / Or.
class CustomRule extends DateRule {
  final DateCondition first;
  final DateCondition? second;
  final bool and;

  const CustomRule(this.first, {this.second, this.and = true});

  @override
  bool matches(DateTime? day, DateTime today) {
    final a = first.matches(day);
    final b = second?.matches(day);
    if (b == null) return a;
    return and ? a && b : a || b;
  }

  @override
  String get label {
    String one(DateCondition c) => switch (c.op) {
      DateOperator.equals => formatFilterDay(c.date),
      DateOperator.notEquals => 'not ${formatFilterDay(c.date)}',
      DateOperator.after => 'after ${formatFilterDay(c.date)}',
      DateOperator.afterOrEqual => 'from ${formatFilterDay(c.date)}',
      DateOperator.before => 'before ${formatFilterDay(c.date)}',
      DateOperator.beforeOrEqual => 'until ${formatFilterDay(c.date)}',
    };
    final s = second;
    if (s == null) return one(first);
    if (and &&
        first.op == DateOperator.afterOrEqual &&
        s.op == DateOperator.beforeOrEqual) {
      return '${formatFilterDay(first.date)} – ${formatFilterDay(s.date)}';
    }
    return '${one(first)} ${and ? 'and' : 'or'} ${one(s)}';
  }

  @override
  bool operator ==(Object other) =>
      other is CustomRule &&
      other.first == first &&
      other.second == second &&
      other.and == and;

  @override
  int get hashCode => Object.hash(first, second, and);
}

/// What an Excel-style date filter keeps. No filter at all is a null
/// value, not an instance: "everything ticked" clears the filter.
class ExcelDateFilterValue {
  /// A rule from the Date Filters menu, or null for ticked days.
  final DateRule? rule;

  /// The ticked days (when [rule] is null), at local midnight.
  final Set<DateTime> days;

  /// Whether "(Blanks)" is ticked (when [rule] is null).
  final bool blanks;

  ExcelDateFilterValue.rule(DateRule this.rule)
    : days = const {},
      blanks = false;

  ExcelDateFilterValue.days(Iterable<DateTime> days, {this.blanks = false})
    : rule = null,
      days = {for (final d in days) dayOf(d)};

  /// The existing days (of [available]) this value keeps, and whether it
  /// keeps blanks. [today] defaults to now.
  ({Set<DateTime> days, bool blanks}) resolve(
    List<DateTime> available, {
    DateTime? today,
  }) {
    final r = rule;
    if (r == null) {
      return (
        days: {
          for (final d in available)
            if (days.contains(dayOf(d))) dayOf(d),
        },
        blanks: blanks,
      );
    }
    final now = today ?? DateTime.now();
    return (
      days: {
        for (final d in available)
          if (r.matches(d, now)) dayOf(d),
      },
      blanks: r.matches(null, now),
    );
  }

  /// The `dates` query parameter: the kept days of [available], with runs
  /// of consecutive available days squeezed into `from~to` ranges, plus
  /// `blank`; `none` when nothing is kept. Null when everything that exists
  /// is kept (no filter needed).
  String? toQuery(
    List<DateTime> available, {
    bool hasBlanks = false,
    DateTime? today,
  }) {
    final sorted = {for (final d in available) dayOf(d)}.toList()..sort();
    final kept = resolve(sorted, today: today);
    final keepsBlanks = kept.blanks && hasBlanks;
    if (kept.days.length == sorted.length && (keepsBlanks || !hasBlanks)) {
      // Everything there is passes; only a rule that might drop days that
      // aren't listed yet still says so.
      if (rule == null || sorted.isEmpty) return null;
    }
    final tokens = <String>[];
    DateTime? runStart;
    DateTime? runEnd;
    void flush() {
      if (runStart == null) return;
      tokens.add(
        runStart == runEnd
            ? _iso(runStart!)
            : '${_iso(runStart!)}~${_iso(runEnd!)}',
      );
      runStart = runEnd = null;
    }

    for (final d in sorted) {
      if (kept.days.contains(d)) {
        runStart ??= d;
        runEnd = d;
      } else {
        flush();
      }
    }
    flush();
    if (kept.blanks) tokens.add('blank');
    return tokens.isEmpty ? 'none' : tokens.join(',');
  }

  /// The filter button's text: "This Month", "10 Nov 2026", "12 dates".
  String label(List<DateTime> available) {
    final r = rule;
    if (r != null) return r.label;
    final kept = resolve(available);
    final n = kept.days.length + (kept.blanks ? 1 : 0);
    if (n == 1 && kept.days.length == 1) {
      return formatFilterDay(kept.days.first);
    }
    if (n == 1) return '(Blanks)';
    return '$n dates';
  }

  @override
  bool operator ==(Object other) =>
      other is ExcelDateFilterValue &&
      other.rule == rule &&
      other.blanks == blanks &&
      other.days.length == days.length &&
      other.days.containsAll(days);

  @override
  int get hashCode => Object.hash(rule, blanks, Object.hashAllUnordered(days));
}
