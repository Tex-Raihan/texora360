package rbac

import (
	"context"
	"sync"

	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
)

// PermissionCache holds every role's granted permissions in memory so
// RequirePermission (middleware.go) and any domain's AccessPolicy (see
// AccessPolicy below) never cost a DB round trip on the request hot path —
// the same "no per-request DB hit" property authz.AuthMiddleware already
// gives role checks, extended to fine-grained permissions. It's rebuilt
// from the role_permissions table at boot (LoadPermissionCache) and again
// after any write to that table (Reload) — small enough (a handful of
// roles x permissions) that reloading the whole thing is simpler and safer
// than trying to patch it in place.
type PermissionCache struct {
	mu    sync.RWMutex
	repo  *RolePermissionRepo
	grant map[string]map[string]struct{} // role -> set of permission keys
	// user -> permission key -> on/off, for keys a user's own permission
	// overrides change (see user_permission.go); HasFor checks it first.
	user map[uint]map[string]bool
}

// LoadPermissionCache builds a cache and performs its first load.
func LoadPermissionCache(ctx context.Context, db *gorm.DB) (*PermissionCache, error) {
	c := &PermissionCache{repo: NewRolePermissionRepo(db)}
	if err := c.Reload(ctx); err != nil {
		return nil, err
	}
	return c, nil
}

// Cache is the process-wide PermissionCache, set once at boot by InitCache
// (see main.go) — mirroring how controllers.InitAuth wires a single shared
// authn.TokenIssuer. Route registration (routes/routes.go, from Phase 5
// onward) reads this directly rather than threading a cache value through
// every layer.
var Cache *PermissionCache

// InitCache loads Cache for the first time. Must be called once at startup,
// after AutoMigrate/Seed have run, before any request touches
// RequirePermission or a permission-gated AccessPolicy.
func InitCache(ctx context.Context, db *gorm.DB) error {
	c, err := LoadPermissionCache(ctx, db)
	if err != nil {
		return err
	}
	Cache = c
	Auth = NewAuthorizer(db, c)
	return nil
}

// Reload re-fetches every grant from the database and atomically swaps the
// in-memory map. Call this after any Grant/Revoke (or Role/Permission
// rename/delete) — nothing invalidates the cache automatically.
func (c *PermissionCache) Reload(ctx context.Context) error {
	rows, err := c.repo.ListAll(ctx)
	if err != nil {
		return err
	}
	grant := make(map[string]map[string]struct{}, len(rows))
	for _, r := range rows {
		if grant[r.RoleName] == nil {
			grant[r.RoleName] = make(map[string]struct{})
		}
		grant[r.RoleName][r.PermissionKey] = struct{}{}
	}
	user, err := userKeyOverrides(ctx, c.repo.db)
	if err != nil {
		return err
	}
	c.mu.Lock()
	c.grant = grant
	c.user = user
	c.mu.Unlock()
	return nil
}

// Has reports whether role has been granted permissionKey.
func (c *PermissionCache) Has(role, permissionKey string) bool {
	c.mu.RLock()
	defer c.mu.RUnlock()
	_, ok := c.grant[role][permissionKey]
	return ok
}

// HasFor is Has for one user: a key the user's own permission overrides
// change answers from them; any other key follows role.
func (c *PermissionCache) HasFor(userID uint, role, permissionKey string) bool {
	c.mu.RLock()
	v, ok := c.user[userID][permissionKey]
	c.mu.RUnlock()
	if ok {
		return v
	}
	return c.Has(role, permissionKey)
}

// AccessPolicyFor adapts the cache (plus, optionally, resource-scoped role
// assignment) into a dbmodel.AccessPolicy for one resource — e.g.
// AccessPolicyFor("costsheet", assignments) makes GenericService.Can check
// cache.Has(role, "costsheet:"+action) for each of dbmodel's 9 Action*
// suffixes, and, if assignments is non-nil, additionally honor a caller
// assigned a role directly on that one resource instance (see
// AssignmentRepo.RoleFor and dbmodel.Allow). Pass a nil assignments for
// domains that don't use resource-scoped assignment.
func (c *PermissionCache) AccessPolicyFor(resource string, assignments *AssignmentRepo) dbmodel.AccessPolicy {
	policy := dbmodel.AccessPolicy{
		Can: func(role, action string) bool { return c.Has(role, resource+":"+action) },
	}
	if assignments != nil {
		policy.AssignedRole = func(ctx context.Context, resourceID, callerUserID uint) (string, bool) {
			return assignments.RoleFor(ctx, resource, resourceID, callerUserID)
		}
	}
	// Group-aware checks (membership, ownership group, grants) ride on top of
	// the role-string policy; they decline for users without memberships.
	if Auth != nil {
		policy = Auth.PolicyFor(resource, policy)
	}
	// CAD buyer assignments widen cost sheet row checks (cad_buyer.go).
	if resource == ResourceCostSheet && assignments != nil {
		policy = withCadBuyerAccess(policy, assignments.db, c, resource)
	}
	// Access groups narrow a partial user to their buyers (access_group.go).
	if resource == ResourceCostSheet && assignments != nil {
		policy = WithAccessGroupScope(policy, assignments.db)
	}
	return policy
}

// FlatAccessPolicy adapts the cache into a dbmodel.AccessPolicy gated on one
// fixed permission key regardless of which of the 9 actions is being
// checked — the RBAC domain's own Role/Permission/Group/Assignment CRUD
// isn't row-owned in any business sense, so every action (view/patch/
// update/delete, mine or all) collapses to the same "does this role hold
// rbac:manage" check, matching the old single-permission AccessPolicy this
// replaces for that one domain.
func (c *PermissionCache) FlatAccessPolicy(permissionKey string) dbmodel.AccessPolicy {
	return dbmodel.AccessPolicy{
		Can: func(role, _ string) bool { return c.Has(role, permissionKey) },
	}
}
