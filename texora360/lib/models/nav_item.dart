import '../model/permission/permission_codes.dart';

/// A single sidebar navigation entry.
class NavItem {
  final String id;
  final String label;
  final String iconAsset;
  final bool hasDropdown;
  final String? route;
  final List<String> activeRouteAliases;
  final List<NavDropdownItem> dropdownItems;

  /// The role permission needed to open [route] (see PermissionService);
  /// the sidebar hides the entry without it. Null = open to every role.
  final String? viewCode;

  /// Other codes any one of which also shows the entry.
  final List<String> orViewCodes;

  const NavItem({
    required this.id,
    required this.label,
    required this.iconAsset,
    this.hasDropdown = false,
    this.route,
    this.activeRouteAliases = const [],
    this.dropdownItems = const [],
    this.viewCode,
    this.orViewCodes = const [],
  });

  String get sidebarCode =>
      'nav_${id.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}';
}

/// A child entry rendered inside a sidebar dropdown.
class NavDropdownItem {
  final String id;
  final String label;
  final String route;

  const NavDropdownItem({
    required this.id,
    required this.label,
    required this.route,
  });
}

/// A titled group of [NavItem]s, rendered under a section header.
class NavSection {
  final String title;
  final List<NavItem> items;

  const NavSection({required this.title, required this.items});
}

