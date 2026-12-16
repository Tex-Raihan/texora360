import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../models/nav_item.dart';
import '../providers/app_state_provider.dart';
import '../services/auth_storage.dart';
import '../services/permission_service.dart';
import '../services/session.dart';
import '../services/table_filter_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'live_refresh.dart';

/// Navigates via `context.go()`, first consulting
/// [AppStateProvider.unsavedChangesGuard] if the current page set one —
/// sidebar taps use `go()`, which replaces the route stack and so never
/// triggers a PopScope on the page being left.
///
/// Going to another menu resets every table's column filters and sort
/// (TableFilterStore.clearAllTables); opening a row and coming Back keeps
/// them, since that doesn't come through here.
Future<void> _navigateWithGuard(BuildContext context, String route) async {
  final appState = context.read<AppStateProvider>();
  final guard = appState.unsavedChangesGuard;
  if (guard != null) {
    final canLeave = await guard();
    if (!canLeave || !context.mounted) return;
  }
  final current = GoRouterState.of(context).uri.path;
  if (Uri.parse(route).path != current) TableFilterStore.clearAllTables();
  context.go(route);
}

/// Confirms, then ends the session via [Session.signOut] — which revokes the
/// refresh token, clears the stored tokens and saved table filters, and
/// shows the sign-in screen. Any unsaved-changes guard the current page set
/// is honoured first, so signing out can't silently discard edits.
Future<void> _confirmLogout(BuildContext context) async {
  final appState = context.read<AppStateProvider>();
  final guard = appState.unsavedChangesGuard;
  if (guard != null) {
    final canLeave = await guard();
    if (!canLeave || !context.mounted) return;
  }

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Log out?', style: AppTextStyles.pageTitle),
      content: Text(
        'You will need to sign in again to access your dashboard.',
        style: AppTextStyles.sectionTitle.copyWith(
          color: AppColors.textSecondary,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text('Cancel', style: AppTextStyles.buttonSecondary),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(
            'Logout',
            style: AppTextStyles.buttonSecondary.copyWith(
              color: AppColors.logoutRed,
            ),
          ),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return;
  await Session.signOut(context);
}

/// Left navigation sidebar: logo, grouped nav sections, and user profile.
///
/// Desktop/Laptop:
/// - Can be expanded/collapsed using the toggle.
///
/// Tablet:
/// - Automatically uses collapsed mode.
///
/// Mobile Drawer:
/// - Always remains expanded when [forceExpanded] is true.
class Sidebar extends StatefulWidget {
  final bool forceExpanded;

  static const double maxWidth = 300.0;

  static const double laptopWidth = 250.0;

  const Sidebar({super.key, this.forceExpanded = false});

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> with LiveRefresh<Sidebar> {
  static const double _collapsedWidth = 68.0;

  /// The nav list's scroll position, seeded from — and written back to —
  /// [AppStateProvider.sidebarScrollOffset] so that tapping a nav item (which
  /// rebuilds the whole page, Sidebar included) doesn't jump the list back to
  /// the top and force the user to scroll down again for the next tab.
  late final AppStateProvider _appState;
  late final ScrollController _navScrollController;

  @override
  void initState() {
    super.initState();
    _appState = context.read<AppStateProvider>();
    _navScrollController = ScrollController(
      initialScrollOffset: _appState.sidebarScrollOffset,
    )..addListener(_saveScrollOffset);

    _appState.refreshScheduleBidCount();
    listenLive(
      resources: const {'bidding_event'},
      onChange: _appState.refreshScheduleBidCount,
    );
  }

  /// Records the live offset. Also runs when the position clamps an offset
  /// that no longer fits (the collapsed rail is shorter than the expanded
  /// one), so the stored value stays within range.
  void _saveScrollOffset() {
    if (!_navScrollController.hasClients) return;
    _appState.sidebarScrollOffset = _navScrollController.offset;
  }

  @override
  void dispose() {
    _navScrollController.removeListener(_saveScrollOffset);
    _navScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppStateProvider>();
    final currentPath = GoRouterState.of(context).uri.path;
    // Entries the role's Sidebar Permission hides (NavItem.sidebarCode), or
    // whose page it can't open (NavItem.viewCode), are left out; a section
    // left with none is dropped entirely.
    final permissions = PermissionService.maybeOf(context);
    bool permitted(NavItem item) =>
        permissions == null || navItemVisible(item, permissions.can);

    final topItems = topLevelNavItems.where((item) {
      if (!permitted(item)) return false;
      if (item.id != 'all_widget') return true;
      return currentPath == '/dev' || currentPath == '/dev/widgets-view';
    });
    final sections = [
      for (final section in navSections)
        if (section.items.any(permitted))
          NavSection(
            title: section.title,
            items: section.items.where(permitted).toList(),
          ),
    ];

    final screenWidth = MediaQuery.sizeOf(context).width;

    final tabletForced = !widget.forceExpanded && screenWidth <= 1200;

    final collapsed = widget.forceExpanded
        ? false
        : (tabletForced || state.sidebarCollapsed);

    final showToggle = !widget.forceExpanded && !tabletForced;

    final isLaptop = screenWidth >= 1024 && screenWidth < 1441;
    final expandedWidth = isLaptop ? Sidebar.laptopWidth : Sidebar.maxWidth;
    final sidebarWidth = collapsed ? _collapsedWidth : expandedWidth;

    final sectionHeaderStyle = isLaptop
        ? AppTextStyles.sectionTitle.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            height: 1.2,
          )
        : AppTextStyles.sectionTitle;

    final navItemStyle = isLaptop
        ? AppTextStyles.navItem.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            height: 1.2,
          )
        : AppTextStyles.navItem;

    final navItemActiveStyle = isLaptop
        ? AppTextStyles.navItemActive.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            height: 1.2,
          )
        : AppTextStyles.navItemActive;

    return AnimatedContainer(
      duration: Duration.zero,
      width: sidebarWidth,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.sidebarDivider)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: _LogoHeader(collapsed: collapsed, showToggle: showToggle),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: ListView(
                controller: _navScrollController,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  ...topItems.map(
                    (item) => _NavTile(
                      item: item,
                      collapsed: collapsed,
                      navItemStyle: navItemStyle,
                      navItemActiveStyle: navItemActiveStyle,
                    ),
                  ),
                  for (final section in sections)
                    _NavSectionView(
                      section: section,
                      collapsed: collapsed,
                      sectionHeaderStyle: sectionHeaderStyle,
                      navItemStyle: navItemStyle,
                      navItemActiveStyle: navItemActiveStyle,
                    ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.sidebarDivider),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _ProfileFooter(collapsed: collapsed),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LogoHeader extends StatefulWidget {
  final bool collapsed;
  final bool showToggle;

  const _LogoHeader({required this.collapsed, required this.showToggle});

  @override
  State<_LogoHeader> createState() => _LogoHeaderState();
}

class _LogoHeaderState extends State<_LogoHeader> {
  bool _hovering = false;

  void _toggleSidebar(BuildContext context) {
    context.read<AppStateProvider>().toggleSidebar();
  }

  @override
  Widget build(BuildContext context) {
    final collapsed = widget.collapsed;
    final showToggle = widget.showToggle;

    final logo = collapsed
        ? Padding(
            padding: const EdgeInsets.all(10),
            child: Image.asset(
              'assets/icons/texora_logo2.png',
              fit: BoxFit.contain,
            ),
          )
        : Image.asset(
            'assets/icons/texora_logo.png',
            height: 44,
            fit: BoxFit.fitHeight,
          );

    final leading = !showToggle
        ? (collapsed
              ? SizedBox(width: 44, height: 44, child: Center(child: logo))
              : logo)
        : MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) {
              setState(() {
                _hovering = true;
              });
            },
            onExit: (_) {
              setState(() {
                _hovering = false;
              });
            },
            child: InkWell(
              onTap: () {
                _toggleSidebar(context);
              },
              borderRadius: BorderRadius.circular(8),
              child: collapsed
                  ? SizedBox(
                      width: 44,
                      height: 44,
                      child: AnimatedSwitcher(
                        duration: Duration.zero,
                        child: _hovering
                            ? Padding(
                                key: const ValueKey('toggle'),
                                padding: const EdgeInsets.all(10),
                                child: Image.asset(
                                  'assets/icons/sidebar.png',
                                  color: AppColors.textPrimary,
                                ),
                              )
                            : KeyedSubtree(
                                key: const ValueKey('logo'),
                                child: logo,
                              ),
                      ),
                    )
                  : logo,
            ),
          );

    return SizedBox(
      height: 44,
      child: Row(
        mainAxisAlignment: collapsed
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: [
          leading,
          if (showToggle && !collapsed) ...[
            const Spacer(),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () {
                _toggleSidebar(context);
              },
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Image.asset(
                  'assets/icons/sidebar.png',
                  width: 22,
                  height: 22,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NavSectionView extends StatelessWidget {
  final NavSection section;
  final bool collapsed;
  final TextStyle sectionHeaderStyle;
  final TextStyle navItemStyle;
  final TextStyle navItemActiveStyle;

  const _NavSectionView({
    required this.section,
    required this.collapsed,
    required this.sectionHeaderStyle,
    required this.navItemStyle,
    required this.navItemActiveStyle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!collapsed)
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 6),
            child: Text(section.title, style: sectionHeaderStyle),
          )
        else
          const SizedBox(height: 16),
        ...section.items.map(
          (item) => _NavTile(
            item: item,
            collapsed: collapsed,
            navItemStyle: navItemStyle,
            navItemActiveStyle: navItemActiveStyle,
          ),
        ),
      ],
    );
  }
}

class _NavTile extends StatefulWidget {
  final NavItem item;
  final bool collapsed;
  final TextStyle navItemStyle;
  final TextStyle navItemActiveStyle;

  const _NavTile({
    required this.item,
    required this.collapsed,
    required this.navItemStyle,
    required this.navItemActiveStyle,
  });

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool? _expanded;

  // Remembers the last role check, so the tap target doesn't flip
  // when the sidebar rebuilds on every page change.
  static bool? _cachedIsCeo;
  bool _isCeo = _cachedIsCeo ?? false;

  @override
  void initState() {
    super.initState();
    if (widget.item.id == 'cost_sheet') _loadRole();
  }

  Future<void> _loadRole() async {
    final role = await AuthStorage.role;
    debugPrint('ROLE = "$role"'); // delete this line once the role is confirmed
    final isCeo = role?.trim().toLowerCase() == 'ceo';
    _cachedIsCeo = isCeo;
    if (!mounted) return;
    if (isCeo != _isCeo) setState(() => _isCeo = isCeo);
  }

  /// The address a tap on this item opens. The CEO's Cost sheet goes to
  /// the CEO Pending page.
  String? _routeFor(NavItem item) {
    if (item.id == 'cost_sheet' && _isCeo) {
      return '/dev/ceo-cost-sheet/pending';
    }
    return item.route;
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final badge = context.select<AppStateProvider, int?>(
      (s) => s.navBadges[item.id],
    );
    final collapsed = widget.collapsed;
    final currentUri = GoRouterState.of(context).uri;

    final isActive = _isItemActive(item, currentUri);
    final hasDropdown = item.hasDropdown || item.dropdownItems.isNotEmpty;
    final dropdownOpen =
        !collapsed && item.dropdownItems.isNotEmpty && (_expanded ?? isActive);
    final highlightTile = isActive;

    final tile = Column(
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
            color: highlightTile
                ? AppColors.sidebarActiveBlue
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              context.read<AppStateProvider>().setActiveNavItem(item.id);

              if (item.dropdownItems.isNotEmpty) {
                setState(() {
                  _expanded = !dropdownOpen;
                });
              }

              final route = _routeFor(item);
              if (route != null) {
                _navigateWithGuard(context, route);
              }

              if (item.dropdownItems.isEmpty || collapsed) {
                Scaffold.maybeOf(context)?.closeDrawer();
              }
            },
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: 12,
                horizontal: collapsed ? 8 : 12,
              ),
              child: Row(
                mainAxisAlignment: collapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  Image.asset(
                    item.iconAsset,
                    width: 24,
                    height: 24,
                    color: highlightTile ? Colors.white : AppColors.textPrimary,
                    errorBuilder: (context, error, stackTrace) {
                      return Icon(
                        Icons.image_not_supported_outlined,
                        size: 24,
                        color: highlightTile
                            ? Colors.white
                            : AppColors.textPrimary,
                      );
                    },
                  ),
                  if (!collapsed) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item.label,
                        overflow: TextOverflow.ellipsis,
                        style: highlightTile
                            ? widget.navItemActiveStyle
                            : widget.navItemStyle,
                      ),
                    ),
                    if (badge != null && badge > 0)
                      Container(
                        margin: const EdgeInsets.only(left: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: highlightTile
                              ? Colors.white
                              : AppColors.sidebarActiveBlue,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$badge',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: highlightTile
                                ? AppColors.sidebarActiveBlue
                                : Colors.white,
                          ),
                        ),
                      ),
                    if (hasDropdown)
                      Transform.rotate(
                        angle: dropdownOpen ? math.pi : 0,
                        child: Image.asset(
                          'assets/icons/arrow.png',
                          width: 16,
                          height: 16,
                          color: highlightTile
                              ? Colors.white
                              : AppColors.buttonBg,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (dropdownOpen)
          Padding(
            padding: const EdgeInsets.only(left: 36, bottom: 6),
            child: Column(
              children: [
                for (final child in item.dropdownItems)
                  _NavDropdownTile(item: child, currentUri: currentUri),
              ],
            ),
          ),
      ],
    );

    if (!widget.collapsed) {
      return tile;
    }

    return Tooltip(message: item.label, child: tile);
  }

  bool _isItemActive(NavItem item, Uri currentUri) {
    // Cost sheet stays highlighted on both CEO pages (/pending, /approved).
    // This check uses only the address, so it works for any role text.
    if (item.id == 'cost_sheet' &&
        _pathMatches('/dev/ceo-cost-sheet', currentUri.path)) {
      return true;
    }

    final route = item.route;
    if (route != null) {
      final routePath = Uri.parse(route).path;
      if (_pathMatches(routePath, currentUri.path) &&
          !_hasMoreSpecificNavRoute(routePath, currentUri.path)) {
        return true;
      }
    }

    for (final alias in item.activeRouteAliases) {
      if (_pathMatches(Uri.parse(alias).path, currentUri.path)) {
        return true;
      }
    }

    for (final child in item.dropdownItems) {
      if (_dropdownRouteMatches(child.route, currentUri)) {
        return true;
      }
    }

    return false;
  }

  /// True when another sidebar item's route is a longer match for
  /// [currentPath] than [routePath], e.g. Access Groups
  /// (/dev/role-permission/access-groups) under Role Permission
  /// (/dev/role-permission). The most specific item wins, so only it
  /// is highlighted.
  bool _hasMoreSpecificNavRoute(String routePath, String currentPath) {
    if (routePath == currentPath) return false;
    for (final section in navSections) {
      for (final other in section.items) {
        final otherRoute = other.route;
        if (otherRoute == null) continue;
        final otherPath = Uri.parse(otherRoute).path;
        if (otherPath.length > routePath.length &&
            _pathMatches(otherPath, currentPath)) {
          return true;
        }
      }
    }
    return false;
  }

  bool _pathMatches(String routePath, String currentPath) {
    if (routePath == currentPath) return true;
    return routePath != '/dev' && currentPath.startsWith('$routePath/');
  }

  bool _dropdownRouteMatches(String route, Uri currentUri) {
    final targetUri = Uri.parse(route);
    if (targetUri.path != currentUri.path) return false;

    for (final entry in targetUri.queryParameters.entries) {
      if (currentUri.queryParameters[entry.key] != entry.value) {
        return false;
      }
    }

    return true;
  }
}

class _NavDropdownTile extends StatelessWidget {
  final NavDropdownItem item;
  final Uri currentUri;

  const _NavDropdownTile({required this.item, required this.currentUri});

  /// Dropdown children that show an icon instead of the bullet marker.
  static const Map<String, String> _iconAssets = {
    'awaiting_pi_submission': 'assets/icons/awaiting_pi_submission.png',
    'pi_workflow': 'assets/icons/pi_workflow.png',
  };

  @override
  Widget build(BuildContext context) {
    final isActive = _isActive;
    final iconAsset = _iconAssets[item.id];

    return Container(
      margin: const EdgeInsets.only(bottom: 2),
      decoration: BoxDecoration(
        color: isActive
            ? AppColors.sidebarActiveBlue.withValues(alpha: 0.16)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          context.read<AppStateProvider>().setActiveNavItem(item.id);
          _navigateWithGuard(context, item.route);
          Scaffold.maybeOf(context)?.closeDrawer();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          child: Row(
            children: [
              if (iconAsset != null)
                Image.asset(
                  iconAsset,
                  width: 20,
                  height: 20,
                  errorBuilder: (context, error, stackTrace) => Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppColors.textSecondary,
                      shape: BoxShape.circle,
                    ),
                  ),
                )
              else
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: isActive
                        ? AppColors.sidebarActiveBlue
                        : AppColors.textSecondary,
                    shape: BoxShape.circle,
                  ),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.label,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.tableData.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _isActive {
    final targetUri = Uri.parse(item.route);
    if (targetUri.path != currentUri.path) return false;

    for (final entry in targetUri.queryParameters.entries) {
      if (currentUri.queryParameters[entry.key] != entry.value) {
        return false;
      }
    }

    return true;
  }
}

/// Footer identity block: the signed-in user's name and role, as
/// [AuthStorage] kept them from the /login response (backend2's auth.go
/// returns `name`/`role` beside the token pair). These were hardcoded to
/// 'Joybordhan Sarkar' / 'Merchandiser', so every user saw the same name
/// whoever had actually signed in.
class _ProfileFooter extends StatefulWidget {
  final bool collapsed;

  const _ProfileFooter({required this.collapsed});

  @override
  State<_ProfileFooter> createState() => _ProfileFooterState();
}

class _ProfileFooterState extends State<_ProfileFooter> {
  String? _name;
  String? _role;

  @override
  void initState() {
    super.initState();
    _loadIdentity();
  }

  /// shared_preferences reads are async, so the first frame paints without
  /// the name; the row keeps its height either way, so nothing shifts when
  /// the values arrive.
  Future<void> _loadIdentity() async {
    final name = await AuthStorage.name;
    final role = await AuthStorage.role;
    if (!mounted) return;
    setState(() {
      _name = name;
      _role = role;
    });
  }

  @override
  Widget build(BuildContext context) {
    final collapsed = widget.collapsed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: collapsed
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              const CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.buttonSecondaryBg,
                backgroundImage: AssetImage('assets/images/profile .png'),
              ),
              if (!collapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _name ?? '',
                        style: AppTextStyles.profileName,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        _role ?? '',
                        style: AppTextStyles.profileRole,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                RotatedBox(
                  quarterTurns: 3,
                  child: Image.asset(
                    'assets/icons/arrow.png',
                    width: 16,
                    height: 16,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _confirmLogout(context),
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: 12,
              horizontal: collapsed ? 8 : 12,
            ),
            child: Row(
              mainAxisAlignment: collapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                Image.asset(
                  'assets/icons/logout.png',
                  width: 24,
                  height: 24,
                  color: AppColors.logoutRed,
                ),
                if (!collapsed) ...[
                  const SizedBox(width: 12),
                  Text(
                    'Logout',
                    style: AppTextStyles.navItem.copyWith(
                      color: AppColors.logoutRed,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
