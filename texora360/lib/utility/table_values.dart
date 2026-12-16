/// How the list tables order and offer column values, the way Excel's
/// AutoFilter does: numbers as numbers, dates as dates, other text in a
/// natural order, blanks last; and a column filter's values taken only from
/// the rows the other filters leave (cascading).
library;

/// Orders two cell values (B4 in Filter_Issues_and_Fixes.docx):
/// - blanks last;
/// - numbers — an optional currency (`$`, `৳`, `€`, `£`, `¥` or a 3-letter
///   code such as `USD`), thousands commas, decimals and an optional unit
///   (`%`, `PCS`, `Dozen (DZ)`) — by value, before anything else;
/// - dates (`2026-11-27`, `27/11/2026`, `27-11-2026`, `27.11.2026`,
///   `27 Nov 2026`, `27 Nov 26`, `27-Nov-2026`, `Nov 27, 2026`) by date;
/// - anything else case-insensitively, with runs of digits compared as
///   numbers ("G26-5" before "G26-48").
int compareTableValues(String a, String b) {
  final x = a.trim();
  final y = b.trim();
  if (x.isEmpty || y.isEmpty) {
    if (x.isEmpty && y.isEmpty) return 0;
    return x.isEmpty ? 1 : -1;
  }

  final nx = _number(x);
  final ny = _number(y);
  if (nx != null && ny != null) {
    final c = nx.compareTo(ny);
    return c != 0 ? c : _natural(x, y);
  }
  if (nx != null) return -1; // numbers before text
  if (ny != null) return 1;

  final dx = _date(x);
  final dy = _date(y);
  if (dx != null && dy != null) {
    final c = dx.compareTo(dy);
    return c != 0 ? c : _natural(x, y);
  }
  if (dx != null) return -1; // dates before other text
  if (dy != null) return 1;

  return _natural(x, y);
}

/// The distinct [values], in [compareTableValues] order.
List<String> sortTableValues(Iterable<String> values) =>
    values.toSet().toList()..sort(compareTableValues);

/// The values to offer in column [column]'s filter: the distinct values of
/// [rows] that pass every *other* active column filter ([activeFilters]:
/// column → the values kept), so filtering Buyer narrows Style to that
/// buyer's styles. The column's own filter is left out, so its selection
/// can still be changed.
List<String> cascadingValues<R>({
  required Iterable<R> rows,
  required Map<int, Set<String>> activeFilters,
  required String Function(R row, int column) valueOf,
  required int column,
}) {
  final seen = <String>{};
  final out = <String>[];
  for (final row in rows) {
    var passes = true;
    for (final entry in activeFilters.entries) {
      if (entry.key == column) continue;
      if (!entry.value.contains(valueOf(row, entry.key))) {
        passes = false;
        break;
      }
    }
    if (!passes) continue;
    final value = valueOf(row, column);
    if (seen.add(value)) out.add(value);
  }
  return out;
}

/// The number a cell value reads as (see [compareTableValues]), or null.
double? parseTableNumber(String value) => _number(value.trim());

/// The date a cell value reads as (see [compareTableValues]), or null.
DateTime? parseTableDate(String value) => _date(value.trim());

// ── Numbers ──────────────────────────────────────────────────────────────

final _numberPattern = RegExp(
  r'^(?:[$৳€£¥]\s?|[A-Z]{3}\s)?'
  r'([-+]?(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?|[-+]?\.\d+)'
  r'\s*(?:%|[A-Za-z][A-Za-z ().]*)?$',
);

/// The number [s] reads as, or null when it isn't one.
double? _number(String s) {
  final match = _numberPattern.firstMatch(s);
  if (match == null) return null;
  return double.tryParse(match.group(1)!.replaceAll(',', ''));
}

// ── Dates ────────────────────────────────────────────────────────────────

const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, //
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

final _isoDate = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T].*)?$');
final _dayFirstDate = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2}|\d{4})$');
final _dayMonthName = RegExp(
  r'^(\d{1,2})[\s-]+([A-Za-z]{3})[A-Za-z]*[\s,-]+(\d{2}|\d{4})$',
);
final _monthNameDay = RegExp(
  r'^([A-Za-z]{3})[A-Za-z]*\s+(\d{1,2}),?\s+(\d{2}|\d{4})$',
);

int _year(String y) => y.length == 2 ? 2000 + int.parse(y) : int.parse(y);

DateTime? _valid(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1 || d > 31) return null;
  final date = DateTime(y, m, d);
  return date.month == m ? date : null;
}

/// The date [s] reads as, or null when it isn't one.
DateTime? _date(String s) {
  var m = _isoDate.firstMatch(s);
  if (m != null) {
    return _valid(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }
  m = _dayFirstDate.firstMatch(s);
  if (m != null) {
    return _valid(
      _year(m.group(3)!),
      int.parse(m.group(2)!),
      int.parse(m.group(1)!),
    );
  }
  m = _dayMonthName.firstMatch(s);
  if (m != null) {
    final month = _months[m.group(2)!.toLowerCase()];
    if (month == null) return null;
    return _valid(_year(m.group(3)!), month, int.parse(m.group(1)!));
  }
  m = _monthNameDay.firstMatch(s);
  if (m != null) {
    final month = _months[m.group(1)!.toLowerCase()];
    if (month == null) return null;
    return _valid(_year(m.group(3)!), month, int.parse(m.group(2)!));
  }
  return null;
}

// ── Natural text order ───────────────────────────────────────────────────

final _chunks = RegExp(r'\d+|\D+');

/// Case-insensitive, with runs of digits compared as numbers.
int _natural(String a, String b) {
  final x = _chunks.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final y = _chunks.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final dx = int.tryParse(x[i]);
    final dy = int.tryParse(y[i]);
    final int c;
    if (dx != null && dy != null) {
      c = dx != dy ? dx.compareTo(dy) : x[i].length.compareTo(y[i].length);
    } else {
      c = x[i].compareTo(y[i]);
    }
    if (c != 0) return c;
  }
  final c = x.length.compareTo(y.length);
  return c != 0 ? c : a.compareTo(b);
}
