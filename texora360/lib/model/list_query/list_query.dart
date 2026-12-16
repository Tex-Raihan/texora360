import 'dart:convert';

/// Client side of backend2's server-side list filtering
/// (backend2/internal/platform/listquery): every list page sends the same
/// [ListQuery] and gets back a [ListPage], a column's [ColumnValues], or an
/// Excel export — always computed over the FULL data set on the server, not
/// over the rows of the current page.

/// A number/date condition of a column filter.
enum ListFilterOp {
  gt('gt'),
  gte('gte'),
  lt('lt'),
  lte('lte'),
  eq('eq'),
  between('between');

  const ListFilterOp(this.wire);
  final String wire;
}

/// One column's filter. [values] (+ [blanks]) is the ticked value list;
/// [op] is a number/date condition. Both together are ANDed. Dates are
/// `YYYY-MM-DD`. `values: []` with no blanks matches nothing.
class ListFilter {
  const ListFilter({
    required this.column,
    this.values,
    this.blanks = false,
    this.op,
    this.value,
    this.from,
    this.to,
  });

  /// Ticked values (Excel's checkbox list), optionally with "(Blanks)".
  const ListFilter.values(
    this.column,
    List<String> this.values, {
    this.blanks = false,
  }) : op = null,
       value = null,
       from = null,
       to = null;

  /// Greater than / less than / equals on a number or date column.
  const ListFilter.condition(
    this.column,
    ListFilterOp this.op,
    Object this.value,
  ) : values = null,
      blanks = false,
      from = null,
      to = null;

  /// Inclusive range on a number or date column; either end may be null.
  const ListFilter.between(this.column, {this.from, this.to})
    : values = null,
      blanks = false,
      op = ListFilterOp.between,
      value = null;

  final String column;
  final List<String>? values;
  final bool blanks;
  final ListFilterOp? op;
  final Object? value;
  final Object? from;
  final Object? to;

  Map<String, dynamic> toJson() => {
    'col': column,
    if (values != null) 'values': values,
    if (blanks) 'blanks': true,
    if (op != null) 'op': op!.wire,
    if (value != null) 'value': _wire(value!),
    if (from != null) 'from': _wire(from!),
    if (to != null) 'to': _wire(to!),
  };

  static Object _wire(Object v) => v is DateTime ? formatListDate(v) : v;
}

/// `YYYY-MM-DD`, the date format filters and value lists use.
String formatListDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Everything a list request carries. Any change to search, sort or a
/// filter should go through the `with…` helpers, which go back to page 1
/// as Excel-style lists must after a filter change.
class ListQuery {
  const ListQuery({
    this.page = 1,
    this.pageSize = 10,
    this.search = '',
    this.sort,
    this.descending = false,
    this.filters = const {},
    this.extra = const {},
  });

  final int page;
  final int pageSize;
  final String search;

  /// A column key, or null for the list's default order.
  final String? sort;
  final bool descending;

  /// At most one filter per column, keyed by column.
  final Map<String, ListFilter> filters;

  /// Endpoint-specific fixed parameters (e.g. `type: internal`, a tab).
  final Map<String, String> extra;

  bool get isFiltered => search.trim().isNotEmpty || filters.isNotEmpty;

  ListQuery copyWith({
    int? page,
    int? pageSize,
    String? search,
    String? Function()? sort,
    bool? descending,
    Map<String, ListFilter>? filters,
    Map<String, String>? extra,
  }) => ListQuery(
    page: page ?? this.page,
    pageSize: pageSize ?? this.pageSize,
    search: search ?? this.search,
    sort: sort != null ? sort() : this.sort,
    descending: descending ?? this.descending,
    filters: filters ?? this.filters,
    extra: extra ?? this.extra,
  );

  ListQuery withPage(int page) => copyWith(page: page);

  ListQuery withSearch(String search) => copyWith(search: search, page: 1);

  ListQuery withSort(String? column, {bool descending = false}) =>
      copyWith(sort: () => column, descending: descending, page: 1);

  ListQuery withFilter(ListFilter filter) =>
      copyWith(filters: {...filters, filter.column: filter}, page: 1);

  ListQuery withoutFilter(String column) =>
      copyWith(filters: {...filters}..remove(column), page: 1);

  /// "Clear filters": drops the search box and every column filter, keeps
  /// sort, page size and [extra]. Page-level filters such as date/factory
  /// live in [extra]; pass [clearExtra] to drop them too.
  ListQuery cleared({bool clearExtra = false}) => ListQuery(
    pageSize: pageSize,
    sort: sort,
    descending: descending,
    extra: clearExtra ? const {} : extra,
  );

