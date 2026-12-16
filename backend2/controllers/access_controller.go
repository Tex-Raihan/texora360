package controllers

// access_controller.go is the HTTP surface of group-based RBAC: the group
// tree, memberships, per-group permission ceilings, role permissions, buyer
// assignment, and sharing a cost sheet with another user or group.
//
// Every handler decides access through rbac.Authorizer / dbmodel.AllowRow;
// the services in internal/rbac only validate and record.
//
// Who may do what:
//   - Group admin actions need rbac:manage in a group at or above the target
//     (so a merchant head manages its own subtree and nothing beside it).
//   - Changing a group's permission ceiling, or deactivating it, is judged on
//     the group's *parent*: an admin must not be able to lift the limit that
//     the level above put on their own group.
//   - Roles and their permissions are global, so they need rbac:manage over
//     every group.
//   - Sharing a cost sheet needs share.any / share.mine on that sheet.

import (
	"net/http"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
	"backend2/models"
)

type accessServices struct {
	groups  *rbac.GroupService
	members *rbac.MembershipService
	grants  *rbac.GrantService
}

// accessSvc builds the services per call, like costSheetAccessPolicy: config.DB
// and the rbac singletons only exist once main() has run.
// Resource names for the activity log, in the same vocabulary every other
// resource uses (see dbmodel.ResourceName / controllers/sse_publish.go), so
// an access change is queryable the same way a record change is:
// /activities/group/3, /activities/role/5, /activities/user/7.
var (
	groupResource = dbmodel.ResourceName[rbac.Group]()
	roleResource  = dbmodel.ResourceName[rbac.Role]()
)

func accessSvc() accessServices {
	return accessServices{
		groups:  rbac.NewGroupService(config.DB, rbac.Auth),
		members: rbac.NewMembershipService(config.DB, rbac.Auth),
		grants:  rbac.NewGrantService(config.DB, rbac.Cache),
	}
}

// requireManage answers 403 itself unless the caller may administer RBAC for
// groupID (0 = globally).
func requireManage(c *gin.Context, claims *authn.Claims, groupID uint) bool {
	allowed, handled := false, false
	if rbac.Auth != nil {
		allowed, handled = rbac.Auth.CanManage(c.Request.Context(), claims.UserID, groupID)
	}
	if !handled {
		allowed = rbac.Cache != nil && rbac.Cache.Has(claims.Role, rbac.PermRBACManage)
	}
	if !allowed {
		httpx.Fail(c, http.StatusForbidden, "forbidden", "you do not have permission to manage this")
	}
	return allowed
}

// parentOf returns the parent id of group id (0 if root); 404s itself.
func parentOf(c *gin.Context, id uint) (uint, bool) {
	var g rbac.Group
	if err := config.DB.Select("id", "parent_group_id").First(&g, id).Error; err != nil {
		writeServiceError(c, err)
		return 0, false
	}
	return g.ParentGroupID, true
}

func uintParam(c *gin.Context, name string) (uint, bool) {
	n, err := strconv.ParseUint(c.Param(name), 10, 64)
	if err != nil || n == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "invalid "+name)
		return 0, false
	}
	return uint(n), true
}

// ---- groups -------------------------------------------------------------

// GetGroupTree handles GET /rbac/groups/tree: every group ordered by path
// (a parent always precedes its children). Readable by any signed-in user —
// they need it to pick a group to share with or assign into.
func GetGroupTree(c *gin.Context) {
	groups, err := accessSvc().groups.Tree(c.Request.Context())
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, groups)
}

// GetGroup handles GET /rbac/groups/:id.
func GetGroup(c *gin.Context) {
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var g rbac.Group
	if err := config.DB.First(&g, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, g)
}

