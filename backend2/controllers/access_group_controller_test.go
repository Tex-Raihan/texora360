package controllers_test

import (
	"context"
	"encoding/json"
	"net/http"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

func setupAccessGroupRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	tables := append(rbac.AccessModels(), rbac.AccessGroupModels()...)
	tables = append(tables, &rbac.RolePermissionTemplate{}, &models.Activity{}, &models.User{}, &models.RefreshToken{}, &models.Buyer{}, &models.Factory{})
	config.DB = testutil.SetupDB(t, tables...)
	ctx := context.Background()
	// The boot order (config/database.go), so Head of Merchant gets its
	// default sys_manage_buyer_group toggle and the key it maps to.
	require.NoError(t, rbac.Seed(ctx, config.DB))
	require.NoError(t, rbac.MigrateUserPermissions(config.DB))
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, config.DB))
	require.NoError(t, rbac.BackfillRoleDefinitions(ctx, config.DB))
	require.NoError(t, rbac.SeedRoleTemplateDefaults(ctx, config.DB))
	require.NoError(t, rbac.InitCache(ctx, config.DB))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	router := gin.New()
	protected := router.Group("")
	protected.Use(authz.AuthMiddleware(issuer))
	protected.GET("/me/access", controllers.GetMyAccess)

	bg := protected.Group("")
	bg.Use(rbac.RequirePermission(rbac.Cache, rbac.PermBuyerGroupManage))
	{
		bg.GET("/access-groups", controllers.GetAccessGroups)
		bg.GET("/access-groups/options", controllers.GetAccessGroupOptions)
		bg.GET("/access-groups/:id", controllers.GetAccessGroup)
		bg.POST("/access-groups", controllers.PostAccessGroup)
		bg.PATCH("/access-groups/:id", controllers.PatchAccessGroup)
		bg.PUT("/access-groups/:id/buyers", controllers.PutAccessGroupBuyers)
		bg.PUT("/access-groups/:id/members", controllers.PutAccessGroupMembers)
		bg.DELETE("/access-groups/:id", controllers.DeleteAccessGroup)
	}
	um := protected.Group("")
	um.Use(rbac.RequireAnyPermission(rbac.Cache, rbac.PermUserView, rbac.PermUserManage))
	um.GET("/users", controllers.GetUsers)
	um.PATCH("/users/:id/role", controllers.PatchUserRole)
	return router, issuer
}

func bgUser(t *testing.T, name, role string) models.User {
	t.Helper()
	u := models.User{UserId: uuid.New(), Name: name, Email: name + "@example.com", Role: role, Status: "active"}
	require.NoError(t, config.DB.Create(&u).Error)
	return u
}

func bgBuyer(t *testing.T, name string) uint {
	t.Helper()
	b := models.Buyer{BuyerName: name}
	require.NoError(t, config.DB.Create(&b).Error)
	return b.ID
}

func bgRoleID(t *testing.T, name string) uint {
	t.Helper()
	var r rbac.Role
	require.NoError(t, config.DB.Where("name = ?", name).First(&r).Error)
	return r.ID
}

