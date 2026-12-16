package rbac_test

import (
	"context"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
)

var sapCodes = []string{
	"sap_create_request", "sap_decide_request", "sap_delete_data",
	"sap_upload_data", "sap_view_data", "sap_view_request",
}

// ACC_SAP gets every SAP code on: when its definition is first built, and
// when the codes are new to a definition it already had. Once listed, an
// admin's choice stays.
func TestRoleTemplateDefaults_SwitchSapOnForAccSap(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, append(rbac.AccessModels(), &rbac.RolePermissionTemplate{})...)
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))

	// A fresh definition (built from the role's grants).
	require.NoError(t, rbac.BackfillRoleDefinitions(ctx, db))
	codes, err := rbac.EffectivePermissionCodes(ctx, db, rbac.RoleAccSap)
	require.NoError(t, err)
	require.Subset(t, codes, sapCodes)
	merch, err := rbac.EffectivePermissionCodes(ctx, db, "Merchandiser")
	require.NoError(t, err)
	// Its SAP Data sidebar tick (on by default) opens the page, but none
	// of the SAP actions inside it are switched on for it.
	require.Contains(t, merch, "sap_view_data")
	for _, code := range []string{"sap_create_request", "sap_decide_request", "sap_delete_data", "sap_upload_data"} {
		require.NotContains(t, merch, code)
	}

	// A definition saved before the SAP codes existed.
	require.NoError(t, db.Model(&rbac.Role{}).Where("name = ?", rbac.RoleAccSap).
		UpdateColumn("permissions", []byte(`[{"code":"cs_view_all","value":true}]`)).Error)
	require.NoError(t, rbac.SeedRoleTemplateDefaults(ctx, db))
	codes, err = rbac.EffectivePermissionCodes(ctx, db, rbac.RoleAccSap)
	require.NoError(t, err)
	require.Subset(t, codes, append([]string{"cs_view_all"}, sapCodes...))

	// An admin turned one off: it stays off.
	require.NoError(t, db.Model(&rbac.Role{}).Where("name = ?", rbac.RoleAccSap).
		UpdateColumn("permissions", []byte(`[{"code":"sap_delete_data","value":false},{"code":"sap_view_data","value":true}]`)).Error)
	require.NoError(t, rbac.SeedRoleTemplateDefaults(ctx, db))
	require.NoError(t, rbac.SeedRoleTemplateDefaults(ctx, db), "idempotent")
	codes, err = rbac.EffectivePermissionCodes(ctx, db, rbac.RoleAccSap)
	require.NoError(t, err)
	require.NotContains(t, codes, "sap_delete_data")
	require.Contains(t, codes, "sap_upload_data")
}

// Each approval stage's role gets its own Approve / Send Back code and the
// key behind it — and no other stage's. Full-access roles that aren't a
// stage (CAD here) get neither, and an admin's revoke survives a reboot.
func TestRoleTemplateDefaults_CostSheetApprovalStages(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, append(rbac.AccessModels(), &rbac.RolePermissionTemplate{})...)
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
	require.NoError(t, rbac.BackfillRoleDefinitions(ctx, db))
	require.NoError(t, rbac.SeedRoleTemplateDefaults(ctx, db))

	repo := rbac.NewRolePermissionRepo(db)
	keysOf := func(role string) []string {
		keys, err := repo.PermissionsForRole(ctx, role)
		require.NoError(t, err)
		return keys
	}

	stages := map[string][]string{
		"IE":    {rbac.PermCostSheetIeApprove, rbac.PermCostSheetIeSendBack},
		"Audit": {rbac.PermCostSheetAuditApprove, rbac.PermCostSheetAuditSendBack},
		"CEO":   {rbac.PermCostSheetCeoApprove, rbac.PermCostSheetCeoSendBack},
	}
	for role, own := range stages {
		keys := keysOf(role)
		require.Subset(t, keys, own, role)
		for other, theirs := range stages {
			if other != role {
				require.NotContains(t, keys, theirs[0], "%s holds %s's approve", role, other)
			}
		}
		codes, err := rbac.EffectivePermissionCodes(ctx, db, role)
		require.NoError(t, err)
		require.Contains(t, codes, "cs_view_list", role)
	}
	for _, role := range []string{"CAD", "ADMIN", "Merchandiser"} {
		require.NotContains(t, keysOf(role), rbac.PermCostSheetCeoApprove, role)
	}

	merch, err := rbac.EffectivePermissionCodes(ctx, db, "Merchandiser")
	require.NoError(t, err)
	require.Subset(t, merch, []string{"cs_view_list", "cs_save_draft", "cs_submit"})

	// An admin revokes the CEO's send-back; the next boot leaves it revoked.
	require.NoError(t, repo.Revoke(ctx, "CEO", rbac.PermCostSheetCeoSendBack))
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.SeedRoleTemplateDefaults(ctx, db))
	require.NotContains(t, keysOf("CEO"), rbac.PermCostSheetCeoSendBack)
}
