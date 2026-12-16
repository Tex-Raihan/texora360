import 'package:texora_supplier/supplier_paths.dart';

/// A single sidebar navigation entry.
class SupplierNavItem {
  final String id;
  final String label;
  final String iconAsset;
  final bool hasDropdown;
  final String? route;
  final List<String> activeRouteAliases;
  final List<SupplierNavDropdownItem> dropdownItems;
  final String? viewCode;

  const SupplierNavItem({
    required this.id,
    required this.label,
    required this.iconAsset,
    this.hasDropdown = false,
    this.route,
    this.activeRouteAliases = const [],
    this.dropdownItems = const [],
    this.viewCode,
  });

String get sidebarCode => 'snav_$id';
}

/// A child entry rendered inside a sidebar dropdown.
class SupplierNavDropdownItem {
  final String id;
  final String label;
  final String route;

  const SupplierNavDropdownItem({
    required this.id,
    required this.label,
    required this.route,
  });
}

/// A titled group of [SupplierNavItem]s, rendered under a section header.
class SupplierNavSection {
  final String title;
  final List<SupplierNavItem> items;

  const SupplierNavSection({required this.title, required this.items});
}

/// Items shown at the top, with no section title.
final List<SupplierNavItem> supplierTopNavItems = [
  const SupplierNavItem(
    id: 'dashboard',
    label: 'Dashboard',
    iconAsset: 'assets/icons/dashboard.png',
    route: SupplierPaths.dashboard,
  ),
];

final List<SupplierNavSection> supplierNavSections = [
  const SupplierNavSection(
    title: 'BIDDING ITEM LIST',
    items: [
      SupplierNavItem(
        id: 'waiting_for_bidding',
        label: 'Waiting for Bidding',
        iconAsset: 'assets/icons/waiting_for_bidding.png',
        route: SupplierPaths.waitingForBidding,
      ),
      SupplierNavItem(
        id: 'active_bidding',
        label: 'Active Bidding',
        iconAsset: 'assets/icons/active_bidding.png',
        route: SupplierPaths.activeBidding,
      ),
       SupplierNavItem(
        id: 'approve_price_list',
        label: 'Approve Price List',
        iconAsset: 'assets/icons/approve_price_list.png',
        route: SupplierPaths.approvePriceList,
      ),
    ],
  ),
  const SupplierNavSection(
    title: 'COMMERCIAL',
    items: [
      SupplierNavItem(
        id: 'booking_list',
        label: 'Order List',
        iconAsset: 'assets/icons/booking_list.png',
        route: SupplierPaths.bookingList,
      ),
      SupplierNavItem(
        id: 'pi_submission',
        label: 'PI Submission',
        iconAsset: 'assets/icons/pl_submission.png',
        route: SupplierPaths.piSubmission,
      ),
      SupplierNavItem(
        id: 'po_list',
        label: 'PO list',
        iconAsset: 'assets/icons/po_list.png',
        route: SupplierPaths.poList,
      ),
      SupplierNavItem(
        id: 'lc_list',
        label: 'LC List',
        iconAsset: 'assets/icons/lc_list.png',
        route: SupplierPaths.lcList,
      ),
      SupplierNavItem(
        id: 'outstanding_status',
        label: 'Outstanding Status',
        iconAsset: 'assets/icons/outstanding_status.png',
        route: SupplierPaths.outstandingStatus,
      ),
      SupplierNavItem(
        id: 'discrepancy_claim',
        label: 'Discrepancy & Claim',
        iconAsset: 'assets/icons/discrepancy_claim.png',
        route: SupplierPaths.discrepancyClaim,
      ),
    ],
  ),
  const SupplierNavSection(
    title: 'REPORTS & ANALYTICS',
    items: [
      SupplierNavItem(
        id: 'my_reports',
        label: 'My Reports',
        iconAsset: 'assets/icons/my_reports.png',
        route: SupplierPaths.myReports,
      ),
    ],
  ),
];

/// Every sidebar entry, top items first, in the order the sidebar shows them.
List<SupplierNavItem> get supplierAllNavItems => [
  ...supplierTopNavItems,
  for (final section in supplierNavSections) ...section.items,
];