// CreateGroup handles POST /rbac/groups.
func CreateGroup(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var req struct {
		Name          string `json:"name"`
		Description   string `json:"description"`
		Kind          string `json:"kind"`
		ParentGroupID uint   `json:"parentGroupId"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if !requireManage(c, claims, req.ParentGroupID) {
		return
	}
	g := rbac.Group{Name: req.Name, Description: req.Description, Kind: req.Kind, ParentGroupID: req.ParentGroupID}
	g.OUId = claims.UserID
	if err := accessSvc().groups.Create(c.Request.Context(), claims.UserID, &g); err != nil {
		writeServiceError(c, err)
		return
	}
	logAccessActivity(c, groupResource, g.ID, g.Name, activity.ActionCreate, nil, &g, nil)
	c.JSON(http.StatusCreated, g)
}

// UpdateGroup handles PATCH /rbac/groups/:id — name and description only;
// moving and activation have their own endpoints because they change access.
func UpdateGroup(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req struct {
		Name        *string `json:"name"`
		Description *string `json:"description"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if !requireManage(c, claims, id) {
		return
	}
	var g rbac.Group
	if err := config.DB.First(&g, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	beforeJSON := activity.Snapshot(&g) // before the overlay below
	if req.Name != nil {
		g.Name = *req.Name
	}
	if req.Description != nil {
		g.Description = *req.Description
	}
	if err := config.DB.Model(&g).Select("name", "description").Updates(&g).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: groupResource, EntityID: g.ID, EntityLabel: g.Name,
		Action: activity.ActionPatch, BeforeJSON: beforeJSON, After: &g,
	})
	c.JSON(http.StatusOK, g)
}

// MoveGroup handles POST /rbac/groups/:id/move {"parentGroupId": n}.
func MoveGroup(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req struct {
		ParentGroupID uint `json:"parentGroupId"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	// The admin must reach the group being moved and the place it lands.
	if !requireManage(c, claims, id) || !requireManage(c, claims, req.ParentGroupID) {
		return
	}
	previousParent, _ := parentOf(c, id)
	if err := accessSvc().groups.Move(c.Request.Context(), claims.UserID, id, req.ParentGroupID); err != nil {
		writeServiceError(c, err)
		return
	}
	// Moving a group changes what its members can reach, so it belongs in
	// the access trail even though it edits no permission directly.
	logAccessActivity(c, groupResource, id, "", activity.ActionPatch,
		gin.H{"parentGroupId": previousParent},
		gin.H{"parentGroupId": req.ParentGroupID},
		map[string]any{"previousParentGroupId": previousParent, "newParentGroupId": req.ParentGroupID})
	c.Status(http.StatusNoContent)
}

// SetGroupActive handles POST /rbac/groups/:id/active {"active": bool}.
func SetGroupActive(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req struct {
		Active bool `json:"active"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	parent, ok := parentOf(c, id)
	if !ok || !requireManage(c, claims, parent) {
		return
	}
	if err := accessSvc().groups.SetActive(c.Request.Context(), claims.UserID, id, req.Active); err != nil {
		writeServiceError(c, err)
		return
	}
	// Deactivating a group withdraws its members' access wholesale.
	logAccessActivity(c, groupResource, id, "", activity.ActionPatch,
		gin.H{"active": !req.Active}, gin.H{"active": req.Active}, nil)
	c.Status(http.StatusNoContent)
}

// ---- group permission ceiling -------------------------------------------

// GetGroupPermissions handles GET /rbac/groups/:id/permissions.
func GetGroupPermissions(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok || !requireManage(c, claims, id) {
		return
	}
	keys, err := accessSvc().groups.Ceiling(c.Request.Context(), id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"groupId": id, "permissions": keys, "unrestricted": len(keys) == 0})
}

// GrantGroupPermission handles POST /rbac/groups/:id/permissions
// {"permission": "costsheet:view.all"}.
func GrantGroupPermission(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req struct {
		Permission string `json:"permission"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.Permission == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "permission is required")
		return
	}
	parent, ok := parentOf(c, id)
	if !ok || !requireManage(c, claims, parent) {
		return
	}
	if err := accessSvc().groups.GrantCeiling(c.Request.Context(), claims.UserID, id, req.Permission); err != nil {
		writeServiceError(c, err)
		return
	}
	logAccessActivity(c, groupResource, id, "", activity.ActionCreate,
		nil, gin.H{"permission": req.Permission},
		map[string]any{"permission": req.Permission})
	c.Status(http.StatusNoContent)
}

// RevokeGroupPermission handles DELETE /rbac/groups/:id/permissions/:key.
func RevokeGroupPermission(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	parent, ok := parentOf(c, id)
	if !ok || !requireManage(c, claims, parent) {
		return
	}
	if err := accessSvc().groups.RevokeCeiling(c.Request.Context(), claims.UserID, id, c.Param("key")); err != nil {
		writeServiceError(c, err)
		return
	}
	logAccessActivity(c, groupResource, id, "", activity.ActionDelete,
		gin.H{"permission": c.Param("key")}, nil,
		map[string]any{"permission": c.Param("key")})
	c.Status(http.StatusNoContent)
}

// ---- membership ---------------------------------------------------------

// GetGroupMembers handles GET /rbac/groups/:id/members.
func GetGroupMembers(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok || !requireManage(c, claims, id) {
		return
	}
	out, err := accessSvc().members.ListForGroup(c.Request.Context(), id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// AddGroupMember handles POST /rbac/groups/:id/members {"userId": n, "role": "Merchandiser"}.
func AddGroupMember(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req struct {
		UserID uint   `json:"userId"`
		Role   string `json:"role"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.UserID == 0 || req.Role == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "userId and role are required")
		return
	}
	if !requireManage(c, claims, id) {
		return
	}
	var users int64
	if err := config.DB.Model(&models.User{}).Where("id = ?", req.UserID).Count(&users).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if users == 0 {
		httpx.Fail(c, http.StatusUnprocessableEntity, "invalid", "user does not exist")
		return
	}
	m, err := accessSvc().members.Add(c.Request.Context(), claims.UserID, req.UserID, id, req.Role)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusCreated, m)
}

