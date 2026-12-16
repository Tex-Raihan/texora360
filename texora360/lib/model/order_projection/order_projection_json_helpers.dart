library;

/// Parses the timestamp fields embedded by backend2's BaseModel.
DateTime? orderProjectionParseDateTime(dynamic value) {
  if (value == null || (value is String && value.isEmpty)) return null;
  return DateTime.tryParse(value.toString());
}

/// Reads a JSON number as an int without depending on its decoded subtype.
int orderProjectionIntFrom(dynamic value, [int fallback = 0]) =>
    (value as num?)?.toInt() ?? fallback;

/// Reads a JSON number as a double without depending on its decoded subtype.
double orderProjectionDoubleFrom(dynamic value, [double fallback = 0]) =>
    (value as num?)?.toDouble() ?? fallback;
