part of 'client.dart';

/// Sentinel used by copyWith to distinguish omitted values from explicit null.
const clientUnset = Object();

int clientIntFrom(dynamic value, [int fallback = 0]) =>
    (value as num?)?.toInt() ?? fallback;

DateTime? clientParseDateTime(dynamic value) =>
    value == null ? null : DateTime.tryParse(value.toString());

Map<String, dynamic> clientMapFrom(Object? value) => value == null
    ? <String, dynamic>{}
    : Map<String, dynamic>.from(value as Map);

List<T> clientListFrom<T>(Object? value, T Function(dynamic) parse) =>
    value == null ? <T>[] : (value as List).map(parse).toList();
