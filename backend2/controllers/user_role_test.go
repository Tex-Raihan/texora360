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
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// Two things are proved here:
//   - users.role is editable at all (it wasn't), and the change is audited;
//   - an activity row records *both* roles — the one the token carried and
//     the one the actor had been assigned through a group — which is the
//     whole point of actorGroupRole (see models.Activity).
func setupUserRoleRouter(t *testing.T) (*gin.Engine, *authn.TokenIssuer) {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t,
		&models.Activity{}, &models.User{}, &models.RefreshToken{}, &models.CostSheet{},
		&models.Item{}, &models.FileApproval{}, &models.ItemSets{}, &models.OrderBreak{},
		&models.FeasibilityModel{}, &models.FeasibilitySubModel{},
		&models.PriceQuotation{}, &models.PI{}, &models.ReviewInformation{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{},
		&rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{},
		&rbac.AccessAudit{}, &rbac.Assignment{},
		// PatchUserRole drops the user from access groups of the old role.
		&rbac.AccessGroup{}, &rbac.AccessGroupBuyer{}, &rbac.AccessGroupMember{})
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)

	router := gin.New()
	protected := router.Group("")
	protected.Use(authz.AuthMiddleware(issuer))

	userView := protected.Group("")
	userView.Use(rbac.RequireAnyPermission(rbac.Cache, rbac.PermUserView, rbac.PermUserManage))
	{
		userView.GET("/users", controllers.GetUsers)
		userView.GET("/users/activities", controllers.GetUserAccountActivities)
	}
	userManage := protected.Group("")
	userManage.Use(rbac.RequirePermission(rbac.Cache, rbac.PermUserManage))
	{
		userManage.GET("/users/:id", controllers.GetUser)
		userManage.PATCH("/users/:id/role", controllers.PatchUserRole)
	}

	protected.POST("/cost-sheets", controllers.CreateCostSheet)
	// Sharing is registered in routes.go, not RegisterAccessRoutes.
	protected.POST("/cost-sheets/:id/shares", controllers.ShareCostSheet)
	protected.DELETE("/cost-sheets/:id/shares/:grantId", controllers.RevokeCostSheetShare)
	protected.GET("/activities", controllers.GetActivities)
	protected.GET("/activities/:entityType/:entityId", controllers.GetRecordActivities)
	controllers.RegisterAccessRoutes(protected)

	return router, issuer
}

// seedUser inserts a user account directly, the way an admin-created
// account looks before anyone has logged in as it.
func seedUser(t *testing.T, name, email, role string) models.User {
	t.Helper()
	user := models.User{
		UserId: uuid.New(), Name: name, Email: email, Role: role, Status: "active",
	}
	require.NoError(t, config.DB.Create(&user).Error)
	return user
}

// joinGroup gives a user a group membership under roleName, which is what
// actorGroupRole reports. managerUserID, when non-zero, is also made a
// member of the group's parent as "Head of Merchant", so that it passes
// requireManage (rbac.Auth.CanManage) for the RBAC admin routes — holding
// rbac:manage on its role is not enough on its own, the authorizer wants
// actual reach over the group.
func joinGroup(t *testing.T, userID uint, groupName, roleName string, managerUserID uint) rbac.Group {
	t.Helper()
	groups := rbac.NewGroupService(config.DB, rbac.Auth)
	members := rbac.NewMembershipService(config.DB, rbac.Auth)
	ctx := context.Background()

	parent := rbac.Group{Name: groupName + " HQ", Kind: rbac.GroupKindSuperMerchant}
	require.NoError(t, groups.Create(ctx, 1, &parent))
	if managerUserID != 0 {
		_, err := members.Add(ctx, 1, managerUserID, parent.ID, "Head of Merchant")
		require.NoError(t, err)
	}

	group := rbac.Group{Name: groupName, Kind: rbac.GroupKindMerchant, ParentGroupID: parent.ID}
	require.NoError(t, groups.Create(ctx, 1, &group))

	var role rbac.Role
	require.NoError(t, config.DB.Where("name = ?", roleName).First(&role).Error)
	require.NoError(t, config.DB.Create(&rbac.GroupMember{
		UserID: userID, GroupID: group.ID, RoleID: role.ID,
	}).Error)
	return group
}

