package rbac

import (
	"context"
	"encoding/json"
	"fmt"
	"sort"

	"gorm.io/datatypes"
	"gorm.io/gorm"
)

// SidebarSection is the RolePermissionTemplate section of the sidebar
// codes: one "nav_<entry>" code per Flutter sidebar entry
// (texora360/lib/models/nav_item.dart — NavItem.sidebarCode). With the code
// off, the entry is hidden from the role's sidebar. They are edited on the
// Add / Edit Role page's "Sidebar Permission" card.
//
// Every role has them on by default (a new code is switched on for every
// existing role by SeedSidebarDefaults), so adding an entry never takes a
// menu away from anyone; an admin turns one off per role.
const SidebarSection = "sidebar"
const SupplierSidebarSection = "supplier_sidebar"

// sidebarDefaultOn is whether a sidebar template starts switched on for
func sidebarDefaultOn(section, roleName string) bool {
	if roleName == RoleSupplier {
		return section == SupplierSidebarSection
	}
	return section == SidebarSection
}

// sidebarEntry is one sidebar entry: its NavItem.sidebarCode, label and the
// sidebar group it sits under (the template's SubSection).
type sidebarEntry struct{ code, label, group string }

// sidebarEntries mirrors the Flutter sidebar, in its order. Keep it in step
// with nav_item.dart: a NavItem's code is "nav_" + its id in snake_case.
var sidebarEntries = []sidebarEntry{
	{"nav_all_widget", "All Widget", "nav_main"},
	{"nav_dashboard", "Dashboard", "nav_main"},
	{"nav_procurement_dashboard", "Procurement Dashboard", "nav_main"},

	{"nav_order_book", "Order Book", "nav_sales_order"},
	{"nav_po_approvals", "PO Approvals", "nav_sales_order"},
	{"nav_order_projection", "Order Projection", "nav_sales_order"},
	{"nav_capacity_board", "Capacity Board", "nav_sales_order"},
	{"nav_tna", "T&A", "nav_sales_order"},

	{"nav_cost_sheet", "Cost sheet", "nav_costing_pricing"},
	{"nav_requisition_sample", "Requisition Sample", "nav_costing_pricing"},
	{"nav_pending_mat_info", "Pending Mat. Info", "nav_costing_pricing"},
	{"nav_price_approvals", "Price Approvals", "nav_costing_pricing"},
	{"nav_efficiency", "Efficiency", "nav_costing_pricing"},

	{"nav_materials_booking", "Materials Booking", "nav_procurement_materials"},
	{"nav_mat_inventory", "Mat. Inventory", "nav_procurement_materials"},

	{"nav_pi_management", "PI Management", "nav_commercial_management"},
	{"nav_pi_approvals", "PI Approvals", "nav_commercial_management"},
	{"nav_po_management", "PO Management", "nav_commercial_management"},
	{"nav_payment_manager", "Payment Manager", "nav_commercial_management"},

	{"nav_line_planning_board", "Line Planning Board", "nav_production_planning"},

	{"nav_reports", "Reports", "nav_reports_analytics"},
	{"nav_production_file_prepare", "Production File Prepare", "nav_reports_analytics"},

	{"nav_sap_data", "MM List", "nav_sap"},
	{"nav_sap_material_requests", "Material Requests", "nav_sap"},

	{"nav_buyer_list", "Buyer List", "nav_buyer_management"},
	{"nav_factory_list", "Factory List", "nav_buyer_management"},
	{"nav_factory_configuration", "Factory Configuration", "nav_buyer_management"},

	{"nav_uns_pool", "USN Pool", "nav_sourcing_management"},
	{"nav_items_groups", "Item's Groups", "nav_sourcing_management"},
	{"nav_waiting_price_bidding", "Waiting Price Bidding", "nav_sourcing_management"},
	{"nav_active_bids_list", "Active Bids List", "nav_sourcing_management"},
	{"nav_schedule_bid_list", "Schedule Bid List", "nav_sourcing_management"},
	{"nav_pending_approvals", "Pending Approvals", "nav_sourcing_management"},
	{"nav_awarded_list", "Awarded List", "nav_sourcing_management"},
	{"nav_suppliers_list", "Suppliers List", "nav_sourcing_management"},

	{"nav_ceo_cost_sheet", "Cost Sheet (CEO)", "nav_ceo_dashboard"},
	{"nav_ceo_price_approvals", "Price Approvals (CEO)", "nav_ceo_dashboard"},

	{"nav_cad_dashboard", "CAD Dashboard", "nav_consumption_control"},
	{"nav_fabric_review", "Fabric Review", "nav_consumption_control"},
	{"nav_trims_and_others", "Trims And Others", "nav_consumption_control"},
	{"nav_kpi_scorecard", "KPI Scorecard", "nav_consumption_control"},
	{"nav_cad_buyer_assignment", "CAD Buyer Assignment", "nav_consumption_control"},

	{"nav_costing_review", "Costing Review", "nav_industrial_engineering"},

	{"nav_task_allocation_process", "Task Allocation Process", "nav_settings"},
	{"nav_role_permission", "Role Permission", "nav_settings"},
	{"nav_buyer_groups", "Access Groups", "nav_settings"},
}

