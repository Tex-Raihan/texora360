/// Every route and static page of the supplier app in one place, so pages
/// link to each other through these names instead of string literals.
/// Routes are registered in supplier_routes.dart; the two `.html` pages are
/// Flutter web assets (pubspec.yaml) served outside the app.
///
/// The two HTML pages (auth/supplier_login.html, landing/
/// supplier_landing_page.html) can't import this file, so their links to
/// these routes are written out by hand — keep them in step.
abstract final class SupplierPaths {
  // Before a session exists (exempt in web/index.html's session gate).
  static const login = '/supplier/login';
  static const landing = '/supplier/landing';
  static const signup = '/supplier/signup';
  static const verifyEmail = '/supplier/verify-email';

  /// A blank screen shown for the moment the browser takes to open one of the
  /// static HTML pages below (supplier_routes.dart, _leaveFor).
  static const leaving = '/supplier/leaving';

  // Onboarding: the signed-in supplier's own application.
  static const generalInformation = '/supplier/general-information';
  static const commercialInformation = '/supplier/commercial-information';
  static const applicationSubmitted = '/supplier/application-submitted';
  static const commercialInformationSubmitted =
      '/supplier/commercial-information-submitted';

  // Portal: an approved supplier's pages (portal/; mock data for now).
  static const dashboard = '/supplier/dashboard';
  static const waitingForBidding = '/supplier/waiting-for-bidding';
  static const approvePriceList = '/supplier/approve-price-list';
  static const approvePriceListDetails = '/supplier/approve-price-list/details';

  /// Takes `?id=` (the bid id).
  static const bidDetails = '/supplier/waiting-for-bidding/details';
  static const optedOutList = '/supplier/waiting-for-bidding/opted-out';
  static const activeBidding = '/supplier/active-bidding';

  /// Takes `?id=` (the bid id).
  static const activeBiddingDetails = '/supplier/active-bidding/details';
  static const bookingList = '/supplier/booking-list';
  /// Takes `?id=` (the booking id).
  static const bookingDetails = '/supplier/booking-list/details';
  static const piSubmission = '/supplier/pi-submission';
  static const createBulkPi = '/supplier/pi-submission/create-bulk';
  static const String issuePi = '/pi-submission-list/issue-pi';
static const String piStatus = '/pi-submission-list/pi-status';
  static const poList = '/supplier/po-list';

  /// Takes `?id=` (the PO number).
  static const poDetails = '/supplier/po-list/details';
  static const lcList = '/supplier/lc-list';
  static const outstandingStatus = '/supplier/outstanding-status';
  static const discrepancyClaim = '/supplier/discrepancy-claim';
  static const myReports = '/supplier/my-reports';

  /// The signed-in supplier's own details (the sidebar's profile picture).
  static const profile = '/supplier/profile';

  // Static pages served from Flutter's asset bundle. Bump ?v= when the file
  // changes so browsers don't keep a cached copy.
  static const loginAsset = 'assets/lib/auth/supplier_login.html?v=9';

  /// "Set your password" (with `?token=`, from an invite or a reset email)
  /// or "Forgot password" (without one): the static page lib/auth/
  /// supplier_password.html. The emailed link opens [setPassword], which
  /// hands over to it with the token.
  static const setPassword = '/supplier/set-password';
  static const passwordAsset = 'assets/lib/auth/supplier_password.html?v=1';
  static const landingAsset =
      'assets/lib/landing/supplier_landing_page.html?v=12';
}
