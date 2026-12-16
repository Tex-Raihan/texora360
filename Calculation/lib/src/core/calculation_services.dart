import 'api_cache.dart';
import 'api_client.dart';
import 'app_router.dart';
import 'connectivity_checker.dart';
import 'token_provider.dart';

/// Registry the host app fills in once at startup so [BaseModel] and
/// [SyncHelper] can reach networking/session/cache functionality without
/// this package depending on the host app's implementation of any of it.
///
/// Usage (host app, once during startup):
/// ```dart
/// CalculationServices.configure(
///   apiClient: DioApiClientAdapter(),
///   tokenProvider: UserSessionTokenProviderAdapter(),
///   apiCache: ApiCacheServiceAdapter(),
///   connectivityChecker: ConnectivityPlusAdapter(),
/// );
/// ```
class CalculationServices {
  CalculationServices._();

  static ApiClient? _apiClient;
  static TokenProvider? _tokenProvider;
  static ApiCache? _apiCache;
  static ConnectivityChecker? _connectivityChecker;
  static AppRouter? _router;

  static void configure({
    required ApiClient apiClient,
    required TokenProvider tokenProvider,
    required ApiCache apiCache,
    required ConnectivityChecker connectivityChecker,
    required AppRouter router,
  }) {
    _apiClient = apiClient;
    _tokenProvider = tokenProvider;
    _apiCache = apiCache;
    _connectivityChecker = connectivityChecker;
    _router = router;
  }

  static ApiClient get apiClient => _require(_apiClient, 'apiClient');
  static TokenProvider get tokenProvider => _require(_tokenProvider, 'tokenProvider');
  static ApiCache get apiCache => _require(_apiCache, 'apiCache');
  static ConnectivityChecker get connectivityChecker =>
      _require(_connectivityChecker, 'connectivityChecker');
  static AppRouter get router => _require(_router, 'router');

  static T _require<T>(T? value, String name) {
    if (value == null) {
      throw StateError(
        'CalculationServices.$name was used before CalculationServices.configure() was called. '
        'Call CalculationServices.configure(...) once during app startup.',
      );
    }
    return value;
  }
}
