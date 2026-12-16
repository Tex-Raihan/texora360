import 'dart:async';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';

import '../../model/list_query/list_query.dart';
import '../../services/fetchapi.dart';
import '../../services/server_list_store.dart';

export '../../services/server_list_store.dart';

/// Where a server-filtered list table reads its data: one page, one
/// column's value list, and the Excel export — all computed by backend2's
/// listquery over the FULL data set (see model/list_query/list_query.dart).
class ServerListSource<T> {
  const ServerListSource({
    required this.fetchPage,
    required this.fetchValues,
    this.downloadExcel,
  });

  /// The usual source: a listquery endpoint at [path] (e.g.
  /// '/suppliers/list'), read through [api].
  factory ServerListSource.fetchApi(
    FetchApi api,
    String path,
    T Function(Map<String, dynamic>) item,
  ) => ServerListSource(
    fetchPage: (q) => api.fetchListPage(path, q, item),
    fetchValues: (q, column, {valueSearch = ''}) =>
        api.fetchListValues(path, q, column, valueSearch: valueSearch),
    downloadExcel: (q, columns) =>
        api.downloadListExcel(path, q, columns: columns),
  );

  final Future<ListPage<T>> Function(ListQuery query) fetchPage;
  final Future<ColumnValues> Function(
    ListQuery query,
    String column, {
    String valueSearch,
  })
  fetchValues;

  /// Null hides the table's "Export to Excel" button.
  final Future<Uint8List> Function(ListQuery query, List<String> columns)?
  downloadExcel;
}

/// The state of one server-filtered table: the query, the page it got,
/// loading and error. Every change that narrows the list goes back to
/// page 1; responses to superseded requests are dropped.
class ServerListController<T> extends ChangeNotifier {
  ServerListController({
    required this.pageKey,
    required this.source,
    required int pageSize,
    String search = '',
    Map<String, String> params = const {},
  }) {
    final saved = ServerListStore.get(pageKey);
    final sameScope =
        saved != null &&
        mapEquals(saved.extra, params) &&
        saved.search == search;
    _query = (saved ?? const ListQuery()).copyWith(
      pageSize: pageSize,
      search: search,
      extra: params,
      // A different search or filter bar than when it was saved: start over
      // at page 1, keeping the column filters and sort.
      page: sameScope ? saved.page : 1,
    );
  }

  final String pageKey;

  /// Swapped when the page rebuilds with a new source (same list).
  ServerListSource<T> source;

  late ListQuery _query;
  ListQuery get query => _query;

  ListPage<T>? _page;
  ListPage<T>? get page => _page;

  bool _loading = false;
  bool get loading => _loading;

  Object? _error;
  Object? get error => _error;

  int _seq = 0;
  Timer? _searchDebounce;
  bool _disposed = false;

  /// Column key → its active filter.
  Map<String, ListFilter> get filters => _query.filters;

  /// A column filter is on (the search box and filter bar not counted).
  bool get hasColumnFilters => _query.filters.isNotEmpty;

  /// Anything narrows the list: a column filter, the search box, or the
  /// page's filter bar ([ListQuery.extra] beyond fixed scope is the page's
  /// business; the server says whether rows were filtered out).
  bool get isFiltered => _query.isFiltered || (_page?.filtered ?? false);

  Future<void> refresh() async {
    final seq = ++_seq;
    _loading = true;
    _error = null;
    _notify();
    try {
      final page = await source.fetchPage(_query);
      if (seq != _seq || _disposed) return;
      _page = page;
      if (page.page != _query.page) {
        _query = _query.withPage(page.page);
      }
      ServerListStore.set(pageKey, _query);
    } catch (e) {
      if (seq != _seq || _disposed) return;
      _error = e;
    } finally {
      if (seq == _seq && !_disposed) {
        _loading = false;
        _notify();
      }
    }
  }

  void _set(ListQuery query) {
    _query = query;
    ServerListStore.set(pageKey, _query);
    refresh();
  }

  void setPage(int page) => _set(_query.withPage(page));

  void setSort(String column, {required bool ascending}) =>
      _set(_query.withSort(column, descending: !ascending));

  /// [filter] null clears [column]'s filter.
  void setFilter(String column, ListFilter? filter) => _set(
    filter == null ? _query.withoutFilter(column) : _query.withFilter(filter),
  );

  /// A column's ✕ in the popup: its filter and, if it is sorted, its sort.
  void clearColumn(String column) {
    var q = _query.withoutFilter(column);
    if (q.sort == column) q = q.withSort(null);
    _set(q);
  }

  /// The page's search box, debounced while typing.
  void setSearch(String search) {
    // Cancel first: typing "a" then deleting it within the debounce must
    // not still apply "a".
    _searchDebounce?.cancel();
    if (search == _query.search) return;
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      _set(_query.withSearch(search));
    });
  }

  /// The page's own filter bar and fixed scope (factory, dates, status…).
  void setParams(Map<String, String> params) {
    if (mapEquals(params, _query.extra)) return;
    _set(_query.copyWith(extra: params, page: 1));
  }

  /// Every column filter and the sort (the page clears its own search box
  /// and filter bar, which reach here through [setSearch]/[setParams]).
  void clearColumnFilters() => _set(
    ListQuery(
      pageSize: _query.pageSize,
      search: _query.search,
      extra: _query.extra,
    ),
  );

  /// A page's "Clear filters" for a list it drives itself (no table widget
  /// in between): column filters, sort, search and filter bar, at once.
  void clearAll({Map<String, String> params = const {}}) {
    _searchDebounce?.cancel();
    _set(ListQuery(pageSize: _query.pageSize, extra: params));
  }

  Future<ColumnValues> fetchValues(String column, {String valueSearch = ''}) =>
      source.fetchValues(_query, column, valueSearch: valueSearch);

  /// Downloads the filtered rows, in their sort, as [name].xlsx; [columns]
  /// are the visible columns' keys, in order.
  Future<void> exportExcel(String name, List<String> columns) async {
    final download = source.downloadExcel;
    if (download == null) return;
    final bytes = await download(_query, columns);
    await FileSaver.instance.saveFile(
      name: name,
      bytes: bytes,
      fileExtension: 'xlsx',
      includeExtension: true,
      mimeType: MimeType.microsoftExcel,
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _searchDebounce?.cancel();
    super.dispose();
  }
}
