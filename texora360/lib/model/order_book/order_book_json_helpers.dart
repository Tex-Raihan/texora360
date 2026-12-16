/// Small JSON-parsing helpers shared by every file under
/// lib/model/order_book/ — same pattern as lib/model/buyer/
/// buyer_json_helpers.dart, kept as its own copy per model folder rather
/// than a shared top-level util, matching this codebase's existing
/// convention.
library;

/// Parses an ISO-8601 string (backend2's time.Time fields) into a
/// [DateTime], or returns null for null/empty/unparseable input instead of
/// throwing — API responses may omit optional timestamps entirely.
DateTime? orderBookParseDateTime(dynamic value) {
  if (value == null) return null;
  if (value is String && value.isEmpty) return null;
  return DateTime.tryParse(value.toString());
}

/// Reads a JSON number as an [int], defaulting to [fallback] when absent —
/// covers both `int` and `double`-typed JSON numbers from `num?`.
int orderBookIntFrom(dynamic value, [int fallback = 0]) =>
    (value as num?)?.toInt() ?? fallback;

/// Reads a JSON number as a [double], defaulting to [fallback] when absent.
double orderBookDoubleFrom(dynamic value, [double fallback = 0]) =>
    (value as num?)?.toDouble() ?? fallback;

/// Reads a jsonb string array (OrderBook.StyleImages/StyleImageThumbnails)
/// into a `List<String>`, defaulting to an empty list when the field is
/// absent — same pattern as lib/model/buyer/buyer_json_helpers.dart's
/// buyerStringListFrom.
List<String> orderBookStringListFrom(dynamic value) {
  if (value == null) return [];
  return (value as List).map((e) => e.toString()).toList();
}

/// Reads a jsonb number array (OrderBook.FobHistory) into a
/// `List<double>`, skipping anything that isn't a number and defaulting to
/// an empty list when the field is absent — a row saved before the column
/// existed reads back as null.
List<double> orderBookDoubleListFrom(dynamic value) {
  if (value is! List) return [];
  return value.whereType<num>().map((e) => e.toDouble()).toList();
}
