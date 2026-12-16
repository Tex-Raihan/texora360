package dbmodel

// The 11 grantable actions every domain's AccessPolicy is checked against
// (see access.go's Allow). Defined here — the lower platform layer — rather
// than in internal/rbac, which already imports this package, so both
// dbmodel callers (GenericService, bespoke controllers like CostSheet's)
// and rbac's permission-key seeding share one source of truth instead of
// two copies of the same string literals drifting apart.
//
// "All"/"Any" tiers bypass row ownership entirely. "Less"/"Mine" tiers only
// apply to a row the caller owns or is resource-scoped-assigned to (see
// AccessPolicy.AssignedRole); "Less" additionally restricts which JSON
// fields are visible/patchable to whatever the domain's summary DTO
// exposes (see fields.go's AllowedJSONFields). Create has no row yet, so it
// has no Mine/Any split.
const (
	ActionViewLess   = "view.less"
	ActionViewAll    = "view.all"
	ActionPatchLess  = "patch.less"
	ActionPatchAll   = "patch.all"
	ActionCreate     = "create"
	ActionUpdateMine = "update.mine"
	ActionUpdateAny  = "update.any"
	ActionDeleteMine = "delete.mine"
	ActionDeleteAny  = "delete.any"
	// Share lets the holder grant other users/groups a role on a row (see
	// rbac.GrantService). A role used for a grant should NOT hold these, so
	// a grantee cannot re-share further.
	ActionShareMine = "share.mine"
	ActionShareAny  = "share.any"
)

// AllActions lists every grantable action, in the order above — used by
// rbac's seed data to grant a role every action on a resource without
// hand-listing all 9 keys per full-access role.
var AllActions = []string{
	ActionViewLess, ActionViewAll,
	ActionPatchLess, ActionPatchAll,
	ActionCreate,
	ActionUpdateMine, ActionUpdateAny,
	ActionDeleteMine, ActionDeleteAny,
	ActionShareMine, ActionShareAny,
}
