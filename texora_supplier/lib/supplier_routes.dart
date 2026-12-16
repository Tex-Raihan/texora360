import 'package:flutter/widgets.dart';
// The app's own NoTransitionPage (no_transition_page.dart), as in texora360.
import 'package:go_router/go_router.dart' hide NoTransitionPage;
import 'package:web/web.dart' as web;

import 'package:texora_supplier/auth/supplier_email_verification_page.dart';
import 'package:texora_supplier/auth/supplier_signup_page.dart';
import 'package:texora_supplier/onboarding/commercial_info_page.dart';
import 'package:texora_supplier/onboarding/commercial_information_submitted_page.dart';
import 'package:texora_supplier/onboarding/supplier_application_submitted_page.dart';
import 'package:texora_supplier/onboarding/supplier_general_information_page.dart';
import 'package:texora_supplier/portal/pages/bidding/active_bidding_details_page.dart';
import 'package:texora_supplier/portal/pages/bidding/active_bidding_page.dart';
import 'package:texora_supplier/portal/pages/bidding/bid_details_page.dart';
import 'package:texora_supplier/portal/pages/bidding/opted_out_list_page.dart';
import 'package:texora_supplier/portal/pages/bidding/waiting_for_bidding_page.dart';
import 'package:texora_supplier/portal/pages/coming_soon_page.dart';
import 'package:texora_supplier/no_transition_page.dart';
import 'package:texora_supplier/portal/pages/dashboard/dashboard_page.dart';
import 'package:texora_supplier/portal/pages/profile/supplier_profile_page.dart';
import 'package:texora_supplier/supplier_home.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:texora360/services/auth_storage.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/services/permission_service.dart';
import 'package:texora_supplier/portal/supplier_nav_items.dart';
import 'package:texora_supplier/portal/pages/approve_price_list/approve_price_list_page.dart';
import 'package:texora_supplier/portal/pages/approve_price_list/approve_price_list_details_page.dart';
import 'package:texora_supplier/portal/pages/booking_list/booking_list_page.dart';
import 'package:texora_supplier/portal/pages/booking_list/booking_list_details_page.dart';
import 'package:texora_supplier/portal/pages/pi_submission_list/pi_submission_list_page.dart';
import 'package:texora_supplier/portal/pages/pi_submission_list/pi_status_page.dart';
import 'package:texora_supplier/portal/pages/pi_submission_list/issue_pi_page.dart';
import 'package:texora_supplier/portal/pages/po_list/po_details_page.dart';
import 'package:texora_supplier/portal/pages/po_list/po_list_page.dart';
/// The supplier app: its routes, opening on the landing page.
final GoRouter supplierRouter = GoRouter(
  initialLocation: SupplierPaths.landing,
  routes: supplierRoutes,
  // The bare address, or anything this app doesn't have, goes to the landing.
  redirect: (context, state) =>
      state.uri.path == '/' ? SupplierPaths.landing : null,
  errorBuilder: (context, state) {
    _leaveFor(SupplierPaths.landingAsset);
    return const SizedBox.shrink();
  },
);

