package rbac_test

import (
	"context"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
)

func assertModel[T any, PT dbmodel.Model[T]]() {}

// TestModelsSatisfyDBModelContract is the rbac-domain analog of
// models/dbmodel_contract_test.go — compile-time proof every rbac type
// embedding dbmodel.Base still plugs into GenericService[T,PT,DTO].
func TestModelsSatisfyDBModelContract(t *testing.T) {
	assertModel[rbac.Role, *rbac.Role]()
	assertModel[rbac.Permission, *rbac.Permission]()
	assertModel[rbac.Group, *rbac.Group]()
	assertModel[rbac.Assignment, *rbac.Assignment]()
	assertModel[rbac.RolePermissionTemplate, *rbac.RolePermissionTemplate]()
}

func TestSeed_IsIdempotentAndScoped(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, &rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.Assignment{})

	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.Seed(ctx, db), "seeding twice must not error or duplicate rows")

	var roleCount int64
	require.NoError(t, db.Model(&rbac.Role{}).Count(&roleCount).Error)
	require.EqualValues(t, 13, roleCount, "13 baseline roles, not duplicated by the second Seed call")

	cache, err := rbac.LoadPermissionCache(ctx, db)
	require.NoError(t, err)

	require.True(t, cache.Has("ADMIN", rbac.PermBuyerDelete), "full-access roles get every permission")
	require.True(t, cache.Has("ADMIN", "costsheet:delete.any"), "full-access roles get every action in the 9-action scheme too")
	require.True(t, cache.Has("Source", "costsheet:view.all"), "ACC_SAP isn't the only extra full-access role — Source/CAD/etc all get everything")

	// CAD keeps its flat grants but reaches cost sheets only through the
	// buyers Head of CAD assigns it (cad_buyer.go).
	require.True(t, cache.Has(rbac.RoleCAD, "costsheet:view.less"))
	require.True(t, cache.Has(rbac.RoleCAD, rbac.PermBuyerRead), "CAD is still full access outside cost sheets")
	for _, action := range []string{"view.all", "patch.all", "update.any", "delete.any", "share.any"} {
		require.False(t, cache.Has(rbac.RoleCAD, "costsheet:"+action), "CAD must not hold costsheet:%s", action)
	}
	require.True(t, cache.Has(rbac.PermissionBypassRole, rbac.PermCadAssignBuyer))
	require.False(t, cache.Has(rbac.RoleCAD, rbac.PermCadAssignBuyer))

	require.True(t, cache.Has("Merchandiser", "costsheet:create"))
	require.True(t, cache.Has("Merchandiser", "costsheet:view.less"))
	require.True(t, cache.Has("Merchandiser", "costsheet:patch.less"))
	require.True(t, cache.Has("Merchandiser", "costsheet:update.mine"))
	require.True(t, cache.Has("Merchandiser", "costsheet:delete.mine"))
	require.False(t, cache.Has("Merchandiser", "costsheet:view.all"), "Merchandiser is deliberately narrower than the full-access roles")
	require.False(t, cache.Has("Merchandiser", "costsheet:update.any"))
	require.False(t, cache.Has("Merchandiser", "costsheet:delete.any"))
	require.False(t, cache.Has("Merchandiser", rbac.PermRBACManage))

	require.True(t, cache.Has("Merchandiser", rbac.PermBuyerWrite), "Buyer stays on the legacy flat scheme until Phase B")
	require.False(t, cache.Has("Merchandiser", rbac.PermBuyerRead))
}

func TestRolePermissionRepo_GrantRevoke(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, &rbac.RolePermission{})
	repo := rbac.NewRolePermissionRepo(db)

	require.NoError(t, repo.Grant(ctx, "Auditor", "audit:read"))
	require.NoError(t, repo.Grant(ctx, "Auditor", "audit:read"), "granting twice must be a no-op, not an error")

	keys, err := repo.PermissionsForRole(ctx, "Auditor")
	require.NoError(t, err)
	require.Equal(t, []string{"audit:read"}, keys)

	require.NoError(t, repo.Revoke(ctx, "Auditor", "audit:read"))
	keys, err = repo.PermissionsForRole(ctx, "Auditor")
	require.NoError(t, err)
	require.Empty(t, keys)
}

func TestPermissionCache_ReloadPicksUpChanges(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, &rbac.RolePermission{})
	repo := rbac.NewRolePermissionRepo(db)

	cache, err := rbac.LoadPermissionCache(ctx, db)
	require.NoError(t, err)
	require.False(t, cache.Has("Auditor", "audit:read"))

	require.NoError(t, repo.Grant(ctx, "Auditor", "audit:read"))
	require.False(t, cache.Has("Auditor", "audit:read"), "cache doesn't see writes until Reload")

	require.NoError(t, cache.Reload(ctx))
	require.True(t, cache.Has("Auditor", "audit:read"))
}

