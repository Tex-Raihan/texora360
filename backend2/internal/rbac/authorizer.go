package rbac

import (
	"context"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
)

// Authorizer answers group-aware access questions. It owns the group tree,
// the per-group permission ceilings and each user's memberships (all cached
// in a snapshot that Invalidate drops), and reads role permissions from the
// PermissionCache. Resource grants are always read live from the database so
// a revoke or an expiry takes effect immediately.
//
// The model, in one place:
//   - A membership is (user, group, role). Its effective permissions are the
//     role's permissions intersected with the group's ceiling, where a
//     group's ceiling is itself bounded by every ancestor's. A group without
//     ceiling rows adds no restriction.
//   - An "all"-tier action (view.all, update.any, ...) reaches rows owned by
//     the group the membership is in, and by every group below it. That is
//     what lets a super merchant act on its merchants' rows while a sibling
//     merchant cannot.
//   - A "mine"-tier action reaches rows the caller created, as long as the
//     row's group is still inside one of the caller's memberships.
//   - A resource grant gives its grantee (a user, or every member of a group
//     and its subtree) exactly the grant role's permissions on that one row.
//
// The authorizer works from a plain user id, so it does not depend on what
// the JWT carries.
type Authorizer struct {
	db    *gorm.DB
	perms *PermissionCache

	mu   sync.RWMutex
	snap *snapshot
}

// NewAuthorizer builds an Authorizer reading role permissions from perms.
func NewAuthorizer(db *gorm.DB, perms *PermissionCache) *Authorizer {
	return &Authorizer{db: db, perms: perms}
}

// Auth is the process-wide Authorizer, set by InitCache next to Cache.
var Auth *Authorizer

// Invalidate drops the cached tree, ceilings and memberships; the next check
// rebuilds them. Every service that changes a group, a membership, a ceiling
// or a role calls this after writing.
func (a *Authorizer) Invalidate() {
	a.mu.Lock()
	a.snap = nil
	a.mu.Unlock()
}

type groupNode struct {
	id        uint
	path      string
	ancestors []uint // ids from the root down to and including this group
	active    bool   // false if this group or any ancestor is inactive
}

// Membership is one resolved (group, role) pair of a user.
type Membership struct {
	GroupID  uint
	RoleID   uint
	RoleName string
}

type snapshot struct {
	groups   map[uint]*groupNode
	ceilings map[uint]map[string]struct{}
	roles    map[uint]string // role id -> name

	mu       sync.Mutex
	members  map[uint][]Membership // lazily loaded per user (active groups only)
	enrolled map[uint]bool         // user has any membership row, active or not
}

func (a *Authorizer) snapshot(ctx context.Context) (*snapshot, error) {
	a.mu.RLock()
	s := a.snap
	a.mu.RUnlock()
	if s != nil {
		return s, nil
	}

	var groups []Group
	if err := a.db.WithContext(ctx).Find(&groups).Error; err != nil {
		return nil, err
	}
	var ceilingRows []GroupPermission
	if err := a.db.WithContext(ctx).Find(&ceilingRows).Error; err != nil {
		return nil, err
	}
	var roles []Role
	if err := a.db.WithContext(ctx).Find(&roles).Error; err != nil {
		return nil, err
	}

	s = &snapshot{
		groups:   make(map[uint]*groupNode, len(groups)),
		ceilings: make(map[uint]map[string]struct{}),
		roles:    make(map[uint]string, len(roles)),
		members:  make(map[uint][]Membership),
		enrolled: make(map[uint]bool),
	}
	byID := make(map[uint]Group, len(groups))
	for _, g := range groups {
		byID[g.ID] = g
	}
	for _, g := range groups {
		s.groups[g.ID] = &groupNode{id: g.ID, path: g.Path, ancestors: parsePath(g.Path), active: effectivelyActive(g, byID)}
	}
	for _, c := range ceilingRows {
		if s.ceilings[c.GroupID] == nil {
			s.ceilings[c.GroupID] = make(map[string]struct{})
		}
		s.ceilings[c.GroupID][c.PermissionKey] = struct{}{}
	}
	for _, r := range roles {
		s.roles[r.ID] = r.Name
	}

	a.mu.Lock()
	a.snap = s
	a.mu.Unlock()
	return s, nil
}

