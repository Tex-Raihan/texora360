import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'base_model.dart';
import 'calculation_services.dart';

/// Local key prefix historically used by scan_qr_mer for cached/synced data.
/// Kept as a constant here (rather than importing the host app's constants)
/// so this package has no dependency direction back onto the host app.
const String _storageKeyPrefix = 'slh_scan_qr_mer_';

class SyncHelper<T extends BaseModel<T>> {
  late final String storageKey;
  final T Function(Map<String, dynamic>) fromJson;
  final Future<T> Function(int id)? customLoader;

  SyncHelper({
    required String modelKey,
    required this.fromJson,
    this.customLoader,
  }) {
    storageKey = '$_storageKeyPrefix$modelKey';
  }

  Future<T?> getById(int id) async {
    final isOnline = await CalculationServices.connectivityChecker.isOnline();

    if (!isOnline) {
      debugPrint('📴 Offline - cannot fetch by ID');
      return null;
    }

    try {
      final model = await fromJson({}).loadById(id);
      return model;
    } catch (e) {
      debugPrint('❌ Online fetch failed: $e');
      return null;
    }
  }

  Future<T?> getByName(String name) async {
    final isOnline = await CalculationServices.connectivityChecker.isOnline();

    if (!isOnline) {
      debugPrint('📴 Offline - cannot fetch by name');
      return null;
    }

    try {
      T instance = fromJson({});
      final endpoint = storageKey.replaceFirst(_storageKeyPrefix, '');
      final allData = await instance.loadAll<T>(
        endpoint: endpoint,
        fromJson: fromJson,
      );

      final match = allData.firstWhere(
        (e) => e.toJson()['name'] == name,
        orElse: () => fromJson({}),
      );
      if (match.id != null || match.localId != null) return match;
    } catch (e) {
      debugPrint('❌ Online fetch by name failed: $e');
    }

    return null;
  }

