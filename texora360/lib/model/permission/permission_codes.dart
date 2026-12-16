// Role permission codes — one per backend2 role_permission_templates row
// (internal/rbac seed; edited on the Role Permission page). The signed-in
// user's role carries the codes switched on for it (POST /login, /refresh,
// GET /me), and PermissionService.can(code) checks against them.
//
// Generated from the catalog; when a template is added server-side, add its
// constant and name here too.

/// Every role permission code the app checks.
abstract final class PermissionCodes {
  // buyer
  static const byCreate = 'by_create';
  static const byDelete = 'by_delete';
  static const byEdit = 'by_edit';
  static const byUploadDocument = 'by_upload_document';
  static const byViewDetails = 'by_view_details';
  static const byViewList = 'by_view_list';

  // capacity_board
  static const cbViewBoard = 'cb_view_board';

  // cost_sheet
  static const csDeleteAny = 'cs_delete_any';
  static const csDeleteMine = 'cs_delete_mine';
  static const csShareAny = 'cs_share_any';
  static const csShareMine = 'cs_share_mine';
  static const csAuditAll = 'cs_audit_all';
  static const csCadConsume = 'cs_cad_consume';
  static const csCadPrice = 'cs_cad_price';
  static const csCadValue = 'cs_cad_value';
  static const csAssignCadBuyer = 'cs_assign_cad_buyer';
  static const csCeoAll = 'cs_ceo_all';
  static const csCreate = 'cs_create';
  static const csPatchAll = 'cs_patch_all';
  static const csPatchLess = 'cs_patch_less';
  static const csUpdateAny = 'cs_update_any';
  static const csUpdateMine = 'cs_update_mine';
  static const csIeSmv = 'cs_ie_smv';
  static const csMerchantFabric = 'cs_merchant_fabric';
  static const csMerchantFinishingPackingTrims =
      'cs_merchant_finishing_packing_trims';
  static const csMerchantOperationalBreakdown =
      'cs_merchant_operational_breakdown';
  static const csMerchantOtherCharge = 'cs_merchant_other_charge';
  static const csMerchantRevisionLog = 'cs_merchant_revision_log';
  static const csMerchantStitchingTrims = 'cs_merchant_stitching_trims';
  static const csMerchantValueAddition = 'cs_merchant_value_addition';
  static const csExport = 'cs_export';
  static const csPrint = 'cs_print';
  static const csViewAll = 'cs_view_all';
  static const csViewLess = 'cs_view_less';
  static const csViewList = 'cs_view_list';
  static const csAssignUser = 'cs_assign_user';
  static const csSaveDraft = 'cs_save_draft';
  static const csSubmit = 'cs_submit';
  static const csUploadArtwork = 'cs_upload_artwork';
  static const csIeApprove = 'cs_ie_approve';
  static const csIeSendBack = 'cs_ie_send_back';
  static const csAuditApprove = 'cs_audit_approve';
  static const csAuditSendBack = 'cs_audit_send_back';
  static const csCeoApprove = 'cs_ceo_approve';
  static const csCeoSendBack = 'cs_ceo_send_back';

  // dashboard
  static const dashViewPage = 'dash_view_page';

  // efficiency
  static const effCreateEfficiency = 'eff_create_efficiency';
  static const effEditEfficiency = 'eff_edit_efficiency';
  static const effManageOtherData = 'eff_manage_other_data';
  static const effViewReport = 'eff_view_report';

  // factory
  static const facCreate = 'fac_create';
  static const facDelete = 'fac_delete';
  static const facEdit = 'fac_edit';
  static const facManageConfig = 'fac_manage_config';
  static const facExport = 'fac_export';
  static const facViewConfig = 'fac_view_config';
  static const facViewList = 'fac_view_list';

  // order_book
  static const obConvertCosting = 'ob_convert_costing';
  static const obCreateOrder = 'ob_create_order';
  static const obDeleteOrder = 'ob_delete_order';
  static const obEditOrder = 'ob_edit_order';
  static const obRepeatOrder = 'ob_repeat_order';
  static const obAddPo = 'ob_add_po';
  static const obDeletePo = 'ob_delete_po';
  static const obEditPo = 'ob_edit_po';
  static const obViewDetails = 'ob_view_details';
  static const obViewDrafts = 'ob_view_drafts';
  static const obViewList = 'ob_view_list';

  /// Audit's decision on a submitted PO or a PO edit request (Order Book PO
  /// approval — backend2 po:audit.approve / po:audit.reject).
  static const poAuditApprove = 'po_audit_approve';
  static const poAuditReject = 'po_audit_reject';