// ChangeGroupMemberRole handles PATCH /rbac/groups/:id/members/:userId {"role": "..."}.
func ChangeGroupMemberRole(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	userID, ok := uintParam(c, "userId")
	if !ok {
		return
	}
	var req struct {
		Role string `json:"role"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.Role == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "role is required")
		return
	}
	if !requireManage(c, claims, id) {
		return
	}
	if err := accessSvc().members.ChangeRole(c.Request.Context(), claims.UserID, userID, id, req.Role); err != nil {
		writeServiceError(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}

// RemoveGroupMember handles DELETE /rbac/groups/:id/members/:userId.
func RemoveGroupMember(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	userID, ok := uintParam(c, "userId")
	if !ok || !requireManage(c, claims, id) {
		return
	}
	if err := accessSvc().members.Remove(c.Request.Context(), claims.UserID, userID, id); err != nil {
		writeServiceError(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}

// GetUserMemberships handles GET /rbac/users/:userId/memberships — a user may
// read their own; anyone else's needs rbac:manage over every group.
func GetUserMemberships(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	userID, ok := uintParam(c, "userId")
	if !ok {
		return
	}
	if userID != claims.UserID && !requireManage(c, claims, 0) {
		return
	}
	out, err := accessSvc().members.ListForUser(c.Request.Context(), userID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// ---- role permissions (global) ------------------------------------------

// roleNameParam resolves the :id route param (a role id) to the role's name,
// which is what role_permissions is keyed by. 404s itself.
func roleNameParam(c *gin.Context) (string, bool) {
	id, ok := parseIDParam(c)
	if !ok {
		return "", false
	}
	var r rbac.Role
	if err := config.DB.Select("id", "name").First(&r, id).Error; err != nil {
		writeServiceError(c, err)
		return "", false
	}
	return r.Name, true
}

// GetRolePermissions handles GET /rbac/roles/:id/permissions.
func GetRolePermissions(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok || !requireManage(c, claims, 0) {
		return
	}
	name, ok := roleNameParam(c)
	if !ok {
		return
	}
	keys, err := rbac.NewRolePermissionRepo(config.DB).PermissionsForRole(c.Request.Context(), name)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"role": name, "permissions": keys})
}

// GrantRolePermission handles POST /rbac/roles/:id/permissions {"permission": "..."}.
func GrantRolePermission(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok || !requireManage(c, claims, 0) {
		return
	}
	name, ok := roleNameParam(c)
	if !ok {
		return
	}
	var req struct {
		Permission string `json:"permission"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.Permission == "" {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "permission is required")
		return
	}
	if !roleAndPermissionExist(c, name, req.Permission) {
		return
	}
	if err := rbac.NewRolePermissionRepo(config.DB).Grant(c.Request.Context(), name, req.Permission); err != nil {
		writeServiceError(c, err)
		return
	}
	// Keyed on the role, with its name as the label, so the feed reads
	// "... added Permission 'costsheet:update.any'" against a role rather
	// than against an opaque id.
	roleID, _ := parseIDParam(c)
	logAccessActivity(c, roleResource, roleID, name, activity.ActionCreate,
		nil, gin.H{"permission": req.Permission},
		map[string]any{"role": name, "permission": req.Permission})
	reloadRBAC(c)
}

