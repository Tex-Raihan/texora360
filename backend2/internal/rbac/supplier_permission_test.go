package rbac_test

import (
	"context"
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
)

var supplierCodes = []string{"src_create_supplier", "src_edit_supplier", "src_delete_supplier"}

// The Suppliers List's add / edit / delete ticks follow what each role could
// already do, and an admin's untick survives a restart.
func TestSupplierPermissions(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, append(rbac.AccessModels(), &rbac.RolePermissionTemplate{})...)
	boot := func() {
		t.Helper()
		require.NoError(t, rbac.Seed(ctx, db))
		require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
		require.NoError(t, rbac.BackfillRoleDefinitions(ctx, db))
		require.NoError(t, rbac.SeedRoleTemplateDefaults(ctx, db))
		require.NoError(t, rbac.SeedNewTemplateCodesFromGrants(ctx, db))
	}
	boot()

	repo := rbac.NewRolePermissionRepo(db)
	keysOf := func(role string) []string {
		keys, err := repo.PermissionsForRole(ctx, role)
		require.NoError(t, err)
		return keys
	}
	codesOf := func(role string) []string {
		codes, err := rbac.EffectivePermissionCodes(ctx, db, role)
		require.NoError(t, err)
		return codes
	}

	require.Subset(t, keysOf("CEO"), []string{rbac.PermSupplierCreate, rbac.PermSupplierWrite, rbac.PermSupplierDelete})
	require.Subset(t, codesOf("CEO"), supplierCodes)
	require.Subset(t, keysOf("Merchandiser"), []string{rbac.PermSupplierCreate, rbac.PermSupplierWrite})
	require.NotContains(t, keysOf("Merchandiser"), rbac.PermSupplierDelete)
	require.Subset(t, codesOf("Merchandiser"), []string{"src_create_supplier", "src_edit_supplier"})
	require.NotContains(t, codesOf("Merchandiser"), "src_delete_supplier")

	// An admin unticks "Can delete a supplier?" for the CEO: it stays off
	// through a restart. A key no tick controls is still granted each boot.
	var ceo rbac.Role
	require.NoError(t, db.Where("name = ?", "CEO").First(&ceo).Error)
	before := ceo
	ceo.Permissions = []byte(`[{"code":"src_delete_supplier","value":false}]`)
	require.NoError(t, db.Transaction(func(tx *gorm.DB) error { return rbac.SyncRoleDefinition(tx, &ceo, &before) }))
	require.NotContains(t, keysOf("CEO"), rbac.PermSupplierDelete)
	require.NoError(t, repo.Revoke(ctx, "CEO", rbac.PermBuyerRead))

	boot()
	require.NotContains(t, keysOf("CEO"), rbac.PermSupplierDelete, "untick survives a restart")
	require.NotContains(t, codesOf("CEO"), "src_delete_supplier")
	require.Contains(t, keysOf("CEO"), rbac.PermSupplierCreate, "other ticks untouched")
	require.Contains(t, keysOf("CEO"), rbac.PermBuyerRead, "keys no tick controls are still seeded")

	// A code new to a saved role starts from what the role holds.
	require.NoError(t, db.Model(&rbac.Role{}).Where("name = ?", "Merchandiser").
		UpdateColumn("permissions", []byte(`[{"code":"cs_view_list","value":true}]`)).Error)
	require.NoError(t, rbac.SeedNewTemplateCodesFromGrants(ctx, db))
	require.Subset(t, codesOf("Merchandiser"), []string{"cs_view_list", "src_create_supplier", "src_edit_supplier"})
	require.NotContains(t, codesOf("Merchandiser"), "src_delete_supplier")
}
