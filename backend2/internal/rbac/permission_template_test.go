package rbac_test

import (
	"context"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
)

func TestPermissionTemplate_CodeFormat(t *testing.T) {
	valid := []string{"sys_create_group", "cs_view_all", "cs_edit_own", "sys_manage_role2"}
	for _, code := range valid {
		tpl := rbac.RolePermissionTemplate{Code: code, Name: "n", Section: "system"}
		require.NoError(t, tpl.Validate(), code)
	}
	invalid := []string{"", "create", "Sys_Create_Group", "sys-create-group", "sys create group", "_sys_create", "sys_create_", "sys__create", "1sys_create", "costsheet:view.all"}
	for _, code := range invalid {
		tpl := rbac.RolePermissionTemplate{Code: code, Name: "n", Section: "system"}
		require.Error(t, tpl.Validate(), "%q must be rejected", code)
	}
}

func TestPermissionTemplate_RequiredFields(t *testing.T) {
	require.Error(t, (&rbac.RolePermissionTemplate{Code: "sys_create_group", Section: "system"}).Validate(), "name required")
	require.Error(t, (&rbac.RolePermissionTemplate{Code: "sys_create_group", Name: "n"}).Validate(), "section required")
}

func TestSeedPermissionTemplates_IdempotentAndKeepsEdits(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, &rbac.RolePermissionTemplate{})

	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
	var n int64
	require.NoError(t, db.Model(&rbac.RolePermissionTemplate{}).Count(&n).Error)
	require.Positive(t, n)

	require.NoError(t, db.Model(&rbac.RolePermissionTemplate{}).
		Where("code = ?", "cs_view_all").UpdateColumn("name", "Edited").Error)
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))

	var again int64
	require.NoError(t, db.Model(&rbac.RolePermissionTemplate{}).Count(&again).Error)
	require.Equal(t, n, again, "second seed must not duplicate rows")

	var got rbac.RolePermissionTemplate
	require.NoError(t, db.Where("code = ?", "cs_view_all").First(&got).Error)
	require.Equal(t, "Edited", got.Name, "seed must not overwrite admin edits")
	require.Equal(t, "cost_sheet", got.Section)
}

func TestPermissionTemplate_CodeUnique(t *testing.T) {
	db := testutil.SetupDB(t, &rbac.RolePermissionTemplate{})
	require.NoError(t, db.Create(&rbac.RolePermissionTemplate{Code: "sys_create_group", Name: "a", Section: "system"}).Error)
	require.Error(t, db.Create(&rbac.RolePermissionTemplate{Code: "sys_create_group", Name: "b", Section: "system"}).Error)
}

// Every seeded code satisfies the permcode format and is unique, and a boot
// against a catalog that is missing some rows inserts just those.
func TestSeedPermissionTemplates_FillsMissing(t *testing.T) {
	db := testutil.SetupDB(t, &rbac.RolePermissionTemplate{})
	ctx := context.Background()
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))

	var all []rbac.RolePermissionTemplate
	require.NoError(t, db.Find(&all).Error)
	seen := map[string]bool{}
	for _, tpl := range all {
		require.False(t, seen[tpl.Code], "duplicate code %s", tpl.Code)
		seen[tpl.Code] = true
		require.NoError(t, tpl.Validate(), tpl.Code)
		require.LessOrEqual(t, len(tpl.Code), 64, tpl.Code)
	}

	require.NoError(t, db.Unscoped().Where("code IN ?", []string{"ob_create_order", "by_delete"}).
		Delete(&rbac.RolePermissionTemplate{}).Error)
	require.NoError(t, db.Model(&rbac.RolePermissionTemplate{}).Where("code = ?", "cs_create").
		UpdateColumn("name", "Edited by an admin").Error)
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))

	var after int64
	require.NoError(t, db.Model(&rbac.RolePermissionTemplate{}).Count(&after).Error)
	require.Equal(t, int64(len(all)), after)
	var edited rbac.RolePermissionTemplate
	require.NoError(t, db.Where("code = ?", "cs_create").First(&edited).Error)
	require.Equal(t, "Edited by an admin", edited.Name)
}

var costSheetApprovalCodes = []string{
	"cs_audit_approve", "cs_audit_send_back", "cs_ceo_approve",
	"cs_ceo_send_back", "cs_ie_approve", "cs_ie_send_back",
	// The bid quotation approval codes are held back the same way.
	"pq_audit_approve", "pq_audit_send_back", "pq_ceo_approve", "pq_ceo_send_back",
	"po_audit_approve", "po_audit_reject", "po_ceo_approve", "po_ceo_reject",
	"pi_audit_approve", "pi_audit_return", "pi_ceo_approve", "pi_ceo_return",
}

// EffectivePermissionCodes: ADMIN gets the whole catalog bar the cost sheet
// approval codes, which it holds only when its own Permissions switch them
// on; another role only the codes switched on in its Permissions; an
// unknown role gets none.
func TestEffectivePermissionCodes(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, &rbac.RolePermissionTemplate{}, &rbac.Role{})
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))

	var catalog int64
	require.NoError(t, db.Model(&rbac.RolePermissionTemplate{}).Count(&catalog).Error)
	admin, err := rbac.EffectivePermissionCodes(ctx, db, rbac.PermissionBypassRole)
	require.NoError(t, err)
	require.Len(t, admin, int(catalog)-len(costSheetApprovalCodes), "ADMIN gets every other code")
	for _, code := range costSheetApprovalCodes {
		require.NotContains(t, admin, code)
	}

	require.NoError(t, db.Create(&rbac.Role{
		Name:        rbac.PermissionBypassRole,
		Permissions: []byte(`[{"code":"cs_ceo_approve","value":true},{"code":"cs_ie_approve","value":false}]`),
	}).Error)
	admin, err = rbac.EffectivePermissionCodes(ctx, db, rbac.PermissionBypassRole)
	require.NoError(t, err)
	require.Contains(t, admin, "cs_ceo_approve", "switched on for ADMIN itself")
	require.NotContains(t, admin, "cs_ie_approve")

	require.NoError(t, db.Create(&rbac.Role{
		Name: "Merchandiser",
		Permissions: []byte(`[{"code":"ob_view_list","value":true},` +
			`{"code":"ob_create_order","value":true},{"code":"ob_delete_order","value":false}]`),
	}).Error)
	merchant, err := rbac.EffectivePermissionCodes(ctx, db, "Merchandiser")
	require.NoError(t, err)
	require.Equal(t, []string{"ob_create_order", "ob_view_list"}, merchant)

	none, err := rbac.EffectivePermissionCodes(ctx, db, "NoSuchRole")
	require.NoError(t, err)
	require.NotNil(t, none)
	require.Empty(t, none)
}
