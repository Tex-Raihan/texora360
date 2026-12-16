/// Mirrors backend2/models/factory.go's Factory — the minimal
/// full-name/short-name/address master record behind the Company List page.
/// GET/POST/PATCH /factories all return/accept this shape.
class Factory {
  final int id;
  final String fullName;
  final String shortName;

  final String address;

  const Factory({
    required this.id,
    this.fullName = '',
    this.shortName = '',
    this.address = '',
  });

  factory Factory.fromJson(Map<String, dynamic> json) => Factory(
    id: (json['id'] as num?)?.toInt() ?? 0,
    fullName: json['fullName'] as String? ?? '',
    shortName: json['shortName'] as String? ?? '',
    address: json['address'] as String? ?? '',
  );

  /// Request body for POST /factories — backend2's CreateFactory resets
  /// BaseModel server-side, so no id is sent.
  Map<String, dynamic> toCreateJson() => {
    'fullName': fullName,
    'shortName': shortName,
    'address': address,
  };

  /// The short name, used wherever a factory is shown in a compact spot
  /// (e.g. the Factory Configuration dropdown) — falls back to the full
  /// name when a factory has no short name set, so the dropdown never
  /// shows a blank entry.
  String get displayName => shortName.isNotEmpty ? shortName : fullName;
}

/// One failed field from backend2's validator — mirrors
/// backend2/models/validation.go's FieldValidationError, same shape as
/// BuyerFieldError but kept separate so a Factory 422 doesn't need to
/// import the buyer model.
class FactoryFieldError {
  final String field;
  final String tag;
  final String message;

  const FactoryFieldError({
    required this.field,
    required this.tag,
    required this.message,
  });

  factory FactoryFieldError.fromJson(Map<String, dynamic> json) =>
      FactoryFieldError(
        field: json['field'] as String? ?? '',
        tag: json['tag'] as String? ?? '',
        message: json['message'] as String? ?? '',
      );
}