func TestPatchUserRole_ChangesRoleAndAudits(t *testing.T) {
	router, issuer := setupUserRoleRouter(t)
	user := seedUser(t, "Esrat Jahan", "esrat@example.com", "Merchandiser")

	// An admin issues a refresh token for that user, to prove the change
	// revokes it.
	require.NoError(t, config.DB.Create(&models.RefreshToken{
		UserId: user.UserId.String(), TokenHash: "hash-1", ExpiresAt: time.Now().Add(time.Hour),
	}).Error)

	w := doActivityRequest(t, router, activityRequest(issuer, 1, "Admin", "ADMIN",
		http.MethodPatch, "/users/"+itoa(user.ID)+"/role", map[string]any{
			"role": "IE", "changeReason": "moved to industrial engineering",
		}), http.StatusOK)

	var res controllers.UserRoleResponse
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &res))
	require.Equal(t, "IE", res.User.Role)
	require.Equal(t, "Merchandiser", res.PreviousRole)
	require.EqualValues(t, 1, res.RefreshTokensRevoked, "the old session must not be extendable")
	require.NotEmpty(t, res.EffectiveNote)

	// Actually stored.
	var stored models.User
	require.NoError(t, config.DB.First(&stored, user.ID).Error)
	require.Equal(t, "IE", stored.Role)

	// And the refresh token really is revoked.
	var revoked models.RefreshToken
	require.NoError(t, config.DB.Where("token_hash = ?", "hash-1").First(&revoked).Error)
	require.True(t, revoked.Revoked)

	// Audited, with both sides of the role and the reason.
	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 1, "Admin", "ADMIN", http.MethodGet,
			"/activities/user/"+itoa(user.ID), nil), http.StatusOK))
	require.Equal(t, int64(1), page.TotalCount)

	row := page.Items[0]
	require.Equal(t, activity.ActionPatch, row.Action)
	require.Equal(t, "Esrat Jahan", row.EntityLabel)
	require.Equal(t, uint(1), row.ActorUserID, "the admin who changed it, not the subject")
	role := changeAtPath(t, row, "role")
	require.Equal(t, "Merchandiser", role.OldValue)
	require.Equal(t, "IE", role.NewValue)

	// The password hash and friends must never reach the log: the handler
	// snapshots the safe projection, not the raw User.
	for _, c := range row.Changes {
		require.NotContains(t, []string{"password", "VerificationCode", "PasswordResetToken"}, c.Path)
	}
}

func TestPatchUserRole_RejectsUnknownRoleAndNoOp(t *testing.T) {
	router, issuer := setupUserRoleRouter(t)
	user := seedUser(t, "Esrat", "esrat2@example.com", "Merchandiser")

	// A role nobody grants anything to would lock the account out silently.
	doActivityRequest(t, router, activityRequest(issuer, 1, "Admin", "ADMIN",
		http.MethodPatch, "/users/"+itoa(user.ID)+"/role", map[string]any{"role": "Wizard"}),
		http.StatusUnprocessableEntity)

	doActivityRequest(t, router, activityRequest(issuer, 1, "Admin", "ADMIN",
		http.MethodPatch, "/users/"+itoa(user.ID)+"/role", map[string]any{"role": ""}),
		http.StatusBadRequest)

	// Setting the role it already has is a no-op: no audit row, and the
	// user's session is left alone.
	doActivityRequest(t, router, activityRequest(issuer, 1, "Admin", "ADMIN",
		http.MethodPatch, "/users/"+itoa(user.ID)+"/role", map[string]any{"role": "Merchandiser"}),
		http.StatusOK)

	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 1, "Admin", "ADMIN", http.MethodGet, "/activities", nil),
		http.StatusOK))
	require.Equal(t, int64(0), page.TotalCount)
}

