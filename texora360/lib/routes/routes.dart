import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';
import 'package:texora360/pages/dev/bidding/active_bid/single_group_bid_page.dart';
import 'package:texora360/pages/dev/bidding/active_bid/multi_bid_page.dart';
import 'dart:async';
import 'package:texora360/services/auth_storage.dart';
// import 'package:texora360/services/auth_storage.dart'; // AUTH DISABLED
import 'package:texora360/pages/dev/Buyer_list/buyer_details_page.dart';
import 'package:texora360/pages/dev/Buyer_list/buyer_list_page.dart';
import 'package:texora360/pages/dev/Company_list/company_list_page.dart';
import 'package:texora360/pages/dev/Company_list/factory_configuration_page.dart';
import 'package:texora360/pages/dev/Company_list/factory_configuration_details_page.dart';
import 'package:texora360/pages/dev/Company_list/add_factory_configuration_page.dart';
import 'package:texora360/pages/dev/cost_sheet/cost_details_page.dart';
import 'package:texora360/pages/dev/cost_sheet/costsheet_list_page.dart';
import 'package:texora360/pages/dev/cost_sheet/feasibility_page.dart';
import 'package:texora360/pages/dev/cost_sheet/order_breakdown_page.dart';
import 'package:texora360/pages/dev/cost_sheet/cost_sheet_tna_page.dart';
import 'package:texora360/pages/dev/cost_sheet/trim_card_page.dart';
import 'package:texora360/pages/dev/efficiency/efficiency_page.dart';
import 'package:texora360/pages/dev/login/login_page.dart';
import 'package:texora360/pages/dev/Buyer_list/add_buyer_page.dart';
import 'package:texora360/pages/dev/order_book/add_po/add_po_page.dart';
import 'package:texora360/pages/dev/order_book/draft_list/draft_list_page.dart';
import 'package:texora360/pages/dev/order_book/order_book_details_page.dart';
import 'package:texora360/model/po_order_book/po_order_book_summary_model.dart';
import 'package:texora360/pages/dev/order_projection/dropped_orders/dropped_orders_page.dart';
import 'package:texora360/pages/dev/order_projection/projection_history/projection_history_page.dart';
import 'package:texora360/pages/dev/order_book/add_orders/convert_costing_page.dart';
import 'package:texora360/pages/dev/order_book/add_orders/new_order_page.dart';
import 'package:texora360/pages/dev/order_book/add_orders/repeat_order_page.dart';
import 'package:texora360/pages/dev/order_book/order_book_page.dart';
import '../pages/dev/order_book/po_approvals_page.dart';
import 'package:texora360/pages/dev/order_projection/order_projection_page.dart';
import 'package:texora360/pages/dev/bidding/live_biding/live_bid_page.dart';
import 'package:texora360/pages/dev/bidding/live_biding/active_bid_page.dart';
import 'package:texora360/pages/dev/bidding/active_bid/active_bids_list_page.dart';
import 'package:texora360/pages/dev/bidding/complate_bid/complate_bidding_list_page.dart';
import 'package:texora360/pages/dev/bidding/complate_bid/complate_bidding_list_detail_page.dart';
import 'package:texora360/pages/dev/bidding/wating_bid/draft_list_page.dart';
import 'package:texora360/pages/dev/price_quotation/price_quotation_page.dart';
import 'package:texora360/pages/dev/items_groups/items_groups_list.page.dart';
import 'package:texora360/pages/dev/uns_pool/uns_list_page.dart';
import 'package:texora360/pages/dev/dashboard/Prprocurement_dashpoard_page.dart';
import 'package:texora360/pages/dev/items_groups/launch_bidding_page.dart';
import 'package:texora360/pages/dev/bidding/schedule_bid/schedule_bidding_page.dart';
import 'package:texora360/pages/dev/bidding/schedule_bid/schedule_bidding_details_page.dart';
import 'package:texora360/pages/dev/price_quotation/price_approval_quotation_page.dart';
import 'package:texora360/pages/dev/price_quotation/price_approval_quotation_details_page.dart';
import 'package:texora360/pages/dev/price_quotation/price_quotation_maker_page.dart';
import 'package:texora360/pages/dev/price_quotation/price_quotation_marklist_page.dart';
import 'package:texora360/pages/dev/price_quotation/price_quotation_send_approval_page.dart';
import 'package:texora360/pages/dev/bidding/wating_bid/schedule_list_page.dart';
import 'package:texora360/pages/dev/tna/tna_details_page.dart';
import 'package:texora360/pages/dev/tna/tna_page.dart';
import 'package:texora360/pages/dev/widgets_view/widgets.dart';
import 'package:texora360/pages/dev/capacity_board/capacity_board_page.dart';
import 'package:texora360/pages/dev/dashboard/dashboard_page.dart';
import 'package:texora360/pages/dev/role permission/access_group/access_group_page.dart';
import 'package:texora360/pages/dev/role permission/role_details_page.dart';
import 'package:texora360/pages/dev/role permission/role_permission_list.dart';
import 'package:texora360/pages/dev/role permission/user_list_page.dart';
import 'package:texora360/pages/dev/role permission/user_permission_page.dart';
import 'package:texora360/pages/dev/role permission/role_permission_page.dart';
import 'package:texora360/pages/dev/sap/material_requests_page.dart';
import 'package:texora360/pages/dev/sap/sap_data_page.dart';
import 'package:texora360/pages/dev/supplier_list/supplier_list_page.dart';
import 'package:texora360/pages/dev/supplier_list/add_supplier_page.dart';
import 'package:texora360/pages/dev/supplier_list/supplier_details_page.dart';
import 'package:texora360/pages/price%20quotation%20approval/price_quotation_approval_details_page.dart';
import 'package:texora360/pages/price%20quotation%20approval/price_quotation_approval_page.dart';
import 'package:texora360/main.dart' show routeObserver;
import 'package:texora360/pages/dev/pending_approvals/pending_approvals_page.dart';
import 'package:texora360/pages/dev/pending_approvals/pending_approvals_details_page.dart';
import 'package:texora360/pages/dev/awarded_list/awareded_list_page.dart';
import 'package:texora360/pages/dev/awarded_list/awarded_list_details_page.dart';
import 'package:texora360/pages/dev/schedule_bid_list/schedule_bid_list_page.dart';
import 'package:texora360/pages/dev/ceo_dashboard/cost_sheet/ceo_pending_cost_sheet_page.dart';
import 'package:texora360/pages/dev/commercial/commercial_list_pages.dart';
import 'package:texora360/pages/dev/commercial/pi_approvals_page.dart';
import 'package:texora360/pages/dev/commercial/awaiting_pi_submission_page.dart';
import 'package:texora360/pages/dev/commercial/add_pi_page.dart';
import 'package:texora360/pages/dev/ceo_dashboard/Price_Approvals/ceo_price_approval_page.dart';
import 'package:texora360/pages/dev/ceo_dashboard/Price_Approvals/price_quotation_details_page.dart';
import 'package:texora360/pages/dev/IE_dashboard/Costing_Review/costing_review_page.dart';
import 'package:texora360/pages/dev/IE_dashboard/Costing_Review/costing_review_pending_list_page.dart';
import 'package:texora360/pages/dev/IE_dashboard/Costing_Review/costing_review_approved_list_page.dart';
import 'package:texora360/pages/dev/IE_dashboard/Costing_Review/costing_review_send_back_list_page.dart';
import 'package:texora360/pages/dev/IE_dashboard/Costing_Review/costing_review_resubmitted_list_page.dart';
import 'package:texora360/pages/dev/consumption_control/cad_buyer_assignment/cad_buyer_assignment_page.dart';
import 'package:texora360/pages/dev/consumption_control/cad_dashboard/cad_dashboard_page.dart';
import 'package:texora360/pages/dev/consumption_control/kpi_scorecard/kpi_scorecard_page.dart';
import 'package:texora360/pages/dev/consumption_control/fabric_review/fabric_review_list_page.dart';
import 'package:texora360/pages/dev/consumption_control/fabric_review/fabric_review_details.dart';
import 'package:texora360/pages/dev/consumption_control/fabric_review/fabric_review_submit_page.dart';
import 'package:texora360/pages/dev/consumption_control/trims_and_others/trims_and_others_details_page.dart';
import 'package:texora360/pages/dev/consumption_control/trims_and_others/trims_and_others_list_page.dart';
import 'package:texora360/pages/dev/consumption_control/trims_and_others/trims_and_others_submit_page.dart';
import 'package:texora360/pages/dev/merchandiser/create_booking_page.dart';
import 'package:texora360/pages/dev/merchandiser/create_bulk_booking_page.dart';
import 'package:texora360/pages/dev/merchandiser/mat_inventory_page.dart';
import 'package:texora360/pages/dev/merchandiser/materials_booking_page.dart';
import 'package:texora360/pages/dev/merchandiser/pending_mat_info_page.dart';
import 'package:texora360/pages/dev/merchandiser/pending_mat_info_query_page.dart';