  /// The CEO's final decision on a PO Audit approved (backend2
  /// po:ceo.approve / po:ceo.reject). Only then does its qty count.
  static const poCeoApprove = 'po_ceo_approve';
  static const poCeoReject = 'po_ceo_reject';

  /// Audit's, then the CEO's, decision on a supplier's PI (backend2
  /// pi:audit.approve and so on).
  static const piAuditApprove = 'pi_audit_approve';
  static const piAuditReturn = 'pi_audit_return';
  static const piCeoApprove = 'pi_ceo_approve';
  static const piCeoReturn = 'pi_ceo_return';

  /// The approve / reject code for a PO waiting at [status]'s stage.
  static String poApproveCodeFor(String status) =>
      status == '2925_po_pending_ceo' ? poCeoApprove : poAuditApprove;
  static String poRejectCodeFor(String status) =>
      status == '2925_po_pending_ceo' ? poCeoReject : poAuditReject;

  // order_projection
  static const opManageBlockCapacity = 'op_manage_block_capacity';
  static const opConfirmOrder = 'op_confirm_order';
  static const opCreateProjection = 'op_create_projection';
  static const opDropOrder = 'op_drop_order';
  static const opEditProjection = 'op_edit_projection';
  static const opViewDropped = 'op_view_dropped';
  static const opViewList = 'op_view_list';

  // price_approval
  static const paApprove = 'pa_approve';
  static const paSendBack = 'pa_send_back';
  static const paViewDetails = 'pa_view_details';
  static const paViewList = 'pa_view_list';

  // sap
  static const sapCreateRequest = 'sap_create_request';
  static const sapDecideRequest = 'sap_decide_request';
  static const sapDeleteData = 'sap_delete_data';
  static const sapUploadData = 'sap_upload_data';
  static const sapViewData = 'sap_view_data';
  static const sapViewRequest = 'sap_view_request';

  // sourcing
  static const srcManageBid = 'src_manage_bid';
  static const srcManageGroup = 'src_manage_group';
  static const srcViewBid = 'src_view_bid';
  static const srcViewBidPnl = 'src_view_bid_pnl';
  static const srcViewBidPrice = 'src_view_bid_price';
  static const srcViewBidTotal = 'src_view_bid_total';
  static const srcViewGroup = 'src_view_group';
  static const srcViewPool = 'src_view_pool';
  static const srcVerifyUsn = 'src_verify_usn';
  static const srcCreateSupplier = 'src_create_supplier';
  static const srcEditSupplier = 'src_edit_supplier';
  static const srcDeleteSupplier = 'src_delete_supplier';

  // supplier
  static const supApproveApplication = 'sup_approve_application';

  // system
  static const sysCreateGroup = 'sys_create_group';
  static const sysGroupBaseRole = 'sys_group_base_role';
  static const sysManageGroup = 'sys_manage_group';
  static const sysManageMember = 'sys_manage_member';
  // Access groups (GID): create groups and choose their buyers and members.
  static const sysManageBuyerGroup = 'sys_manage_buyer_group';
  static const sysCreateRole = 'sys_create_role';
  static const sysDeleteRole = 'sys_delete_role';
  static const sysEditRole = 'sys_edit_role';
  static const sysManageRole = 'sys_manage_role';
  static const sysViewRole = 'sys_view_role';
  static const sysViewRoleDetails = 'sys_view_role_details';
  static const sysViewUser = 'sys_view_user';
  static const sysManageUser = 'sys_manage_user';
  static const sysCreateUser = 'sys_create_user';

  // tna
  static const tnaExport = 'tna_export';
  static const tnaPrint = 'tna_print';
  static const tnaViewDetails = 'tna_view_details';
  static const tnaViewList = 'tna_view_list';
}

