package dbmodel

import (
	"context"

	"gorm.io/gorm"
)

// RowRef identifies the row an access check is about: its id, who created
// it (OwnerID) and which group owns it (OwnerGroupID, the row's ou_gid).
//
// GrantID is the id of the shareable root row whose resource grants apply to
// this row — the cost sheet's own id for a cost sheet, the parent cost
// sheet's id for one of its items, and 0 for rows nothing can be shared
// under (no grant lookup happens).
//
// CostSheetID is the cost sheet whose buyer decides CAD buyer access
// (rbac.withCadBuyerAccess) for a row that is not shareable itself, such as
// the order book behind a sheet. 0 means "use GrantID".
//
// BuyerID/HasBuyer carry the row's own buyer when the caller knows it (an
// order book row has a buyer_id); otherwise the policy's BuyerOfRow works it
// out from CostSheetID/GrantID. See AccessPolicy.BuyerScope.
//
// FactoryID/HasFactory are the same for the row's factory (an order book row
// names one); otherwise the policy's FactoryOfRow works it out, and a row
// with no known factory is not narrowed by factory. See
// AccessPolicy.FactoryScope.
type RowRef struct {
	ID           uint
	GrantID      uint
	OwnerID      uint
	OwnerGroupID uint
	CostSheetID  uint
	BuyerID      uint
	HasBuyer     bool
	FactoryID    uint
	HasFactory   bool
}

// ListScope narrows a list query to the rows a caller may see. table is the
// queried table's name so the scope can qualify its columns. grantExpr is a
// SQL expression yielding, per row, the id of the shareable root a grant
// would be on (e.g. "items.cost_sheet_id"); empty means shared rows do not
// widen this list.
type ListScope func(q *gorm.DB, table, grantExpr string) *gorm.DB

// ListMode picks which tier a list is for: rows the caller owns ("mine", what
// ListMine returns) or every row the caller's groups can see ("all").
type ListMode string

const (
	ListModeMine ListMode = "mine"
	ListModeAll  ListMode = "all"
)

// AccessPolicy is how a domain plugs its permission grants into
// GenericService (and, for bespoke controllers like CostSheet's, into a
// direct Allow call) without dbmodel importing internal/rbac — rbac already
// imports dbmodel, so the reverse would cycle. Both fields are populated by
// the domain layer; see rbac.PermissionCache.AccessPolicyFor.
//
// The group-aware hooks (AllowRow, CanAny, ListScope, OwnerGroup) are
// optional. Each returns a "handled" flag: when the caller has no group
// membership yet the hook declines and the role-string behaviour below
// applies unchanged, so a database that predates group_members keeps
// working.
type AccessPolicy struct {
	// Can reports whether role has been granted the given action suffix
	// (one of the Action* constants in actions.go) — the caller is
	// responsible for resource-qualifying it (e.g. rbac.AccessPolicyFor
	// closes over "costsheet:" + suffix).
	Can func(role, action string) bool

	// AssignedRole looks up whether callerUserID has been assigned a role
	// on this specific resource instance (resourceID), returning that
	// role's name if so. nil for domains that don't use resource-scoped
	// assignment (e.g. RBAC's own Role/Permission/Group/Assignment models).
	AssignedRole func(ctx context.Context, resourceID, callerUserID uint) (role string, ok bool)

	// AllowRow decides a row-level check through group membership,
	// ownership and resource grants. handled=false means "this caller has no
	// memberships, use the role-string path".
	AllowRow func(ctx context.Context, allAction, mineAction string, row RowRef, callerUserID uint) (allowed, handled bool)

	// CanAny answers "does the caller hold this action anywhere" — used by
	// Create and by list guards, where there is no row to check.
	CanAny func(ctx context.Context, callerUserID uint, action string) (allowed, handled bool)

	// ListScope returns the query scope for a list in the given mode.
	ListScope func(ctx context.Context, callerUserID uint, mode ListMode) (scope ListScope, allowed, handled bool)

	// CoversAll reports whether the caller's holdings of action reach every
	// group — what a broadcast topic needs before it can be shown to them.
	CoversAll func(ctx context.Context, callerUserID uint, action string) (covers, handled bool)

	// OwnerGroup picks the group a new row created by callerUserID belongs
	// to: requested if the caller may create there, else their primary group.
	OwnerGroup func(ctx context.Context, callerUserID, requested uint) (groupID uint, ok bool)

	// BuyerScope narrows the caller to some buyers (rbac access groups: a
	// "partial" user). restricted=false means every buyer. It only ever
	// narrows: AllowRow applies it after every other rule has allowed the
	// row, and lists AND it onto their scope. Optional.
	BuyerScope func(ctx context.Context, callerUserID uint) (buyerIDs []uint, restricted bool)

	// BuyerOfRow works out a row's buyer when RowRef.HasBuyer is false (for
	// a cost sheet child, from its sheet). known=false means the row has no
	// buyer to check, and BuyerScope does not apply to it.
	BuyerOfRow func(ctx context.Context, row RowRef) (buyerID uint, known bool)

	// FactoryScope narrows the caller to some factories (rbac access groups
	// that hold factories). restricted=false means every factory. Like
	// BuyerScope it only ever narrows, and both apply together. Optional.
	FactoryScope func(ctx context.Context, callerUserID uint) (factoryIDs []uint, restricted bool)

	// FactoryOfRow works out a row's factory when RowRef.HasFactory is
	// false. known=false means the row has no factory to check. Optional.
	FactoryOfRow func(ctx context.Context, row RowRef) (factoryID uint, known bool)
}

