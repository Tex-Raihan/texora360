/// Small JSON-parsing helpers shared by every file under
/// lib/model/po_order_book/ — same pattern as lib/model/order_book/
/// order_book_json_helpers.dart, kept as its own copy per model folder
/// rather than a shared top-level util, matching this codebase's existing
/// convention.
library;

/// Parses an ISO-8601 string (backend2's time.Time fields) into a
/// [DateTime], or returns null for null/empty/unparseable input instead of
/// throwing — API responses may omit optional timestamps entirely.
DateTime? poOrderBookParseDateTime(dynamic value) {
  if (value == null) return null;
  if (value is String && value.isEmpty) return null;
  return DateTime.tryParse(value.toString());
}

/// Reads a JSON number as an [int], defaulting to [fallback] when absent —
/// covers both `int` and `double`-typed JSON numbers from `num?`.
int poOrderBookIntFrom(dynamic value, [int fallback = 0]) =>
    (value as num?)?.toInt() ?? fallback;

/// Reads a JSON number as a [double], defaulting to [fallback] when absent.
double poOrderBookDoubleFrom(dynamic value, [double fallback = 0]) =>
    (value as num?)?.toDouble() ?? fallback;