func TestAccessGroupAPI_FullFlow(t *testing.T) {
	router, issuer := setupAccessGroupRouter(t)
	head := bgUser(t, "Head", "Head of Merchant")
	m1 := bgUser(t, "Mina", "Merchandiser")
	bgUser(t, "Rafi", "Merchandiser")
	ie := bgUser(t, "Ishan", "IE")
	hm, zara := bgBuyer(t, "H&M"), bgBuyer(t, "Zara")
	merch := bgRoleID(t, "Merchandiser")
	as := func(method, path string, body any, want int) []byte {
		return doActivityRequest(t, router,
			activityRequest(issuer, head.ID, head.Name, head.Role, method, path, body), want).Body.Bytes()
	}

	// Options: roles to pick from, every buyer, and the chosen role's users.
	var opts rbac.AccessGroupOptions
	require.NoError(t, json.Unmarshal(as(http.MethodGet, "/access-groups/options?roleId="+itoa(merch), nil, http.StatusOK), &opts))
	require.Len(t, opts.Buyers, 2)
	require.Len(t, opts.Users, 2, "only Merchandisers")
	var roleCount int64
	require.NoError(t, config.DB.Model(&rbac.Role{}).Count(&roleCount).Error)
	require.Len(t, opts.Roles, int(roleCount), "every role is offered")

	// Create.
	var g rbac.AccessGroupView
	require.NoError(t, json.Unmarshal(as(http.MethodPost, "/access-groups", map[string]any{
		"name": "Team A", "memberRoleId": merch, "buyerIds": []uint{hm}, "memberIds": []uint{m1.ID},
	}, http.StatusCreated), &g))
	require.Equal(t, rbac.GroupCodeFor(g.ID), g.GroupCode)

	// An IE user cannot join a Merchandiser group.
	as(http.MethodPut, "/access-groups/"+itoa(g.ID)+"/members", map[string]any{"memberIds": []uint{ie.ID}}, http.StatusUnprocessableEntity)
	// The list must be sent, even if empty.
	as(http.MethodPut, "/access-groups/"+itoa(g.ID)+"/buyers", map[string]any{}, http.StatusBadRequest)

	require.NoError(t, json.Unmarshal(as(http.MethodPut, "/access-groups/"+itoa(g.ID)+"/buyers",
		map[string]any{"buyerIds": []uint{hm, zara}}, http.StatusOK), &g))
	require.Equal(t, []uint{hm, zara}, g.BuyerIDs)

	off := false
	require.NoError(t, json.Unmarshal(as(http.MethodPatch, "/access-groups/"+itoa(g.ID),
		map[string]any{"isActive": off}, http.StatusOK), &g))
	require.False(t, g.IsActive)

	var list []rbac.AccessGroupView
	require.NoError(t, json.Unmarshal(as(http.MethodGet, "/access-groups?roleId="+itoa(merch), nil, http.StatusOK), &list))
	require.Len(t, list, 1)

	as(http.MethodDelete, "/access-groups/"+itoa(g.ID), nil, http.StatusNoContent)
	as(http.MethodGet, "/access-groups/"+itoa(g.ID), nil, http.StatusNotFound)
}

func TestAccessGroupAPI_NeedsPermission(t *testing.T) {
	router, issuer := setupAccessGroupRouter(t)
	m := bgUser(t, "Mina", "Merchandiser")
	doActivityRequest(t, router, activityRequest(issuer, m.ID, m.Name, m.Role, http.MethodGet, "/access-groups", nil), http.StatusForbidden)
	doActivityRequest(t, router, activityRequest(issuer, m.ID, m.Name, m.Role, http.MethodPost, "/access-groups",
		map[string]any{"name": "x"}), http.StatusForbidden)
}

func TestMyAccess_HeadAndPartial(t *testing.T) {
	router, issuer := setupAccessGroupRouter(t)
	head := bgUser(t, "Head", "Head of Merchant")
	m1 := bgUser(t, "Mina", "Merchandiser")
	m2 := bgUser(t, "Rafi", "Merchandiser")
	hm, zara, gap := bgBuyer(t, "H&M"), bgBuyer(t, "Zara"), bgBuyer(t, "Gap")
	merch := bgRoleID(t, "Merchandiser")
	ctx := context.Background()
	a, err := rbac.CreateAccessGroup(ctx, config.DB, head.ID, rbac.AccessGroupInput{Name: "A", MemberRoleID: merch, BuyerIDs: []uint{hm, zara}, MemberIDs: []uint{m1.ID}})
	require.NoError(t, err)
	b, err := rbac.CreateAccessGroup(ctx, config.DB, head.ID, rbac.AccessGroupInput{Name: "B", MemberRoleID: merch, BuyerIDs: []uint{zara, gap}, MemberIDs: []uint{m1.ID}})
	require.NoError(t, err)

	access := func(u models.User) controllers.MyAccessResponse {
		var out controllers.MyAccessResponse
		w := doActivityRequest(t, router, activityRequest(issuer, u.ID, u.Name, u.Role, http.MethodGet, "/me/access", nil), http.StatusOK)
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &out))
		return out
	}

	got := access(m1)
	require.Equal(t, rbac.AccessLevelPartial, got.Level)
	require.Equal(t, "Merchandiser", got.Role)
	require.Equal(t, []uint{hm, zara, gap}, got.BuyerIDs)
	require.Len(t, got.Groups, 2)
	require.Equal(t, a.GroupCode, got.Groups[0].GroupCode)
	require.Equal(t, b.GroupCode, got.Groups[1].GroupCode)

	got = access(m2)
	require.Equal(t, rbac.AccessLevelHead, got.Level)
	require.Empty(t, got.Groups)
	require.NotNil(t, got.Groups, "an empty list, not null")
}

