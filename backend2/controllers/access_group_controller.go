package controllers

import (
	"net/http"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/internal/sourcing"
	"backend2/models"
)

// Access groups (GID): head / partial access by buyer and by factory
// (internal/rbac/access_group.go). Every /access-groups route needs
// buyer_group:manage ("Can manage access groups (GID)?"); GET /me/access needs
// only a token.

// optionalRoleID reads ?roleId=, 0 when absent.
func optionalRoleID(c *gin.Context) (uint, bool) {
	raw := strings.TrimSpace(c.Query("roleId"))
	if raw == "" {
		return 0, true
	}
	v, err := strconv.ParseUint(raw, 10, 64)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_role_id", "roleId must be a positive integer")
		return 0, false
	}
	return uint(v), true
}

// GetAccessGroups handles GET /access-groups?roleId=: every access group (or
// those made for roleId) with its buyer ids and members.
func GetAccessGroups(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	roleID, ok := optionalRoleID(c)
	if !ok {
		return
	}
	out, err := rbac.ListAccessGroups(c.Request.Context(), config.DB, roleID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, out)
}

// GetAccessGroupOptions handles GET /access-groups/options?roleId=: the roles
// a group can be made for, every buyer, and the users of roleId.
func GetAccessGroupOptions(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	roleID, ok := optionalRoleID(c)
	if !ok {
		return
	}
	out, err := rbac.ListAccessGroupOptions(c.Request.Context(), config.DB, roleID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, out)
}

// GetAccessGroup handles GET /access-groups/:id.
func GetAccessGroup(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	out, err := rbac.GetAccessGroup(c.Request.Context(), config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, out)
}

// PostAccessGroup handles POST /access-groups {name, description,
// memberRoleId, buyerIds, factoryIds, memberIds}: 201 with the new group and
// its GID. 422 for a taken name, an unknown role, buyer or factory, or a
// member of another role.
func PostAccessGroup(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var req rbac.AccessGroupInput
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	out, err := rbac.CreateAccessGroup(c.Request.Context(), config.DB, claims.UserID, req)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.Created(c, out)
}

// PatchAccessGroup handles PATCH /access-groups/:id {name?, description?,
// isActive?}. The group's role cannot change.
func PatchAccessGroup(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req rbac.AccessGroupUpdate
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	out, err := rbac.UpdateAccessGroup(c.Request.Context(), config.DB, claims.UserID, id, req)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, out)
}

type accessGroupBuyersRequest struct {
	BuyerIDs []uint `json:"buyerIds"`
}

// PutAccessGroupBuyers handles PUT /access-groups/:id/buyers {"buyerIds":
// [...]}: replaces the group's buyers (send [] to clear).
func PutAccessGroupBuyers(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req accessGroupBuyersRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if req.BuyerIDs == nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "buyerIds is required (send [] to clear)")
		return
	}
	out, err := rbac.SetAccessGroupBuyers(c.Request.Context(), config.DB, claims.UserID, id, req.BuyerIDs)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, out)
}

type accessGroupFactoriesRequest struct {
	FactoryIDs []uint `json:"factoryIds"`
}

// PutAccessGroupFactories handles PUT /access-groups/:id/factories
// {"factoryIds": [...]}: replaces the group's factories (send [] to clear).
func PutAccessGroupFactories(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req accessGroupFactoriesRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if req.FactoryIDs == nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "factoryIds is required (send [] to clear)")
		return
	}
	out, err := rbac.SetAccessGroupFactories(c.Request.Context(), config.DB, claims.UserID, id, req.FactoryIDs)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, out)
}

type accessGroupMembersRequest struct {
	MemberIDs []uint `json:"memberIds"`
}

// PutAccessGroupMembers handles PUT /access-groups/:id/members {"memberIds":
// [...]}: replaces the group's members (send [] to clear). Every user must
// hold the group's role.
func PutAccessGroupMembers(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req accessGroupMembersRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if req.MemberIDs == nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "memberIds is required (send [] to clear)")
		return
	}
	out, err := rbac.SetAccessGroupMembers(c.Request.Context(), config.DB, claims.UserID, id, req.MemberIDs)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, out)
}

