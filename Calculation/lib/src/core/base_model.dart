import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'calculation_services.dart';
import 'entity_memory_store.dart';
import 'memory_store_manager.dart';

abstract class BaseModel<T extends BaseModel<T>> {
  String get modelKey;
  String get apiEndpoint;
  int? id;
  final String? userId;
  String? localId;
  late final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? deletedAt;
  final bool visibility;
  bool isEdited;
  final String endpoint;
  final int initLimit;
  final int chunks;
  static final Map<Type, dynamic> syncHelpers = {};

  BaseModel({
    this.id,
    this.userId,
    required this.visibility,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.localId,
    this.isEdited = false,
    this.initLimit = 10,
    this.chunks = 30,
    required this.endpoint,
  });

  Map<String, dynamic> toJson();
  T fromJson(Map<String, dynamic> json);

  /// --- Memory Store Functions ---

  String getEntityId() {
    return id?.toString() ?? localId ?? '';
  }

  EntityMemoryStore<T> getMemoryStore() {
    return MemoryStoreManager.I.getOrCreate<T>(
      entityKey: modelKey,
      getEntityId: (entity) => (entity as BaseModel).getEntityId(),
    );
  }

  Future<List<T>> loadFromMemory({
    bool forceRefresh = false,
    Duration maxAge = const Duration(minutes: 10),
    Map<String, String>? filters,
  }) async {
    final store = getMemoryStore();

    if (!forceRefresh && store.hasData && !store.isStale(maxAge: maxAge)) {
      debugPrint('📦 [$modelKey] Loading from memory (${store.entities.length} items)');
      return store.entities;
    }

    debugPrint('🔄 [$modelKey] Memory stale or empty, fetching from API');
    final data = await loadAllWithPagination(
      model: this as T,
      filters: filters,
    );

    store.setEntities(data);
    return data;
  }

  void updateInMemory(T updatedEntity) {
    final store = getMemoryStore();
    store.updateEntity(updatedEntity);
    debugPrint('📝 [$modelKey] Updated entity ${(updatedEntity as BaseModel).getEntityId()} in memory');
  }

  void addToMemory(T newEntity) {
    final store = getMemoryStore();
    store.addEntity(newEntity);
    debugPrint('➕ [$modelKey] Added entity ${(newEntity as BaseModel).getEntityId()} to memory');
  }

  void removeFromMemory(String entityId) {
    final store = getMemoryStore();
    store.removeEntity(entityId);
    debugPrint('🗑️ [$modelKey] Removed entity $entityId from memory');
  }

  void clearMemory() {
    final store = getMemoryStore();
    store.clear();
    debugPrint('🧹 [$modelKey] Cleared memory store');
  }

  bool existsInMemory(String entityId) {
    final store = getMemoryStore();
    return store.entities.any((e) => (e as BaseModel).getEntityId() == entityId);
  }

  T? getFromMemory(String entityId) {
    final store = getMemoryStore();
    try {
      return store.entities.firstWhere(
        (e) => (e as BaseModel).getEntityId() == entityId,
      );
    } catch (_) {
      return null;
    }
  }

  /// --- API Functions ---

  Future<String?> _getToken() => CalculationServices.tokenProvider.currentToken();

  Future<T> save() async {
    final token = await _getToken();
    if (token == null) throw Exception('No token found');

    final isCreate = id == null;
    final path = isCreate ? '/$endpoint' : '/$endpoint/$id';
    final headers = {'Authorization': 'Bearer $token'};

    final response = isCreate
        ? await CalculationServices.apiClient.post(path, data: toJson(), headers: headers)
        : await CalculationServices.apiClient.put(path, data: toJson(), headers: headers);

    final data = response.data;
    final saved = data is Map<String, dynamic> ? fromJson(data) : this as T;

    if (isCreate) {
      id = saved.id;
      addToMemory(saved);
      debugPrint('✅ [$modelKey] Created entity $id and added to memory');
    } else {
      updateInMemory(saved);
      debugPrint('✅ [$modelKey] Updated entity $id in memory');
    }
    return saved;
  }

  Future<void> delete() async {
    if (id == null) throw Exception('Cannot delete: id is null');

    final token = await _getToken();
    if (token == null) throw Exception('No token found');

    await CalculationServices.apiClient.delete(
      '/$endpoint/$id',
      headers: {'Authorization': 'Bearer $token'},
    );

    removeFromMemory(getEntityId());
    debugPrint('✅ [$modelKey] Deleted entity $id and removed from memory');
  }

  Future<T> loadById(int fetchId) async {
    final token = await _getToken();
    if (token == null) throw Exception('No token found');

    final response = await CalculationServices.apiClient.get(
      '/$endpoint/$fetchId',
      headers: {'Authorization': 'Bearer $token'},
    );

    final entity = fromJson(response.data);
    updateInMemory(entity);
    debugPrint('✅ [$modelKey] Loaded entity $fetchId and updated memory');

    return entity;
  }

  Future<List<T>> loadAll<T extends BaseModel<T>>({
    required String endpoint,
    required T Function(Map<String, dynamic>) fromJson,
    Map<String, String>? filters,
  }) async {
    return await _fetchAll(endpoint: endpoint, fromJson: fromJson, filters: filters);
  }