// Allow composes the three ways a caller can be granted an action on one
// row: holding the resource-wide grant (allAction — bypasses ownership
// entirely), owning the row and holding the row-scoped grant (mineAction),
// or being resource-scoped-assigned a role that itself holds either grant.
// Pass "" for allAction or mineAction to skip that tier (e.g. Create has no
// row to own, so it's checked directly against Policy.Can, never through
// Allow; view.all has no mine-tier since it already bypasses ownership).
//
// Allow is the group-unaware form; AllowRow is what row-level checks should
// call.
func Allow(ctx context.Context, policy AccessPolicy, allAction, mineAction string, ownerID, resourceID, callerUserID uint, callerRole string) bool {
	if policy.Can == nil {
		return false
	}
	if allAction != "" && policy.Can(callerRole, allAction) {
		return true
	}
	if mineAction != "" && ownerID == callerUserID && policy.Can(callerRole, mineAction) {
		return true
	}
	if policy.AssignedRole != nil {
		if assignedRole, ok := policy.AssignedRole(ctx, resourceID, callerUserID); ok {
			if allAction != "" && policy.Can(assignedRole, allAction) {
				return true
			}
			if mineAction != "" && policy.Can(assignedRole, mineAction) {
				return true
			}
		}
	}
	return false
}

// AllowRow is Allow with the row's owning group: "all"-tier grants then only
// reach rows inside the groups where the caller holds them, and a grant
// shared on the row is honoured. Falls back to Allow when the policy has no
// group hooks or the caller has no memberships.
//
// Whatever allowed the row, a caller narrowed to some buyers (BuyerScope) is
// still refused a row of another buyer, and one narrowed to some factories
// (FactoryScope) a row of another factory.
func AllowRow(ctx context.Context, policy AccessPolicy, allAction, mineAction string, row RowRef, callerUserID uint, callerRole string) bool {
	if policy.AllowRow != nil {
		if allowed, handled := policy.AllowRow(ctx, allAction, mineAction, row, callerUserID); handled {
			return allowed && ScopeAllowed(ctx, policy, row, callerUserID)
		}
	}
	return Allow(ctx, policy, allAction, mineAction, row.OwnerID, row.ID, callerUserID, callerRole) &&
		ScopeAllowed(ctx, policy, row, callerUserID)
}

// ScopeAllowed reports whether the row is inside the caller's access group
// scope: its buyer (BuyerAllowed) and its factory (FactoryAllowed).
func ScopeAllowed(ctx context.Context, policy AccessPolicy, row RowRef, callerUserID uint) bool {
	return BuyerAllowed(ctx, policy, row, callerUserID) && FactoryAllowed(ctx, policy, row, callerUserID)
}