const List<NavDropdownItem> widgetCatalogNavItems = [
  NavDropdownItem(
    id: 'buttons',
    label: 'Buttons',
    route: '/dev/widgets-view?section=buttons',
  ),
  NavDropdownItem(
    id: 'page-header-actions',
    label: 'Page header actions',
    route: '/dev/widgets-view?section=page-header-actions',
  ),
  NavDropdownItem(
    id: 'search-widget',
    label: 'Search widget',
    route: '/dev/widgets-view?section=search-widget',
  ),
  NavDropdownItem(
    id: 'header-title-breadcrumb',
    label: 'Header title & breadcrumb',
    route: '/dev/widgets-view?section=header-title-breadcrumb',
  ),
  NavDropdownItem(
    id: 'stat-card',
    label: 'Stat card',
    route: '/dev/widgets-view?section=stat-card',
  ),
  NavDropdownItem(
    id: 'trim-card-tiles',
    label: 'Trim card tiles',
    route: '/dev/widgets-view?section=trim-card-tiles',
  ),
  NavDropdownItem(
    id: 'filter-dropdown',
    label: 'Filter dropdown',
    route: '/dev/widgets-view?section=filter-dropdown',
  ),
  NavDropdownItem(
    id: 'capacity-board-controls',
    label: 'Capacity board controls',
    route: '/dev/widgets-view?section=capacity-board-controls',
  ),
  NavDropdownItem(
    id: 'column-filter',
    label: 'Column filter',
    route: '/dev/widgets-view?section=column-filter',
  ),
  NavDropdownItem(
    id: 'row-action-menu',
    label: 'Row action menu',
    route: '/dev/widgets-view?section=row-action-menu',
  ),
  NavDropdownItem(
    id: 'form-fields',
    label: 'Form fields',
    route: '/dev/widgets-view?section=form-fields',
  ),
  NavDropdownItem(
    id: 'file-upload',
    label: 'File upload',
    route: '/dev/widgets-view?section=file-upload',
  ),
  NavDropdownItem(
    id: 'pagination',
    label: 'Pagination',
    route: '/dev/widgets-view?section=pagination',
  ),
  NavDropdownItem(
    id: 'forecast-table',
    label: 'Forecast table',
    route: '/dev/widgets-view?section=forecast-table',
  ),
  NavDropdownItem(
    id: 'projection-table',
    label: 'Projection table',
    route: '/dev/widgets-view?section=projection-table',
  ),
  NavDropdownItem(
    id: 'universal-table-order-book',
    label: 'Universal table',
    route: '/dev/widgets-view?section=universal-table-order-book',
  ),
  NavDropdownItem(
    id: 'cost-sheet-table',
    label: 'Cost sheet table',
    route: '/dev/widgets-view?section=cost-sheet-table',
  ),
  NavDropdownItem(
    id: 'tna-table',
    label: 'T&A table',
    route: '/dev/widgets-view?section=tna-table',
  ),
  NavDropdownItem(
    id: 'price-quotation-table',
    label: 'Price quotation table',
    route: '/dev/widgets-view?section=price-quotation-table',
  ),
  NavDropdownItem(
    id: 'price-quotation-approval-table',
    label: 'Price quotation approval table',
    route: '/dev/widgets-view?section=price-quotation-approval-table',
  ),
  NavDropdownItem(
    id: 'production-costing-table',
    label: 'Production costing table',
    route: '/dev/widgets-view?section=production-costing-table',
  ),
  NavDropdownItem(
    id: 'learning-efficiency-table',
    label: 'Learning efficiency table',
    route: '/dev/widgets-view?section=learning-efficiency-table',
  ),
  NavDropdownItem(
    id: 'assemble-efficiency-popup-table',
    label: 'Assemble efficiency popup table',
    route: '/dev/widgets-view?section=assemble-efficiency-popup-table',
  ),
  NavDropdownItem(
    id: 'add-po-section',
    label: 'Add PO section',
    route: '/dev/widgets-view?section=add-po-section',
  ),
  NavDropdownItem(
    id: 'monthly-status-table',
    label: 'Monthly status table',
    route: '/dev/widgets-view?section=monthly-status-table',
  ),
  NavDropdownItem(
    id: 'dashboard-charts',
    label: 'Dashboard Charts',
    route: '/dev/widgets-view?section=dashboard-charts',
  ),
  NavDropdownItem(
    id: 'quarterly-capacity-trend',
    label: 'Quarterly Capacity Trend',
    route: '/dev/widgets-view?section=quarterly-capacity-trend',
  ),
  NavDropdownItem(
    id: 'capacity-summary-monthly',
    label: 'Capacity Summary (Monthly)',
    route: '/dev/widgets-view?section=capacity-summary-monthly',
  ),
  NavDropdownItem(
    id: 'capacity-summary-next-6-months',
    label: 'Capacity Summary (Next 6 Months)',
    route: '/dev/widgets-view?section=capacity-summary-next-6-months',
  ),
  NavDropdownItem(
    id: 'performance-overview-ytd',
    label: 'Performance Overview (YTD)',
    route: '/dev/widgets-view?section=performance-overview-ytd',
  ),
  NavDropdownItem(
    id: 'custom-date-selector-popup',
    label: 'Custom Date Selector (Popup)',
    route: '/dev/widgets-view?section=custom-date-selector-popup',
  ),
  NavDropdownItem(
    id: 'add-table-rows-dialog',
    label: 'Add table rows dialog',
    route: '/dev/widgets-view?section=add-table-rows-dialog',
  ),
  NavDropdownItem(
    id: 'assign-users-dialog',
    label: 'Assign users dialog',
    route: '/dev/widgets-view?section=assign-users-dialog',
  ),
  NavDropdownItem(
    id: 'challan-records-dialog',
    label: 'Challan records dialog',
    route: '/dev/widgets-view?section=challan-records-dialog',
  ),
  NavDropdownItem(
    id: 'item-detail-comments-dialog',
    label: 'Item detail + comments dialog',
    route: '/dev/widgets-view?section=item-detail-comments-dialog',
  ),
  NavDropdownItem(
    id: 'tna-details-table',
    label: 'T&A details table',
    route: '/dev/widgets-view?section=tna-details-table',
  ),
  NavDropdownItem(
    id: 'details-card',
    label: 'Details card',
    route: '/dev/widgets-view?section=details-card',
  ),
  NavDropdownItem(
    id: 'costing-activity-timeline',
    label: 'Costing activity timeline',
    route: '/dev/widgets-view?section=costing-activity-timeline',
  ),
  NavDropdownItem(
    id: 'collapsible-card',
    label: 'Collapsible card',
    route: '/dev/widgets-view?section=collapsible-card',
  ),
];