// effectivelyActive is false when g or any ancestor is inactive. The walk is
// bounded so a corrupted parent cycle cannot loop forever.
func effectivelyActive(g Group, byID map[uint]Group) bool {
	cur := g
	for i := 0; i < 64; i++ {
		if !cur.IsActive {
			return false
		}
		if cur.ParentGroupID == 0 {
			return true
		}
		parent, ok := byID[cur.ParentGroupID]
		if !ok {
			return true
		}
		cur = parent
	}
	return false
}

func parsePath(path string) []uint {
	var ids []uint
	for _, part := range strings.Split(path, "/") {
		if part == "" {
			continue
		}
		if n, err := strconv.ParseUint(part, 10, 64); err == nil {
			ids = append(ids, uint(n))
		}
	}
	return ids
}

// memberships returns the user's memberships in active groups, loading and
// caching them on first use.
func (a *Authorizer) memberships(ctx context.Context, userID uint) ([]Membership, *snapshot, error) {
	s, err := a.snapshot(ctx)
	if err != nil {
		return nil, nil, err
	}
	s.mu.Lock()
	cached, ok := s.members[userID]
	s.mu.Unlock()
	if ok {
		return cached, s, nil
	}

	var rows []GroupMember
	if err := a.db.WithContext(ctx).Where("user_id = ?", userID).Order("id asc").Find(&rows).Error; err != nil {
		return nil, nil, err
	}
	out := make([]Membership, 0, len(rows))
	for _, r := range rows {
		node, ok := s.groups[r.GroupID]
		if !ok || !node.active {
			continue
		}
		out = append(out, Membership{GroupID: r.GroupID, RoleID: r.RoleID, RoleName: s.roles[r.RoleID]})
	}
	s.mu.Lock()
	s.members[userID] = out
	s.enrolled[userID] = len(rows) > 0
	s.mu.Unlock()
	return out, s, nil
}

// isEnrolled reports whether the user has any membership row, even if every
// group they belong to is inactive. Only users with none at all fall back to
// the role-string rules: otherwise deactivating a group would hand its
// members their old role's access back.
func (s *snapshot) isEnrolled(userID uint) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.enrolled[userID]
}

// Memberships lists the user's memberships in active groups.
func (a *Authorizer) Memberships(ctx context.Context, userID uint) ([]Membership, error) {
	m, _, err := a.memberships(ctx, userID)
	return m, err
}

// ceilingAllows reports whether key survives the ceiling of groupID and of
// every ancestor.
func (s *snapshot) ceilingAllows(groupID uint, key string) bool {
	node, ok := s.groups[groupID]
	if !ok {
		return false
	}
	for _, id := range node.ancestors {
		if set, restricted := s.ceilings[id]; restricted && len(set) > 0 {
			if _, ok := set[key]; !ok {
				return false
			}
		}
	}
	return true
}

// effective reports whether the membership holds key: the role has it and
// the group's ceiling lets it through.
func (a *Authorizer) effective(s *snapshot, m Membership, key string) bool {
	return a.perms.Has(m.RoleName, key) && s.ceilingAllows(m.GroupID, key)
}

// inSubtree reports whether groupID is the group root or sits below it.
func (s *snapshot) inSubtree(root, groupID uint) bool {
	r, ok := s.groups[root]
	if !ok {
		return false
	}
	g, ok := s.groups[groupID]
	if !ok {
		return false
	}
	return strings.HasPrefix(g.path, r.path)
}

// subtreeIDs lists root and every group below it.
func (s *snapshot) subtreeIDs(root uint) []uint {
	var ids []uint
	for id := range s.groups {
		if s.inSubtree(root, id) {
			ids = append(ids, id)
		}
	}
	sort.Slice(ids, func(i, j int) bool { return ids[i] < ids[j] })
	return ids
}

func key(resource, action string) string { return resource + ":" + action }

