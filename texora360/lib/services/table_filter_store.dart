import 'dart:convert';

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:shared_preferences/shared_preferences.dart';

import 'server_list_store.dart';

/// Central, per-table persistence for [UniversalTableWidget] column filters
/// and sort state, keyed by a page-supplied `pageKey` (e.g. 'order_book').
///
/// Backed by SharedPreferences (localStorage on web) so filters survive
/// navigating away/back and closing the browser/app, with an in-memory
/// cache so repeated widget rebuilds don't re-hit storage.
class TableFilterStore {
  TableFilterStore._();

  static const _prefix = 'table_filter.';

  static SharedPreferences? _prefs;
  static final Map<String, Map<int, Set<String>>> _filterCache = {};
  static final Map<String, ({int? columnIndex, bool ascending})> _sortCache =
      {};

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static Map<int, Set<String>> getFilters(String pageKey) {
    return _filterCache.putIfAbsent(pageKey, () {
      final raw = _prefs?.getString('$_prefix$pageKey.filters');
      if (raw == null) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (key, value) =>
            MapEntry(int.parse(key), Set<String>.from(value as List)),
      );
    });
  }

  static void setFilters(String pageKey, Map<int, Set<String>> filters) {
    _filterCache[pageKey] = filters;
    final encoded = filters.map(
      (key, value) => MapEntry(key.toString(), value.toList()),
    );
    _prefs?.setString('$_prefix$pageKey.filters', jsonEncode(encoded));
  }

  static ({int? columnIndex, bool ascending}) getSort(String pageKey) {
    return _sortCache.putIfAbsent(pageKey, () {
      final columnIndex = _prefs?.getInt('$_prefix$pageKey.sortColumn');
      final ascending =
          _prefs?.getBool('$_prefix$pageKey.sortAscending') ?? true;
      return (columnIndex: columnIndex, ascending: ascending);
    });
  }

  static void setSort(String pageKey, int? columnIndex, bool ascending) {
    _sortCache[pageKey] = (columnIndex: columnIndex, ascending: ascending);
    if (columnIndex == null) {
      _prefs?.remove('$_prefix$pageKey.sortColumn');
    } else {
      _prefs?.setInt('$_prefix$pageKey.sortColumn', columnIndex);
    }
    _prefs?.setBool('$_prefix$pageKey.sortAscending', ascending);
  }

  /// The tables on screen, by page key, told when [clearTable] or
  /// [clearAllTables] resets them (UniversalTableWidget listens).
  static final Map<String, Set<VoidCallback>> _resetListeners = {};

  static void addResetListener(String pageKey, VoidCallback listener) =>
      _resetListeners.putIfAbsent(pageKey, () => {}).add(listener);

  static void removeResetListener(String pageKey, VoidCallback listener) =>
      _resetListeners[pageKey]?.remove(listener);

  /// Clears table [pageKey]'s column filters and sort — a page's "Clear
  /// filters" — and resets the table if it is on screen.
  static void clearTable(String pageKey) {
    _forgetTable(pageKey);
    ServerListStore.clear(pageKey);
    for (final listener in [...?_resetListeners[pageKey]]) {
      listener();
    }
  }

  /// Clears every table's column filters and sort, but not a page's own
  /// filter bar ([getPageFilters]). The sidebar calls it on a menu change:
  /// filters are kept when the user opens a row and comes Back, and reset
  /// when they go to another menu.
  static void clearAllTables() {
    final keys = <String>{..._filterCache.keys, ..._sortCache.keys};
    final prefs = _prefs;
    if (prefs != null) {
      for (final key in prefs.getKeys()) {
        if (!key.startsWith(_prefix)) continue;
        final rest = key.substring(_prefix.length);
        for (final suffix in const [
          '.filters',
          '.sortColumn',
          '.sortAscending',
        ]) {
          if (rest.endsWith(suffix)) {
            keys.add(rest.substring(0, rest.length - suffix.length));
          }
        }
      }
    }
    for (final key in keys) {
      clearTable(key);
    }
    // Server-filtered tables keep their state in memory only.
    ServerListStore.clearAll();
  }

  static void _forgetTable(String pageKey) {
    _filterCache[pageKey] = {};
    _sortCache[pageKey] = (columnIndex: null, ascending: true);
    _prefs?.remove('$_prefix$pageKey.filters');
    _prefs?.remove('$_prefix$pageKey.sortColumn');
    _prefs?.remove('$_prefix$pageKey.sortAscending');
  }

  static final Map<String, Map<String, Object?>> _pageFilterCache = {};

  /// A page's own filter bar selections (e.g. the Capacity Board's unit,
  /// factory and period), kept until [clearPageFilters] — i.e. until the
  /// user presses that page's Clear filters — or logout ([clearAll]).
  static Map<String, Object?> getPageFilters(String pageKey) {
    return _pageFilterCache.putIfAbsent(pageKey, () {
      final raw = _prefs?.getString('$_prefix$pageKey.pageFilters');
      if (raw == null) return {};
      try {
        final decoded = jsonDecode(raw);
        return decoded is Map<String, dynamic> ? decoded : {};
      } on FormatException {
        return {};
      }
    });
  }

  static void setPageFilters(String pageKey, Map<String, Object?> filters) {
    _pageFilterCache[pageKey] = filters;
    _prefs?.setString('$_prefix$pageKey.pageFilters', jsonEncode(filters));
  }

  static void clearPageFilters(String pageKey) {
    _pageFilterCache.remove(pageKey);
    _prefs?.remove('$_prefix$pageKey.pageFilters');
  }

  /// Clears every table's saved filter/sort state. Call this on logout so
  /// the next login on the same browser/machine doesn't inherit stale
  /// filters from a previous user.
  static Future<void> clearAll() async {
    final prefs = _prefs;
    if (prefs == null) return;
    final keys = prefs.getKeys().where((k) => k.startsWith(_prefix));
    for (final key in keys) {
      await prefs.remove(key);
    }
    _filterCache.clear();
    _sortCache.clear();
    _pageFilterCache.clear();
    ServerListStore.clearAll();
  }
}