// DeleteAccessGroup handles DELETE /access-groups/:id: 204. Its members become
// head again unless they are in another group.
func DeleteAccessGroup(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if err := rbac.DeleteAccessGroup(c.Request.Context(), config.DB, claims.UserID, id); err != nil {
		writeServiceError(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}

// MyAccessResponse is GET /me/access.
type MyAccessResponse struct {
	// Level is "head" (in no access group: everything the role allows) or
	// "partial" (in at least one, narrowed by the kinds below).
	Level string `json:"level"`
	// Role is the caller's current role, read from the database, which may
	// be newer than the one in their token.
	Role   string                `json:"role"`
	Groups []rbac.AccessGroupRef `json:"groups"`
	// BuyersRestricted: the caller sees only BuyerIDs; false means every
	// buyer the role allows (BuyerIDs is then empty).
	BuyersRestricted bool   `json:"buyersRestricted"`
	BuyerIDs         []uint `json:"buyerIds"`
	// FactoriesRestricted / FactoryIDs: the same for factories.
	FactoriesRestricted bool   `json:"factoriesRestricted"`
	FactoryIDs          []uint `json:"factoryIds"`
}

// GetMyAccess handles GET /me/access: whether the caller is head or partial
// and, if partial, their groups, buyers and factories. Read live, so a change made on
// the group page shows on the caller's next call.
func GetMyAccess(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	ctx := c.Request.Context()
	var roles []string
	if err := config.DB.WithContext(ctx).Table("users").
		Where("id = ? AND deleted_at IS NULL", claims.UserID).Pluck("role", &roles).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	role := claims.Role
	if len(roles) > 0 {
		role = roles[0]
	}

	scope, err := rbac.UserAccessScope(ctx, config.DB, claims.UserID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	groups, err := rbac.ActiveAccessGroupsByUser(ctx, config.DB, []uint{claims.UserID})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out := MyAccessResponse{
		Level: scope.Level, Role: role, Groups: groups[claims.UserID],
		BuyersRestricted: scope.BuyersRestricted, BuyerIDs: scope.BuyerIDs,
		FactoriesRestricted: scope.FactoriesRestricted, FactoryIDs: scope.FactoryIDs,
	}
	if out.Groups == nil {
		out.Groups = []rbac.AccessGroupRef{}
	}
	httpx.OK(c, out)
}

// RequireBuyerReach is route middleware for /buyers/:id...: a user limited
// by buyer (access groups) gets 403 buyer_not_in_group on a buyer outside their
// groups. A head, or a request with no claims or a bad id (the handler
// answers those itself), passes through.
func RequireBuyerReach(c *gin.Context) {
	claims, ok := authz.ClaimsFromContext(c)
	if !ok {
		c.Next()
		return
	}
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		c.Next()
		return
	}
	scope, err := rbac.UserAccessScope(c.Request.Context(), config.DB, claims.UserID)
	if err != nil {
		writeServiceError(c, err)
		c.Abort()
		return
	}
	if !scope.AllowsBuyer(uint(id)) {
		httpx.Fail(c, http.StatusForbidden, "buyer_not_in_group", "this buyer is not in any of your access groups")
		c.Abort()
		return
	}
	c.Next()
}

// partialBuyers returns the caller's buyers when their access groups limit
// them by buyer, nil otherwise (no narrowing), for the sourcing filters that take *[]uint.
// It answers the error itself and returns false when the lookup fails.
func partialBuyers(c *gin.Context, userID uint) (*[]uint, bool) {
	scope, err := rbac.UserAccessScope(c.Request.Context(), config.DB, userID)
	if err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	if !scope.BuyersRestricted {
		return nil, true
	}
	ids := scope.BuyerIDs
	return &ids, true
}

// requireReach is the shared shape of the route middlewares below: allowed
// reports whether the partial caller (buyers) reaches the :id row; found
// false lets the handler answer its own 404.
func requireReach(c *gin.Context, allowed func(id uint, buyers []uint) (ok, found bool, err error)) {
	claims, ok := authz.ClaimsFromContext(c)
	if !ok {
		c.Next()
		return
	}
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		c.Next()
		return
	}
	buyers, ok := partialBuyers(c, claims.UserID)
	if !ok {
		c.Abort()
		return
	}
	if buyers == nil {
		c.Next()
		return
	}
	reach, found, err := allowed(uint(id), *buyers)
	if err != nil {
		writeServiceError(c, err)
		c.Abort()
		return
	}
	if found && !reach {
		httpx.Fail(c, http.StatusForbidden, "buyer_not_in_group", "this record's buyer is not in any of your access groups")
		c.Abort()
		return
	}
	c.Next()
}

// RequireUsnBuyerReach is route middleware for /uns-pool/:id...: the :id
// USN (item) belongs to its cost sheet's buyer, and a partial user may only
// act on USNs of their buyers.
func RequireUsnBuyerReach(c *gin.Context) {
	requireReach(c, func(id uint, buyers []uint) (bool, bool, error) {
		var rows []struct{ BuyerID *uint }
		if err := config.DB.WithContext(c.Request.Context()).Raw(`SELECT cs.buyer_id FROM items i
JOIN cost_sheets cs ON cs.id = i.cost_sheet_id WHERE i.id = ? AND i.deleted_at IS NULL`, id).Scan(&rows).Error; err != nil {
			return false, false, err
		}
		if len(rows) == 0 {
			return false, false, nil
		}
		return rows[0].BuyerID != nil && dbmodel.ContainsID(buyers, *rows[0].BuyerID), true, nil
	})
}

// RequireItemGroupBuyerReach is route middleware for /item-groups/:id...: a
// partial user may only open or change a group they can list
// (sourcing.RestrictGroupsToBuyers).
func RequireItemGroupBuyerReach(c *gin.Context) {
	requireReach(c, func(id uint, buyers []uint) (bool, bool, error) {
		db := config.DB.WithContext(c.Request.Context())
		var exists int64
		if err := db.Model(&models.ItemGroup{}).Where("id = ?", id).Count(&exists).Error; err != nil {
			return false, false, err
		}
		if exists == 0 {
			return false, false, nil
		}
		var n int64
		q := sourcing.RestrictGroupsToBuyers(db, db.Model(&models.ItemGroup{}).Where("item_groups.id = ?", id), buyers)
		if err := q.Count(&n).Error; err != nil {
			return false, true, err
		}
		return n > 0, true, nil
	})
}