// Can decides a row-level check. handled=false means the caller has no
// memberships and no grant that allows it, so the caller should fall back to
// the role-string path.
func (a *Authorizer) Can(ctx context.Context, resource, allAction, mineAction string, row dbmodel.RowRef, userID uint) (allowed, handled bool) {
	members, s, err := a.memberships(ctx, userID)
	if err != nil {
		return false, true // fail closed
	}

	for _, m := range members {
		if allAction != "" && a.effective(s, m, key(resource, allAction)) && s.inSubtree(m.GroupID, row.OwnerGroupID) {
			return true, true
		}
		if mineAction != "" && row.OwnerID == userID && a.effective(s, m, key(resource, mineAction)) &&
			(row.OwnerGroupID == 0 || s.inSubtree(m.GroupID, row.OwnerGroupID)) {
			return true, true
		}
	}

	granted, err := a.grantAllows(ctx, s, members, resource, allAction, mineAction, row.GrantID, userID)
	if err != nil {
		return false, true
	}
	if granted {
		return true, true
	}
	return false, s.isEnrolled(userID)
}

// grantAllows reports whether an active grant on the row gives userID the
// action, directly or through a group the user belongs to.
func (a *Authorizer) grantAllows(ctx context.Context, s *snapshot, members []Membership, resource, allAction, mineAction string, resourceID, userID uint) (bool, error) {
	if resourceID == 0 {
		return false, nil
	}
	var grants []ResourceGrant
	if err := a.db.WithContext(ctx).
		Where("resource_type = ? AND resource_id = ?", resource, resourceID).
		Find(&grants).Error; err != nil {
		return false, err
	}
	now := time.Now()
	for _, g := range grants {
		if !g.Active(now) {
			continue
		}
		roleName, ok := s.roles[g.RoleID]
		if !ok {
			continue
		}
		holds := func(groupCeiling uint) bool {
			for _, action := range []string{allAction, mineAction} {
				if action == "" {
					continue
				}
				k := key(resource, action)
				if a.perms.Has(roleName, k) && (groupCeiling == 0 || s.ceilingAllows(groupCeiling, k)) {
					return true
				}
			}
			return false
		}
		switch g.GranteeType {
		case GranteeUser:
			if g.GranteeID == userID && holds(0) {
				return true, nil
			}
		case GranteeGroup:
			for _, m := range members {
				if s.inSubtree(g.GranteeID, m.GroupID) && holds(g.GranteeID) {
					return true, nil
				}
			}
		}
	}
	return false, nil
}

// CanAny reports whether any of the user's memberships holds action.
func (a *Authorizer) CanAny(ctx context.Context, resource, action string, userID uint) (allowed, handled bool) {
	members, s, err := a.memberships(ctx, userID)
	if err != nil {
		return false, true
	}
	if !s.isEnrolled(userID) {
		return false, false
	}
	for _, m := range members {
		if a.effective(s, m, key(resource, action)) {
			return true, true
		}
	}
	return false, true
}

// CanManage reports whether the user may administer RBAC for groupID:
// they hold rbac:manage in a group at or above it. groupID 0 means a change
// that is not inside any one group (a new root group, a role's permissions)
// and needs rbac:manage over every group. handled=false means the user has
// no memberships, so the caller falls back to the role-string check.
func (a *Authorizer) CanManage(ctx context.Context, userID, groupID uint) (allowed, handled bool) {
	if groupID == 0 {
		return a.CoversAllGroups(ctx, PermRBACManage, userID)
	}
	members, s, err := a.memberships(ctx, userID)
	if err != nil {
		return false, true
	}
	if !s.isEnrolled(userID) {
		return false, false
	}
	for _, m := range members {
		if a.effective(s, m, PermRBACManage) && s.inSubtree(m.GroupID, groupID) {
			return true, true
		}
	}
	return false, true
}

// VisibleGroups lists the groups the user belongs to plus every group below
// them, whatever permissions they hold there — the reach of flat-permission
// resources such as buyers, whose read/write rights are not per-action.
// handled=false means the user has no memberships.
func (a *Authorizer) VisibleGroups(ctx context.Context, userID uint) (ids []uint, handled bool) {
	members, s, err := a.memberships(ctx, userID)
	if err != nil {
		return nil, true
	}
	if !s.isEnrolled(userID) {
		return nil, false
	}
	set := map[uint]struct{}{}
	for _, m := range members {
		for _, id := range s.subtreeIDs(m.GroupID) {
			set[id] = struct{}{}
		}
	}
	return sortedKeys(set), true
}