  Future<List<T>> _fetchAll<T extends BaseModel<T>>({
    required String endpoint,
    required T Function(Map<String, dynamic>) fromJson,
    Map<String, String>? filters,
  }) async {
    final token = await _getToken();
    if (token == null) throw Exception('No token found');

    final response = await CalculationServices.apiClient.get(
      '/$endpoint',
      queryParameters: filters,
      headers: {'Authorization': 'Bearer $token'},
    );

    final decoded = response.data;

    if (decoded is List) {
      return decoded.map<T>((e) => fromJson(e)).toList();
    }

    if (decoded is Map && decoded.containsKey('data')) {
      return (decoded['data'] as List).map<T>((e) => fromJson(e)).toList();
    }

    throw ApiException('Unexpected response format');
  }

  Future<List<T>> loadAllWithPagination<T extends BaseModel<T>>({
    required T model,
    Map<String, String>? filters,
  }) async {
    final token = await _getToken();
    if (token == null) throw Exception('No token found');

    List<T> allData = [];
    int totalCount = -1;
    int loadCount = 0;
    int offset = 0;

    while (true) {
      loadCount++;
      final currentLimit = (loadCount == 1) ? model.initLimit : model.chunks;

      final response = await CalculationServices.apiClient.get(
        '/${model.endpoint}',
        queryParameters: {
          'limit': currentLimit.toString(),
          'offset': offset.toString(),
          if (filters != null) ...filters,
        },
        headers: {'Authorization': 'Bearer $token'},
      );

      final decoded = response.data;
      List<T> chunk;

      if (decoded is List) {
        chunk = decoded.map<T>((e) => model.fromJson(e)).toList();
      } else if (decoded is Map && decoded.containsKey('data')) {
        chunk = (decoded['data'] as List).map<T>((e) => model.fromJson(e)).toList();
      } else {
        throw ApiException('Unexpected response format');
      }

      allData.addAll(chunk);

      if (totalCount == -1) {
        final countHeader = response.header('totalcount') ?? response.header('totalCount');
        totalCount = int.tryParse(countHeader ?? '') ?? 0;
      }

      offset += chunk.length;
      if (allData.length >= totalCount || chunk.isEmpty) break;
    }

    return allData;
  }

  Future<List<String>> getDropdownValues(
    String field, {
    String? search,
  }) async {
    final token = await _getToken();
    if (token == null) throw Exception('No token found');

    final response = await CalculationServices.apiClient.get(
      '/filter/dropdown',
      queryParameters: {
        'model': apiEndpoint,
        'field': field,
        if (search != null && search.isNotEmpty) 'search': search,
      },
      headers: {'Authorization': 'Bearer $token'},
    );

    return List<String>.from(response.data['values'] ?? []);
  }

  Future<List<T>> filter(
    Map<String, dynamic> filters, {
    int limit = 100,
    int offset = 0,
  }) async {
    final token = await _getToken();
    if (token == null) throw Exception('No token found');

    final response = await CalculationServices.apiClient.post(
      '/filter',
      data: {
        'model': apiEndpoint,
        'filters': filters,
        'limit': limit,
        'offset': offset,
      },
      headers: {'Authorization': 'Bearer $token'},
    );

    final List data = response.data['data'] ?? [];
    final results = data.map<T>((e) => fromJson(e)).toList();

    final store = getMemoryStore();
    for (var entity in results) {
      store.updateEntity(entity);
    }

    return results;
  }

  Future<Map<String, List<String>>> getFilterOptions(
    List<String> fields, {
    Map<String, dynamic>? currentFilters,
  }) async {
    final token = await _getToken();
    if (token == null) throw Exception('No token found');

    final response = await CalculationServices.apiClient.post(
      '/filter/options',
      data: {
        'model': apiEndpoint,
        'filters': currentFilters ?? {},
        'fields': fields,
      },
      headers: {'Authorization': 'Bearer $token'},
    );

    final Map<String, dynamic> options = response.data['options'] ?? {};
    return options.map((key, value) => MapEntry(key, List<String>.from(value)));
  }

  Future<List<T>> filterAndCache(
    Map<String, dynamic> filters, {
    int limit = 100,
    int offset = 0,
  }) async {
    final results = await filter(filters, limit: limit, offset: offset);

    final store = getMemoryStore();
    store.setEntities(results);

    debugPrint('📦 [$modelKey] Cached ${results.length} filtered items');
    return results;
  }
}

// --- Standalone Helper Functions ---

Future<List<Map<String, dynamic>>> loadDropdown({
  required String model,
  required String field,
}) async {
  final token = await CalculationServices.tokenProvider.currentToken();
  if (token == null) throw Exception('No token found');

  final response = await CalculationServices.apiClient.get(
    '/dropdown',
    queryParameters: {'model': model, 'field': field},
    headers: {'Authorization': 'Bearer $token'},
  );

  return List<Map<String, dynamic>>.from(response.data);
}

Future<Map<String, String>> fetchCalculationSyncStatus() async {
  final token = await CalculationServices.tokenProvider.currentToken();
  if (token == null || token.isEmpty) throw Exception('No token found');

  final response = await CalculationServices.apiClient.get(
    '/sync_status',
    headers: {'Authorization': 'Bearer $token'},
  );

  debugPrint('📥 sync_status raw response: ${response.data}');

  final Map<String, dynamic> jsonMap = response.data['sync_status'];
  return jsonMap.map((k, v) => MapEntry(k, v.toString()));
}

Future<void> initSyncHelper(Type modelType) async {
  debugPrint('🧩 initSyncHelper called with modelType: $modelType');

  final helper = BaseModel.syncHelpers[modelType];
  if (helper == null) {
    debugPrint('❌ No SyncHelper found for $modelType during init.');
    return;
  }

  await helper.init();
}