func TestPatchUserRole_RequiresUserManage(t *testing.T) {
	router, issuer := setupUserRoleRouter(t)
	user := seedUser(t, "Esrat", "esrat3@example.com", "Merchandiser")

	// Merchandiser doesn't hold user:manage — it must not be able to
	// promote itself (or anyone else).
	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "Merchandiser",
		http.MethodPatch, "/users/"+itoa(user.ID)+"/role", map[string]any{"role": "ADMIN"}),
		http.StatusForbidden)

	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "Merchandiser",
		http.MethodGet, "/users", nil), http.StatusForbidden)
}

// The point of actorGroupRole: the token says one thing, the group
// assignment says another, and the log records both rather than letting one
// stand in for the other.
func TestActivity_RecordsBothTokenRoleAndAssignedGroupRole(t *testing.T) {
	router, issuer := setupUserRoleRouter(t)
	user := seedUser(t, "Esrat", "esrat4@example.com", "Merchandiser")
	group := joinGroup(t, user.ID, "Knit Team", "IE", 0)

	// The token still carries users.role, as it would until the user's next
	// login — that is exactly the drift actorGroupRole exists to show.
	doActivityRequest(t, router, activityRequest(issuer, user.ID, "Esrat", "Merchandiser",
		http.MethodPost, "/cost-sheets", map[string]any{"buyerId": acmeBuyerID(t), "style": "S"}),
		http.StatusCreated)

	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 1, "Admin", "ADMIN", http.MethodGet, "/activities/costsheet/1", nil),
		http.StatusOK))
	require.Equal(t, int64(1), page.TotalCount)

	row := page.Items[0]
	require.Equal(t, "Merchandiser", row.ActorRole, "what the request was authorized under")
	require.Equal(t, "IE", row.ActorGroupRole, "what an admin had assigned them")
	require.Equal(t, group.ID, row.ActorGroupID)
	require.Equal(t, "Knit Team", row.ActorGroupName)
}

// Group membership changes stay out of the activity feed on purpose (see
// logAccessActivity) — rbac.AccessAudit remains their only record.
func TestActivity_IgnoresGroupMembershipChanges(t *testing.T) {
	router, issuer := setupUserRoleRouter(t)
	user := seedUser(t, "Esrat", "esrat5@example.com", "Merchandiser")
	// The acting admin needs real reach over the group (see joinGroup).
	admin := seedUser(t, "Admin", "admin@example.com", "ADMIN")
	group := joinGroup(t, user.ID, "Knit Team", "Merchandiser", admin.ID)

	// The admin changes the role that user holds in that group.
	doActivityRequest(t, router, activityRequest(issuer, admin.ID, "Admin", "ADMIN",
		http.MethodPatch, "/rbac/groups/"+itoa(group.ID)+"/members/"+itoa(user.ID),
		map[string]any{"role": "IE"}), http.StatusNoContent)

	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, admin.ID, "Admin", "ADMIN", http.MethodGet,
			"/activities/user/"+itoa(user.ID), nil), http.StatusOK))
	require.Equal(t, int64(0), page.TotalCount, "membership changes are not mirrored into activities")

	// RBAC's own audit still records it, as it always did.
	var audits int64
	require.NoError(t, config.DB.Model(&rbac.AccessAudit{}).
		Where("action = ?", rbac.AuditMemberChangeRole).Count(&audits).Error)
	require.Equal(t, int64(1), audits)
}

func TestActivity_RecordsRolePermissionGrant(t *testing.T) {
	router, issuer := setupUserRoleRouter(t)

	var role rbac.Role
	require.NoError(t, config.DB.Where("name = ?", "Merchandiser").First(&role).Error)

	doActivityRequest(t, router, activityRequest(issuer, 1, "Admin", "ADMIN",
		http.MethodPost, "/rbac/roles/"+itoa(role.ID)+"/permissions",
		map[string]any{"permission": rbac.PermBuyerRead}), http.StatusNoContent)

	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 1, "Admin", "ADMIN", http.MethodGet,
			"/activities/role/"+itoa(role.ID), nil), http.StatusOK))
	require.Equal(t, int64(1), page.TotalCount)

	row := page.Items[0]
	require.Equal(t, "Merchandiser", row.EntityLabel, "the role's name, not a bare id")
	require.Equal(t, rbac.PermBuyerRead, changeAtPath(t, row, "permission").NewValue)
	require.Equal(t, activity.ActionAdded, changeAtPath(t, row, "permission").Action)
}