// RevokeRolePermission handles DELETE /rbac/roles/:id/permissions/:key.
func RevokeRolePermission(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok || !requireManage(c, claims, 0) {
		return
	}
	name, ok := roleNameParam(c)
	if !ok {
		return
	}
	if err := rbac.NewRolePermissionRepo(config.DB).Revoke(c.Request.Context(), name, c.Param("key")); err != nil {
		writeServiceError(c, err)
		return
	}
	roleID, _ := parseIDParam(c)
	logAccessActivity(c, roleResource, roleID, name, activity.ActionDelete,
		gin.H{"permission": c.Param("key")}, nil,
		map[string]any{"role": name, "permission": c.Param("key")})
	reloadRBAC(c)
}

func roleAndPermissionExist(c *gin.Context, role, permission string) bool {
	var roles, perms int64
	if err := config.DB.Model(&rbac.Role{}).Where("name = ?", role).Count(&roles).Error; err != nil {
		writeServiceError(c, err)
		return false
	}
	if err := config.DB.Model(&rbac.Permission{}).Where("key = ?", permission).Count(&perms).Error; err != nil {
		writeServiceError(c, err)
		return false
	}
	if roles == 0 || perms == 0 {
		httpx.Fail(c, http.StatusUnprocessableEntity, "invalid", "unknown role or permission")
		return false
	}
	return true
}

// reloadRBAC refreshes the permission cache and the authorizer snapshot after
// a change to roles or role permissions — the step nothing did before.
func reloadRBAC(c *gin.Context) {
	if err := rbac.Cache.Reload(c.Request.Context()); err != nil {
		writeServiceError(c, err)
		return
	}
	if rbac.Auth != nil {
		rbac.Auth.Invalidate()
	}
	c.Status(http.StatusNoContent)
}

// ---- buyers into groups -------------------------------------------------

// buyerChildModels are the buyer grid tables, which carry the owning group
// too (models.BuyerGrids).
var buyerChildModels = models.BuyerGridModels()

