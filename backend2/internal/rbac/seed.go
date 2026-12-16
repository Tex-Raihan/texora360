package rbac

import (
	"context"
	"fmt"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/internal/platform/dbmodel"
)

// Flat, non-CRUD capability permissions — these don't fit the 9-action
// resource scheme below (there's no "row" to own/list for "manage every
// role" or "manage every user account"), so they stay simple boolean
// grants, same as Phase 4 originally seeded them.
const (
	PermRBACManage = "rbac:manage"
	PermUserManage = "user:manage"
	// PermUserCreate creates a user account with a password and a role
	// (POST /users, "Create User" on the Role List). Granted per role by
	// the "Can create a user?" toggle (sys_create_user), apart from
	// user:manage, so a role can create accounts without managing them.
	PermUserCreate = "user:create"
	// PermUserView opens the User List (GET /users, GET /users/activities)
	// without changing anyone's role. Granted per role by "Can open the User
	// List?" (sys_view_user); user:manage includes it, so roles that already
	// manage users keep seeing the list.
	PermUserView = "user:view"
	// PermActivityRead widens the audit log from "what I did and what
	// happened to my group's records" to every row in it. It's a flat
	// grant, not a 9-action resource: activity rows are never created,
	// updated or deleted by a client, so view is the only action there is
	// (see controllers/activity_controller.go).
	PermActivityRead = "activity:read"
)

// Resource names for the action scheme (see dbmodel.AllActions). Each
// gets one permission key per action of the form "<resource>:<action>" — e.g.
// "costsheet:view.less", "costsheet:update.any".
//
// Only CostSheet is on this scheme so far — it's the reference
// implementation this whole extension was designed and tested against
// first. Buyer (and Item/ItemSets/OrderBreak/FeasibilityModel/
// FeasibilitySubModel/PriceQuotation/PI/ReviewInformation, which never had
// per-model permissions at all — they piggyback on CostSheet's grants via
// registry.go) are the mechanical follow-up: add a ResourceX constant here,
// an entry in resourceGrants below, and wire its AccessPolicy in
// controllers/registry.go the same way CostSheet's is wired.
const (
	ResourceCostSheet = "costsheet"
)

// Legacy flat permission keys, still governing Buyer until it's moved onto
// the 9-action scheme. Buyer's routes/controller are untouched by this
// pass — see seed.go's doc above.
const (
	PermBuyerRead   = "buyer:read"
	PermBuyerWrite  = "buyer:write"
	PermBuyerDelete = "buyer:delete"
)

// Supplier uses the same flat read/write/delete keys as Buyer, since its
// controller follows Buyer's (see controllers/supplier_controller.go).
const (
	PermSupplierRead = "supplier:read"
	// PermSupplierCreate adds a supplier (Suppliers List "Add Supplier"),
	// apart from supplier:write (edit) so a role can be allowed one without
	// the other.
	PermSupplierCreate = "supplier:create"
	PermSupplierWrite  = "supplier:write"
	PermSupplierDelete = "supplier:delete"
	// PermSupplierApprove approves or rejects an external supplier's
	// portal application (POST /suppliers/:id/approve|reject).
	PermSupplierApprove = "supplier:approve"
)

// SAP team permissions (controllers/sap_controller.go): importing SAP data
// and adding material requests, deleting SAP data, and approving or
// rejecting material requests. Reading SAP data needs only a staff token.
const (
	PermSapWrite         = "sap:write"
	PermSapDelete        = "sap:delete"
	PermSapDecideRequest = "sap:request.decide"
)

// PermSourcingGroupWrite adds USNs from the USN Pool to item groups and
// takes them out again (controllers/item_group_controller.go). Reading
// the pool and the groups needs only a staff token.
const PermSourcingGroupWrite = "sourcing:group.write"

// PermSourcingVerifyUsn answers the UNS Pool's "Verify Request" — the
// merchandiser confirming a nominated USN, which puts it back in the pool
// marked verified (controllers/uns_verify_controller.go). It is the
// merchandiser's action, not Sourcing's, so it is its own permission.
const PermSourcingVerifyUsn = "sourcing:verify.usn"

// PermSourcingBidWrite saves, schedules, launches, edits, cancels and
// deletes bidding events (controllers/bidding_event_controller.go).
// Reading them needs only a staff token.
const PermSourcingBidWrite = "sourcing:bid.write"

// Cost sheet approval chain (models.CostSheetApprovalStages): each stage's
// Approve and Send Back are separate grants, checked on the status change
// itself (controllers/cost_sheet_controller.go's checkCostSheetDecision).
// Deliberately not in the full-access grant loop below — only the stage's
// own role gets them by default (roleTemplateDefaults), so CAD or Source
// cannot approve on IE's, Audit's or the CEO's behalf.
const (
	PermCostSheetIeApprove     = "costsheet:ie.approve"
	PermCostSheetIeSendBack    = "costsheet:ie.send_back"
	PermCostSheetAuditApprove  = "costsheet:audit.approve"
	PermCostSheetAuditSendBack = "costsheet:audit.send_back"
	PermCostSheetCeoApprove    = "costsheet:ceo.approve"
	PermCostSheetCeoSendBack   = "costsheet:ceo.send_back"
)

