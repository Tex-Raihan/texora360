/// Small JSON-parsing helpers shared by every file under lib/model/buyer/.
///
/// Pulled out on their own so each model file only has to import this one
/// file instead of redefining the same "safely read a nullable dynamic"
/// logic eight times.
library;

/// Parses an ISO-8601 string (backend2's time.Time / date-only fields) into
/// a [DateTime], or returns null for null/empty/unparseable input instead of
/// throwing — API responses may omit optional timestamps entirely.
DateTime? buyerParseDateTime(dynamic value) {
  if (value == null) return null;
  if (value is String && value.isEmpty) return null;
  return DateTime.tryParse(value.toString());
}

/// Reads a jsonb string array (e.g. Buyer.requiredCertificates,
/// BuyerMaterial.certificateOverrides) into a `List<String>`, defaulting to
/// an empty list when the field is absent.
List<String> buyerStringListFrom(dynamic value) {
  if (value == null) return [];
  return (value as List).map((e) => e.toString()).toList();
}

/// Reads a JSON number as an [int], defaulting to [fallback] when absent —
/// covers both `int` and `double`-typed JSON numbers from `num?`.
int buyerIntFrom(dynamic value, [int fallback = 0]) =>
    (value as num?)?.toInt() ?? fallback;

/// Reads a JSON number as a [double], defaulting to [fallback] when absent.
double buyerDoubleFrom(dynamic value, [double fallback = 0]) =>
    (value as num?)?.toDouble() ?? fallback;