  static const _syncStatusKey = 'sync_status';
  static Future<Map<String, String>> getSyncStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_syncStatusKey);
    if (jsonStr == null) return {};
    final Map<String, dynamic> decoded = jsonDecode(jsonStr);
    return decoded.map((key, value) => MapEntry(key, value.toString()));
  }

  Future<void> init() async {
    final statusMap = await SyncHelper.getSyncStatus();
    final modelKey = storageKey.replaceFirst(_storageKeyPrefix, '');

    final status = statusMap[modelKey] ?? 'unknown';

    debugPrint('Initializing SyncHelper for $modelKey with status: $status');

    if (status == 'dirty') {
      debugPrint('Status dirty - forcing sync for $modelKey');
      try {
        await syncAndLoad();
        statusMap[modelKey] = 'clean';
        await SyncHelper.saveSyncStatus(statusMap);
      } catch (e) {
        debugPrint('Failed to sync during init: $e');
      }
    }
  }

  static Future<void> saveSyncStatus(Map<String, String> status) async {
    final prefs = await SharedPreferences.getInstance();
    prefs.setString(_syncStatusKey, jsonEncode(status));
  }

  Type get modelType => T;

  Future<List<T>> syncAndLoadWithStatus({
    Map<String, String>? filters,
    String? endpointOverride,
    required String userId,
  }) async {
    final syncStatus = await fetchCalculationSyncStatus();
    final currentModelKey = storageKey.replaceFirst(_storageKeyPrefix, '');
    if (syncStatus[currentModelKey] == 'dirty') {
      debugPrint('Model $currentModelKey marked dirty by server, forcing sync.');
    }

    return syncAndLoad(filters: filters);
  }

  /// Save or update an item online/offline.
  Future<void> saveModel({
    required T model,
    required BuildContext context,
    String? successRoute,
    void Function(T savedModel)? onSuccess,
  }) async {
    final isOnline = await CalculationServices.connectivityChecker.isOnline();

    if (!isOnline) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot save: No internet connection')),
      );
      return;
    }

    try {
      final saved = await model.save();
      if (saved.id != null) {
        await _removeFromCache(saved.id!);
      }
      if (!context.mounted) return;

      if (saved.id != null && successRoute != null) {
        CalculationServices.router.go(context, successRoute);
      } else if (onSuccess != null) {
        onSuccess(saved);
      }
    } catch (e) {
      debugPrint('❌ Online save failed: $e');
      if (e is ApiException && e.statusCode == 401) {
        return;
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    }
  }

  Future<List<T>> getAll({bool forceRefresh = false}) async {
    return await syncAndLoad(forceRefresh: forceRefresh);
  }

  Future<List<T>> syncAndLoad({
    Map<String, String>? filters,
    bool forceRefresh = false,
  }) async {
    final endpoint = storageKey.replaceFirst(_storageKeyPrefix, '');
    final isCacheable = _isCacheableEndpoint(endpoint);
    final cacheKey = _buildCacheKey(endpoint, filters);

    if (isCacheable) {
      try {
        final cachedJson = await CalculationServices.apiCache.getJsonList(
          cacheKey: cacheKey,
          forceRefresh: forceRefresh,
          fetcher: () async {
            final freshData = await _fetchFresh(endpoint: endpoint, filters: filters);
            return freshData.map((item) => item.toJson()).toList();
          },
        );

        return cachedJson.map<T>((e) => fromJson(e)).toList();
      } catch (e) {
        debugPrint('❌ Cached load failed for $cacheKey: $e');
      }
    }

    final isOnline = await CalculationServices.connectivityChecker.isOnline();
    if (isOnline) {
      try {
        return await _fetchFresh(endpoint: endpoint, filters: filters);
      } catch (e) {
        debugPrint('❌ Server fetch failed: $e');
      }
    }

    debugPrint('📴 Offline - no data available');
    return [];
  }

  Future<List<T>> _fetchFresh({required String endpoint, Map<String, String>? filters}) async {
    final instance = fromJson({});
    return await instance.loadAll<T>(
      endpoint: endpoint,
      fromJson: fromJson,
      filters: filters,
    );
  }

  bool _isCacheableEndpoint(String endpoint) {
    final base = endpoint.split('?').first.trim();
    return base == 'products';
  }

  String _buildCacheKey(String endpoint, Map<String, String>? filters) {
    if (filters == null || filters.isEmpty) return endpoint;

    final entries = filters.entries.toList()..sort((a, b) => a.key.compareTo(b.key));

    final query = entries
        .map((entry) => '${Uri.encodeQueryComponent(entry.key)}=${Uri.encodeQueryComponent(entry.value)}')
        .join('&');

    return '$endpoint?$query';
  }

  static Future<void> oneTimeCacheClear() async {
    final prefs = await SharedPreferences.getInstance();

    final cacheCleared = prefs.getBool('cache_cleared_v2') ?? false;

    if (!cacheCleared) {
      debugPrint('🧹 Performing one-time cache cleanup...');

      final keys = prefs.getKeys();
      for (final key in keys) {
        if (key.startsWith(_storageKeyPrefix) ||
            key.startsWith('scan_qr_mer_api_cache_v2_') ||
            key.startsWith('scan_qr_mer_api_cache_v3_') ||
            key.contains('_deleted')) {
          await prefs.remove(key);
          debugPrint('🗑️ Removed: $key');
        }
      }

      await prefs.setBool('cache_cleared_v2', true);
      debugPrint('✅ Cache cleanup complete!');
    }
  }

  static Future<String> getGlobalSyncStatus(List<String> modelKeys) async {
    final prefs = await SharedPreferences.getInstance();

    for (final key in modelKeys) {
      final dataKey = '$_storageKeyPrefix$key';
      final deleteKey = '${dataKey}_deleted';

      final cached = prefs.getString(dataKey);
      final deleted = prefs.getString(deleteKey);

      final hasUnsyncedData =
          (cached != null && jsonDecode(cached).isNotEmpty) || (deleted != null && jsonDecode(deleted).isNotEmpty);

      if (hasUnsyncedData) return 'not synced';
    }

    return 'synced';
  }

  // ------------------- PRIVATE HELPERS -------------------

  Future<void> _removeFromCache(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(storageKey);
    if (cached == null) return;

    List<dynamic> cacheList = jsonDecode(cached);
    cacheList.removeWhere((e) => e['id'] == id);

    await prefs.setString(storageKey, jsonEncode(cacheList));
  }
}
