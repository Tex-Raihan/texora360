/// Reports whether the device currently has network connectivity.
abstract class ConnectivityChecker {
  Future<bool> isOnline();
}