/// Static sidebar navigation structure matching the mockup.
final List<NavItem> topLevelNavItems = [
  const NavItem(
    id: 'all_widget',
    label: 'All Widget',
    iconAsset: 'assets/icons/sidebar.png',
    route: '/dev/widgets-view',
    activeRouteAliases: ['/dev'],
    dropdownItems: widgetCatalogNavItems,
  ),
  const NavItem(
    id: 'dashboard',
    label: 'Dashboard',
    iconAsset: 'assets/icons/dashboard.png',
    route: '/dev/dashboard',
    viewCode: PermissionCodes.dashViewPage,
  ),
  const NavItem(
    id: 'procurement_dashboard',
    label: 'Procurement Dashboard',
    iconAsset: 'assets/icons/dashboard.png',
    route: '/dev/procurement-dashboard',
  ),
];

final List<NavSection> navSections = [
  const NavSection(
    title: 'SALES & ORDER',
    items: [
      NavItem(
        id: 'order_book',
        label: 'Order Book',
        iconAsset: 'assets/icons/order_book.png',
        route: '/dev/order-book',
        viewCode: PermissionCodes.obViewList,
      ),
      NavItem(
        id: 'po_approvals',
        label: 'PO Approvals',
        iconAsset: 'assets/icons/pending_approvals.png',
        route: '/dev/order-book/po-approvals',
        viewCode: PermissionCodes.poAuditApprove,
        orViewCodes: [PermissionCodes.poCeoApprove],
      ),
      NavItem(
        id: 'order_projection',
        label: 'Order Projection',
        iconAsset: 'assets/icons/order_forecast.png',
        route: '/dev/order-projection',
        viewCode: PermissionCodes.opViewList,
      ),
      NavItem(
        id: 'capacity_board',
        label: 'Capacity Board',
        iconAsset: 'assets/icons/capacity_board.png',
        route: '/dev/capacity-board',
        // No viewCode: every role sees the Capacity Board.
      ),
      NavItem(
        id: 'tna',
        label: 'T&A',
        iconAsset: 'assets/icons/tna.png',
        route: '/dev/tna',
        viewCode: PermissionCodes.tnaViewList,
      ),
    ],
  ),
  const NavSection(
    title: 'COSTING & PRICING',
    items: [
      NavItem(
        id: 'cost_sheet',
        label: 'Cost sheet',
        iconAsset: 'assets/icons/cost_sheet.png',
        route: '/dev/cost-sheet',
        viewCode: PermissionCodes.csViewList,
      ),
      NavItem(
        id: 'requisition_sample',
        label: 'Requisition Sample',
        iconAsset: 'assets/icons/requesation_sample.png',
      ),
      NavItem(
        id: 'pending_mat_info',
        label: 'Pending Mat. Info',
        iconAsset: 'assets/icons/pending_mat_info.png',
        route: '/dev/merchandiser/pending-mat-info',
        activeRouteAliases: ['/dev/merchandiser/pending-mat-info/query'],
      ),
      NavItem(
        id: 'price_approvals',
        label: 'Price Approvals',
        iconAsset: 'assets/icons/price_approvals.png',
        route: '/dev/price-quotation-approval',
        viewCode: PermissionCodes.paViewList,
      ),
      NavItem(
        id: 'efficiency',
        label: 'Efficiency',
        iconAsset: 'assets/icons/reports.png',
        route: '/dev/efficiency',
        viewCode: PermissionCodes.effViewReport,
      ),
    ],
  ),
  const NavSection(
    title: 'PROCUREMENT & MATERIALS',
    items: [
      NavItem(
        id: 'materials_booking',
        label: 'Materials Booking',
        iconAsset: 'assets/icons/materials_booking.png',
        route: '/dev/materials-booking',
        activeRouteAliases: [
          '/dev/materials-booking/create',
          '/dev/materials-booking/bulk-create',
        ],
      ),
      NavItem(
        id: 'mat_inventory',
        label: 'Mat. Inventory',
        iconAsset: 'assets/icons/mat_inventory.png',
        route: '/dev/mat-inventory',
      ),
    ],
  ),
  const NavSection(
    title: 'COMMERCIAL MANAGEMENT',
    items: [
      NavItem(
        id: 'pi_management',
        label: 'PI Management',
        iconAsset: 'assets/icons/pi_management.png',
        hasDropdown: true,
        activeRouteAliases: ['/dev/pi-management/add'],
        dropdownItems: [
          NavDropdownItem(
            id: 'awaiting_pi_submission',
            label: 'Awaiting PI Submission',
            route: '/dev/pi-management/awaiting-submission',
          ),
          NavDropdownItem(
            id: 'pi_workflow',
            label: 'PI Workflow',
            route: '/dev/pi-management',
          ),
        ],
      ),
      NavItem(
        id: 'pi_approvals',
        label: 'PI Approvals',
        iconAsset: 'assets/icons/pending_approvals.png',
        route: '/dev/pi-approvals',
        viewCode: PermissionCodes.piAuditApprove,
        orViewCodes: [PermissionCodes.piCeoApprove],
      ),
      NavItem(
        id: 'po_management',
        label: 'PO Management',
        iconAsset: 'assets/icons/po_management.png',
        hasDropdown: true,
      ),
      NavItem(
        id: 'payment_manager',
        label: 'Payment Manager',
        iconAsset: 'assets/icons/payment_manager.png',
        hasDropdown: true,
      ),
    ],
  ),
  const NavSection(
    title: 'PRODUCTION PLANNING',
    items: [
      NavItem(
        id: 'line_planning_board',
        label: 'Line Planning Board',
        iconAsset: 'assets/icons/line_planning_board.png',
      ),
    ],
  ),
  const NavSection(
    title: 'REPORTS & ANALYTICS',
    items: [
      NavItem(
        id: 'reports',
        label: 'Reports',
        iconAsset: 'assets/icons/reports.png',
        hasDropdown: true,
      ),
      NavItem(
        id: 'production_file_prepare',
        label: 'Production File Prepare',
        iconAsset: 'assets/icons/production_file_prepare.png',
      ),
    ],
  ),
  const NavSection(
    title: 'MATERIALS MASTER',
    items: [
      NavItem(
        id: 'sap_data',
        label: 'MM List',
        iconAsset: 'assets/icons/mat_inventory.png',
        route: '/dev/sap/data',
        viewCode: PermissionCodes.sapViewData,
      ),
      NavItem(
        id: 'sap_material_requests',
        label: 'Material Requests',
        iconAsset: 'assets/icons/materials_booking.png',
        route: '/dev/sap/material-requests',
        viewCode: PermissionCodes.sapViewRequest,
      ),
    ],
  ),
  const NavSection(
    title: 'BUYER MANAGEMENT',
    items: [
      NavItem(
        id: 'buyer_list',
        label: 'Buyer List',
        iconAsset: 'assets/icons/buyer_list.png',
        route: '/dev/buyer-list',
        viewCode: PermissionCodes.byViewList,
      ),
      NavItem(
        id: 'factory_list',
        label: 'Factory List',
        iconAsset: 'assets/icons/buyer_list.png',
        route: '/dev/factory-list',
        viewCode: PermissionCodes.facViewList,
      ),
      NavItem(
        id: 'factory_configuration',
        label: 'Factory Configuration',
        iconAsset: 'assets/icons/buyer_list.png',
        route: '/dev/factory-configuration',
        viewCode: PermissionCodes.facViewConfig,
      ),
    ],
  ),

  // SOURCING MANAGEMENT
  const NavSection(
    title: 'SOURCING MANAGEMENT',
    items: [
      NavItem(
        id: 'uns_pool',
        label: 'USN Pool',
        iconAsset: 'assets/icons/UNS Pool.png',
        route: '/dev/uns-pool',
        viewCode: PermissionCodes.srcViewPool,
      ),
      NavItem(
        id: 'items_groups',
        label: "Item's Groups",
        iconAsset: 'assets/icons/price_quot_market_list.png',
        route: '/dev/items-groups',
        viewCode: PermissionCodes.srcViewGroup,
      ),
      NavItem(
        id: 'waiting_price_bidding',
        label: 'Waiting Price Bidding',
        iconAsset: 'assets/icons/waiting_price.png',
        route: '/dev/waiting-price-bidding',
      ),

      // NavItem(
      //   id: 'price_quotation_maker_list',
      //   label: 'Price Quotation Maker List',
      //   iconAsset: 'assets/icons/price_quot_market_list.png',
      //   route: '/dev/price-quotation-maker-list',
      // ),
      // NavItem(
      //   id: 'live_bid_list',
      //   label: 'LIVE Bid List',
      //   iconAsset: 'assets/icons/live_bid.png',
      //   route: '/dev/live-bid-list',
      // ),
      NavItem(
        id: 'active_bids_list',
        label: 'Active Bids List',
        iconAsset: 'assets/icons/live_bid.png',
        route: '/dev/active-bids-list',
      ),
      // NavItem(
      //   id: 'complete_bid_list',
      //   label: 'Complete Bid List',
      //   iconAsset: 'assets/icons/complete_bid.png',
      //   route: '/dev/complete-bid-list',
      // ),
      NavItem(
        id: 'Schedule Bid List',
        label: 'Schedule Bid List',
        iconAsset:
            'assets/icons/schedule_bid_list.png', // TODO: add this icon asset
        route: '/dev/schedule-bid-list',
      ),
      NavItem(
        id: 'pending_approvals',
        label: 'Pending Approvals',
        iconAsset: 'assets/icons/pending_approvals.png',
        route: '/dev/pending-approvals',
      ),
      //  NavItem(
      //    id: 'approved_quotation_list',
      //   label: 'Approved Quotation List',
      //    iconAsset: 'assets/icons/approved_quot_list.png',
      //   route: '/dev/approved-quotation-list',
      //  ),
      NavItem(
        id: 'awarded_list',
        label: 'Awarded List',
        iconAsset: 'assets/icons/awarded_list.png',
        route: '/dev/awarded-list',
      ),
      NavItem(
        id: 'suppliers_list',
        label: 'Suppliers List',
        iconAsset: 'assets/icons/supplier_list.png',
        route: '/dev/suppliers-list',
      ),
    ],
  ),

  // CEO DASHBOARD
  const NavSection(
    title: 'CEO DASHBOARD',
    items: [
      NavItem(
        id: 'ceo_cost_sheet',
        label: 'Cost Sheet',
        iconAsset: 'assets/icons/cost_sheet.png',
        route: '/dev/ceo-cost-sheet/pending',
        activeRouteAliases: ['/dev/ceo-cost-sheet'],
      ),
      NavItem(
        id: 'ceo_price_approvals',
        label: 'Price Approvals',
        iconAsset: 'assets/icons/price_approvals.png',
        route: '/dev/ceo-price-approvals',
      ),
    ],
  ),

  // CONSUMPTION CONTROL
  const NavSection(
    title: 'CONSUMPTION CONTROL',
    items: [
      NavItem(
        id: 'cad_dashboard',
        label: 'CAD Dashboard',
        iconAsset: 'assets/icons/dashboard.png',
        route: '/dev/consumption-control/cad-dashboard',
      ),
      NavItem(
        id: 'fabric_review',
        label: 'Fabric Review',
        iconAsset: 'assets/icons/fabric_review.png',
        route: '/dev/consumption-control/fabric-review',
      ),
      NavItem(
        id: 'trims_and_others',
        label: 'Trims And Others',
        iconAsset: 'assets/icons/trims_and_others.png',
        route: '/dev/consumption-control/trims-and-others',
      ),
      NavItem(
        id: 'kpi_scorecard',
        label: 'KPI Scorecard',
        iconAsset: 'assets/icons/reports.png',
        route: '/dev/consumption-control/kpi-scorecard',
      ),
      // Head of CAD: which buyers' cost sheets each CAD user works on.
      NavItem(
        id: 'cad_buyer_assignment',
        label: 'CAD Buyer Assignment',
        iconAsset: 'assets/icons/task_allocation_process.png',
        route: '/dev/consumption-control/cad-buyer-assignment',
        viewCode: PermissionCodes.csAssignCadBuyer,
      ),
    ],
  ),

  // INDUSTRIAL ENGINEERING
  const NavSection(
    title: 'INDUSTRIAL ENGINEERING',
    items: [
      NavItem(
        id: 'costing_review',
        label: 'Costing Review',
        iconAsset: 'assets/icons/costing_review.png',
        route: '/dev/costing-review/pending',
        activeRouteAliases: ['/dev/costing-review'],
      ),
    ],
  ),

  // Settings
  const NavSection(
    title: 'SETTINGS',
    items: [
      NavItem(
        id: 'task_allocation_process',
        label: 'Task Allocation Process',
        iconAsset: 'assets/icons/task_allocation_process.png',
      ),
      NavItem(
        id: 'role_permission',
        label: 'Role Permission',
        iconAsset: 'assets/icons/task_allocation_process.png',
        route: '/dev/role-permission',
        viewCode: PermissionCodes.sysViewRole,
      ),
      // Access groups (GID): which buyers each group of users sees.
      NavItem(
        id: 'buyer_groups',
        label: 'Access Groups',
        iconAsset: 'assets/icons/task_allocation_process.png',
        route: '/dev/role-permission/access-groups',
        viewCode: PermissionCodes.sysManageBuyerGroup,
      ),
    ],
  ),
];