func TestRequirePermission_Middleware(t *testing.T) {
	gin.SetMode(gin.TestMode)
	ctx := context.Background()
	db := testutil.SetupDB(t, &rbac.RolePermission{})
	require.NoError(t, rbac.NewRolePermissionRepo(db).Grant(ctx, "Merchandiser", "cost-sheet:write"))
	cache, err := rbac.LoadPermissionCache(ctx, db)
	require.NoError(t, err)

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	newReq := func(role string) *http.Request {
		token, _ := issuer.IssueAccessToken(authn.IssueClaims{UserID: 1, Role: role})
		req := httptest.NewRequest(http.MethodPost, "/cost-sheets", nil)
		req.Header.Set("Authorization", "Bearer "+token)
		return req
	}

	router := gin.New()
	router.Use(authz.AuthMiddleware(issuer))
	router.POST("/cost-sheets", rbac.RequirePermission(cache, "cost-sheet:write"), func(c *gin.Context) {
		c.Status(http.StatusOK)
	})

	w := httptest.NewRecorder()
	router.ServeHTTP(w, newReq("Merchandiser"))
	require.Equal(t, http.StatusOK, w.Code)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, newReq("SomeOtherRole"))
	require.Equal(t, http.StatusForbidden, w.Code)

	w = httptest.NewRecorder()
	router.ServeHTTP(w, httptest.NewRequest(http.MethodPost, "/cost-sheets", nil)) // no token at all
	require.Equal(t, http.StatusUnauthorized, w.Code)
}

func TestPermissionCache_FlatAccessPolicy(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, &rbac.RolePermission{})
	require.NoError(t, rbac.NewRolePermissionRepo(db).Grant(ctx, "ADMIN", "widget:read"))
	cache, err := rbac.LoadPermissionCache(ctx, db)
	require.NoError(t, err)

	policy := cache.FlatAccessPolicy("widget:read")
	require.True(t, policy.Can("ADMIN", dbmodel.ActionViewAll))
	require.False(t, policy.Can("Merchandiser", dbmodel.ActionViewAll))
}

// widget is a minimal dbmodel.Model[T] stand-in, used only to prove
// AccessPolicy plugs straight into GenericService the way the plan intends.
type widget struct {
	dbmodel.Base
	Name string `json:"name"`
}

func TestPermissionCache_FlatAccessPolicy_WithGenericService(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, &rbac.RolePermission{}, &widget{})
	require.NoError(t, rbac.NewRolePermissionRepo(db).Grant(ctx, "ADMIN", "widget:read"))
	cache, err := rbac.LoadPermissionCache(ctx, db)
	require.NoError(t, err)

	repo := dbmodel.NewGormRepo[widget](db)
	svc := dbmodel.NewGenericService[widget, *widget, widget](repo, cache.FlatAccessPolicy("widget:read"), func(w *widget) widget { return *w })

	require.NoError(t, svc.Create(ctx, "ADMIN", dbmodel.Origin{UserID: 1}, &widget{Name: "a"}))
	require.NoError(t, svc.Create(ctx, "ADMIN", dbmodel.Origin{UserID: 2}, &widget{Name: "b"}))

	_, err = svc.ListAll(ctx, 1, "Merchandiser", nil, 1, 20)
	require.ErrorIs(t, err, dbmodel.ErrForbidden)

	page, err := svc.ListAll(ctx, 1, "ADMIN", nil, 1, 20)
	require.NoError(t, err)
	require.Len(t, page.Items, 2)
}

// TestPermissionCache_AccessPolicyFor_WithAssignment is the end-to-end proof
// for "assign multiple roles on one CostSheet": a user with no costsheet
// grant of their own, and who doesn't own the row, still gets access once
// an Assignment row gives them a role that itself holds the grant — the
// real rbac.AssignmentRepo this time, not a stub.
func TestPermissionCache_AccessPolicyFor_WithAssignment(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, &rbac.RolePermission{}, &rbac.Assignment{}, &widget{})
	require.NoError(t, rbac.NewRolePermissionRepo(db).Grant(ctx, "Audit", "widget:"+dbmodel.ActionViewAll))

	cache, err := rbac.LoadPermissionCache(ctx, db)
	require.NoError(t, err)

	assignments := rbac.NewAssignmentRepo(db)
	policy := cache.AccessPolicyFor("widget", assignments)

	repo := dbmodel.NewGormRepo[widget](db)
	svc := dbmodel.NewGenericService[widget, *widget, widget](repo, policy, func(w *widget) widget { return *w })

	// Owned by user 1; user 55 has neither ownership nor any global grant.
	require.NoError(t, db.WithContext(ctx).Create(&widget{Name: "gizmo", Base: dbmodel.Base{OUId: 1}}).Error)
	var w widget
	require.NoError(t, db.First(&w).Error)

	_, err = svc.Get(ctx, 55, "nobody", w.ID)
	require.ErrorIs(t, err, dbmodel.ErrForbidden)

	require.NoError(t, db.Create(&rbac.Assignment{
		ResourceType: "widget", ResourceID: w.ID, AssigneeUserID: 55, Role: "Audit",
	}).Error)

	got, err := svc.Get(ctx, 55, "nobody", w.ID)
	require.NoError(t, err, "assigned Audit role should grant view.all on this one resource")
	require.IsType(t, &widget{}, got)
}
