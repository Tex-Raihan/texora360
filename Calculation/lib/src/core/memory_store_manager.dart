import 'package:flutter/material.dart';

import 'entity_memory_store.dart';

/// Singleton manager for all entity memory stores
class MemoryStoreManager {
  MemoryStoreManager._();
  static final MemoryStoreManager I = MemoryStoreManager._();

  final Map<String, EntityMemoryStore> _stores = {};

  EntityMemoryStore<T> register<T>({
    required String entityKey,
    required String Function(T entity) getEntityId,
  }) {
    if (_stores.containsKey(entityKey)) {
      return _stores[entityKey] as EntityMemoryStore<T>;
    }

    final store = EntityMemoryStore<T>(
      entityKey: entityKey,
      getEntityId: getEntityId,
    );

    _stores[entityKey] = store;
    debugPrint('✅ Registered memory store for: $entityKey');

    return store;
  }

  EntityMemoryStore<T>? get<T>(String entityKey) {
    return _stores[entityKey] as EntityMemoryStore<T>?;
  }

  EntityMemoryStore<T> getOrCreate<T>({
    required String entityKey,
    required String Function(T entity) getEntityId,
  }) {
    return get<T>(entityKey) ??
        register<T>(
          entityKey: entityKey,
          getEntityId: getEntityId,
        );
  }

  void clearAll() {
    for (var store in _stores.values) {
      store.clear();
    }
    debugPrint('🗑️ Cleared all memory stores');
  }

  void disposeAll() {
    for (var store in _stores.values) {
      store.dispose();
    }
    _stores.clear();
    debugPrint('🗑️ Disposed all memory stores');
  }
}