/// Every sidebar entry, grouped as the sidebar shows them: the top entries
/// under "MAIN", then each [navSections] group. The Add / Edit Role page's
/// "Sidebar Permission" card lists these.
List<NavSection> get sidebarGroups => [
  NavSection(title: 'MAIN', items: topLevelNavItems),
  ...navSections,
];

/// [NavItem.sidebarCode] of every sidebar entry — all of them on shows the
/// whole sidebar.
List<String> get allSidebarCodes => [
  for (final group in sidebarGroups)
    for (final item in group.items) item.sidebarCode,
];

/// Whether the sidebar shows [item] to a role, [can] answering whether the
/// role holds a permission code: its Sidebar Permission code is on and it
/// may open the page ([NavItem.viewCode] / [NavItem.orViewCodes]).
bool navItemVisible(NavItem item, bool Function(String code) can) =>
    can(item.sidebarCode) &&
    (item.viewCode == null || can(item.viewCode!) || item.orViewCodes.any(can));

/// The page a role starts on: the first entry of its sidebar, in sidebar
/// order (Dashboard first), that it can see and that opens a page — so a
/// role without the Dashboard lands on the next page it may open instead
/// of a "no permission" popup. Null when it may open none. All Widget
/// (the developer catalog) and placeholder entries with no page yet are
/// skipped.
String? firstAllowedRoute(bool Function(String code) can) {
  final items = [
    for (final item in topLevelNavItems)
      if (item.id != 'all_widget') item,
    for (final section in navSections) ...section.items,
  ];
  for (final item in items) {
    if (!navItemVisible(item, can)) continue;
    final route =
        item.route ??
        (item.dropdownItems.isEmpty ? null : item.dropdownItems.first.route);
    if (route != null) return route;
  }
  return null;
}
