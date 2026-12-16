import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:texora_supplier/portal/supplier_nav_items.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:texora360/providers/app_state_provider.dart';
import 'package:texora360/services/auth_storage.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora360/services/session.dart';
import 'package:texora360/services/table_filter_store.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';

/// Navigates via `context.go()`, first consulting
/// [AppStateProvider.unsavedChangesGuard] if the current page set one.
/// SupplierSidebar taps use `go()`, which replaces the route stack, so a PopScope on
/// the page being left would never run. This function asks first.
///
/// Going to another menu resets every table's column filters, sort and
/// search (TableFilterStore.clearAllTables), as in the ERP sidebar; opening
/// a row and coming Back keeps them, since that doesn't come through here.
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

/// Asks the user to confirm, then goes to the login page.
/// Any unsaved-changes guard the current page set is honoured first.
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
  // The app's one sign-out (revokes the refresh token, clears the session),
  // landing on the supplier login rather than the staff one.
  await Session.signOut(context, webLoginUrl: SupplierPaths.loginAsset);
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
class SupplierSidebar extends StatefulWidget {
  final bool forceExpanded;

  static const double maxWidth = 300.0;

  static const double laptopWidth = 250.0;

  const SupplierSidebar({super.key, this.forceExpanded = false});

  @override
  State<SupplierSidebar> createState() => _SupplierSidebarState();
}

class _SupplierSidebarState extends State<SupplierSidebar> {
  static const double _collapsedWidth = 68.0;

  /// The nav list's scroll position, seeded from (and written back to)
  /// [AppStateProvider.sidebarScrollOffset], so tapping a menu item does not
  /// jump the list back to the top.
  late final AppStateProvider _appState;
  late final ScrollController _navScrollController;

  @override
  void initState() {
    super.initState();
    _appState = context.read<AppStateProvider>();
    _navScrollController = ScrollController(
      initialScrollOffset: _appState.sidebarScrollOffset,
    )..addListener(_saveScrollOffset);
  }

  /// Records the live scroll offset.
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

    // Only the entries the Supplier role's Sidebar Permission switches on
    final permissions = PermissionService.maybeOf(context);
    bool shown(SupplierNavItem item) =>
        permissions == null || permissions.can(item.sidebarCode);
    final topItems = supplierTopNavItems.where(shown).toList();
    final sections = [
      for (final section in supplierNavSections)
        if (section.items.any(shown))
          SupplierNavSection(
            title: section.title,
            items: section.items.where(shown).toList(),
          ),
    ];

    final screenWidth = MediaQuery.sizeOf(context).width;

    final tabletForced = !widget.forceExpanded && screenWidth <= 1200;

    final collapsed = widget.forceExpanded
        ? false
        : (tabletForced || state.sidebarCollapsed);

    final showToggle = !widget.forceExpanded && !tabletForced;

    final isLaptop = screenWidth >= 1024 && screenWidth < 1441;
    final expandedWidth = isLaptop
        ? SupplierSidebar.laptopWidth
        : SupplierSidebar.maxWidth;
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
  final SupplierNavSection section;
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
  final SupplierNavItem item;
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

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final collapsed = widget.collapsed;
    final currentUri = GoRouterState.of(context).uri;

    final isActive = _isItemActive(item, currentUri);
    final hasDropdown = item.hasDropdown || item.dropdownItems.isNotEmpty;
    final dropdownOpen =
        !collapsed && item.dropdownItems.isNotEmpty && (_expanded ?? isActive);
    final highlightTile = isActive && item.dropdownItems.isEmpty;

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

              if (item.route != null) {
                _navigateWithGuard(context, item.route!);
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
                    if (hasDropdown)
                      Image.asset(
                        'assets/icons/arrow.png',
                        width: 16,
                        height: 16,
                        color: highlightTile
                            ? Colors.white
                            : AppColors.buttonBg,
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

  bool _isItemActive(SupplierNavItem item, Uri currentUri) {
    final route = item.route;
    if (route != null && _pathMatches(Uri.parse(route).path, currentUri.path)) {
      return true;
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

  /// True when the menu route is the current page, or a sub-page of it
  /// (for example `/booking-list/BK-1219` keeps "Booking List" active).
  bool _pathMatches(String routePath, String currentPath) {
    return routePath == currentPath || currentPath.startsWith('$routePath/');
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
  final SupplierNavDropdownItem item;
  final Uri currentUri;

  const _NavDropdownTile({required this.item, required this.currentUri});

  @override
  Widget build(BuildContext context) {
    final isActive = _isActive;

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: isActive ? AppColors.tableHeaderBg : Colors.transparent,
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
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
          child: Row(
            children: [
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
                    color: isActive
                        ? AppColors.sidebarActiveBlue
                        : AppColors.textSecondary,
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

/// Footer identity block: the signed-in supplier's picture (tap it for their
/// Supplier Details), name, role and the Logout button.
class _ProfileFooter extends StatefulWidget {
  final bool collapsed;

  const _ProfileFooter({required this.collapsed});

  @override
  State<_ProfileFooter> createState() => _ProfileFooterState();
}

class _ProfileFooterState extends State<_ProfileFooter> {
  String _name = '';
  String _role = 'Supplier';

  @override
  void initState() {
    super.initState();
    _loadIdentity();
  }

  /// Read asynchronously, so the first frame paints without the name; the
  /// row keeps its height either way.
  Future<void> _loadIdentity() async {
    final name = await AuthStorage.name;
    final role = await AuthStorage.role;
    if (!mounted) return;
    setState(() {
      _name = name ?? '';
      if (role != null && role.isNotEmpty) _role = role;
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
              // Opens the supplier's own details (SupplierProfilePage).
              Tooltip(
                message: 'Supplier Details',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () =>
                      _navigateWithGuard(context, SupplierPaths.profile),
                  child: const CircleAvatar(
                    radius: 16,
                    backgroundColor: AppColors.buttonSecondaryBg,
                    backgroundImage: AssetImage('assets/images/profile .png'),
                  ),
                ),
              ),
              if (!collapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _name,
                        style: AppTextStyles.profileName,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        _role,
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
