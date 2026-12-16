/// Read-through JSON list cache used by [SyncHelper] for offline-first loads.
///
/// The host app supplies an implementation backed by its own cache/storage
/// layer (see `ApiCacheAdapter` in scan_qr_mer).
abstract class ApiCache {
  Future<List<Map<String, dynamic>>> getJsonList({
    required String cacheKey,
    required Future<List<Map<String, dynamic>>> Function() fetcher,
    bool forceRefresh = false,
  });
}
