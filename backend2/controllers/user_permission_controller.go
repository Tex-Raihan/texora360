package controllers

// user_permission_controller.go: the User Permission page — one user's own
// permissions on top of their role (see internal/rbac/user_permission.go).
// Both routes need user:manage.

import (
	"context"
	"errors"
	"net/http"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/dto"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
)

// UserPermissionsResponse is the User Permission page's data.
type UserPermissionsResponse struct {
	User dto.UserProfileDTO `json:"user"`
	// RolePermissions is every catalog code with whether the user's role
	// switches it on — the page's "role default".
	RolePermissions []rbac.RolePermissionSelection `json:"rolePermissions"`
	// Overrides is the codes the user has differently from the role.
	Overrides []rbac.RolePermissionSelection `json:"overrides"`
}

// userPermissionsRequest is PutUserPermissions' body: the permissions the
// user should have (code -> on). Codes left out keep following the role.
type userPermissionsRequest struct {
	Permissions []rbac.RolePermissionSelection `json:"permissions"`
}

// GetUserPermissions handles GET /api/v0.1/users/:id/permissions.
func GetUserPermissions(c *gin.Context) {
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var user models.User
	if err := config.DB.First(&user, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	resp, err := userPermissionsResponse(c.Request.Context(), &user)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, resp)
}

// PutUserPermissions handles PUT /api/v0.1/users/:id/permissions — stores
// the permissions an admin chose for one user, keeping only the codes that
// differ from their role. Sending the role's own values clears every
// override. Takes effect on the server at once; in the user's app when it
// next loads their permissions (/me, /refresh or a new login).
//
// An admin can't change their own permissions here, so nobody can lock
// themselves out of this page.
func PutUserPermissions(c *gin.Context) {
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if claims, ok := authz.ClaimsFromContext(c); ok && claims.UserID == id {
		httpx.Fail(c, http.StatusForbidden, "own_permissions",
			"you can't change your own permissions; ask another administrator")
		return
	}

	var req userPermissionsRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}

	var user models.User
	if err := config.DB.First(&user, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}

	ctx := c.Request.Context()
	before, err := rbac.UserOverrides(ctx, config.DB, user.ID)
	if err != nil {
		writeServiceError(c, err)
		return
	}

	chosen := make(map[string]bool, len(req.Permissions))
	for _, p := range req.Permissions {
		chosen[p.Code] = p.Value
	}
	if err := rbac.SetUserOverrides(ctx, config.DB, user.ID, user.Role, chosen); err != nil {
		if errors.Is(err, rbac.ErrInvalidOverride) {
			httpx.Fail(c, http.StatusUnprocessableEntity, "invalid_permission", err.Error())
			return
		}
		writeServiceError(c, err)
		return
	}
	// Server-side checks read the cache; rebuild it so the change is live.
	if rbac.Cache != nil {
		if err := rbac.Cache.Reload(ctx); err != nil {
			writeServiceError(c, err)
			return
		}
	}

	resp, err := userPermissionsResponse(ctx, &user)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: userResource, EntityID: user.ID, EntityLabel: user.Name,
		Action:  activity.ActionPatch,
		Message: actorName(c) + " changed " + user.Name + "'s permissions",
		Metadata: map[string]any{
			"previousOverrides": before,
			"overrides":         resp.Overrides,
		},
	})
	httpx.OK(c, resp)
}

func userPermissionsResponse(ctx context.Context, user *models.User) (UserPermissionsResponse, error) {
	roleSel, err := rbac.RoleCodeSelections(ctx, config.DB, user.Role)
	if err != nil {
		return UserPermissionsResponse{}, err
	}
	overrides, err := rbac.UserOverrides(ctx, config.DB, user.ID)
	if err != nil {
		return UserPermissionsResponse{}, err
	}
	out := make([]rbac.RolePermissionSelection, 0, len(overrides))
	for _, s := range roleSel {
		if v, ok := overrides[s.Code]; ok {
			out = append(out, rbac.RolePermissionSelection{Code: s.Code, Value: v})
		}
	}
	return UserPermissionsResponse{
		User:            dto.ToUserProfileDTO(user),
		RolePermissions: roleSel,
		Overrides:       out,
	}, nil
}