// sidebarPageCodes is the page-open code each sidebar entry grants: with
// the entry's sidebar code on, the role may open that page (the sidebar
// shows it and the page's route guard lets it in) — keep in step with the
// entry's NavItem.viewCode in nav_item.dart. Only the page itself: what can
// be done inside it (details, create, edit, delete, approve, …) still
// follows that permission's own tick. Price Approvals is left out, so
// unticking "Can open Price Approvals?" hides it. PO Approvals and PI Approvals
// are left out too: their page code is the approve permission itself, which a
// sidebar tick must never grant.
var sidebarPageCodes = map[string]string{
	"nav_dashboard":             "dash_view_page",
	"nav_order_book":            "ob_view_list",
	"nav_order_projection":      "op_view_list",
	"nav_tna":                   "tna_view_list",
	"nav_cost_sheet":            "cs_view_list",
	"nav_efficiency":            "eff_view_report",
	"nav_sap_data":              "sap_view_data",
	"nav_sap_material_requests": "sap_view_request",
	"nav_buyer_list":            "by_view_list",
	"nav_factory_list":          "fac_view_list",
	"nav_factory_configuration": "fac_view_config",
	"nav_uns_pool":              "src_view_pool",
	"nav_items_groups":          "src_view_group",
	"nav_role_permission":       "sys_view_role",
}

// supplierSidebarEntries mirrors the supplier portal's sidebar, in its
// order. Keep it in step with supplier_nav_items.dart: an entry's code is
// "snav_" + its id. A sidebar entry with no row here is hidden from every
// supplier — TestSidebarEntriesMatchTheApps fails when one is missing.
var supplierSidebarEntries = []sidebarEntry{
	{"snav_dashboard", "Dashboard", "snav_main"},

	{"snav_waiting_for_bidding", "Waiting for Bidding", "snav_bidding_item_list"},
	{"snav_active_bidding", "Active Bidding", "snav_bidding_item_list"},
	{"snav_approve_price_list", "Approve Price List", "snav_bidding_item_list"},

	{"snav_booking_list", "Booking List", "snav_commercial"},
	{"snav_pi_submission", "PI Submission", "snav_commercial"},
	{"snav_po_list", "PO list", "snav_commercial"},
	{"snav_lc_list", "LC List", "snav_commercial"},
	{"snav_outstanding_status", "Outstanding Status", "snav_commercial"},
	{"snav_discrepancy_claim", "Discrepancy & Claim", "snav_commercial"},

	{"snav_my_reports", "My Reports", "snav_reports_analytics"},
}

// sidebarTemplates is sidebarEntries and supplierSidebarEntries as catalog
// rows. A staff entry is on by default (a new role gets it); a supplier
// portal entry is off by default, so only RoleSupplier — switched on by
// SeedSidebarDefaults / BackfillRoleDefinitions — has them.
func sidebarTemplates() []RolePermissionTemplate {
	out := make([]RolePermissionTemplate, 0, len(sidebarEntries)+len(supplierSidebarEntries))
	for _, e := range sidebarEntries {
		out = append(out, RolePermissionTemplate{
			Code:        e.code,
			Name:        e.label,
			Description: fmt.Sprintf("Show %s in the sidebar", e.label),
			Section:     SidebarSection,
			SubSection:  e.group,
			Value:       true,
		})
	}
	for _, e := range supplierSidebarEntries {
		out = append(out, RolePermissionTemplate{
			Code:        e.code,
			Name:        e.label,
			Description: fmt.Sprintf("Show %s in the supplier portal's sidebar", e.label),
			Section:     SupplierSidebarSection,
			SubSection:  e.group,
		})
	}
	return out
}

func SeedSidebarDefaults(ctx context.Context, db *gorm.DB) error {
	var templates []RolePermissionTemplate
	if err := db.WithContext(ctx).
		Where("section IN ?", []string{SidebarSection, SupplierSidebarSection}).
		Order("code").Find(&templates).Error; err != nil {
		return err
	}
	if len(templates) == 0 {
		return nil
	}
	var roles []Role
	if err := db.WithContext(ctx).Where("permissions IS NOT NULL").Find(&roles).Error; err != nil {
		return err
	}
	for _, role := range roles {
		if len(role.Permissions) == 0 {
			continue
		}
		var selections []RolePermissionSelection
		if err := json.Unmarshal(role.Permissions, &selections); err != nil {
			return fmt.Errorf("role %s permissions: %w", role.Name, err)
		}
		listed := make(map[string]bool, len(selections))
		for _, s := range selections {
			listed[s.Code] = true
		}
		added := false
		for _, t := range templates {
			if !listed[t.Code] && sidebarDefaultOn(t.Section, role.Name) {
				selections = append(selections, RolePermissionSelection{Code: t.Code, Value: true})
				added = true
			}
		}
		if !added {
			continue
		}
		sort.Slice(selections, func(i, j int) bool { return selections[i].Code < selections[j].Code })
		raw, err := json.Marshal(selections)
		if err != nil {
			return err
		}
		if err := db.WithContext(ctx).Model(&Role{}).Where("id = ?", role.ID).
			UpdateColumn("permissions", datatypes.JSON(raw)).Error; err != nil {
			return err
		}
	}
	return nil
}

// SidebarPageCodes returns a copy of sidebarPageCodes (for tests).
func SidebarPageCodes() map[string]string {
	out := make(map[string]string, len(sidebarPageCodes))
	for k, v := range sidebarPageCodes {
		out[k] = v
	}
	return out
}