//EndListRoute
/// A route whose page needs a role permission: the page [pageBuilder] makes
/// is shown inside a [PermissionGate], which shows the "no permission" popup
/// and leaves when the signed-in role lacks it (the sidebar already hides
/// the entry — this covers links and typed URLs). [code] is a
/// [PermissionCodes] constant, or a `String Function(GoRouterState)` for a
/// route that opens both a create and an edit page.
GoRoute _gated(
  Object code, {
  List<String> orCodes = const [],
  required String path,
  GoRouterRedirect? redirect,
  required Page<void> Function(BuildContext context, GoRouterState state)
  pageBuilder,
}) => GoRoute(
  path: path,
  redirect: redirect,
  pageBuilder: (context, state) {
    final page = pageBuilder(context, state) as CustomTransitionPage<void>;
    final required = code is String Function(GoRouterState)
        ? code(state)
        : code as String;
    return NoTransitionPage(
      child: PermissionGate(
        code: required,
        orCodes: orCodes,
        child: page.child,
      ),
    );
  },
);

/// The ids in query parameter [name], e.g. `?items=1,2,3` (Launch Bidding's
/// picked USNs or groups).
List<int> _idsParam(GoRouterState state, String name) => [
  for (final part in (state.uri.queryParameters[name] ?? '').split(','))
    ?int.tryParse(part.trim()),
];

