import 'package:flutter/material.dart';

/// Generic memory store for any entity type
class EntityMemoryStore<T> extends ChangeNotifier {
  final String entityKey;

  List<T>? _entities;
  DateTime? _lastLoadedAt;
  String? _lastSyncTime;
  final Set<String> _pendingUpdates = {};

  final String Function(T entity) getEntityId;

  EntityMemoryStore({
    required this.entityKey,
    required this.getEntityId,
  });

  bool get hasData => _entities != null && _entities!.isNotEmpty;
  List<T> get entities => _entities ?? [];
  DateTime? get lastLoadedAt => _lastLoadedAt;
  String? get lastSyncTime => _lastSyncTime;
  bool get hasPendingUpdates => _pendingUpdates.isNotEmpty;

  bool isStale({Duration maxAge = const Duration(minutes: 10)}) {
    if (_lastLoadedAt == null) return true;
    return DateTime.now().difference(_lastLoadedAt!) > maxAge;
  }

  bool needsRefresh(String backendSyncTime) {
    if (_lastSyncTime == null) return true;
    try {
      final backend = DateTime.parse(backendSyncTime);
      final current = DateTime.parse(_lastSyncTime!);
      return backend.isAfter(current);
    } catch (_) {
      return true;
    }
  }

  void markForUpdate(String entityId) {
    _pendingUpdates.add('$entityKey:$entityId');
    debugPrint('📌 [$entityKey] Marked $entityId for update. Pending: ${_pendingUpdates.length}');
    notifyListeners();
  }

  bool needsUpdate(String entityId) {
    return _pendingUpdates.contains('$entityKey:$entityId');
  }

  void updateEntity(T updatedEntity) {
    if (_entities == null) return;

    final entityId = getEntityId(updatedEntity);
    final index = _entities!.indexWhere((e) => getEntityId(e) == entityId);

    if (index != -1) {
      _entities![index] = updatedEntity;
      _pendingUpdates.remove('$entityKey:$entityId');
      debugPrint('✅ [$entityKey] Updated entity $entityId in memory');
      notifyListeners();
    }
  }

  void addEntity(T newEntity) {
    _entities ??= [];
    _entities!.add(newEntity);
    debugPrint('➕ [$entityKey] Added new entity ${getEntityId(newEntity)}');
    notifyListeners();
  }

  void removeEntity(String entityId) {
    if (_entities == null) return;

    final index = _entities!.indexWhere((e) => getEntityId(e) == entityId);
    if (index != -1) {
      _entities!.removeAt(index);
      _pendingUpdates.remove('$entityKey:$entityId');
      debugPrint('🗑️ [$entityKey] Removed entity $entityId');
      notifyListeners();
    }
  }

  void clearUpdate(String entityId) {
    if (_pendingUpdates.remove('$entityKey:$entityId')) {
      debugPrint('✅ [$entityKey] Cleared update marker for $entityId');
      notifyListeners();
    }
  }

  void setEntities(List<T> data, {String? syncTime}) {
    debugPrint('🧠 [$entityKey] MemoryStore setEntities: ${data.length}');
    _entities = data;
    _lastLoadedAt = DateTime.now();
    _lastSyncTime = syncTime ?? DateTime.now().toIso8601String();
    _pendingUpdates.clear();
    notifyListeners();
  }

  void clear() {
    _entities = null;
    _lastLoadedAt = null;
    _lastSyncTime = null;
    _pendingUpdates.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    clear();
    super.dispose();
  }
}