// BuyerScopeFor reports which buyers the caller is narrowed to;
// restricted=false means every buyer (or a policy without BuyerScope).
func BuyerScopeFor(ctx context.Context, policy AccessPolicy, callerUserID uint) (buyerIDs []uint, restricted bool) {
	if policy.BuyerScope == nil {
		return nil, false
	}
	return policy.BuyerScope(ctx, callerUserID)
}

// BuyerAllowed reports whether the row's buyer is one the caller may reach.
// A row with no known buyer is not narrowed.
func BuyerAllowed(ctx context.Context, policy AccessPolicy, row RowRef, callerUserID uint) bool {
	ids, restricted := BuyerScopeFor(ctx, policy, callerUserID)
	if !restricted {
		return true
	}
	buyerID, known := row.BuyerID, row.HasBuyer
	if !known && policy.BuyerOfRow != nil {
		buyerID, known = policy.BuyerOfRow(ctx, row)
	}
	if !known {
		return true
	}
	return ContainsID(ids, buyerID)
}

// FactoryScopeFor reports which factories the caller is narrowed to;
// restricted=false means every factory (or a policy without FactoryScope).
func FactoryScopeFor(ctx context.Context, policy AccessPolicy, callerUserID uint) (factoryIDs []uint, restricted bool) {
	if policy.FactoryScope == nil {
		return nil, false
	}
	return policy.FactoryScope(ctx, callerUserID)
}

// FactoryAllowed reports whether the row's factory is one the caller may
// reach. A row with no known factory is not narrowed; a known factory of 0
// (named, but matching no factory) is refused to a narrowed caller.
func FactoryAllowed(ctx context.Context, policy AccessPolicy, row RowRef, callerUserID uint) bool {
	ids, restricted := FactoryScopeFor(ctx, policy, callerUserID)
	if !restricted {
		return true
	}
	factoryID, known := row.FactoryID, row.HasFactory
	if !known && policy.FactoryOfRow != nil {
		factoryID, known = policy.FactoryOfRow(ctx, row)
	}
	if !known {
		return true
	}
	return ContainsID(ids, factoryID)
}

// RestrictToBuyers narrows q to rows whose buyerExpr is one of ids. An
// empty ids matches nothing (a partial user whose groups hold no buyer).
func RestrictToBuyers(q *gorm.DB, buyerExpr string, ids []uint) *gorm.DB {
	if len(ids) == 0 {
		return q.Where("1 = 0")
	}
	return q.Where(buyerExpr+" IN ?", ids)
}

// ContainsID reports whether id is in ids. 0 is never contained.
func ContainsID(ids []uint, id uint) bool {
	if id == 0 {
		return false
	}
	for _, v := range ids {
		if v == id {
			return true
		}
	}
	return false
}

// CanAction reports whether the caller holds action anywhere, for checks with
// no row (Create, list guards).
func CanAction(ctx context.Context, policy AccessPolicy, callerUserID uint, callerRole, action string) bool {
	if policy.CanAny != nil {
		if allowed, handled := policy.CanAny(ctx, callerUserID, action); handled {
			return allowed
		}
	}
	return policy.Can != nil && policy.Can(callerRole, action)
}

// ScopeFor resolves the list scope for the caller. allowed=false means the
// caller may not list at all; a nil scope with allowed=true means "no extra
// group filter, use the legacy ou_id behaviour".
func ScopeFor(ctx context.Context, policy AccessPolicy, callerUserID uint, mode ListMode) (scope ListScope, allowed, handled bool) {
	if policy.ListScope == nil {
		return nil, true, false
	}
	return policy.ListScope(ctx, callerUserID, mode)
}

// CanAll reports whether the caller holds action over every group, not just
// their own: the gate for anything that exposes all rows at once.
func CanAll(ctx context.Context, policy AccessPolicy, callerUserID uint, callerRole, action string) bool {
	if policy.CoversAll != nil {
		if covers, handled := policy.CoversAll(ctx, callerUserID, action); handled {
			return covers
		}
	}
	return policy.Can != nil && policy.Can(callerRole, action)
}