// CoversAllGroups reports whether the user's memberships holding permKey
// together reach every active group. Topics that broadcast every row's
// events ("<resource>:all") are only safe for such callers: anyone narrower
// would see rows outside their groups.
func (a *Authorizer) CoversAllGroups(ctx context.Context, permKey string, userID uint) (covers, handled bool) {
	members, s, err := a.memberships(ctx, userID)
	if err != nil {
		return false, true
	}
	if !s.isEnrolled(userID) {
		return false, false
	}
	reach := map[uint]struct{}{}
	for _, m := range members {
		if a.effective(s, m, permKey) {
			for _, id := range s.subtreeIDs(m.GroupID) {
				reach[id] = struct{}{}
			}
		}
	}
	for id, node := range s.groups {
		if !node.active {
			continue
		}
		if _, ok := reach[id]; !ok {
			return false, true
		}
	}
	return len(reach) > 0, true
}

// OwnerGroup picks the group a new row belongs to: requested, if it lies
// inside a group where the user may create; otherwise the user's first group
// where they may create.
func (a *Authorizer) OwnerGroup(ctx context.Context, resource string, userID, requested uint) (uint, bool) {
	members, s, err := a.memberships(ctx, userID)
	if err != nil || len(members) == 0 {
		return 0, false
	}
	var primary uint
	for _, m := range members {
		if !a.effective(s, m, key(resource, dbmodel.ActionCreate)) {
			continue
		}
		if primary == 0 {
			primary = m.GroupID
		}
		if requested != 0 && s.inSubtree(m.GroupID, requested) {
			return requested, true
		}
	}
	return primary, primary != 0
}