// Bid quotation approval chain (models.BidQuotation): Audit, then the CEO,
// each approve or send back (controllers/bid_quotation_controller.go). Like
// the cost sheet ones, deliberately not in the full-access grant loop: only
// the Audit and CEO roles get them by default (roleTemplateDefaults).
const (
	PermQuotationAuditApprove  = "quotation:audit.approve"
	PermQuotationAuditSendBack = "quotation:audit.send_back"
	PermQuotationCeoApprove    = "quotation:ceo.approve"
	PermQuotationCeoSendBack   = "quotation:ceo.send_back"
)

// Order Book PO approval (models/po_status.go): Audit is the single
// approval gate for a submitted PO and for an edit request on an approved
// one (qty / FOB / PO number / cancellation). Like the cost sheet keys,
// deliberately not in the full-access grant loop: only the Audit role gets
// them by default (roleTemplateDefaults), so a merchant can't approve their
// own PO.
const (
	PermPoAuditApprove = "po:audit.approve"
	PermPoAuditReject  = "po:audit.reject"
	PermPoCeoApprove   = "po:ceo.approve"
	PermPoCeoReject    = "po:ceo.reject"
)

// Supplier PI approval (models/supplier_pi.go): Audit, then the CEO, approve
// or return. Deliberately not in the full-access grant loop either.
const (
	PermPiAuditApprove = "pi:audit.approve"
	PermPiAuditReturn  = "pi:audit.return"
	PermPiCeoApprove   = "pi:ceo.approve"
	PermPiCeoReturn    = "pi:ceo.return"
)

// RoleAccSap is the SAP / accounting team's role (it came over from the old
// backend's texora_accsap app with the SAP pages).
const RoleAccSap = "ACC_SAP"

// roleTemplateDefaults switches template codes on for a role by default:
// when its definition is first built (BackfillRoleDefinitions) and when a
// code is new to an existing definition (SeedRoleTemplateDefaults). Only
// ever for a code the role doesn't have yet, so an admin turning one off on
// the Role Permission page sticks.
var roleTemplateDefaults = map[string][]string{
	RoleAccSap: {
		"sap_view_data", "sap_upload_data", "sap_delete_data",
		"sap_view_request", "sap_create_request", "sap_decide_request",
	},
	"Source": {"src_view_pool", "src_view_group", "src_manage_group", "src_view_bid", "src_manage_bid", "src_view_bid_price", "src_view_bid_total", "src_view_bid_pnl"},
	// The cost sheet flow: the merchant drafts and submits, then IE, Audit
	// and the CEO each approve or send back at their own stage.
	// The merchandiser also answers the USN Pool's verification requests.
	"Merchandiser":     {"cs_view_list", "cs_save_draft", "cs_submit", "src_verify_usn"},
	"Head of Merchant": {"src_verify_usn", "sys_manage_buyer_group"},
	// IE reviews every cost sheet at its stage, so it also sees every order and
	// PO behind one (the Order Breakdown page lists the order's POs, which are
	// otherwise limited to the caller's own).
	"IE":    {"cs_view_list", "cs_view_all", "cs_ie_approve", "cs_ie_send_back"},
	"Audit": {"cs_view_list", "cs_audit_approve", "cs_audit_send_back", "pq_audit_approve", "pq_audit_send_back", "po_audit_approve", "po_audit_reject", "pi_audit_approve", "pi_audit_return", "src_view_bid_price", "src_view_bid_total", "src_view_bid_pnl"},
	// The CEO's Re-Bid (Price Approvals) re-launches and schedules a bid, which
	// takes the bidding codes.
	"CEO": {"cs_view_list", "cs_ceo_approve", "cs_ceo_send_back", "pq_ceo_approve", "pq_ceo_send_back", "po_ceo_approve", "po_ceo_reject", "pi_ceo_approve", "pi_ceo_return", "src_view_bid", "src_manage_bid", "src_view_bid_price", "src_view_bid_total", "src_view_bid_pnl"},

	// Head of CAD sees every cost sheet and decides, per CAD user, which
	// buyers' sheets that user works on (cad_buyer.go).
	RoleHeadOfCAD: {"cs_view_list", "cs_view_less", "cs_view_all", "cs_cad_price", "cs_cad_consume", "cs_cad_value", "cs_assign_cad_buyer", "sys_manage_buyer_group"},
}

// RoleSupplier is the role every self-registered external supplier gets
// (controllers/supplier_portal_controller.go). It holds no permissions and
// is kept off every staff route by authz.DenyRole in routes.go; its only
// routes are the /supplier-portal group.
const RoleSupplier = "Supplier"

// baselineRoles mirrors backend's existing informal privileged-role list
// (see backend/controllers/base_controller.go's privilegedRoles map —
// Audit/CEO/IE/CAD/Source/ACC_SAP/ADMIN/"Head of Merchant") plus
// "Merchandiser", the standard non-privileged operator role backend2's own
// getRoleBasedResetURL already treats as a distinct role.
//
// Sanjana's 8 named roles (Admin, Head of Merchant, Merchandiser, Ceo,
// Source, Audit, CAD, IE) map onto 8 of these 9 by identity/case
// (Admin->ADMIN, Ceo->CEO, ...) — per her explicit instruction, existing
// Role rows/users.role data are NOT renamed to match her casing. ACC_SAP
// isn't in her list but exists in real seeded/assigned data, so it stays in
// the full-access tier below rather than being silently dropped.
var baselineRoles = []string{
	"ADMIN", "CEO", "Audit", "IE", "CAD", "Source", "ACC_SAP", "Head of Merchant",
	"Merchandiser", RoleHeadOfCAD,
	RoleGrantViewer, RoleGrantEditor,
	RoleSupplier,
}