class NoTransitionPage extends CustomTransitionPage<void> {
  NoTransitionPage({required super.child})
    : super(
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return child;
        },
      );
}

/// The bidding event id in an Active Bids List details route. Each page
/// loads its own details by this id, so a refresh or a shared link opens
/// the bid instead of bouncing back to the list.
int? _eventIdForRoute(GoRouterState state) =>
    int.tryParse(state.pathParameters['eventId'] ?? '');

/// The order id of the New / Edit Order route: `?id=42` in the URL, so a
/// refresh reopens the same order. The old in-memory `extra` is still read.
int? _orderIdFor(GoRouterState state) =>
    int.tryParse(state.uri.queryParameters['id'] ?? '') ??
    (state.extra is int ? state.extra as int : null);

Future<bool> _isCeo() async {
  final role = await AuthStorage.role;
  return role?.trim().toLowerCase() == 'ceo';
}

bool _initialRoleRouteChecked = false;

Future<String?> _routerRedirect(BuildContext context, GoRouterState state) async {


  if (!_initialRoleRouteChecked) {
    _initialRoleRouteChecked = true;
    if (state.uri.path == '/dev/dashboard') {
      final role = await AuthStorage.role;
      final normalized = role?.trim().toLowerCase();
      if (normalized == 'source') {
        return '/dev/procurement-dashboard';
      }
      if (normalized == 'cad' || normalized == 'head of cad') {
        return '/dev/consumption-control/cad-dashboard';
      }
    }
  }
  return null;
}

