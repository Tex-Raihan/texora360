import '../model/list_query/list_query.dart';

/// The column filters, sort and page of every server-filtered table, by
/// page key, in memory: kept when the user opens a row and comes Back,
/// cleared on a menu change and on logout (TableFilterStore.clearAllTables
/// and clearAll call [clearAll]) — never written to the browser.
class ServerListStore {
  ServerListStore._();

  static final Map<String, ListQuery> _queries = {};

  static ListQuery? get(String pageKey) => _queries[pageKey];

  static void set(String pageKey, ListQuery query) => _queries[pageKey] = query;

  static void clear(String pageKey) => _queries.remove(pageKey);

  static void clearAll() => _queries.clear();

  /// The search a page last used, so its search box can start with it
  /// when the user comes Back.
  static String savedSearch(String pageKey) => _queries[pageKey]?.search ?? '';
}