// Roles meant for sharing a single row (ResourceGrant), not for membership.
// Neither holds a share action, so a grantee cannot share further.
const (
	RoleGrantViewer = "Viewer"
	RoleGrantEditor = "Editor"
)

// fullAccessRoles get every action on every resource in the 9-action scheme,
// plus rbac:manage/user:manage — the direct equivalent of backend's
// privilegedRoles map, which let every one of these roles see/edit every
// row regardless of who created it. A role listed for a resource in
// resourceGrants gets that narrower set on that resource instead (CAD on
// CostSheet).
var fullAccessRoles = map[string]bool{
	"ADMIN": true, "CEO": true, "Audit": true, "IE": true, "CAD": true,
	"Source": true, "ACC_SAP": true, "Head of Merchant": true,
}

// resourceGrants is the narrower, non-full-access grant for each resource —
// roles not listed here (and not in fullAccessRoles) get nothing on that
// resource. This is the table to edit when a role's access on a given
// resource needs to change; Seed below is purely mechanical from here on.
//
// Merchandiser: create + view.less + patch.less + update.mine + delete.mine
// on CostSheet — can create/edit/delete its own rows with the CostSheet
// summary DTO's field set on PATCH, but never sees or touches another
// user's cost sheet, and never gets a full-field PATCH/PUT on any row
// (including its own) via patch.all/update.any. It can also share its own
// rows (share.mine) with other users or groups.
//
// Viewer/Editor are the roles a ResourceGrant hands out on one shared row.
// They hold no share action, so a grantee cannot pass access on.
var resourceGrants = map[string]map[string][]string{
	ResourceCostSheet: {
		"Merchandiser": {
			dbmodel.ActionViewLess, dbmodel.ActionPatchLess, dbmodel.ActionCreate,
			dbmodel.ActionUpdateMine, dbmodel.ActionDeleteMine, dbmodel.ActionShareMine,
		},
		// CAD sees and edits only the sheets of the buyers Head of CAD
		// assigned it (cad_buyer.go) plus its own; view.less keeps the list
		// pages open to it.
		RoleCAD:         {dbmodel.ActionViewLess},
		RoleGrantViewer: {dbmodel.ActionViewAll},
		RoleGrantEditor: {dbmodel.ActionViewAll, dbmodel.ActionPatchAll, dbmodel.ActionUpdateAny},
	},
}

// resourcePermissions builds the Permission rows for resource, with a
// human-readable description per action.
func resourcePermissions(resource string) []Permission {
	descriptions := map[string]string{
		dbmodel.ActionViewLess:   "View own/shared %s rows (summary fields)",
		dbmodel.ActionViewAll:    "View every %s row (full fields)",
		dbmodel.ActionPatchLess:  "Partially update own/assigned %s rows (summary fields only)",
		dbmodel.ActionPatchAll:   "Partially update any %s row (any field)",
		dbmodel.ActionCreate:     "Create a new %s",
		dbmodel.ActionUpdateMine: "Fully replace own/assigned %s rows",
		dbmodel.ActionUpdateAny:  "Fully replace any %s row",
		dbmodel.ActionDeleteMine: "Soft-delete own/assigned %s rows",
		dbmodel.ActionDeleteAny:  "Soft-delete any %s row",
		dbmodel.ActionShareMine:  "Share own %s rows with other users/groups",
		dbmodel.ActionShareAny:   "Share any %s row with other users/groups",
	}
	perms := make([]Permission, 0, len(dbmodel.AllActions))
	for _, action := range dbmodel.AllActions {
		perms = append(perms, Permission{
			Key:         resource + ":" + action,
			Description: fmt.Sprintf(descriptions[action], resource),
		})
	}
	return perms
}