final GoRouter router = GoRouter(
  initialLocation: '/dev/dashboard',
  redirect: _routerRedirect,
  observers: [routeObserver],
  routes: [
    GoRoute(
      path: '/dev/login',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const LoginPage()),
    ),
    GoRoute(
      path: '/dev',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const WidgetsViewPage()),
    ),
    _gated(
      PermissionCodes.dashViewPage,
      path: '/dev/dashboard',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const DashboardPage()),
    ),
    _gated(
      PermissionCodes.sysViewRole,
      path: '/dev/role-permission',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const RolePermissionListPage()),
    ),
    _gated(
      PermissionCodes.sysViewUser,
      orCodes: const [PermissionCodes.sysManageUser],
      path: '/dev/role-permission/userlist',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const UserListPage()),
    ),
    // Access groups (GID): which buyers each group of users sees; members
    // become partial (backend2 internal/rbac/access_group.go).
    _gated(
      PermissionCodes.sysManageBuyerGroup,
      path: '/dev/role-permission/access-groups',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const AccessGroupPage()),
    ),
    // One user's own permissions, from the User List's key icon.
    _gated(
      PermissionCodes.sysManageUser,
      path: '/dev/role-permission/userlist/:id/permissions',
      pageBuilder: (context, state) => NoTransitionPage(
        child: UserPermissionPage(
          userId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        ),
      ),
    ),
    _gated(
      PermissionCodes.sysCreateRole,
      path: '/dev/role-permission/add',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const RolePermissionPage()),
    ),
    _gated(
      PermissionCodes.sysViewRoleDetails,
      path: '/dev/role-permission/view/:id',
      pageBuilder: (context, state) => NoTransitionPage(
        child: RoleDetailsPage(
          roleId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        ),
      ),
    ),
    _gated(
      PermissionCodes.sysEditRole,
      path: '/dev/role-permission/edit/:id',
      pageBuilder: (context, state) => NoTransitionPage(
        child: RolePermissionPage(
          roleId: int.tryParse(state.pathParameters['id'] ?? ''),
        ),
      ),
    ),
    _gated(
      PermissionCodes.obViewList,
      path: '/dev/order-book',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const OrderBookPage()),
    ),
    _gated(
      PermissionCodes.obViewDetails,
      path: '/dev/order-book/details',
      pageBuilder: (context, state) => NoTransitionPage(
        child: OrderBookDetailsPage(
          orderId: state.extra is int ? state.extra as int : 0,
          approvalScope: state.uri.queryParameters['scope'] == 'approval',
        ),
      ),
    ),
    // The PO approval queue: Audit's pending POs + edit requests, and the
    // CEO's POs Audit passed on.
    _gated(
      PermissionCodes.poAuditApprove,
      orCodes: const [PermissionCodes.poCeoApprove],
      path: '/dev/order-book/po-approvals',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PoApprovalsPage()),
    ),
    _gated(
      PermissionCodes.obViewDrafts,
      path: '/dev/order-book/drafts-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const DraftListPage()),
    ),
    _gated(
      (GoRouterState state) => _orderIdFor(state) != null
          ? PermissionCodes.obEditOrder
          : PermissionCodes.obCreateOrder,
      path: '/dev/order-book/new-order',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: NewOrderPage(orderId: _orderIdFor(state))),
    ),
    _gated(
      PermissionCodes.obRepeatOrder,
      path: '/dev/order-book/repeat-order',
      pageBuilder: (context, state) {
        final extra = state.extra;
        if (extra is RepeatOrderRouteArgs) {
          return NoTransitionPage(
            child: RepeatOrderPage(
              orderId: extra.orderId,
              sourceOrderId: extra.sourceOrderId,
            ),
          );
        }
        return NoTransitionPage(
          child: RepeatOrderPage(orderId: extra is int ? extra : null),
        );
      },
    ),
    _gated(
      PermissionCodes.obConvertCosting,
      path: '/dev/order-book/convert-costing',
      pageBuilder: (context, state) => NoTransitionPage(
        child: ConvertCostingPage(
          orderId: state.extra is int ? state.extra as int : null,
        ),
      ),
    ),
    _gated(
      (GoRouterState state) => state.extra is PoOrderBookSummary
          ? PermissionCodes.obEditPo
          : PermissionCodes.obAddPo,
      path: '/dev/order-book/add-po',
      pageBuilder: (context, state) {
        final extra = state.extra;
        if (extra is PoOrderBookSummary) {
          return NoTransitionPage(child: AddPoPage(editingPo: extra));
        }
        return NoTransitionPage(
          child: AddPoPage(orderId: extra is int ? extra : null),
        );
      },
    ),
    _gated(
      PermissionCodes.byViewList,
      path: '/dev/buyer-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const BuyerListPage()),
    ),
    _gated(
      PermissionCodes.byCreate,
      path: '/dev/buyer-list/add',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const AddBuyerPage()),
    ),
    _gated(
      PermissionCodes.byEdit,
      path: '/dev/buyer-list/edit/:id',
      pageBuilder: (context, state) => NoTransitionPage(
        child: AddBuyerPage(buyerId: int.parse(state.pathParameters['id']!)),
      ),
    ),
    _gated(
      PermissionCodes.byViewDetails,
      path: '/dev/buyer-list/buyer-details/:id',
      pageBuilder: (context, state) => NoTransitionPage(
        child: BuyerDetailsPage(
          buyerId: int.parse(state.pathParameters['id']!),
        ),
      ),
    ),
    // SAP (the SAP team's texora_accsap pages, brought into texora360).
    _gated(
      PermissionCodes.sapViewData,
      path: '/dev/sap/data',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const SapDataPage()),
    ),
    _gated(
      PermissionCodes.sapViewRequest,
      path: '/dev/sap/material-requests',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const MaterialRequestsPage()),
    ),
    _gated(
      PermissionCodes.facViewList,
      path: '/dev/factory-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CompanyListPage()),
    ),
    _gated(
      PermissionCodes.facViewConfig,
      path: '/dev/factory-configuration',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const FactoryConfigurationPage()),
    ),
    _gated(
      PermissionCodes.facManageConfig,
      path: '/dev/factory-configuration/add',
      pageBuilder: (context, state) {
        final extra = state.extra;
        final args = extra is AddFactoryConfigurationArgs
            ? extra
            : AddFactoryConfigurationArgs(year: DateTime.now().year);
        return NoTransitionPage(
          child: AddFactoryConfigurationPage(year: args.year),
        );
      },
    ),
    _gated(
      PermissionCodes.facViewConfig,
      path: '/dev/factory-configuration/details',
      pageBuilder: (context, state) {
        final extra = state.extra;
        final args = extra is FactoryConfigurationDetailsArgs
            ? extra
            : FactoryConfigurationDetailsArgs(
                year: DateTime.now().year,
                factoryCodes: const [],
              );
        return NoTransitionPage(
          child: FactoryConfigurationDetailsPage(
            year: args.year,
            factoryId: args.factoryId,
            factoryCodes: args.factoryCodes,
            selectedFactoryCode: args.selectedFactoryCode,
            startInEditMode: args.startInEditMode,
            initialCapacityValues: args.initialCapacityValues,
            initialPerformanceValues: args.initialPerformanceValues,
          ),
        );
      },
    ),
    GoRoute(
      path: '/dev/suppliers-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const SupplierListPage()),
    ),
    GoRoute(
      path: '/dev/materials-booking',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const MaterialsBookingPage()),
    ),
    GoRoute(
      path: '/dev/materials-booking/create',
      pageBuilder: (context, state) => NoTransitionPage(
        child: CreateBookingPage(
          itemId: int.tryParse(state.uri.queryParameters['item'] ?? '') ?? 0,
        ),
      ),
    ),
    GoRoute(
      path: '/dev/materials-booking/bulk-create',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CreateBulkBookingPage()),
    ),
    GoRoute(
      path: '/dev/mat-inventory',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const MatInventoryPage()),
    ),
    GoRoute(
      path: '/dev/pi-management/awaiting-submission',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const AwaitingPiSubmissionPage()),
    ),
    GoRoute(
      path: '/dev/pi-management/add',
      pageBuilder: (context, state) =>
          NoTransitionPage(
            child: AddPiPage(
              // Opened for other rows, the form starts over.
              key: ValueKey(state.uri.toString()),
              lines: (state.uri.queryParameters['lines'] ?? '').split(','),
              piId: int.tryParse(state.uri.queryParameters['pi'] ?? ''),
            ),
          ),
    ),
    // Audit's and the CEO's queue of suppliers' PIs.
    _gated(
      PermissionCodes.piAuditApprove,
      orCodes: const [PermissionCodes.piCeoApprove],
      path: '/dev/pi-approvals',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PiApprovalsPage()),
    ),
    GoRoute(
      path: '/dev/pi-management',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PiManagementListPage()),
    ),
    _gated(
      PermissionCodes.srcCreateSupplier,
      path: '/dev/suppliers-list/add',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const AddSupplierPage()),
    ),
    _gated(
      PermissionCodes.srcEditSupplier,
      path: '/dev/suppliers-list/edit/:id',
      pageBuilder: (context, state) => NoTransitionPage(
        child: AddSupplierPage(
          supplierId: int.parse(state.pathParameters['id']!),
        ),
      ),
    ),
    GoRoute(
      path: '/dev/suppliers-list/details/:id',
      pageBuilder: (context, state) => NoTransitionPage(
        child: SupplierDetailsPage(
          supplierId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        ),
      ),
    ),
    _gated(
      PermissionCodes.tnaViewList,
      path: '/dev/tna',
      pageBuilder: (context, state) => NoTransitionPage(child: const TnaPage()),
    ),
    _gated(
      PermissionCodes.tnaViewDetails,
      path: '/dev/tna/details',
      pageBuilder: (context, state) => NoTransitionPage(
        child: TnaDetailsPage(
          orderBookId: int.tryParse(
            state.uri.queryParameters['orderBookId'] ?? '',
          ),
        ),
      ),
    ),
    _gated(
      PermissionCodes.opViewList,
      path: '/dev/order-projection',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const OrderProjectionPage()),
    ),
    GoRoute(
      path: '/dev/active-bids-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const ActiveBidsListPage()),
    ),
    GoRoute(
      path: '/dev/active-bids-list/single-group/:eventId',
      redirect: (context, state) =>
          _eventIdForRoute(state) == null ? '/dev/active-bids-list' : null,
      pageBuilder: (context, state) => NoTransitionPage(
        child: SingleGroupBidPage(eventId: _eventIdForRoute(state)!),
      ),
    ),
    GoRoute(
      path: '/dev/active-bids-list/multi/:eventId',
      redirect: (context, state) =>
          _eventIdForRoute(state) == null ? '/dev/active-bids-list' : null,
      pageBuilder: (context, state) => NoTransitionPage(
        child: MultiBidPage(eventId: _eventIdForRoute(state)!),
      ),
    ),
    GoRoute(
      path: '/dev/live-bid-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const LiveBidPage()),
    ),
    GoRoute(
      path: '/dev/live-bid-list/details',
      pageBuilder: (context, state) => NoTransitionPage(
        child: ActiveBidPage(quotationNumber: state.uri.queryParameters['no']),
      ),
    ),
    GoRoute(
      path: '/dev/waiting-price-bidding',
      // Opens on the Draft List (its button is the selected one).
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const BidDraftListPage()),
    ),
    GoRoute(
      path: '/dev/price-quotation/send-approval',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PriceQuotationSendApprovalPage()),
    ),
    GoRoute(
      path: '/dev/price-quotation-maker-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PriceQuotationMakerListPage()),
    ),
    GoRoute(
      path: '/dev/price-quotation-maker-list/details',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PriceQuotationMakerPage.details()),
    ),
    GoRoute(
      path: '/dev/procurement-dashboard',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const ProcurementDashboardPage()),
    ),
    // One Launch Bidding page for both the UNS Pool and Item's Groups: ?source=
    // picks which (uns_pool or item_groups), ?items= / ?groups= the picked ids,
    // ?event= a saved bid.
    _gated(
      PermissionCodes.srcViewBid,
      path: '/dev/launch-bidding',
      pageBuilder: (context, state) => NoTransitionPage(
        child: LaunchBiddingPage(
          source: state.uri.queryParameters['source'] == 'item_groups'
              ? 'item_groups'
              : 'uns_pool',
          itemIds: _idsParam(state, 'items'),
          groupIds: _idsParam(state, 'groups'),
          eventId: int.tryParse(state.uri.queryParameters['event'] ?? ''),
          openAddSupplier: state.uri.queryParameters['addSupplier'] == '1',
          itemInfoView: state.uri.queryParameters['view'] == 'item',
        ),
      ),
    ),
    // A scheduled bid: ?event= the saved bid.
    _gated(
      PermissionCodes.srcViewBid,
      path: '/dev/schedule-bidding',
      pageBuilder: (context, state) => NoTransitionPage(
        child: ScheduleBiddingPage(
          eventId: int.tryParse(state.uri.queryParameters['event'] ?? '') ?? 0,
        ),
      ),
    ),
    // The old addresses still work.
    GoRoute(
      path: '/dev/uns-pool/launch-bidding',
      redirect: (context, state) =>
          '/dev/launch-bidding?source=uns_pool&${state.uri.query}',
    ),
    GoRoute(
      path: '/dev/items-groups/launch-bidding',
      redirect: (context, state) =>
          '/dev/launch-bidding?source=item_groups&${state.uri.query}',
    ),
    _gated(
      PermissionCodes.srcViewPool,
      path: '/dev/uns-pool',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const UnsListPage()),
    ),
    _gated(
      PermissionCodes.srcViewGroup,
      path: '/dev/items-groups',
      // ?search= starts the page searched (the Procurement Dashboard's
      // Consolidation Opportunities "View" for an item with no group yet).
      pageBuilder: (context, state) => NoTransitionPage(
        child: ItemsGroupsListPage(
          initialSearch: state.uri.queryParameters['search'] ?? '',
        ),
      ),
    ),
    GoRoute(
      path: '/dev/approved-quotation-list/details',
      pageBuilder: (context, state) => NoTransitionPage(
        child: ApprovedQuotationDetailsPage(
          quotationNo: state.uri.queryParameters['no'] ?? 'PQ-1548879',
        ),
      ),
    ),
    GoRoute(
      path: '/dev/approved-quotation-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const ApprovedQuotationListPage()),
    ),
    GoRoute(
      path: '/dev/complete-bid-list/details',
      pageBuilder: (context, state) => NoTransitionPage(
        child: CompleteBidDetailPage(
          quotationNo: state.uri.queryParameters['no'] ?? 'PQ-1548736',
        ),
      ),
    ),
    GoRoute(
      path: '/dev/complete-bid-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CompleteBidListPage()),
    ),
    GoRoute(
      path: '/dev/pending-approvals',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PendingApprovalsPage()),
    ),
    GoRoute(
      path: '/dev/pending-approvals/details',
      pageBuilder: (context, state) => NoTransitionPage(
        child: PendingApprovalsDetailsPage(
          eventId: int.tryParse(state.uri.queryParameters['event'] ?? '') ?? 0,
          bidId: state.uri.queryParameters['no'] ?? '',
        ),
      ),
    ),
    GoRoute(
      path: '/dev/awarded-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const AwardedListPage()),
    ),

    GoRoute(
      path: '/dev/awarded-list/details',
      builder: (context, state) => AwardedListDetailsPage(
        awardId: state.uri.queryParameters['no'] ?? '',
        eventId: int.tryParse(state.uri.queryParameters['id'] ?? '') ?? 0,
      ),
    ),

    GoRoute(
      path: '/dev/schedule-bid-list',
      builder: (context, state) => const ScheduleBidListPage(),
    ),
    GoRoute(
      path: '/dev/price-quotation-maker',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PriceQuotationMakerPage()),
    ),
    GoRoute(
      path: '/dev/price-quotation',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PriceQuotationPage()),
    ),
    GoRoute(
      path: '/dev/waiting-price-bidding/draft-list/details',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PriceQuotationPage.draftDetails()),
    ),
    GoRoute(
      path: '/dev/waiting-price-bidding/draft-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const BidDraftListPage()),
    ),
    // A scheduled bid opened from the Schedule Bid List: ?event= the bid.
    _gated(
      PermissionCodes.srcViewBid,
      path: '/dev/schedule-bid-list/details',
      pageBuilder: (context, state) => NoTransitionPage(
        child: ScheduleBiddingDetailsPage(
          eventId: int.tryParse(state.uri.queryParameters['event'] ?? '') ?? 0,
        ),
      ),
    ),
    GoRoute(
      path: '/dev/waiting-price-bidding/schedule-list',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const ScheduleListPage()),
    ),
    _gated(
      PermissionCodes.opViewDropped,
      path: '/dev/order-projection/dropped-orders',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const DroppedOrdersPage()),
    ),
    _gated(
      PermissionCodes.opViewDropped,
      path: '/dev/order-projection/projection-history',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const ProjectionHistoryPage()),
    ),
    GoRoute(
      path: '/dev/order-forecast',
      redirect: (context, state) => '/dev/order-projection',
    ),
    GoRoute(
      path: '/dev/order-forecast/aborted-orders',
      redirect: (context, state) => '/dev/order-projection/dropped-orders',
    ),
    // Open to every signed-in role: the board shows all bookings to everyone.
    GoRoute(
      path: '/dev/capacity-board',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CapacityBoardPage()),
    ),
    _gated(
      PermissionCodes.effViewReport,
      path: '/dev/efficiency',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const EfficiencyPage()),
    ),

    // last route
    _gated(
      PermissionCodes.csViewList,
      path: '/dev/cost-sheet',
      redirect: (context, state) async =>
          await _isCeo() ? '/dev/ceo-cost-sheet/pending' : null,
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CostsheetListPage()),
    ),
    _gated(
      PermissionCodes.csViewLess,
      path: '/dev/cost-sheet/details',
      pageBuilder: (context, state) => NoTransitionPage(
        child: CostDetailsPage(
          orderBookId: int.tryParse(
            state.uri.queryParameters['orderBookId'] ?? '',
          ),
          openUsn: state.uri.queryParameters['usn'],
        ),
      ),
    ),
    _gated(
      PermissionCodes.csViewLess,
      path: '/dev/cost-sheet/order-breakdown',
      pageBuilder: (context, state) => NoTransitionPage(
        child: OrderBreakdownPage(
          orderBookId: int.tryParse(
            state.uri.queryParameters['orderBookId'] ?? '',
          ),
        ),
      ),
    ),
    _gated(
      PermissionCodes.csViewLess,
      path: '/dev/cost-sheet/feasibility',
      pageBuilder: (context, state) => NoTransitionPage(
        child: FeasibilityPage(
          orderBookId: int.tryParse(
            state.uri.queryParameters['orderBookId'] ?? '',
          ),
        ),
      ),
    ),
    _gated(
      PermissionCodes.csViewLess,
      path: '/dev/cost-sheet/tna',
      pageBuilder: (context, state) => NoTransitionPage(
        child: CostSheetTnaPage(
          orderBookId: int.tryParse(
            state.uri.queryParameters['orderBookId'] ?? '',
          ),
        ),
      ),
    ),
    _gated(
      PermissionCodes.csViewLess,
      path: '/dev/cost-sheet/trim-card',
      pageBuilder: (context, state) => NoTransitionPage(
        child: TrimCardPage(
          orderBookId: int.tryParse(
            state.uri.queryParameters['orderBookId'] ?? '',
          ),
        ),
      ),
    ),
    _gated(
      PermissionCodes.paViewList,
      path: '/dev/price-quotation-approval',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PriceQuotationApprovalPage()),
    ),
    _gated(
      PermissionCodes.paViewDetails,
      path: '/dev/price-quotation-approval/details',
      pageBuilder: (context, state) => NoTransitionPage(
        child: PriceQuotationApprovalDetailsPage(
          eventId: int.tryParse(state.uri.queryParameters['eventId'] ?? ''),
          quotationNo: state.uri.queryParameters['no'],
          orderBookId: int.tryParse(
            state.uri.queryParameters['orderBookId'] ?? '',
          ),
          itemId: int.tryParse(state.uri.queryParameters['itemId'] ?? ''),
          statusName: state.uri.queryParameters['status'],
        ),
      ),
    ),

    GoRoute(
      path: '/dev/ceo-cost-sheet',
      redirect: (context, state) => '/dev/ceo-cost-sheet/pending',
    ),

    // /dev/ceo-cost-sheet/pending
    GoRoute(
      path: '/dev/ceo-cost-sheet/pending',
      pageBuilder: (context, state) => NoTransitionPage(
        child: const CeoCostSheetPage(status: CsStatus.pending),
      ),
    ),
    GoRoute(
      path: '/dev/ceo-cost-sheet/approved',
      pageBuilder: (context, state) => NoTransitionPage(
        child: const CeoCostSheetPage(status: CsStatus.approved),
      ),
    ),

    // CEO Dashboard › Price Approvals (unchanged)
    GoRoute(
      path: '/dev/ceo-price-approvals',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CeoPriceApprovalPage()),
    ),
    GoRoute(
      path: '/dev/price-approval/details',
      builder: (context, state) => PriceQuotationDetailsPage(
        bidId: state.uri.queryParameters['bidId'] ?? '',
        action: state.uri.queryParameters['action'] ?? 'view',
      ),
    ),

    // Consumption Control › Trims And Others
    GoRoute(
      path: '/dev/consumption-control/trims-and-others',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const TrimsAndOthersListPage()),
    ),

    GoRoute(
      path: '/dev/consumption-control/trims-and-others/submit',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const TrimsAndOthersSubmitPage()),
    ),
    GoRoute(
      path: '/dev/consumption-control/trims-and-others/details',
      pageBuilder: (context, state) => NoTransitionPage(
        child: TrimsAndOthersDetailsPage(
          csNumber: state.uri.queryParameters['cs'] ?? '',
          costSheetId: int.tryParse(
            state.uri.queryParameters['costSheetId'] ?? '',
          ),
          orderBookId: int.tryParse(
            state.uri.queryParameters['orderBookId'] ?? '',
          ),
          fromSubmit: state.uri.queryParameters['from'] == 'submit',
        ),
      ),
    ),

    // Consumption Control › CAD Dashboard
    GoRoute(
      path: '/dev/consumption-control/cad-dashboard',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CadDashboardPage()),
    ),

    // Consumption Control › CAD Buyer Assignment (Head of CAD)
    _gated(
      PermissionCodes.csAssignCadBuyer,
      path: '/dev/consumption-control/cad-buyer-assignment',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CadBuyerAssignmentPage()),
    ),

    // Consumption Control › KPI Scorecard
    GoRoute(
      path: '/dev/consumption-control/kpi-scorecard',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const KpiScorecardPage()),
    ),

    // Consumption Control › Fabric Review
    GoRoute(
      path: '/dev/consumption-control/fabric-review',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const FabricReviewListPage()),
    ),
    GoRoute(
      path: '/dev/consumption-control/fabric-review/submit',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const FabricReviewSubmitPage()),
    ),
    GoRoute(
      path: '/dev/consumption-control/fabric-review/details',
      pageBuilder: (context, state) => NoTransitionPage(
        child: FabricReviewDetailsPage(
          csNumber: state.uri.queryParameters['cs'] ?? '',
          itemId: int.tryParse(state.uri.queryParameters['itemId'] ?? '') ?? 0,
          orderBookId:
              int.tryParse(state.uri.queryParameters['orderBookId'] ?? '') ?? 0,
          fromSubmit: state.uri.queryParameters['from'] == 'submit',
        ),
      ),
    ),

    GoRoute(
      path: '/dev/widgets-view',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const WidgetsViewPage()),
    ),

    GoRoute(
      path: '/dev/costing-review',
      builder: (context, state) => const CostingReviewPage(),
    ),
    GoRoute(
      path: '/dev/costing-review/pending',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CostingReviewPendingListPage()),
    ),
    GoRoute(
      path: '/dev/costing-review/approved',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CostingReviewApprovedListPage()),
    ),
    GoRoute(
      path: '/dev/costing-review/send-back',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CostingReviewSendBackListPage()),
    ),
    GoRoute(
      path: '/dev/costing-review/resubmitted',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const CostingReviewResubmittedListPage()),
    ),
    GoRoute(
      path: '/dev/merchandiser/pending-mat-info',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const PendingMatInfoPage()),
    ),
    GoRoute(
      path: '/dev/merchandiser/pending-mat-info/query',
      pageBuilder: (context, state) => NoTransitionPage(
        child: PendingMatInfoQueryPage(
          itemId: int.tryParse(state.uri.queryParameters['item'] ?? '') ?? 0,
          orderBookId:
              int.tryParse(state.uri.queryParameters['order'] ?? '') ?? 0,
          csNumber: state.uri.queryParameters['cs'] ?? '',
          usn: state.uri.queryParameters['usn'] ?? '',
        ),
      ),
    ),
  ],
);
