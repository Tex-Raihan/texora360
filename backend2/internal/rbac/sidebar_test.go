package rbac_test

import (
	"context"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
)

// Sidebar codes are on for every role — a fresh definition, and one stored
// before they existed — and an admin hiding one keeps it hidden on reboot.
func TestSidebarDefaults(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, append(rbac.AccessModels(), &rbac.RolePermissionTemplate{})...)
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
	require.NoError(t, rbac.BackfillRoleDefinitions(ctx, db))
	require.NoError(t, rbac.SeedSidebarDefaults(ctx, db))

	codes, err := rbac.EffectivePermissionCodes(ctx, db, "Merchandiser")
	require.NoError(t, err)
	require.Contains(t, codes, "nav_order_book")
	require.Contains(t, codes, "nav_role_permission")

	// Stored before the sidebar codes existed.
	require.NoError(t, db.Model(&rbac.Role{}).Where("name = ?", "IE").
		UpdateColumn("permissions", []byte(`[{"code":"cs_view_all","value":true}]`)).Error)
	// An admin hid the Order Book from Audit.
	require.NoError(t, db.Model(&rbac.Role{}).Where("name = ?", "Audit").
		UpdateColumn("permissions", []byte(`[{"code":"nav_order_book","value":false}]`)).Error)
	require.NoError(t, rbac.SeedSidebarDefaults(ctx, db))
	require.NoError(t, rbac.SeedSidebarDefaults(ctx, db), "idempotent")

	ie, err := rbac.EffectivePermissionCodes(ctx, db, "IE")
	require.NoError(t, err)
	require.Subset(t, ie, []string{"cs_view_all", "nav_order_book", "nav_costing_review"})

	audit, err := rbac.EffectivePermissionCodes(ctx, db, "Audit")
	require.NoError(t, err)
	require.NotContains(t, audit, "nav_order_book")
	require.Contains(t, audit, "nav_cost_sheet")
}

// The supplier portal's codes are on for the Supplier role only, and its
// staff sidebar codes are not switched on.
func TestSidebarDefaults_SupplierPortal(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, append(rbac.AccessModels(), &rbac.RolePermissionTemplate{})...)
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
	require.NoError(t, rbac.BackfillRoleDefinitions(ctx, db))
	require.NoError(t, rbac.SeedSidebarDefaults(ctx, db))

	supplier, err := rbac.EffectivePermissionCodes(ctx, db, rbac.RoleSupplier)
	require.NoError(t, err)
	require.Subset(t, supplier, []string{"snav_dashboard", "snav_waiting_for_bidding", "snav_my_reports"})
	require.NotContains(t, supplier, "nav_order_book")

	merch, err := rbac.EffectivePermissionCodes(ctx, db, "Merchandiser")
	require.NoError(t, err)
	require.NotContains(t, merch, "snav_dashboard")

	// Stored before the supplier codes existed; an admin hid My Reports.
	require.NoError(t, db.Model(&rbac.Role{}).Where("name = ?", rbac.RoleSupplier).
		UpdateColumn("permissions", []byte(`[{"code":"snav_my_reports","value":false}]`)).Error)
	require.NoError(t, rbac.SeedSidebarDefaults(ctx, db))
	supplier, err = rbac.EffectivePermissionCodes(ctx, db, rbac.RoleSupplier)
	require.NoError(t, err)
	require.Contains(t, supplier, "snav_active_bidding")
	require.NotContains(t, supplier, "snav_my_reports")
	require.NotContains(t, supplier, "nav_dashboard")
}

// A sidebar entry switched on opens its page — even with the page's own
// "Can open …" tick off — but grants nothing inside it, and an entry
// switched off grants nothing. PO Approvals never grants its approve code.
func TestSidebarTickOpensItsPage(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, &rbac.RolePermissionTemplate{}, &rbac.Role{})
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
	require.NoError(t, db.Create(&rbac.Role{
		Name: "CEO",
		Permissions: []byte(`[` +
			`{"code":"nav_order_book","value":true},{"code":"ob_view_list","value":false},` +
			`{"code":"ob_view_details","value":false},` +
			`{"code":"nav_role_permission","value":true},` +
			`{"code":"nav_po_approvals","value":true},` +
			`{"code":"nav_pi_approvals","value":true},` +
			`{"code":"nav_price_approvals","value":true},` +
			`{"code":"nav_tna","value":false}]`),
	}).Error)

	codes, err := rbac.EffectivePermissionCodes(ctx, db, "CEO")
	require.NoError(t, err)
	require.Subset(t, codes, []string{"ob_view_list", "sys_view_role"}, "sidebar tick opens the page")
	require.NotContains(t, codes, "ob_view_details", "inside-page permissions keep their own tick")
	require.NotContains(t, codes, "tna_view_list", "an entry switched off opens nothing")
	require.NotContains(t, codes, "po_audit_approve", "PO Approvals' sidebar tick never grants approving")
	require.NotContains(t, codes, "po_ceo_approve")
	require.NotContains(t, codes, "pi_audit_approve")
	require.NotContains(t, codes, "pi_ceo_approve")
	require.NotContains(t, codes, "pa_view_list", "Price Approvals needs its own tick too")
}

// Every page code a sidebar entry grants is a real permission template.
func TestSidebarPageCodesAreTemplates(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, &rbac.RolePermissionTemplate{})
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
	for nav, page := range rbac.SidebarPageCodes() {
		var n int64
		require.NoError(t, db.Model(&rbac.RolePermissionTemplate{}).Where("code IN ?", []string{nav, page}).Count(&n).Error)
		require.EqualValues(t, 2, n, "%s → %s must both be templates", nav, page)
	}
}