// permissionTemplates is the starter catalog for RolePermissionTemplate.
// Codes follow <section prefix>_<verb>_<subject> in lower snake_case (see the
// permcode validator). The cost-sheet rows mirror dbmodel.AllActions; Value is
// each permission's default granted state.
//
// The sections after cost_sheet's own rows follow the Flutter app's pages —
// one section per nav module (order_book, order_projection, capacity_board,
// tna, price_approval, efficiency, buyer, factory, dashboard) and a
// view / edit / output split per module. Add a row here when a page gains an
// action; SeedPermissionTemplates inserts whatever is missing on the next
// boot and never touches rows that exist.
var permissionTemplates = []RolePermissionTemplate{
	{Code: "sys_create_group", Name: "Can create group?", Section: "system", SubSection: "sys_group"},
	{Code: "sys_group_base_role", Name: "Is a group-based role?", Section: "system", SubSection: "sys_group"},
	{Code: "sys_manage_group", Name: "Can edit, move or deactivate groups?", Section: "system", SubSection: "sys_group"},
	{Code: "sys_manage_member", Name: "Can add or remove group members?", Section: "system", SubSection: "sys_group"},
	{Code: "sys_manage_buyer_group", Name: "Can manage access groups (GID)?", Section: "system", SubSection: "sys_group"},
	{Code: "sys_manage_role", Name: "Can manage roles and their permissions?", Section: "system", SubSection: "sys_role"},
	{Code: "sys_view_user", Name: "Can open the User List?", Section: "system", SubSection: "sys_user"},
	{Code: "sys_manage_user", Name: "Can manage user accounts?", Section: "system", SubSection: "sys_user"},
	{Code: "sys_create_user", Name: "Can create a user?", Section: "system", SubSection: "sys_user"},
	{Code: "cs_view_less", Name: "Can view own or shared cost sheets?", Section: "cost_sheet", SubSection: "cs_view", Value: true},
	{Code: "cs_view_all", Name: "Can view every cost sheet?", Section: "cost_sheet", SubSection: "cs_view"},
	{Code: "cs_create", Name: "Can create a cost sheet?", Section: "cost_sheet", SubSection: "cs_edit", Value: true},
	{Code: "cs_patch_less", Name: "Can partially edit own cost sheets (summary fields)?", Section: "cost_sheet", SubSection: "cs_edit", Value: true},
	{Code: "cs_patch_all", Name: "Can partially edit any cost sheet?", Section: "cost_sheet", SubSection: "cs_edit"},
	{Code: "cs_update_mine", Name: "Can fully edit own cost sheets?", Section: "cost_sheet", SubSection: "cs_edit", Value: true},
	{Code: "cs_update_any", Name: "Can fully edit any cost sheet?", Section: "cost_sheet", SubSection: "cs_edit"},
	{Code: "cs_delete_mine", Name: "Can delete own cost sheets?", Section: "cost_sheet", SubSection: "cs_action_permission", Value: true},
	{Code: "cs_delete_any", Name: "Can delete any cost sheet?", Section: "cost_sheet", SubSection: "cs_action_permission"},
	{Code: "cs_share_mine", Name: "Can share own cost sheets?", Section: "cost_sheet", SubSection: "cs_action_permission", Value: true},
	{Code: "cs_share_any", Name: "Can share any cost sheet?", Section: "cost_sheet", SubSection: "cs_action_permission"},
	{Code: "cs_cad_price", Name: "Can CAD see and edit price?", Section: "cost_sheet", SubSection: "cs_cad_permission"},
	{Code: "cs_cad_consume", Name: "Can CAD see and edit consumption?", Section: "cost_sheet", SubSection: "cs_cad_permission"},
	{Code: "cs_cad_value", Name: "Can CAD see and edit value?", Section: "cost_sheet", SubSection: "cs_cad_permission"},
	{Code: "cs_assign_cad_buyer", Name: "Can assign buyers to CAD users?", Section: "cost_sheet", SubSection: "cs_cad_permission"},
	{Code: "cs_ie_smv", Name: "Can IE see and edit SMV?", Section: "cost_sheet", SubSection: "cs_ie_permission"},
	{Code: "cs_audit_all", Name: "Can Audit access every cost sheet area?", Section: "cost_sheet", SubSection: "cs_audit_permission"},
	{Code: "cs_ceo_all", Name: "Can CEO access every cost sheet area?", Section: "cost_sheet", SubSection: "cs_ceo_permission"},
	{Code: "cs_merchant_operational_breakdown", Name: "Can Merchant access Operational Breakdown?", Section: "cost_sheet", SubSection: "cs_merchant_permission"},
	{Code: "cs_merchant_fabric", Name: "Can Merchant access Fabric?", Section: "cost_sheet", SubSection: "cs_merchant_permission"},
	{Code: "cs_merchant_stitching_trims", Name: "Can Merchant access Stitching Trims?", Section: "cost_sheet", SubSection: "cs_merchant_permission"},
	{Code: "cs_merchant_finishing_packing_trims", Name: "Can Merchant access Finishing & Packing Trims?", Section: "cost_sheet", SubSection: "cs_merchant_permission"},
	{Code: "cs_merchant_value_addition", Name: "Can Merchant access Value Addition?", Section: "cost_sheet", SubSection: "cs_merchant_permission"},
	{Code: "cs_merchant_other_charge", Name: "Can Merchant access Other Charge?", Section: "cost_sheet", SubSection: "cs_merchant_permission"},
	{Code: "cs_merchant_revision_log", Name: "Can Merchant access Revision Log?", Section: "cost_sheet", SubSection: "cs_merchant_permission"},
	{Code: "dash_view_page", Name: "Can open the Dashboard?", Section: "dashboard", SubSection: "dash_view"},
	{Code: "ob_view_list", Name: "Can open the Order Book list?", Section: "order_book", SubSection: "ob_view"},
	{Code: "ob_view_details", Name: "Can view order details?", Section: "order_book", SubSection: "ob_view"},
	{Code: "ob_view_drafts", Name: "Can view the draft order list?", Section: "order_book", SubSection: "ob_view"},
	{Code: "ob_create_order", Name: "Can create an order?", Section: "order_book", SubSection: "ob_edit"},
	{Code: "ob_edit_order", Name: "Can edit an order?", Section: "order_book", SubSection: "ob_edit"},
	{Code: "ob_delete_order", Name: "Can delete an order or draft?", Section: "order_book", SubSection: "ob_edit"},
	{Code: "ob_repeat_order", Name: "Can repeat an order?", Section: "order_book", SubSection: "ob_edit"},
	{Code: "ob_convert_costing", Name: "Can convert a development order to costing?", Section: "order_book", SubSection: "ob_edit"},
	{Code: "ob_add_po", Name: "Can add a PO to an order?", Section: "order_book", SubSection: "ob_po"},
	{Code: "ob_edit_po", Name: "Can edit a PO?", Section: "order_book", SubSection: "ob_po"},
	{Code: "ob_delete_po", Name: "Can delete a PO?", Section: "order_book", SubSection: "ob_po"},
	{Code: "po_audit_approve", Name: "Can approve a PO or a PO edit request?", Section: "order_book", SubSection: "ob_po_approval"},
	{Code: "po_audit_reject", Name: "Can reject a PO or a PO edit request?", Section: "order_book", SubSection: "ob_po_approval"},
	{Code: "po_ceo_approve", Name: "Can CEO approve a PO (after Audit)?", Section: "order_book", SubSection: "ob_po_approval"},
	{Code: "po_ceo_reject", Name: "Can CEO reject a PO (after Audit)?", Section: "order_book", SubSection: "ob_po_approval"},
	{Code: "op_view_list", Name: "Can open Order Projection?", Section: "order_projection", SubSection: "op_view"},
	{Code: "op_view_dropped", Name: "Can view dropped orders?", Section: "order_projection", SubSection: "op_view"},
	{Code: "op_create_projection", Name: "Can add a projection?", Section: "order_projection", SubSection: "op_edit"},
	{Code: "op_edit_projection", Name: "Can edit a projection?", Section: "order_projection", SubSection: "op_edit"},
	{Code: "op_confirm_order", Name: "Can confirm a projected order?", Section: "order_projection", SubSection: "op_edit"},
	{Code: "op_drop_order", Name: "Can drop a projected order?", Section: "order_projection", SubSection: "op_edit"},
	{Code: "op_manage_block_capacity", Name: "Can add or edit block capacity?", Section: "order_projection", SubSection: "op_capacity"},
	{Code: "cb_view_board", Name: "Can open the Capacity Board?", Section: "capacity_board", SubSection: "cb_view"},
	{Code: "tna_view_list", Name: "Can open T&A?", Section: "tna", SubSection: "tna_view"},
	{Code: "tna_view_details", Name: "Can view T&A details?", Section: "tna", SubSection: "tna_view"},
	{Code: "tna_export", Name: "Can export T&A?", Section: "tna", SubSection: "tna_output"},
	{Code: "tna_print", Name: "Can print T&A?", Section: "tna", SubSection: "tna_output"},
	{Code: "cs_view_list", Name: "Can open the Cost Sheet list?", Section: "cost_sheet", SubSection: "cs_view"},
	{Code: "cs_export", Name: "Can export cost sheets?", Section: "cost_sheet", SubSection: "cs_output"},
	{Code: "cs_print", Name: "Can print cost sheets?", Section: "cost_sheet", SubSection: "cs_output"},
	{Code: "cs_upload_artwork", Name: "Can upload art work?", Section: "cost_sheet", SubSection: "cs_workflow"},
	{Code: "cs_assign_user", Name: "Can assign users to a cost sheet?", Section: "cost_sheet", SubSection: "cs_workflow"},
	{Code: "cs_save_draft", Name: "Can save a cost sheet as draft?", Section: "cost_sheet", SubSection: "cs_workflow"},
	{Code: "cs_submit", Name: "Can submit a cost sheet?", Section: "cost_sheet", SubSection: "cs_workflow"},
	{Code: "cs_ie_approve", Name: "Can IE approve a cost sheet?", Section: "cost_sheet", SubSection: "cs_approval"},
	{Code: "cs_ie_send_back", Name: "Can IE send a cost sheet back?", Section: "cost_sheet", SubSection: "cs_approval"},
	{Code: "cs_audit_approve", Name: "Can Audit approve a cost sheet?", Section: "cost_sheet", SubSection: "cs_approval"},
	{Code: "cs_audit_send_back", Name: "Can Audit send a cost sheet back?", Section: "cost_sheet", SubSection: "cs_approval"},
	{Code: "cs_ceo_approve", Name: "Can CEO approve a cost sheet?", Section: "cost_sheet", SubSection: "cs_approval"},
	{Code: "cs_ceo_send_back", Name: "Can CEO send a cost sheet back?", Section: "cost_sheet", SubSection: "cs_approval"},
	{Code: "pa_view_list", Name: "Can open Price Approvals?", Section: "price_approval", SubSection: "pa_view"},
	{Code: "pa_view_details", Name: "Can view price approval details?", Section: "price_approval", SubSection: "pa_view"},
	{Code: "pa_approve", Name: "Can approve a price quotation?", Section: "price_approval", SubSection: "pa_decision"},
	{Code: "pa_send_back", Name: "Can send a price quotation back?", Section: "price_approval", SubSection: "pa_decision"},
	{Code: "pq_audit_approve", Name: "Can Audit approve a bid quotation?", Section: "price_approval", SubSection: "pq_approval"},
	{Code: "pq_audit_send_back", Name: "Can Audit send a bid quotation back?", Section: "price_approval", SubSection: "pq_approval"},
	{Code: "pq_ceo_approve", Name: "Can CEO approve a bid quotation?", Section: "price_approval", SubSection: "pq_approval"},
	{Code: "pq_ceo_send_back", Name: "Can CEO send a bid quotation back (or set a target)?", Section: "price_approval", SubSection: "pq_approval"},
	{Code: "pi_audit_approve", Name: "Can Audit approve a supplier's PI?", Section: "pi_management", SubSection: "pi_approval"},
	{Code: "pi_audit_return", Name: "Can Audit return a supplier's PI?", Section: "pi_management", SubSection: "pi_approval"},
	{Code: "pi_ceo_approve", Name: "Can CEO approve a supplier's PI (after Audit)?", Section: "pi_management", SubSection: "pi_approval"},
	{Code: "pi_ceo_return", Name: "Can CEO return a supplier's PI (after Audit)?", Section: "pi_management", SubSection: "pi_approval"},
	{Code: "eff_view_report", Name: "Can open the Efficiency Report?", Section: "efficiency", SubSection: "eff_view"},
	{Code: "eff_create_efficiency", Name: "Can add efficiency data?", Section: "efficiency", SubSection: "eff_edit"},
	{Code: "eff_edit_efficiency", Name: "Can edit efficiency data?", Section: "efficiency", SubSection: "eff_edit"},
	{Code: "eff_manage_other_data", Name: "Can add or edit other data?", Section: "efficiency", SubSection: "eff_edit"},
	{Code: "by_view_list", Name: "Can open the Buyer List?", Section: "buyer", SubSection: "by_view"},
	{Code: "by_view_details", Name: "Can view buyer details?", Section: "buyer", SubSection: "by_view"},
	{Code: "by_create", Name: "Can add a buyer?", Section: "buyer", SubSection: "by_edit"},
	{Code: "by_edit", Name: "Can edit a buyer?", Section: "buyer", SubSection: "by_edit"},
	{Code: "by_delete", Name: "Can delete a buyer?", Section: "buyer", SubSection: "by_edit"},
	{Code: "by_upload_document", Name: "Can upload buyer pictures and documents?", Section: "buyer", SubSection: "by_edit"},
	{Code: "sup_approve_application", Name: "Can approve or reject supplier applications?", Section: "supplier", SubSection: "sup_review"},
	{Code: "sap_view_data", Name: "Can open MM List (BOM and Material List)?", Section: "sap", SubSection: "sap_view"},
	{Code: "sap_upload_data", Name: "Can upload MM List Excel files?", Section: "sap", SubSection: "sap_edit"},
	{Code: "sap_delete_data", Name: "Can delete MM List data?", Section: "sap", SubSection: "sap_edit"},
	{Code: "sap_view_request", Name: "Can open Material Requests?", Section: "sap", SubSection: "sap_view"},
	{Code: "sap_create_request", Name: "Can add a material request?", Section: "sap", SubSection: "sap_edit"},
	{Code: "sap_decide_request", Name: "Can approve or reject material requests?", Section: "sap", SubSection: "sap_decision"},
	{Code: "src_view_pool", Name: "Can open the USN Pool?", Section: "sourcing", SubSection: "src_view"},
	{Code: "src_view_group", Name: "Can open Item's Groups?", Section: "sourcing", SubSection: "src_view"},
	{Code: "src_manage_group", Name: "Can add USNs to item groups and remove them?", Section: "sourcing", SubSection: "src_edit"},
	{Code: "src_view_bid", Name: "Can open Launch Bidding?", Section: "sourcing", SubSection: "src_view"},
	{Code: "src_manage_bid", Name: "Can save, schedule, launch and cancel bidding?", Section: "sourcing", SubSection: "src_edit"},
	// Active Bids List: each of the supplier table's Supplier Bid Price (and
	// the price trend), Total Bid Value and P&L columns shows unblurred with
	// its own code; without it that column shows blurred, except on an
	// offline offer the user keyed in themselves.
	{Code: "src_view_bid_price", Name: "Can see supplier bid price?", Section: "sourcing", SubSection: "src_view"},
	{Code: "src_view_bid_total", Name: "Can see total bid value?", Section: "sourcing", SubSection: "src_view"},
	{Code: "src_view_bid_pnl", Name: "Can see bid P&L?", Section: "sourcing", SubSection: "src_view"},
	{Code: "src_verify_usn", Name: "Can verify USNs sent for verification?", Section: "sourcing", SubSection: "src_edit"},
	{Code: "src_create_supplier", Name: "Can add a supplier?", Section: "sourcing", SubSection: "src_supplier"},
	{Code: "src_edit_supplier", Name: "Can edit a supplier?", Section: "sourcing", SubSection: "src_supplier"},
	{Code: "src_delete_supplier", Name: "Can delete a supplier?", Section: "sourcing", SubSection: "src_supplier"},
	{Code: "fac_view_list", Name: "Can open the Factory List?", Section: "factory", SubSection: "fac_view"},
	{Code: "fac_view_config", Name: "Can view factory configuration?", Section: "factory", SubSection: "fac_view"},
	{Code: "fac_create", Name: "Can add a factory?", Section: "factory", SubSection: "fac_edit"},
	{Code: "fac_edit", Name: "Can edit a factory?", Section: "factory", SubSection: "fac_edit"},
	{Code: "fac_delete", Name: "Can delete a factory?", Section: "factory", SubSection: "fac_edit"},
	{Code: "fac_manage_config", Name: "Can add or edit factory configuration?", Section: "factory", SubSection: "fac_edit"},
	{Code: "fac_export", Name: "Can export factory data to Excel?", Section: "factory", SubSection: "fac_output"},
	{Code: "sys_view_role", Name: "Can open the Role List?", Section: "system", SubSection: "sys_role"},
	{Code: "sys_view_role_details", Name: "Can view role details?", Section: "system", SubSection: "sys_role"},
	{Code: "sys_create_role", Name: "Can add a role?", Section: "system", SubSection: "sys_role"},
	{Code: "sys_edit_role", Name: "Can edit a role?", Section: "system", SubSection: "sys_role"},
	{Code: "sys_delete_role", Name: "Can delete a role?", Section: "system", SubSection: "sys_role"},
}