  /// The query parameters listquery reads. [paged] false leaves out
  /// page/pageSize (value lists and exports cover every row).
  Map<String, String> toParams({bool paged = true}) => {
    ...extra,
    if (paged) 'page': '$page',
    if (paged) 'pageSize': '$pageSize',
    if (search.trim().isNotEmpty) 'search': search.trim(),
    'sort': ?sort,
    if (sort != null && descending) 'order': 'desc',
    if (filters.isNotEmpty)
      'filters': jsonEncode(filters.values.map((f) => f.toJson()).toList()),
  };
}

/// One page of a server-filtered list.
class ListPage<T> {
  const ListPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalCount,
    required this.unfilteredCount,
    required this.filtered,
  });

  factory ListPage.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) item,
  ) => ListPage(
    items: ((json['items'] as List?) ?? const [])
        .map((e) => item(e as Map<String, dynamic>))
        .toList(),
    page: (json['page'] as num?)?.toInt() ?? 1,
    pageSize: (json['pageSize'] as num?)?.toInt() ?? 10,
    totalCount: (json['totalCount'] as num?)?.toInt() ?? 0,
    unfilteredCount: (json['unfilteredCount'] as num?)?.toInt() ?? 0,
    filtered: json['filtered'] as bool? ?? false,
  );

  final List<T> items;

  /// The same page with each row turned into a [U] (e.g. a page's view row).
  ListPage<U> map<U>(U Function(T row) convert) => ListPage<U>(
    items: [for (final row in items) convert(row)],
    page: page,
    pageSize: pageSize,
    totalCount: totalCount,
    unfilteredCount: unfilteredCount,
    filtered: filtered,
  );

  /// The page actually served (the server pulls a page past the end of the
  /// filtered result back to its last page).
  final int page;
  final int pageSize;

  /// Rows after every filter — what paging and SL count over.
  final int totalCount;

  /// Rows before any filter, for "(filtered from 85)".
  final int unfilteredCount;
  final bool filtered;

  int get pageCount => totalCount == 0 ? 1 : (totalCount / pageSize).ceil();

  /// SL of this page's first row is `serialStart + 1`.
  int get serialStart => (page - 1) * pageSize;

  /// "Showing 1–10 of 23 (filtered from 85)", or "Showing 0 of 0".
  String get showingLabel {
    if (totalCount == 0) {
      return filtered
          ? 'Showing 0 of 0 (filtered from $unfilteredCount)'
          : 'Showing 0 of 0';
    }
    final first = serialStart + 1;
    final last = serialStart + items.length;
    final base = 'Showing $first–$last of $totalCount';
    return filtered ? '$base (filtered from $unfilteredCount)' : base;
  }
}

/// One entry of a column's value list: "Sainsbury (54)".
class ValueCount {
  const ValueCount({
    required this.value,
    required this.count,
    this.blank = false,
  });

  factory ValueCount.fromJson(Map<String, dynamic> json) => ValueCount(
    value: json['value'] as String? ?? '',
    count: (json['count'] as num?)?.toInt() ?? 0,
    blank: json['blank'] as bool? ?? false,
  );

  final String value;
  final int count;

  /// The "(Blanks)" entry; [value] is ''.
  final bool blank;

  String get label => '${blank ? '(Blanks)' : value} ($count)';

  /// [value] as a date, for date columns' Year → Month → Day tree.
  DateTime? get date => blank ? null : DateTime.tryParse(value);
}

/// A column's distinct values under every other active filter (Excel's
/// cascading value list), sorted as the column's type sorts, blanks last.
class ColumnValues {
  const ColumnValues({
    required this.column,
    required this.type,
    required this.values,
    required this.truncated,
  });

  factory ColumnValues.fromJson(Map<String, dynamic> json) => ColumnValues(
    column: json['column'] as String? ?? '',
    type: json['type'] as String? ?? 'text',
    values: ((json['values'] as List?) ?? const [])
        .map((e) => ValueCount.fromJson(e as Map<String, dynamic>))
        .toList(),
    truncated: json['truncated'] as bool? ?? false,
  );

  final String column;

  /// 'text', 'number' or 'date'.
  final String type;
  final List<ValueCount> values;

  /// More values exist than were sent: ask the user to type in the search.
  final bool truncated;

  bool get isNumber => type == 'number';
  bool get isDate => type == 'date';
}
