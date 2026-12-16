import 'package:flutter/material.dart';
import '../services/fetchapi.dart';
/// Holds shared UI state for the app shell:
/// - active sidebar item
/// - sidebar collapse state
/// - sidebar nav-list scroll offset
/// - order-book table pagination
class AppStateProvider extends ChangeNotifier {
  String _activeNavItem = 'dashboard';

  bool _sidebarCollapsed = false;

  int _currentPage = 1;

  final int totalPages = 5;

  String get activeNavItem => _activeNavItem;

  bool get sidebarCollapsed => _sidebarCollapsed;

  int get currentPage => _currentPage;

  /// Last known scroll offset of the sidebar's nav list.
  ///
  /// There is no ShellRoute: every page builds its own [PageLayout], so each
  /// navigation creates a fresh Sidebar with a fresh scroll position that
  /// would otherwise start back at the top. This provider sits above the
  /// router and survives navigation, so keeping the offset here lets the new
  /// Sidebar resume where the previous one was — which matters for the lower
  /// sections, whose items sit below the fold.
  ///
  /// Deliberately a plain field with no [notifyListeners]: it is written on
  /// every scroll frame and nothing renders from it, so notifying would
  /// rebuild the whole shell for nothing.
  double sidebarScrollOffset = 0.0;

  /// Set by a page with unsaved work (e.g. Add Factory Configuration) to
  /// intercept in-app navigation that doesn't go through Navigator.pop —
  /// notably the sidebar, which uses `context.go()` and so never triggers
  /// a PopScope. Resolves to whether navigation should proceed (showing a
  /// confirmation dialog first if needed); null means no guard is active.
  /// The owning page must clear this in dispose().
  Future<bool> Function()? unsavedChangesGuard;

  void setActiveNavItem(String id) {
    if (_activeNavItem == id) return;

    _activeNavItem = id;
    notifyListeners();
  }

  /// Toggle sidebar immediately.
  void toggleSidebar() {
    _sidebarCollapsed = !_sidebarCollapsed;
    notifyListeners();
  }

  void setPage(int page) {
    if (page < 1 || page > totalPages || page == _currentPage) {
      return;
    }

    _currentPage = page;
    notifyListeners();
  }

  void nextPage() {
    setPage(_currentPage + 1);
  }

  void previousPage() {
    setPage(_currentPage - 1);
  }








  /// Sidebar badge count, keyed by NavItem.id.
final Map<String, int> navBadges = {};

Future<void> refreshScheduleBidCount() async {
  try {
    final n = await FetchApi().fetchScheduledBidCount();
    if (navBadges['Schedule Bid List'] == n) return; // same hole rebuild na
    navBadges['Schedule Bid List'] = n;
    notifyListeners();
  } catch (_) {
    // fail hole purono badge thakbe
  }
}
}