func TestGetUsers_ShowsLevelAndGIDs(t *testing.T) {
	router, issuer := setupAccessGroupRouter(t)
	admin := bgUser(t, "Admin", "ADMIN")
	m1 := bgUser(t, "Mina", "Merchandiser")
	m2 := bgUser(t, "Rafi", "Merchandiser")
	g, err := rbac.CreateAccessGroup(context.Background(), config.DB, admin.ID, rbac.AccessGroupInput{
		Name: "A", MemberRoleID: bgRoleID(t, "Merchandiser"), MemberIDs: []uint{m1.ID},
	})
	require.NoError(t, err)

	w := doActivityRequest(t, router, activityRequest(issuer, admin.ID, admin.Name, "ADMIN", http.MethodGet, "/users", nil), http.StatusOK)
	var users []controllers.UserListItem
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &users))
	byID := map[uint]controllers.UserListItem{}
	for _, u := range users {
		byID[u.ID] = u
	}
	require.Equal(t, rbac.AccessLevelPartial, byID[m1.ID].AccessLevel)
	require.Equal(t, []rbac.AccessGroupRef{{ID: g.ID, GroupCode: g.GroupCode, Name: "A"}}, byID[m1.ID].AccessGroups)
	require.Equal(t, rbac.AccessLevelHead, byID[m2.ID].AccessLevel)
	require.Empty(t, byID[m2.ID].AccessGroups)
	require.Equal(t, "Merchandiser", byID[m1.ID].Role, "the profile fields are still there")
}

func TestPatchUserRole_LeavesOldRoleAccessGroups(t *testing.T) {
	router, issuer := setupAccessGroupRouter(t)
	admin := bgUser(t, "Admin", "ADMIN")
	m1 := bgUser(t, "Mina", "Merchandiser")
	g, err := rbac.CreateAccessGroup(context.Background(), config.DB, admin.ID, rbac.AccessGroupInput{
		Name: "A", MemberRoleID: bgRoleID(t, "Merchandiser"), BuyerIDs: []uint{bgBuyer(t, "H&M")}, MemberIDs: []uint{m1.ID},
	})
	require.NoError(t, err)

	w := doActivityRequest(t, router, activityRequest(issuer, admin.ID, admin.Name, "ADMIN",
		http.MethodPatch, "/users/"+itoa(m1.ID)+"/role", map[string]any{"role": "IE"}), http.StatusOK)
	var res controllers.UserRoleResponse
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	require.Equal(t, []uint{g.ID}, res.LeftAccessGroupIDs)

	view, err := rbac.GetAccessGroup(context.Background(), config.DB, g.ID)
	require.NoError(t, err)
	require.Empty(t, view.Members)

	scope, err := rbac.UserAccessScope(context.Background(), config.DB, m1.ID)
	require.NoError(t, err)
	require.True(t, scope.IsHead())

	var audits int64
	require.NoError(t, config.DB.Model(&rbac.AccessAudit{}).Where("action = ? AND subject_id = ?", rbac.AuditAccessGroupLeave, m1.ID).Count(&audits).Error)
	require.EqualValues(t, 1, audits)
}