// Seed idempotently inserts the baseline roles/permissions/grants above.
// Safe to call on every boot (matching config.ConnectDB's existing
// AutoMigrate-on-every-startup convention) — every insert is
// conflict-tolerant, so re-running it never duplicates or errors.
func Seed(ctx context.Context, db *gorm.DB) error {
	for _, name := range baselineRoles {
		if err := db.WithContext(ctx).
			Clauses(clause.OnConflict{Columns: []clause.Column{{Name: "name"}}, DoNothing: true}).
			Create(&Role{Name: name}).Error; err != nil {
			return err
		}
	}

	flatPermissions := []Permission{
		{Key: PermBuyerRead, Description: "View buyers"},
		{Key: PermBuyerWrite, Description: "Create/update buyers"},
		{Key: PermBuyerDelete, Description: "Delete buyers"},
		{Key: PermSupplierRead, Description: "View suppliers"},
		{Key: PermSupplierCreate, Description: "Add suppliers"},
		{Key: PermSupplierWrite, Description: "Edit suppliers"},
		{Key: PermSupplierDelete, Description: "Delete suppliers"},
		{Key: PermSupplierApprove, Description: "Approve/reject supplier applications"},
		{Key: PermSapWrite, Description: "Import SAP data and add material requests"},
		{Key: PermSapDelete, Description: "Delete SAP data"},
		{Key: PermSapDecideRequest, Description: "Approve/reject material requests"},
		{Key: PermSourcingGroupWrite, Description: "Add USNs to item groups and remove them"},
		{Key: PermSourcingVerifyUsn, Description: "Verify USNs sent for verification"},
		{Key: PermSourcingBidWrite, Description: "Save, schedule, launch and cancel bidding events"},
		{Key: PermCostSheetIeApprove, Description: "Approve a cost sheet at the IE stage"},
		{Key: PermCostSheetIeSendBack, Description: "Send a cost sheet back at the IE stage"},
		{Key: PermCostSheetAuditApprove, Description: "Approve a cost sheet at the Audit stage"},
		{Key: PermCostSheetAuditSendBack, Description: "Send a cost sheet back at the Audit stage"},
		{Key: PermCostSheetCeoApprove, Description: "Approve a cost sheet at the CEO stage"},
		{Key: PermCostSheetCeoSendBack, Description: "Send a cost sheet back at the CEO stage"},
		{Key: PermPoAuditApprove, Description: "Approve a submitted PO or a PO edit request (Order Book)"},
		{Key: PermPoAuditReject, Description: "Reject a submitted PO or a PO edit request (Order Book)"},
		{Key: PermPoCeoApprove, Description: "Give the final (CEO) approval to a PO Audit approved (Order Book)"},
		{Key: PermPoCeoReject, Description: "Reject a PO at the CEO stage (Order Book)"},
		{Key: PermQuotationAuditApprove, Description: "Approve a bid quotation at the Audit stage"},
		{Key: PermQuotationAuditSendBack, Description: "Send a bid quotation back at the Audit stage"},
		{Key: PermQuotationCeoApprove, Description: "Approve a bid quotation at the CEO stage"},
		{Key: PermQuotationCeoSendBack, Description: "Send a bid quotation back at the CEO stage"},
		{Key: PermPiAuditApprove, Description: "Approve a supplier's PI at the Audit stage"},
		{Key: PermPiAuditReturn, Description: "Return a supplier's PI at the Audit stage"},
		{Key: PermPiCeoApprove, Description: "Approve a supplier's PI at the CEO stage"},
		{Key: PermPiCeoReturn, Description: "Return a supplier's PI at the CEO stage"},
		{Key: PermRBACManage, Description: "Manage roles, permissions, groups, and assignments"},
		{Key: PermUserManage, Description: "Manage user accounts"},
		{Key: PermUserCreate, Description: "Create user accounts with a password and a role"},
		{Key: PermUserView, Description: "Open the User List and its activity log"},
		{Key: PermActivityRead, Description: "View the full activity log for every record"},
		{Key: PermCadAssignBuyer, Description: "Assign buyers to CAD users (which cost sheets each one sees)"},
		{Key: PermBuyerGroupManage, Description: "Create access groups (GID) and choose their buyers and members"},
	}
	for _, p := range flatPermissions {
		if err := db.WithContext(ctx).
			Clauses(clause.OnConflict{Columns: []clause.Column{{Name: "key"}}, DoNothing: true}).
			Create(&p).Error; err != nil {
			return err
		}
	}

	rpRepo := NewRolePermissionRepo(db)
	// Once a role has been saved on the Role Permission page, that page owns
	// every key a template maps to: Seed stops granting those keys to it, so
	// an admin's untick survives a restart. Keys no template maps (buyer:*,
	// activity:read, ...) are still granted every boot.
	configured, err := configuredRoles(ctx, db)
	if err != nil {
		return err
	}
	templateKeys := make(map[string]bool, len(templatePermissionKeys))
	for _, k := range templatePermissionKeys {
		templateKeys[k] = true
	}
	grantFlat := func(role, key string) error {
		if configured[role] && templateKeys[key] {
			return nil
		}
		return rpRepo.Grant(ctx, role, key)
	}

	for _, role := range baselineRoles {
		if !fullAccessRoles[role] {
			continue
		}
		for resource, roleActions := range resourceGrants {
			if _, narrowed := roleActions[role]; narrowed {
				continue // seeded with its narrower set below
			}
			if err := seedResourcePermissionsAndGrant(ctx, db, grantFlat, resource, role, dbmodel.AllActions); err != nil {
				return err
			}
		}
		for _, key := range []string{
			PermBuyerRead, PermBuyerWrite, PermBuyerDelete,
			PermSupplierRead, PermSupplierCreate, PermSupplierWrite, PermSupplierDelete, PermSupplierApprove,
			PermSapWrite, PermSapDelete, PermSapDecideRequest,
			PermSourcingGroupWrite, PermSourcingBidWrite, PermSourcingVerifyUsn,
			PermRBACManage, PermUserManage, PermActivityRead,
		} {
			if err := grantFlat(role, key); err != nil {
				return err
			}
		}
	}

	// ADMIN sees every action in the app (PermissionBypassRole), Create User
	// included, so it holds user:create too. Every other role gets it only
	// from its "Can create a user?" toggle (SyncRoleDefinition).
	if err := grantFlat(PermissionBypassRole, PermUserCreate); err != nil {
		return err
	}
	if err := grantFlat(PermissionBypassRole, PermUserView); err != nil {
		return err
	}
	if err := grantFlat(PermissionBypassRole, PermCadAssignBuyer); err != nil {
		return err
	}
	if err := grantFlat(PermissionBypassRole, PermBuyerGroupManage); err != nil {
		return err
	}

	// Narrower, resource-specific grants (currently just Merchandiser on
	// CostSheet) — see resourceGrants' doc above.
	for resource, roleActions := range resourceGrants {
		for role, actions := range roleActions {
			if err := seedResourcePermissionsAndGrant(ctx, db, grantFlat, resource, role, actions); err != nil {
				return err
			}
		}
	}

	// Merchandiser: can create/edit buyers (buyer:write) but deliberately
	// does NOT get buyer:read — it only ever sees rows it created itself.
	// Buyer stays on the legacy flat scheme until it's moved onto the
	// 9-action one (see this file's doc comment).
	if err := grantFlat("Merchandiser", PermBuyerWrite); err != nil {
		return err
	}
	// Same for suppliers: Merchandiser creates/edits them, but deleting
	// one needs supplier:delete, which only the full-access roles hold.
	if err := grantFlat("Merchandiser", PermSupplierWrite); err != nil {
		return err
	}
	if err := grantFlat("Merchandiser", PermSupplierCreate); err != nil {
		return err
	}

	return nil
}