/// The supplier app's routes. None are permission-gated: a supplier has no
/// staff role. Sign-up and email verification run before a session exists,
/// so they're also listed in web/index.html's EXEMPT_ROUTES.
final List<RouteBase> supplierRoutes = [
  // The two static HTML pages live in the asset bundle, outside the app.
  GoRoute(
    path: SupplierPaths.login,
    redirect: (context, state) => _leaveFor(SupplierPaths.loginAsset),
  ),
  GoRoute(
    path: SupplierPaths.landing,
    redirect: (context, state) => _leaveFor(SupplierPaths.landingAsset),
  ),
  GoRoute(
    path: SupplierPaths.leaving,
    pageBuilder: (context, state) =>
        NoTransitionPage(child: const ColoredBox(color: Color(0xFFFFFFFF))),
  ),
  // The invite / reset email's link: the password page, with its token.
  GoRoute(
    path: SupplierPaths.setPassword,
    redirect: (context, state) {
      final token = state.uri.queryParameters['token'] ?? '';
      return _leaveFor(
        token.isEmpty
            ? SupplierPaths.passwordAsset
            : '${SupplierPaths.passwordAsset}'
                  '&token=${Uri.encodeQueryComponent(token)}',
      );
    },
  ),
  GoRoute(
    path: SupplierPaths.signup,
    pageBuilder: (context, state) =>
        NoTransitionPage(child: const SupplierSignupPage()),
  ),
  GoRoute(
    path: SupplierPaths.verifyEmail,
    pageBuilder: (context, state) => NoTransitionPage(
      child: SupplierEmailVerificationPage(
        email: state.uri.queryParameters['email'] ?? '',
      ),
    ),
  ),
  GoRoute(
    path: SupplierPaths.generalInformation,
    pageBuilder: (context, state) =>
        NoTransitionPage(child: const SupplierGeneralInformationPage()),
  ),
  GoRoute(
    path: SupplierPaths.commercialInformation,
    pageBuilder: (context, state) =>
        NoTransitionPage(child: const CommercialInfoPage()),
  ),
  GoRoute(
    path: SupplierPaths.applicationSubmitted,
    pageBuilder: (context, state) =>
        NoTransitionPage(child: const SupplierApplicationSubmittedPage()),
  ),
  GoRoute(
    path: SupplierPaths.commercialInformationSubmitted,
    pageBuilder: (context, state) =>
        NoTransitionPage(child: const CommercialInformationSubmittedPage()),
  ),

  // Portal: an approved supplier's pages. Every one is behind _portalOnly.
  // A page behind a sidebar entry passes that entry's navCode (its
  // SupplierNavItem.sidebarCode), so it opens only while the Supplier role
  // shows the entry — see _sidebarGate. A new sidebar page needs its
  // "snav_<id>" row in backend2/internal/rbac/sidebar.go too.
  _portal(
    SupplierPaths.dashboard,
    (state) => const DashboardPage(),
    navCode: 'snav_dashboard',
  ),
  _portal(
    SupplierPaths.waitingForBidding,
    (state) => const WaitingForBiddingPage(),
    navCode: 'snav_waiting_for_bidding',
  ),
  _portal(
    SupplierPaths.approvePriceList,
    (state) => const ApprovePriceList(),
    navCode: 'snav_approve_price_list',
  ),
  // Takes ?id= (bid id) and ?price= (the supplier's price from the list).
  _portal(
    SupplierPaths.approvePriceListDetails,
    (state) => ApprovePriceDetailsPage(
      bidId: state.uri.queryParameters['id'],
      bookingId: state.uri.queryParameters['bookingId'] ?? '',
    ),
    navCode: 'snav_approve_price_list',
  ),
  _portal(
    SupplierPaths.bidDetails,
    (state) => BidDetailsPage(bidId: state.uri.queryParameters['id']),
    navCode: 'snav_waiting_for_bidding',
  ),
  _portal(
    SupplierPaths.optedOutList,
    (state) => const OptedOutListPage(),
    navCode: 'snav_waiting_for_bidding',
  ),
  _portal(
    SupplierPaths.activeBidding,
    (state) => const ActiveBiddingPage(),
    navCode: 'snav_active_bidding',
  ),
  _portal(
    SupplierPaths.activeBiddingDetails,
    (state) => ActiveBiddingDetailsPage(bidId: state.uri.queryParameters['id']),
    navCode: 'snav_active_bidding',
  ),

  _portal(
    SupplierPaths.bookingList,
    (state) => const BookingListPage(),
    navCode: 'snav_booking_list',
  ),

  _portal(
    SupplierPaths.bookingDetails,
    (state) =>
        BookingListDetailsPage(bookingId: state.uri.queryParameters['id']),
    navCode: 'snav_booking_list',
  ),

  _portal(
    SupplierPaths.piSubmission,
    (state) => const PiSubmissionListPage(),
    navCode: 'snav_pi_submission',
  ),
  // Opened from the Action column / row click; same sidebar entry as the list.
  _portal(
    SupplierPaths.issuePi,
    (state) => IssuePiPage(
      key: ValueKey(state.uri),
      bookingId: int.tryParse(state.uri.queryParameters['booking'] ?? ''),
      piId: int.tryParse(state.uri.queryParameters['pi'] ?? ''),
    ),
    navCode: 'snav_pi_submission',
  ),
  _portal(
    SupplierPaths.piStatus,
    (state) => PiStatusPage(
      key: ValueKey(state.uri),
      piId: int.tryParse(state.uri.queryParameters['pi'] ?? ''),
    ),
    navCode: 'snav_pi_submission',
  ),
   _portal(
    SupplierPaths.createBulkPi,
    (state) => const IssuePiPage(),
    navCode: 'snav_pi_submission',
  ),
  _portal(
    SupplierPaths.poList,
    (state) => const PoListPage(),
    navCode: 'snav_po_list',
  ),
  _portal(
    SupplierPaths.poDetails,
    (state) => PoDetailsPage(poNumber: state.uri.queryParameters['id']),
    navCode: 'snav_po_list',
  ),
  _comingSoon(SupplierPaths.lcList, 'LC List', 'snav_lc_list'),
  _comingSoon(
    SupplierPaths.outstandingStatus,
    'Outstanding Status',
    'snav_outstanding_status',
  ),
  _comingSoon(
    SupplierPaths.discrepancyClaim,
    'Discrepancy & Claim',
    'snav_discrepancy_claim',
  ),
  _comingSoon(SupplierPaths.myReports, 'My Reports', 'snav_my_reports'),
  _portal(SupplierPaths.profile, (state) => const SupplierProfilePage()),
];