// ListScope builds the query scope for listing resource rows (stored in a
// table whose ou_id/ou_gid columns follow dbmodel.Base) for the user.
//
//	ListModeAll:  rows in the groups where the user holds view.all, plus
//	              rows shared with them under a role that can view.
//	ListModeMine: rows the user created (while still in a covering group),
//	              plus the shared rows.
func (a *Authorizer) ListScope(ctx context.Context, resource string, userID uint, mode dbmodel.ListMode) (scope dbmodel.ListScope, allowed, handled bool) {
	members, s, err := a.memberships(ctx, userID)
	if err != nil {
		return nil, false, true
	}
	if !s.isEnrolled(userID) {
		return nil, true, false
	}

	viewAll := key(resource, dbmodel.ActionViewAll)
	viewLess := key(resource, dbmodel.ActionViewLess)

	groupSet := map[uint]struct{}{} // groups whose rows are visible via view.all
	mineSet := map[uint]struct{}{}  // groups where the user's own rows are visible
	for _, m := range members {
		if a.effective(s, m, viewAll) {
			for _, id := range s.subtreeIDs(m.GroupID) {
				groupSet[id] = struct{}{}
				mineSet[id] = struct{}{}
			}
		} else if a.effective(s, m, viewLess) {
			for _, id := range s.subtreeIDs(m.GroupID) {
				mineSet[id] = struct{}{}
			}
		}
	}

	// Shared rows: which roles may view, per grantee scope.
	canView := func(roleName string, ceilingGroup uint) bool {
		for _, k := range []string{viewAll, viewLess} {
			if a.perms.Has(roleName, k) && (ceilingGroup == 0 || s.ceilingAllows(ceilingGroup, k)) {
				return true
			}
		}
		return false
	}
	viewRolesFor := func(ceilingGroup uint) []uint {
		var ids []uint
		for id, name := range s.roles {
			if canView(name, ceilingGroup) {
				ids = append(ids, id)
			}
		}
		sort.Slice(ids, func(i, j int) bool { return ids[i] < ids[j] })
		return ids
	}
	userRoles := viewRolesFor(0)
	type groupGrant struct {
		group uint
		roles []uint
	}
	var groupGrants []groupGrant
	seen := map[uint]struct{}{}
	for _, m := range members {
		for _, gid := range s.groups[m.GroupID].ancestors {
			if _, dup := seen[gid]; dup {
				continue
			}
			seen[gid] = struct{}{}
			if roles := viewRolesFor(gid); len(roles) > 0 {
				groupGrants = append(groupGrants, groupGrant{group: gid, roles: roles})
			}
		}
	}

	groupIDs := sortedKeys(groupSet)
	mineIDs := sortedKeys(mineSet)

	// Shared rows count only when the user (or one of their groups) really
	// holds an active grant, so a user with no view permission and nothing
	// shared still gets "forbidden" rather than an empty list.
	var grantClauses []string
	var grantArgs []any
	if len(userRoles) > 0 {
		grantClauses = append(grantClauses, "(grantee_type = 'user' AND grantee_id = ? AND role_id IN ?)")
		grantArgs = append(grantArgs, userID, userRoles)
	}
	for _, gg := range groupGrants {
		grantClauses = append(grantClauses, "(grantee_type = 'group' AND grantee_id = ? AND role_id IN ?)")
		grantArgs = append(grantArgs, gg.group, gg.roles)
	}
	grantSub := ""
	var grantSubArgs []any
	if len(grantClauses) > 0 {
		grantSub = "SELECT resource_id FROM resource_grants WHERE resource_type = ? AND revoked_at IS NULL AND deleted_at IS NULL" +
			" AND (expires_at IS NULL OR expires_at > ?) AND (" + strings.Join(grantClauses, " OR ") + ")"
		grantSubArgs = append([]any{resource, time.Now()}, grantArgs...)
		var n int64
		if err := a.db.WithContext(ctx).Raw("SELECT count(*) FROM ("+grantSub+") g", grantSubArgs...).Scan(&n).Error; err != nil {
			return nil, false, true
		}
		if n == 0 {
			grantSub = ""
		}
	}
	hasGrants := grantSub != ""

	canList := len(mineIDs) > 0 || hasGrants
	if mode == dbmodel.ListModeAll {
		canList = len(groupIDs) > 0 || hasGrants
	}
	if !canList {
		return nil, false, true
	}

	return func(q *gorm.DB, table, grantExpr string) *gorm.DB {
		var clauses []string
		var args []any

		if mode == dbmodel.ListModeAll && len(groupIDs) > 0 {
			clauses = append(clauses, table+".ou_gid IN ?")
			args = append(args, groupIDs)
		}
		if mode == dbmodel.ListModeMine && len(mineIDs) > 0 {
			clauses = append(clauses, "("+table+".ou_id = ? AND ("+table+".ou_gid IN ? OR "+table+".ou_gid = 0 OR "+table+".ou_gid IS NULL))")
			args = append(args, userID, mineIDs)
		}
		if hasGrants && grantExpr != "" {
			clauses = append(clauses, grantExpr+" IN ("+grantSub+")")
			args = append(args, grantSubArgs...)
		}
		if len(clauses) == 0 {
			return q.Where("1 = 0")
		}
		return q.Where("("+strings.Join(clauses, " OR ")+")", args...)
	}, true, true
}

func sortedKeys(set map[uint]struct{}) []uint {
	out := make([]uint, 0, len(set))
	for id := range set {
		out = append(out, id)
	}
	sort.Slice(out, func(i, j int) bool { return out[i] < out[j] })
	return out
}

// PolicyFor attaches the group-aware hooks for resource to a role-string
// policy, so GenericService and the bespoke controllers pick them up without
// changing their call shape.
func (a *Authorizer) PolicyFor(resource string, base dbmodel.AccessPolicy) dbmodel.AccessPolicy {
	base.AllowRow = func(ctx context.Context, allAction, mineAction string, row dbmodel.RowRef, userID uint) (bool, bool) {
		return a.Can(ctx, resource, allAction, mineAction, row, userID)
	}
	base.CanAny = func(ctx context.Context, userID uint, action string) (bool, bool) {
		return a.CanAny(ctx, resource, action, userID)
	}
	base.ListScope = func(ctx context.Context, userID uint, mode dbmodel.ListMode) (dbmodel.ListScope, bool, bool) {
		return a.ListScope(ctx, resource, userID, mode)
	}
	base.CoversAll = func(ctx context.Context, userID uint, action string) (bool, bool) {
		return a.CoversAllGroups(ctx, key(resource, action), userID)
	}
	base.OwnerGroup = func(ctx context.Context, userID, requested uint) (uint, bool) {
		return a.OwnerGroup(ctx, resource, userID, requested)
	}
	return base
}