func TestActivity_RecordsCostSheetShare(t *testing.T) {
	router, issuer := setupUserRoleRouter(t)
	user := seedUser(t, "Riyad", "riyad@example.com", "Merchandiser")

	doActivityRequest(t, router, activityRequest(issuer, 1, "Admin", "ADMIN",
		http.MethodPost, "/cost-sheets", map[string]any{"buyerId": acmeBuyerID(t), "style": "S"}),
		http.StatusCreated)

	doActivityRequest(t, router, activityRequest(issuer, 1, "Admin", "ADMIN",
		// "Viewer": a grant role, i.e. one that cannot itself share (see
		// rbac.GrantService.Share).
		http.MethodPost, "/cost-sheets/1/shares", map[string]any{
			"granteeType": "user", "granteeId": user.ID, "role": "Viewer",
		}), http.StatusCreated)

	// The share shows up in the sheet's own history, next to its edits.
	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 1, "Admin", "ADMIN", http.MethodGet, "/activities/costsheet/1", nil),
		http.StatusOK))
	require.Equal(t, int64(2), page.TotalCount, "the create and the share")

	share := page.Items[0]
	require.EqualValues(t, user.ID, changeAtPath(t, share, "sharedWithId").NewValue)
	require.Equal(t, "Viewer", changeAtPath(t, share, "sharedAsRole").NewValue)
}

// The Role List's conversation log: role changes made by any administrator
// show up for every user:manage holder, each sentence naming whose role it
// was, and the endpoint is closed to anyone without user:manage.
func TestUserAccountActivities_ListsRoleChangesForEveryManager(t *testing.T) {
	router, issuer := setupUserRoleRouter(t)
	user := seedUser(t, "Esrat Jahan", "esrat-log@example.com", "Merchandiser")

	doActivityRequest(t, router, activityRequest(issuer, 1, "Admin", "ADMIN",
		http.MethodPatch, "/users/"+itoa(user.ID)+"/role", map[string]any{"role": "IE"}),
		http.StatusOK)

	// Another administrator (not the actor, owning nothing) still sees it.
	page := readActivityPage(t, doActivityRequest(t, router,
		activityRequest(issuer, 99, "Other Admin", "ADMIN", http.MethodGet, "/users/activities", nil),
		http.StatusOK))
	require.Equal(t, int64(1), page.TotalCount)
	require.Equal(t, "Admin changed Esrat Jahan's role from Merchandiser to IE", page.Items[0].Message)

	doActivityRequest(t, router, activityRequest(issuer, 7, "Esrat", "Merchandiser",
		http.MethodGet, "/users/activities", nil), http.StatusForbidden)
}

// "Can open the User List?" (user:view) opens the list and its log, but
// changing a role still needs user:manage.
func TestUserView_ReadsListButCannotChangeRoles(t *testing.T) {
	router, issuer := setupUserRoleRouter(t)
	user := seedUser(t, "Esrat", "esrat-view@example.com", "Merchandiser")

	ctx := context.Background()
	require.NoError(t, rbac.NewRolePermissionRepo(config.DB).Grant(ctx, "Merchandiser", rbac.PermUserView))
	require.NoError(t, rbac.Cache.Reload(ctx))

	doActivityRequest(t, router, activityRequest(issuer, 5, "Rafi", "Merchandiser",
		http.MethodGet, "/users", nil), http.StatusOK)
	doActivityRequest(t, router, activityRequest(issuer, 5, "Rafi", "Merchandiser",
		http.MethodGet, "/users/activities", nil), http.StatusOK)
	doActivityRequest(t, router, activityRequest(issuer, 5, "Rafi", "Merchandiser",
		http.MethodPatch, "/users/"+itoa(user.ID)+"/role", map[string]any{"role": "IE"}),
		http.StatusForbidden)
}