// AssignBuyerToGroup handles POST /rbac/groups/:id/buyers {"buyerId": n} —
// "assign this buyer to that merchant". The caller must reach the buyer and
// manage the target group; the buyer and its child rows move to the group.
func AssignBuyerToGroup(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	groupID, ok := parseIDParam(c)
	if !ok {
		return
	}
	var req struct {
		BuyerID uint `json:"buyerId"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.BuyerID == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "buyerId is required")
		return
	}
	if !requireManage(c, claims, groupID) || !requireBuyerAccess(c, claims, req.BuyerID) {
		return
	}
	var group rbac.Group
	if err := config.DB.First(&group, groupID).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	if !group.IsActive {
		httpx.Fail(c, http.StatusUnprocessableEntity, "invalid", "group is inactive")
		return
	}

	err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&models.Buyer{}).Where("id = ?", req.BuyerID).UpdateColumn("ou_gid", groupID).Error; err != nil {
			return err
		}
		for _, m := range buyerChildModels {
			if err := tx.Model(m).Where("buyer_id = ?", req.BuyerID).UpdateColumn("ou_gid", groupID).Error; err != nil {
				return err
			}
		}
		return rbac.RecordAudit(tx, claims.UserID, "buyer.assign_group", "buyer", req.BuyerID, map[string]any{"group": groupID})
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}

// ---- cost sheet sharing -------------------------------------------------

// loadSharableCostSheet loads the sheet and answers 404/403 itself unless
// the caller may share it.
func loadSharableCostSheet(c *gin.Context, claims *authn.Claims) (*models.CostSheet, bool) {
	id, ok := parseIDParam(c)
	if !ok {
		return nil, false
	}
	var cs models.CostSheet
	if err := config.DB.Select("id", "ou_id", "ou_gid").First(&cs, id).Error; err != nil {
		writeServiceError(c, err)
		return nil, false
	}
	if !dbmodel.AllowRow(c.Request.Context(), costSheetAccessPolicy(), dbmodel.ActionShareAny, dbmodel.ActionShareMine,
		costSheetRef(&cs), claims.UserID, claims.Role) {
		forbidCostSheetAction(c)
		return nil, false
	}
	return &cs, true
}

// ShareCostSheet handles POST /cost-sheets/:id/shares
// {"granteeType": "group"|"user", "granteeId": n, "role": "Viewer"|"Editor", "expiresAt": "RFC3339"?}.
// The grantee gets exactly that role's permissions on this sheet (and its
// items and other children); the owner group keeps ownership.
func ShareCostSheet(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	cs, ok := loadSharableCostSheet(c, claims)
	if !ok {
		return
	}
	var req struct {
		GranteeType string     `json:"granteeType"`
		GranteeID   uint       `json:"granteeId"`
		Role        string     `json:"role"`
		ExpiresAt   *time.Time `json:"expiresAt"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	grant, err := accessSvc().grants.Share(c.Request.Context(), claims.UserID, rbac.ShareInput{
		ResourceType: rbac.ResourceCostSheet, ResourceID: cs.ID,
		GranteeType: req.GranteeType, GranteeID: req.GranteeID, RoleName: req.Role, ExpiresAt: req.ExpiresAt,
	})
	if err != nil {
		writeServiceError(c, err)
		return
	}
	// Against the cost sheet, so its own history shows it being shared next
	// to the edits that follow.
	logAccessActivity(c, costSheetResource, cs.ID, cs.OrderNo, activity.ActionCreate,
		nil,
		gin.H{"sharedWithType": req.GranteeType, "sharedWithId": req.GranteeID, "sharedAsRole": req.Role},
		map[string]any{
			"grantId": grant.ID, "granteeType": req.GranteeType, "granteeId": req.GranteeID,
			"role": req.Role, "expiresAt": req.ExpiresAt,
		})
	c.JSON(http.StatusCreated, grant)
}

// GetCostSheetShares handles GET /cost-sheets/:id/shares[?all=true] — live
// grants by default, revoked and expired ones too with all=true.
func GetCostSheetShares(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	cs, ok := loadSharableCostSheet(c, claims)
	if !ok {
		return
	}
	out, err := accessSvc().grants.List(c.Request.Context(), rbac.ResourceCostSheet, cs.ID, c.Query("all") != "true")
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// RevokeCostSheetShare handles DELETE /cost-sheets/:id/shares/:grantId.
func RevokeCostSheetShare(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	cs, ok := loadSharableCostSheet(c, claims)
	if !ok {
		return
	}
	grantID, ok := uintParam(c, "grantId")
	if !ok {
		return
	}
	if err := accessSvc().grants.Revoke(c.Request.Context(), claims.UserID, rbac.ResourceCostSheet, cs.ID, grantID); err != nil {
		writeServiceError(c, err)
		return
	}
	logAccessActivity(c, costSheetResource, cs.ID, cs.OrderNo, activity.ActionDelete,
		gin.H{"revokedShareId": grantID}, nil,
		map[string]any{"grantId": grantID})
	c.Status(http.StatusNoContent)
}

// RegisterAccessRoutes wires the group-RBAC admin routes under protected.
func RegisterAccessRoutes(protected *gin.RouterGroup) {
	protected.GET("/rbac/groups/tree", GetGroupTree)
	protected.GET("/rbac/groups/:id", GetGroup)
	protected.POST("/rbac/groups", CreateGroup)
	protected.PATCH("/rbac/groups/:id", UpdateGroup)
	protected.POST("/rbac/groups/:id/move", MoveGroup)
	protected.POST("/rbac/groups/:id/active", SetGroupActive)

	protected.GET("/rbac/groups/:id/permissions", GetGroupPermissions)
	protected.POST("/rbac/groups/:id/permissions", GrantGroupPermission)
	protected.DELETE("/rbac/groups/:id/permissions/:key", RevokeGroupPermission)

	protected.GET("/rbac/groups/:id/members", GetGroupMembers)
	protected.POST("/rbac/groups/:id/members", AddGroupMember)
	protected.PATCH("/rbac/groups/:id/members/:userId", ChangeGroupMemberRole)
	protected.DELETE("/rbac/groups/:id/members/:userId", RemoveGroupMember)
	protected.GET("/rbac/users/:userId/memberships", GetUserMemberships)

	protected.POST("/rbac/groups/:id/buyers", AssignBuyerToGroup)

	protected.GET("/rbac/permission-templates/grouped", GetGroupedPermissionTemplates)
	protected.PUT("/rbac/permission-templates/bulk", BulkUpsertPermissionTemplates)

	protected.GET("/rbac/roles/:id/permissions", GetRolePermissions)
	protected.POST("/rbac/roles/:id/permissions", GrantRolePermission)
	protected.DELETE("/rbac/roles/:id/permissions/:key", RevokeRolePermission)
}
