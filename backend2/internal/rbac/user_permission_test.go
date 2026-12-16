package rbac_test

import (
	"context"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// A user's own overrides change their codes and the keys the server
// enforces; codes left alone keep following the role; choosing the role's
// values clears them.
func TestUserPermissionOverrides(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, append(rbac.AccessModels(),
		&rbac.RolePermissionTemplate{}, &rbac.UserPermissionOverride{}, &models.User{})...)
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
	require.NoError(t, rbac.BackfillRoleDefinitions(ctx, db))

	user := models.User{Name: "Ana", Email: "ana@example.com", Role: "Merchandiser"}
	require.NoError(t, db.Create(&user).Error)

	cache, err := rbac.LoadPermissionCache(ctx, db)
	require.NoError(t, err)
	require.False(t, cache.HasFor(user.ID, user.Role, rbac.PermSapDelete))
	require.True(t, cache.HasFor(user.ID, user.Role, rbac.PermSourcingVerifyUsn))

	// On: sap_delete_data (not in the Merchandiser role). Off:
	// src_verify_usn (on for the role).
	require.NoError(t, rbac.SetUserOverrides(ctx, db, user.ID, user.Role, map[string]bool{
		"sap_delete_data": true,
		"src_verify_usn":  false,
		"cs_submit":       true, // the role's own value: not stored
	}))
	overrides, err := rbac.UserOverrides(ctx, db, user.ID)
	require.NoError(t, err)
	require.Equal(t, map[string]bool{"sap_delete_data": true, "src_verify_usn": false}, overrides)

	codes, err := rbac.EffectivePermissionCodesForUser(ctx, db, user.Role, user.ID)
	require.NoError(t, err)
	require.Contains(t, codes, "sap_delete_data")
	require.NotContains(t, codes, "src_verify_usn")
	require.Contains(t, codes, "cs_submit")

	require.NoError(t, cache.Reload(ctx))
	require.True(t, cache.HasFor(user.ID, user.Role, rbac.PermSapDelete))
	require.False(t, cache.HasFor(user.ID, user.Role, rbac.PermSourcingVerifyUsn))
	// Another user of the same role is untouched.
	require.False(t, cache.HasFor(user.ID+1, user.Role, rbac.PermSapDelete))
	require.True(t, cache.HasFor(user.ID+1, user.Role, rbac.PermSourcingVerifyUsn))

	require.Error(t, rbac.SetUserOverrides(ctx, db, user.ID, user.Role, map[string]bool{"no_such_code": true}))

	// Back to the role's values: no overrides left.
	require.NoError(t, rbac.SetUserOverrides(ctx, db, user.ID, user.Role, map[string]bool{
		"sap_delete_data": false, "src_verify_usn": true,
	}))
	overrides, err = rbac.UserOverrides(ctx, db, user.ID)
	require.NoError(t, err)
	require.Empty(t, overrides)
	require.NoError(t, cache.Reload(ctx))
	require.False(t, cache.HasFor(user.ID, user.Role, rbac.PermSapDelete))
	require.True(t, cache.HasFor(user.ID, user.Role, rbac.PermSourcingVerifyUsn))
}