// retiredTemplateCodes are catalog codes taken out: src_view_bid_value
// was split into src_view_bid_price, src_view_bid_total and
// src_view_bid_pnl; by_approve went with the buyer approval step (buyers
// are activated by whoever edits them, migration 0068).
var retiredTemplateCodes = []string{"src_view_bid_value", "by_approve"}

// SeedPermissionTemplates idempotently inserts the starter
// RolePermissionTemplate catalog. Kept apart from Seed so the catalog table
// is only needed where it is used; existing rows are never overwritten, so
// admin edits to a name or default value survive a restart.
func SeedPermissionTemplates(ctx context.Context, db *gorm.DB) error {
	// Codes taken out of the catalog: drop their rows so the Role Permission
	// page stops offering them.
	if err := db.WithContext(ctx).Where("code IN ?", retiredTemplateCodes).
		Delete(&RolePermissionTemplate{}).Error; err != nil {
		return err
	}
	for _, t := range append(append([]RolePermissionTemplate{}, permissionTemplates...), sidebarTemplates()...) {
		if err := db.WithContext(ctx).
			Clauses(clause.OnConflict{Columns: []clause.Column{{Name: "code"}}, DoNothing: true}).
			Create(&t).Error; err != nil {
			return err
		}
	}
	return nil
}

// seedResourcePermissionsAndGrant inserts resource's 9 Permission rows
// (idempotent, safe to call once per resource regardless of how many roles
// need grants against it) and grants role every key in actions.
func seedResourcePermissionsAndGrant(ctx context.Context, db *gorm.DB, grant func(role, key string) error, resource, role string, actions []string) error {
	for _, p := range resourcePermissions(resource) {
		if err := db.WithContext(ctx).
			Clauses(clause.OnConflict{Columns: []clause.Column{{Name: "key"}}, DoNothing: true}).
			Create(&p).Error; err != nil {
			return err
		}
	}
	for _, action := range actions {
		if err := grant(role, resource+":"+action); err != nil {
			return err
		}
	}
	return nil
}

// configuredRoles is the set of role names whose Role Permission page
// selections are stored (permissions IS NOT NULL).
func configuredRoles(ctx context.Context, db *gorm.DB) (map[string]bool, error) {
	var names []string
	if err := db.WithContext(ctx).Model(&Role{}).Where("permissions IS NOT NULL").
		Pluck("name", &names).Error; err != nil {
		return nil, err
	}
	out := make(map[string]bool, len(names))
	for _, n := range names {
		out[n] = true
	}
	return out, nil
}