/// Each code's question as worded on the Role Permission page, for the
/// "no permission" popup.
const Map<String, String> permissionCodeNames = {
  PermissionCodes.byCreate: 'Can add a buyer?',
  PermissionCodes.byDelete: 'Can delete a buyer?',
  PermissionCodes.byEdit: 'Can edit a buyer?',
  PermissionCodes.byUploadDocument: 'Can upload buyer pictures and documents?',
  PermissionCodes.byViewDetails: 'Can view buyer details?',
  PermissionCodes.byViewList: 'Can open the Buyer List?',
  PermissionCodes.cbViewBoard: 'Can open the Capacity Board?',
  PermissionCodes.csDeleteAny: 'Can delete any cost sheet?',
  PermissionCodes.csDeleteMine: 'Can delete own cost sheets?',
  PermissionCodes.csShareAny: 'Can share any cost sheet?',
  PermissionCodes.csShareMine: 'Can share own cost sheets?',
  PermissionCodes.csAuditAll: 'Can Audit access every cost sheet area?',
  PermissionCodes.csCadConsume: 'Can CAD see and edit consumption?',
  PermissionCodes.csCadPrice: 'Can CAD see and edit price?',
  PermissionCodes.csCadValue: 'Can CAD see and edit value?',
  PermissionCodes.csCeoAll: 'Can CEO access every cost sheet area?',
  PermissionCodes.csCreate: 'Can create a cost sheet?',
  PermissionCodes.csPatchAll: 'Can partially edit any cost sheet?',
  PermissionCodes.csPatchLess:
      'Can partially edit own cost sheets (summary fields)?',
  PermissionCodes.csUpdateAny: 'Can fully edit any cost sheet?',
  PermissionCodes.csUpdateMine: 'Can fully edit own cost sheets?',
  PermissionCodes.csIeSmv: 'Can IE see and edit SMV?',
  PermissionCodes.csMerchantFabric: 'Can Merchant access Fabric?',
  PermissionCodes.csMerchantFinishingPackingTrims:
      'Can Merchant access Finishing & Packing Trims?',
  PermissionCodes.csMerchantOperationalBreakdown:
      'Can Merchant access Operational Breakdown?',
  PermissionCodes.csMerchantOtherCharge: 'Can Merchant access Other Charge?',
  PermissionCodes.csMerchantRevisionLog: 'Can Merchant access Revision Log?',
  PermissionCodes.csMerchantStitchingTrims:
      'Can Merchant access Stitching Trims?',
  PermissionCodes.csMerchantValueAddition:
      'Can Merchant access Value Addition?',
  PermissionCodes.csExport: 'Can export cost sheets?',
  PermissionCodes.csPrint: 'Can print cost sheets?',
  PermissionCodes.csViewAll: 'Can view every cost sheet?',
  PermissionCodes.csViewLess: 'Can view own or shared cost sheets?',
  PermissionCodes.csViewList: 'Can open the Cost Sheet list?',
  PermissionCodes.csAssignUser: 'Can assign users to a cost sheet?',
  PermissionCodes.csSaveDraft: 'Can save a cost sheet as draft?',
  PermissionCodes.csSubmit: 'Can submit a cost sheet?',
  PermissionCodes.csUploadArtwork: 'Can upload art work?',
  PermissionCodes.csIeApprove: 'Can IE approve a cost sheet?',
  PermissionCodes.csIeSendBack: 'Can IE send a cost sheet back?',
  PermissionCodes.csAuditApprove: 'Can Audit approve a cost sheet?',
  PermissionCodes.csAuditSendBack: 'Can Audit send a cost sheet back?',
  PermissionCodes.csCeoApprove: 'Can CEO approve a cost sheet?',
  PermissionCodes.csCeoSendBack: 'Can CEO send a cost sheet back?',
  PermissionCodes.dashViewPage: 'Can open the Dashboard?',
  PermissionCodes.effCreateEfficiency: 'Can add efficiency data?',
  PermissionCodes.effEditEfficiency: 'Can edit efficiency data?',
  PermissionCodes.effManageOtherData: 'Can add or edit other data?',
  PermissionCodes.effViewReport: 'Can open the Efficiency Report?',
  PermissionCodes.facCreate: 'Can add a factory?',
  PermissionCodes.facDelete: 'Can delete a factory?',
  PermissionCodes.facEdit: 'Can edit a factory?',
  PermissionCodes.facManageConfig: 'Can add or edit factory configuration?',
  PermissionCodes.facExport: 'Can export factory data to Excel?',
  PermissionCodes.facViewConfig: 'Can view factory configuration?',
  PermissionCodes.facViewList: 'Can open the Factory List?',
  PermissionCodes.obConvertCosting:
      'Can convert a development order to costing?',
  PermissionCodes.obCreateOrder: 'Can create an order?',
  PermissionCodes.obDeleteOrder: 'Can delete an order or draft?',
  PermissionCodes.obEditOrder: 'Can edit an order?',
  PermissionCodes.obRepeatOrder: 'Can repeat an order?',
  PermissionCodes.obAddPo: 'Can add a PO to an order?',
  PermissionCodes.obDeletePo: 'Can delete a PO?',
  PermissionCodes.obEditPo: 'Can edit a PO?',
  PermissionCodes.obViewDetails: 'Can view order details?',
  PermissionCodes.obViewDrafts: 'Can view the draft order list?',
  PermissionCodes.obViewList: 'Can open the Order Book list?',
  PermissionCodes.poAuditApprove: 'Can approve a PO or a PO edit request?',
  PermissionCodes.poAuditReject: 'Can reject a PO or a PO edit request?',
  PermissionCodes.poCeoApprove: 'Can CEO approve a PO (after Audit)?',
  PermissionCodes.poCeoReject: 'Can CEO reject a PO (after Audit)?',
  PermissionCodes.piAuditApprove: "Can Audit approve a supplier's PI?",
  PermissionCodes.piAuditReturn: "Can Audit return a supplier's PI?",
  PermissionCodes.piCeoApprove: "Can CEO approve a supplier's PI (after Audit)?",
  PermissionCodes.piCeoReturn: "Can CEO return a supplier's PI (after Audit)?",
  PermissionCodes.opManageBlockCapacity: 'Can add or edit block capacity?',
  PermissionCodes.opConfirmOrder: 'Can confirm a projected order?',
  PermissionCodes.opCreateProjection: 'Can add a projection?',
  PermissionCodes.opDropOrder: 'Can drop a projected order?',
  PermissionCodes.opEditProjection: 'Can edit a projection?',
  PermissionCodes.opViewDropped: 'Can view dropped orders?',
  PermissionCodes.opViewList: 'Can open Order Projection?',
  PermissionCodes.paApprove: 'Can approve a price quotation?',
  PermissionCodes.paSendBack: 'Can send a price quotation back?',
  PermissionCodes.paViewDetails: 'Can view price approval details?',
  PermissionCodes.paViewList: 'Can open Price Approvals?',
  PermissionCodes.sapCreateRequest: 'Can add a material request?',
  PermissionCodes.sapDecideRequest: 'Can approve or reject material requests?',
  PermissionCodes.sapDeleteData: 'Can delete MM List data?',
  PermissionCodes.sapUploadData: 'Can upload MM List Excel files?',
  PermissionCodes.sapViewData: 'Can open MM List (BOM and Material List)?',
  PermissionCodes.sapViewRequest: 'Can open Material Requests?',
  PermissionCodes.srcManageBid:
      'Can save, schedule, launch and cancel bidding?',
  PermissionCodes.srcManageGroup:
      'Can add USNs to item groups and remove them?',
  PermissionCodes.srcViewBid: 'Can open Launch Bidding?',
  PermissionCodes.srcViewBidPnl: 'Can see bid P&L?',
  PermissionCodes.srcViewBidPrice: 'Can see supplier bid price?',
  PermissionCodes.srcViewBidTotal: 'Can see total bid value?',
  PermissionCodes.srcViewGroup: "Can open Item's Groups?",
  PermissionCodes.srcViewPool: 'Can open the USN Pool?',
  PermissionCodes.srcCreateSupplier: 'Can add a supplier?',
  PermissionCodes.srcEditSupplier: 'Can edit a supplier?',
  PermissionCodes.srcDeleteSupplier: 'Can delete a supplier?',
  PermissionCodes.supApproveApplication:
      'Can approve or reject supplier applications?',
  PermissionCodes.sysCreateGroup: 'Can create group?',
  PermissionCodes.sysGroupBaseRole: 'Is a group-based role?',
  PermissionCodes.sysManageGroup: 'Can edit, move or deactivate groups?',
  PermissionCodes.sysManageMember: 'Can add or remove group members?',
  PermissionCodes.sysCreateRole: 'Can add a role?',
  PermissionCodes.sysDeleteRole: 'Can delete a role?',
  PermissionCodes.sysEditRole: 'Can edit a role?',
  PermissionCodes.sysManageRole: 'Can manage roles and their permissions?',
  PermissionCodes.sysViewRole: 'Can open the Role List?',
  PermissionCodes.sysViewRoleDetails: 'Can view role details?',
  PermissionCodes.sysViewUser: 'Can open the User List?',
  PermissionCodes.sysManageUser: 'Can manage user accounts?',
  PermissionCodes.sysCreateUser: 'Can create a user?',
  PermissionCodes.tnaExport: 'Can export T&A?',
  PermissionCodes.tnaPrint: 'Can print T&A?',
  PermissionCodes.tnaViewDetails: 'Can view T&A details?',
  PermissionCodes.tnaViewList: 'Can open T&A?',
};