/// Loads the static [asset] page in place of the app. GoRouter still needs a
/// location to settle on while the browser navigates away: a blank one, so no
/// other page (the sign-up form, before) flashes up on the way.
String _leaveFor(String asset) {
  web.window.location.replace(asset);
  return SupplierPaths.leaving;
}

/// A portal page, open only to a signed-in supplier (see [_portalOnly]) —
/// and, with [navCode], only while its sidebar entry is shown (see
/// [_sidebarGate]).
GoRoute _portal(
  String path,
  Widget Function(GoRouterState state) page, {
  String? navCode,
}) => GoRoute(
  path: path,
  redirect: (context, state) async {
    // Read before any await: the context isn't used after one.
    final permissions = PermissionService.maybeOf(context, listen: false);
    final away = await _portalOnly(context, state);
    if (away != null || navCode == null) return away;
    return _sidebarGate(permissions, navCode);
  },
  pageBuilder: (context, state) => NoTransitionPage(child: page(state)),
);

/// A portal menu entry whose page isn't built yet.
GoRoute _comingSoon(String path, String title, String navCode) =>
    _portal(path, (state) => ComingSoonPage(title: title), navCode: navCode);

/// Keeps a page whose sidebar entry the Supplier role hides (Role Permission
/// → Supplier → Sidebar Permission) from opening by URL or link: it goes to
/// the first entry still shown, or Supplier Details when none is. Waits for
/// the role's codes when the app has only just opened. Without a
/// PermissionService (a widget test) every page opens.
Future<String?> _sidebarGate(
  PermissionService? permissions,
  String navCode,
) async {
  if (permissions == null) return null;
  if (!permissions.ready) await permissions.refresh();
  if (permissions.can(navCode)) return null;
  for (final item in supplierAllNavItems) {
    if (item.route != null && permissions.can(item.sidebarCode)) {
      return item.route;
    }
  }
  return SupplierPaths.profile;
}

/// Set once the signed-in supplier is seen approved, so moving between portal
/// pages doesn't ask again. A new session reloads the app, which resets it.
bool _approvedThisSession = false;

/// For tests: forget that the supplier was seen approved.
@visibleForTesting
void resetPortalApproval() => _approvedThisSession = false;

/// Keeps the portal to approved suppliers:
/// - no session, or a staff account (which belongs in the texora360 app,
///   not this one): the supplier login;
/// - a supplier not yet approved by the CEO — internal or external: its
///   application step instead (supplierHomeFor).
///
/// backend2 enforces the same on every /supplier-portal call (403
/// not_approved); this just avoids showing the wrong shell. If its status
/// can't be read, the page loads and the API has the last word.
Future<String?> _portalOnly(BuildContext context, GoRouterState state) async {
  final role = await AuthStorage.isSignedIn
      ? (await AuthStorage.role)?.trim().toLowerCase()
      : null;
  if (role != 'supplier') {
    // Remembered for the login page, which opens it after sign-in.
    try {
      web.window.sessionStorage.setItem(_returnToKey, state.uri.toString());
    } catch (_) {
      // Storage blocked: sign-in lands on the dashboard instead.
    }
    return _leaveFor(SupplierPaths.loginAsset);
  }
  if (_approvedThisSession) return null;
  final api = portalApiFactory();
  try {
    final me = await api.fetchMySupplier();
    final home = supplierHomeFor(me);
    if (home == SupplierPaths.dashboard) {
      _approvedThisSession = true;
      return null;
    }
    return home;
  } catch (_) {
    return null;
  } finally {
    api.close();
  }
}

/// The sessionStorage key of the portal page a signed-out visitor was opening
/// (a bid invitation email's link, say); lib/auth/supplier_login.html opens
/// it after sign-in. Keep in step with that page and web/index.html.
const _returnToKey = 'supplier_return_to';

/// The API client the portal guard reads the supplier with (a test swaps it).
FetchApi Function() portalApiFactory = FetchApi.new;
