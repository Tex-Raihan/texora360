package rbac_test

import (
	"context"
	"testing"
	"time"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/migrations"
	"backend2/models"
)

// doc is a minimal row type: it carries the dbmodel.Base ownership columns
// (ou_id/ou_gid) the group scope filters on.
type doc struct {
	dbmodel.Base
	Title string
}

const res = rbac.ResourceCostSheet

// fixture builds this tree and these people:
//
//	Super (SUPER_MERCHANT)
//	├── M1 (MERCHANT)
//	│   └── B1 (BUYER_GROUP)
//	└── M2 (MERCHANT)
//
//	boss        Head of Merchant in Super   -> sees everything below Super
//	head1       Head of Merchant in M1      -> sees M1 and B1, not M2
//	merch1      Merchandiser in M1          -> only rows they created
//	merch2      Merchandiser in M2
type fixture struct {
	db                          *gorm.DB
	auth                        *rbac.Authorizer
	groups                      *rbac.GroupService
	members                     *rbac.MembershipService
	grants                      *rbac.GrantService
	super, m1, m2, b1           rbac.Group
	boss, head1, merch1, merch2 uint
}

func newFixture(t *testing.T) *fixture {
	t.Helper()
	ctx := context.Background()
	db := testutil.SetupDB(t, append(rbac.AccessModels(), &doc{}, &models.User{}, &models.CostSheet{})...)
	require.NoError(t, rbac.Seed(ctx, db))
	cache, err := rbac.LoadPermissionCache(ctx, db)
	require.NoError(t, err)

	f := &fixture{db: db}
	f.auth = rbac.NewAuthorizer(db, cache)
	f.groups = rbac.NewGroupService(db, f.auth)
	f.members = rbac.NewMembershipService(db, f.auth)
	f.grants = rbac.NewGrantService(db, cache)

	mk := func(g *rbac.Group, name, kind string, parent uint) {
		*g = rbac.Group{Name: name, Kind: kind, ParentGroupID: parent}
		require.NoError(t, f.groups.Create(ctx, 1, g))
	}
	mk(&f.super, "Super", rbac.GroupKindSuperMerchant, 0)
	mk(&f.m1, "M1", rbac.GroupKindMerchant, f.super.ID)
	mk(&f.m2, "M2", rbac.GroupKindMerchant, f.super.ID)
	mk(&f.b1, "B1", rbac.GroupKindBuyerGroup, f.m1.ID)

	user := func(email string) uint {
		u := models.User{Name: email, Email: email}
		require.NoError(t, db.Create(&u).Error)
		return u.ID
	}
	f.boss, f.head1, f.merch1, f.merch2 = user("boss@x.com"), user("head1@x.com"), user("merch1@x.com"), user("merch2@x.com")
	join := func(uid, gid uint, role string) {
		_, err := f.members.Add(ctx, 1, uid, gid, role)
		require.NoError(t, err)
	}
	join(f.boss, f.super.ID, "Head of Merchant")
	join(f.head1, f.m1.ID, "Head of Merchant")
	join(f.merch1, f.m1.ID, "Merchandiser")
	join(f.merch2, f.m2.ID, "Merchandiser")
	return f
}

func (f *fixture) can(t *testing.T, uid uint, all, mine string, row dbmodel.RowRef) bool {
	t.Helper()
	allowed, handled := f.auth.Can(context.Background(), res, all, mine, row, uid)
	require.True(t, handled, "user %d has memberships, so the group path must decide", uid)
	return allowed
}

func TestCan_GroupSubtreeVisibility(t *testing.T) {
	f := newFixture(t)
	inM1 := dbmodel.RowRef{ID: 1, OwnerID: f.merch1, OwnerGroupID: f.m1.ID}
	inB1 := dbmodel.RowRef{ID: 2, OwnerID: f.merch1, OwnerGroupID: f.b1.ID}
	inM2 := dbmodel.RowRef{ID: 3, OwnerID: f.merch2, OwnerGroupID: f.m2.ID}

	// The super merchant reaches every merchant below it.
	for _, row := range []dbmodel.RowRef{inM1, inB1, inM2} {
		require.True(t, f.can(t, f.boss, dbmodel.ActionViewAll, "", row))
		require.True(t, f.can(t, f.boss, dbmodel.ActionUpdateAny, dbmodel.ActionUpdateMine, row))
	}

	// A merchant head reaches its own group and the group below, not a sibling.
	require.True(t, f.can(t, f.head1, dbmodel.ActionViewAll, "", inM1))
	require.True(t, f.can(t, f.head1, dbmodel.ActionViewAll, "", inB1))
	require.False(t, f.can(t, f.head1, dbmodel.ActionViewAll, "", inM2), "sibling merchant's rows are out of reach")
	require.False(t, f.can(t, f.head1, dbmodel.ActionDeleteAny, dbmodel.ActionDeleteMine, inM2))

	// A merchandiser holds only the "mine" tier: own rows yes, a colleague's no.
	require.True(t, f.can(t, f.merch1, "", dbmodel.ActionViewLess, inM1))
	colleague := dbmodel.RowRef{ID: 9, OwnerID: f.head1, OwnerGroupID: f.m1.ID}
	require.False(t, f.can(t, f.merch1, dbmodel.ActionViewAll, dbmodel.ActionViewLess, colleague))
	require.False(t, f.can(t, f.merch1, "", dbmodel.ActionViewLess, inM2))
}

func TestCan_MineTierNeedsCoveringGroup(t *testing.T) {
	f := newFixture(t)
	// merch1 created a row in M2 (say, before being moved out of it): the
	// owner field alone must not keep granting access outside their groups.
	stale := dbmodel.RowRef{ID: 5, OwnerID: f.merch1, OwnerGroupID: f.m2.ID}
	require.False(t, f.can(t, f.merch1, "", dbmodel.ActionUpdateMine, stale))
}

func TestCan_NoMembershipsDeclines(t *testing.T) {
	f := newFixture(t)
	allowed, handled := f.auth.Can(context.Background(), res, dbmodel.ActionViewAll, "", dbmodel.RowRef{ID: 1, OwnerGroupID: f.m1.ID}, 9999)
	require.False(t, allowed)
	require.False(t, handled, "a user without memberships falls back to the role-string path")
}

func TestCan_GroupCeilingIntersectsRole(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	row := dbmodel.RowRef{ID: 1, OwnerID: f.merch1, OwnerGroupID: f.m1.ID}

	require.True(t, f.can(t, f.head1, dbmodel.ActionUpdateAny, "", row))

	// M1's ceiling allows viewing only. The head's role still holds
	// update.any, but the group no longer lets it through.
	require.NoError(t, f.groups.GrantCeiling(ctx, 1, f.m1.ID, res+":"+dbmodel.ActionViewAll))
	require.True(t, f.can(t, f.head1, dbmodel.ActionViewAll, "", row))
	require.False(t, f.can(t, f.head1, dbmodel.ActionUpdateAny, "", row))

	// The boss sits in Super, which has no ceiling, so is unaffected there.
	require.True(t, f.can(t, f.boss, dbmodel.ActionUpdateAny, "", row))

	// Dropping the last ceiling entry means "unrestricted" again.
	require.NoError(t, f.groups.RevokeCeiling(ctx, 1, f.m1.ID, res+":"+dbmodel.ActionViewAll))
	require.True(t, f.can(t, f.head1, dbmodel.ActionUpdateAny, "", row))
}

func TestCeiling_ChildCannotExceedParent(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	require.NoError(t, f.groups.GrantCeiling(ctx, 1, f.m1.ID, res+":"+dbmodel.ActionViewAll))

	// B1 sits under M1, whose ceiling is view.all only.
	require.Error(t, f.groups.GrantCeiling(ctx, 1, f.b1.ID, res+":"+dbmodel.ActionDeleteAny))
	require.NoError(t, f.groups.GrantCeiling(ctx, 1, f.b1.ID, res+":"+dbmodel.ActionViewAll))

	require.Error(t, f.groups.GrantCeiling(ctx, 1, f.b1.ID, "no:such-permission"))
}

func TestCeiling_AncestorCeilingAppliesToDescendants(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	inB1 := dbmodel.RowRef{ID: 2, OwnerID: f.merch1, OwnerGroupID: f.b1.ID}

	// A buyer-group head: role holds update.any, B1 has no ceiling of its own.
	u := models.User{Name: "bh", Email: "bh@x.com"}
	require.NoError(t, f.db.Create(&u).Error)
	_, err := f.members.Add(ctx, 1, u.ID, f.b1.ID, "Head of Merchant")
	require.NoError(t, err)
	require.True(t, f.can(t, u.ID, dbmodel.ActionUpdateAny, "", inB1))

	// Restricting an ancestor restricts the descendant, even with no rows of its own.
	require.NoError(t, f.groups.GrantCeiling(ctx, 1, f.m1.ID, res+":"+dbmodel.ActionViewAll))
	require.False(t, f.can(t, u.ID, dbmodel.ActionUpdateAny, "", inB1))
}

func TestInactiveGroupConfersNothing(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	inB1 := dbmodel.RowRef{ID: 2, OwnerID: f.merch1, OwnerGroupID: f.b1.ID}
	require.True(t, f.can(t, f.head1, dbmodel.ActionViewAll, "", inB1))

	require.NoError(t, f.groups.SetActive(ctx, 1, f.m1.ID, false))
	allowed, handled := f.auth.Can(ctx, res, dbmodel.ActionViewAll, "", inB1, f.head1)
	require.False(t, allowed)
	require.True(t, handled, "head1 still has a membership row, so the role-string fallback must NOT take over")
	// Their own row is cut off too, not just the group-wide tier.
	own := dbmodel.RowRef{ID: 3, OwnerID: f.merch1, OwnerGroupID: f.m1.ID}
	allowed, handled = f.auth.Can(ctx, res, "", dbmodel.ActionViewLess, own, f.merch1)
	require.False(t, allowed)
	require.True(t, handled)

	// Deactivating a parent disables its descendants too.
	require.NoError(t, f.groups.SetActive(ctx, 1, f.m1.ID, true))
	require.NoError(t, f.groups.SetActive(ctx, 1, f.super.ID, false))
	allowed, handled = f.auth.Can(ctx, res, dbmodel.ActionViewAll, "", inB1, f.head1)
	require.False(t, allowed)
	require.True(t, handled)

	// A user who never had a membership still uses the role-string path.
	_, handled = f.auth.Can(ctx, res, dbmodel.ActionViewAll, "", inB1, 9999)
	require.False(t, handled)
}

func TestGrant_ShareToGroupAndRevoke(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	sheet := dbmodel.RowRef{ID: 42, GrantID: 42, OwnerID: f.merch1, OwnerGroupID: f.m1.ID}
	require.False(t, f.can(t, f.merch2, dbmodel.ActionViewAll, dbmodel.ActionViewLess, sheet))

	grant, err := f.grants.Share(ctx, f.merch1, rbac.ShareInput{
		ResourceType: res, ResourceID: 42, GranteeType: rbac.GranteeGroup, GranteeID: f.m2.ID, RoleName: rbac.RoleGrantViewer,
	})
	require.NoError(t, err)

	// A Viewer grant: M2's members may view that one sheet, nothing else.
	require.True(t, f.can(t, f.merch2, dbmodel.ActionViewAll, "", sheet))
	require.False(t, f.can(t, f.merch2, dbmodel.ActionUpdateAny, dbmodel.ActionUpdateMine, sheet), "viewer cannot edit")
	require.False(t, f.can(t, f.merch2, dbmodel.ActionDeleteAny, dbmodel.ActionDeleteMine, sheet))
	other := dbmodel.RowRef{ID: 43, GrantID: 43, OwnerID: f.merch1, OwnerGroupID: f.m1.ID}
	require.False(t, f.can(t, f.merch2, dbmodel.ActionViewAll, "", other), "the grant covers one row only")

	// Re-sharing under a stronger role replaces the grant.
	_, err = f.grants.Share(ctx, f.merch1, rbac.ShareInput{
		ResourceType: res, ResourceID: 42, GranteeType: rbac.GranteeGroup, GranteeID: f.m2.ID, RoleName: rbac.RoleGrantEditor,
	})
	require.NoError(t, err)
	require.True(t, f.can(t, f.merch2, dbmodel.ActionUpdateAny, "", sheet), "editor can update")
	require.False(t, f.can(t, f.merch2, dbmodel.ActionDeleteAny, dbmodel.ActionDeleteMine, sheet), "editor still cannot delete")
	active, err := f.grants.List(ctx, res, 42, true)
	require.NoError(t, err)
	require.Len(t, active, 1, "one live grant per grantee")

	// Revoke ends it; the old grant id can no longer be revoked.
	require.NoError(t, f.grants.Revoke(ctx, f.merch1, res, 42, active[0].ID))
	require.False(t, f.can(t, f.merch2, dbmodel.ActionViewAll, "", sheet))
	require.ErrorIs(t, f.grants.Revoke(ctx, f.merch1, res, 42, grant.ID), gorm.ErrRecordNotFound)
	all, err := f.grants.List(ctx, res, 42, false)
	require.NoError(t, err)
	require.Len(t, all, 2, "revoked grants stay listed for audit")
}

func TestGrant_ToUserAndExpiry(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	sheet := dbmodel.RowRef{ID: 7, GrantID: 7, OwnerID: f.merch1, OwnerGroupID: f.m1.ID}

	_, err := f.grants.Share(ctx, f.merch1, rbac.ShareInput{
		ResourceType: res, ResourceID: 7, GranteeType: rbac.GranteeUser, GranteeID: f.merch2, RoleName: rbac.RoleGrantViewer,
	})
	require.NoError(t, err)
	require.True(t, f.can(t, f.merch2, dbmodel.ActionViewAll, "", sheet))

	// An expired grant confers nothing. Age it directly.
	require.NoError(t, f.db.Model(&rbac.ResourceGrant{}).Where("resource_id = 7").
		UpdateColumn("expires_at", time.Now().Add(-time.Minute)).Error)
	require.False(t, f.can(t, f.merch2, dbmodel.ActionViewAll, "", sheet))
}

func TestGrant_Validation(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	base := rbac.ShareInput{ResourceType: res, ResourceID: 1, GranteeType: rbac.GranteeGroup, GranteeID: f.m2.ID, RoleName: rbac.RoleGrantViewer}

	bad := base
	bad.RoleName = "Head of Merchant" // holds share.any: a grantee could pass it on
	_, err := f.grants.Share(ctx, 1, bad)
	require.Error(t, err)
	require.True(t, dbmodel.IsInvalid(err))

	bad = base
	bad.RoleName = "Nope"
	_, err = f.grants.Share(ctx, 1, bad)
	require.True(t, dbmodel.IsInvalid(err))

	bad = base
	bad.GranteeID = 9999
	_, err = f.grants.Share(ctx, 1, bad)
	require.True(t, dbmodel.IsInvalid(err), "unknown group")

	bad = base
	bad.GranteeType = rbac.GranteeUser
	bad.GranteeID = 9999
	_, err = f.grants.Share(ctx, 1, bad)
	require.True(t, dbmodel.IsInvalid(err), "unknown user")

	bad = base
	past := time.Now().Add(-time.Hour)
	bad.ExpiresAt = &past
	_, err = f.grants.Share(ctx, 1, bad)
	require.True(t, dbmodel.IsInvalid(err))

	bad = base
	bad.GranteeType = "team"
	_, err = f.grants.Share(ctx, 1, bad)
	require.True(t, dbmodel.IsInvalid(err))
}

func TestGrant_GroupCeilingLimitsGrantee(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	sheet := dbmodel.RowRef{ID: 42, GrantID: 42, OwnerID: f.merch1, OwnerGroupID: f.m1.ID}
	_, err := f.grants.Share(ctx, f.merch1, rbac.ShareInput{
		ResourceType: res, ResourceID: 42, GranteeType: rbac.GranteeGroup, GranteeID: f.m2.ID, RoleName: rbac.RoleGrantEditor,
	})
	require.NoError(t, err)
	require.True(t, f.can(t, f.merch2, dbmodel.ActionUpdateAny, "", sheet))

	// M2's ceiling now forbids update.any: the Editor grant can no longer give it.
	require.NoError(t, f.groups.GrantCeiling(ctx, 1, f.m2.ID, res+":"+dbmodel.ActionViewAll))
	require.False(t, f.can(t, f.merch2, dbmodel.ActionUpdateAny, "", sheet))
	require.True(t, f.can(t, f.merch2, dbmodel.ActionViewAll, "", sheet))
}

func TestCanAny_And_OwnerGroup(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()

	ok, handled := f.auth.CanAny(ctx, res, dbmodel.ActionCreate, f.merch1)
	require.True(t, ok)
	require.True(t, handled)
	ok, _ = f.auth.CanAny(ctx, res, dbmodel.ActionViewAll, f.merch1)
	require.False(t, ok, "a merchandiser holds no view.all")
	_, handled = f.auth.CanAny(ctx, res, dbmodel.ActionCreate, 9999)
	require.False(t, handled)

	// New rows go to the creator's own group by default...
	gid, ok := f.auth.OwnerGroup(ctx, res, f.merch1, 0)
	require.True(t, ok)
	require.Equal(t, f.m1.ID, gid)
	// ...a boss may place one in any group below theirs...
	gid, ok = f.auth.OwnerGroup(ctx, res, f.boss, f.b1.ID)
	require.True(t, ok)
	require.Equal(t, f.b1.ID, gid)
	// ...but a request for a group outside their reach falls back to their own.
	gid, ok = f.auth.OwnerGroup(ctx, res, f.head1, f.m2.ID)
	require.True(t, ok)
	require.Equal(t, f.m1.ID, gid)
}

func TestListScope(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()

	rows := []doc{
		{Title: "m1-by-merch1", Base: dbmodel.Base{OUId: f.merch1, OUGid: f.m1.ID}},
		{Title: "m1-by-head1", Base: dbmodel.Base{OUId: f.head1, OUGid: f.m1.ID}},
		{Title: "b1-by-merch1", Base: dbmodel.Base{OUId: f.merch1, OUGid: f.b1.ID}},
		{Title: "m2-by-merch2", Base: dbmodel.Base{OUId: f.merch2, OUGid: f.m2.ID}},
		{Title: "orphan-by-merch1", Base: dbmodel.Base{OUId: f.merch1, OUGid: 0}},
	}
	require.NoError(t, f.db.Create(&rows).Error)
	// Share the M2 row with merch1 (user grant) so it joins merch1's lists.
	var m2Row doc
	require.NoError(t, f.db.Where("title = ?", "m2-by-merch2").First(&m2Row).Error)
	_, err := f.grants.Share(ctx, f.merch2, rbac.ShareInput{
		ResourceType: res, ResourceID: m2Row.ID, GranteeType: rbac.GranteeUser, GranteeID: f.merch1, RoleName: rbac.RoleGrantViewer,
	})
	require.NoError(t, err)

	titles := func(uid uint, mode dbmodel.ListMode) ([]string, bool) {
		scope, allowed, handled := f.auth.ListScope(ctx, res, uid, mode)
		require.True(t, handled)
		if !allowed {
			return nil, false
		}
		var got []doc
		require.NoError(t, scope(f.db.Model(&doc{}), "docs", "docs.id").Order("id").Find(&got).Error)
		out := make([]string, len(got))
		for i, d := range got {
			out[i] = d.Title
		}
		return out, true
	}

	// boss: everything below Super in "all" mode; only own rows in "mine" mode.
	got, _ := titles(f.boss, dbmodel.ListModeAll)
	require.ElementsMatch(t, []string{"m1-by-merch1", "m1-by-head1", "b1-by-merch1", "m2-by-merch2"}, got,
		"orphan row (group 0) is outside every group")
	got, _ = titles(f.boss, dbmodel.ListModeMine)
	require.Empty(t, got)

	// head1: own subtree, not M2.
	got, _ = titles(f.head1, dbmodel.ListModeAll)
	require.ElementsMatch(t, []string{"m1-by-merch1", "m1-by-head1", "b1-by-merch1"}, got)

	// merch1 "mine": created rows (incl. the group-0 orphan) plus the shared M2 row.
	got, _ = titles(f.merch1, dbmodel.ListModeMine)
	require.ElementsMatch(t, []string{"m1-by-merch1", "b1-by-merch1", "orphan-by-merch1", "m2-by-merch2"}, got)

	// merch1 "all": no view.all anywhere, so only the shared row.
	got, ok := titles(f.merch1, dbmodel.ListModeAll)
	require.True(t, ok)
	require.Equal(t, []string{"m2-by-merch2"}, got)

	// merch2 may list its own row; nothing was shared to them.
	got, _ = titles(f.merch2, dbmodel.ListModeMine)
	require.Equal(t, []string{"m2-by-merch2"}, got)

	// Revoking removes the shared row from merch1's list.
	grants, err := f.grants.List(ctx, res, m2Row.ID, true)
	require.NoError(t, err)
	require.NoError(t, f.grants.Revoke(ctx, f.merch2, res, m2Row.ID, grants[0].ID))
	got, _ = titles(f.merch1, dbmodel.ListModeMine)
	require.ElementsMatch(t, []string{"m1-by-merch1", "b1-by-merch1", "orphan-by-merch1"}, got)

	// A user with no memberships: declined, so the legacy path applies.
	_, allowed, handled := f.auth.ListScope(ctx, res, 9999, dbmodel.ListModeMine)
	require.True(t, allowed)
	require.False(t, handled)
}

func TestListScope_NoViewPermissionIsForbidden(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	// Restrict M2's ceiling to create only: merch2 can no longer view anything.
	require.NoError(t, f.groups.GrantCeiling(ctx, 1, f.m2.ID, res+":"+dbmodel.ActionCreate))
	_, allowed, handled := f.auth.ListScope(ctx, res, f.merch2, dbmodel.ListModeMine)
	require.True(t, handled)
	require.False(t, allowed)
}

func TestGroupService_MoveRewritesSubtreeAndRejectsCycles(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()

	// Move M1 (with B1 below it) under M2's sibling-free root: make a new root.
	other := rbac.Group{Name: "Other", Kind: rbac.GroupKindSuperMerchant}
	require.NoError(t, f.groups.Create(ctx, 1, &other))
	require.NoError(t, f.groups.Move(ctx, 1, f.m1.ID, other.ID))

	desc, err := f.groups.Descendants(ctx, other.ID)
	require.NoError(t, err)
	var ids []uint
	for _, g := range desc {
		ids = append(ids, g.ID)
	}
	require.ElementsMatch(t, []uint{other.ID, f.m1.ID, f.b1.ID}, ids)

	var b1 rbac.Group
	require.NoError(t, f.db.First(&b1, f.b1.ID).Error)
	require.Equal(t, other.Path+idStr(f.m1.ID)+"/"+idStr(f.b1.ID)+"/", b1.Path)

	// Visibility follows the move: boss (in Super) no longer reaches B1, "Other" would.
	row := dbmodel.RowRef{ID: 1, OwnerID: f.merch1, OwnerGroupID: f.b1.ID}
	require.False(t, f.can(t, f.boss, dbmodel.ActionViewAll, "", row))
	require.True(t, f.can(t, f.head1, dbmodel.ActionViewAll, "", row), "head1 moved with M1")

	// A group cannot move into its own subtree.
	err = f.groups.Move(ctx, 1, f.m1.ID, f.b1.ID)
	require.True(t, dbmodel.IsInvalid(err))
}

func TestGroupService_NestingRules(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()

	g := rbac.Group{Name: "bad", Kind: rbac.GroupKindSuperMerchant, ParentGroupID: f.m1.ID}
	require.True(t, dbmodel.IsInvalid(f.groups.Create(ctx, 1, &g)), "a super merchant cannot sit under a merchant")

	g = rbac.Group{Name: "orphan", Kind: rbac.GroupKindMerchant, ParentGroupID: 9999}
	require.True(t, dbmodel.IsInvalid(f.groups.Create(ctx, 1, &g)), "missing parent")

	g = rbac.Group{Name: "M1", Kind: rbac.GroupKindMerchant, ParentGroupID: f.super.ID}
	require.Error(t, f.groups.Create(ctx, 1, &g), "name is unique within a parent")
}

func TestMembership_Lifecycle(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	row := dbmodel.RowRef{ID: 1, OwnerID: f.merch1, OwnerGroupID: f.m1.ID}

	_, err := f.members.Add(ctx, 1, f.merch1, f.m1.ID, "Merchandiser")
	require.ErrorIs(t, err, gorm.ErrDuplicatedKey)
	_, err = f.members.Add(ctx, 1, f.merch1, f.m1.ID, "Nope")
	require.True(t, dbmodel.IsInvalid(err))

	// Promote merch1 inside M1, then give them a second group.
	require.False(t, f.can(t, f.merch1, dbmodel.ActionViewAll, "", dbmodel.RowRef{ID: 2, OwnerID: f.head1, OwnerGroupID: f.m1.ID}))
	require.NoError(t, f.members.ChangeRole(ctx, 1, f.merch1, f.m1.ID, "Head of Merchant"))
	require.True(t, f.can(t, f.merch1, dbmodel.ActionViewAll, "", dbmodel.RowRef{ID: 2, OwnerID: f.head1, OwnerGroupID: f.m1.ID}))

	_, err = f.members.Add(ctx, 1, f.merch1, f.m2.ID, "Merchandiser")
	require.NoError(t, err)
	views, err := f.members.ListForUser(ctx, f.merch1)
	require.NoError(t, err)
	require.Len(t, views, 2)
	require.True(t, f.can(t, f.merch1, "", dbmodel.ActionViewLess, dbmodel.RowRef{ID: 3, OwnerID: f.merch1, OwnerGroupID: f.m2.ID}))

	require.NoError(t, f.members.Remove(ctx, 1, f.merch1, f.m2.ID))
	require.ErrorIs(t, f.members.Remove(ctx, 1, f.merch1, f.m2.ID), gorm.ErrRecordNotFound)
	byGroup, err := f.members.ListForGroup(ctx, f.m1.ID)
	require.NoError(t, err)
	require.Len(t, byGroup, 2)

	_ = row
}

func TestAuditTrail(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	_, err := f.grants.Share(ctx, f.merch1, rbac.ShareInput{
		ResourceType: res, ResourceID: 5, GranteeType: rbac.GranteeGroup, GranteeID: f.m2.ID, RoleName: rbac.RoleGrantViewer,
	})
	require.NoError(t, err)

	var n int64
	require.NoError(t, f.db.Model(&rbac.AccessAudit{}).Where("action = ? AND subject_id = ?", rbac.AuditGrantCreate, 5).Count(&n).Error)
	require.EqualValues(t, 1, n)
	require.NoError(t, f.db.Model(&rbac.AccessAudit{}).Where("action = ?", rbac.AuditMemberAdd).Count(&n).Error)
	require.EqualValues(t, 4, n, "the fixture added four members")
}

func TestBackfill_AttachesUsersAndCarriesAssignments(t *testing.T) {
	ctx := context.Background()
	db := testutil.SetupDB(t, append(rbac.AccessModels(), &models.User{}, &models.CostSheet{})...)
	require.NoError(t, rbac.Seed(ctx, db))

	def := rbac.Group{Name: rbac.DefaultGroupName, Kind: rbac.GroupKindSuperMerchant}
	require.NoError(t, db.Create(&def).Error)
	require.NoError(t, db.Model(&def).UpdateColumn("path", "/"+idStr(def.ID)+"/").Error)
	real := rbac.Group{Name: "Real", Kind: rbac.GroupKindMerchant, Path: "/9/"}
	require.NoError(t, db.Create(&real).Error)

	mk := func(email, role string, gid uint) models.User {
		u := models.User{Name: email, Email: email, Role: role, GroupID: gid}
		require.NoError(t, db.Create(&u).Error)
		return u
	}
	a := mk("a@x.com", "Merchandiser", 0)
	b := mk("b@x.com", "Head of Merchant", real.ID)
	c := mk("c@x.com", "NotARole", 0)
	require.NoError(t, db.Create(&rbac.Assignment{ResourceType: res, ResourceID: 3, AssigneeUserID: a.ID, Role: "Editor"}).Error)
	require.NoError(t, db.Create(&rbac.Assignment{ResourceType: res, ResourceID: 4, AssigneeUserID: a.ID}).Error) // no role: skipped

	require.NoError(t, rbac.Backfill(ctx, db, nil))
	require.NoError(t, rbac.Backfill(ctx, db, nil), "idempotent")

	count := func(uid uint) (n int64, gid uint) {
		var ms []rbac.GroupMember
		require.NoError(t, db.Where("user_id = ?", uid).Find(&ms).Error)
		if len(ms) == 1 {
			gid = ms[0].GroupID
		}
		return int64(len(ms)), gid
	}
	n, gid := count(a.ID)
	require.EqualValues(t, 1, n)
	require.Equal(t, def.ID, gid, "no group -> Default")
	n, gid = count(b.ID)
	require.EqualValues(t, 1, n)
	require.Equal(t, real.ID, gid, "users.group_id is honoured")
	n, _ = count(c.ID)
	require.EqualValues(t, 0, n, "an unknown role name keeps the role-string fallback")

	var grants []rbac.ResourceGrant
	require.NoError(t, db.Find(&grants).Error)
	require.Len(t, grants, 1, "the role-less assignment is skipped, the other carried once")
	require.Equal(t, a.ID, grants[0].GranteeID)
	require.Equal(t, uint(3), grants[0].ResourceID)
}

func idStr(id uint) string {
	return string(rune('0' + id%10)) // single-digit ids only in these tests
}

func TestListScope_GroupGrantReachesDescendantMembers(t *testing.T) {
	f := newFixture(t)
	ctx := context.Background()
	row := doc{Title: "m1-row", Base: dbmodel.Base{OUId: f.head1, OUGid: f.m1.ID}}
	require.NoError(t, f.db.Create(&row).Error)

	// Share to the whole Super group: everyone below it (merch2 in M2) is inside it.
	_, err := f.grants.Share(ctx, f.head1, rbac.ShareInput{
		ResourceType: res, ResourceID: row.ID, GranteeType: rbac.GranteeGroup, GranteeID: f.super.ID, RoleName: rbac.RoleGrantViewer,
	})
	require.NoError(t, err)

	scope, allowed, handled := f.auth.ListScope(ctx, res, f.merch2, dbmodel.ListModeAll)
	require.True(t, allowed && handled)
	var got []doc
	require.NoError(t, scope(f.db.Model(&doc{}), "docs", "docs.id").Find(&got).Error)
	require.Len(t, got, 1)
	require.Equal(t, "m1-row", got[0].Title)
	require.True(t, f.can(t, f.merch2, dbmodel.ActionViewAll, "", dbmodel.RowRef{ID: row.ID, GrantID: row.ID, OwnerID: f.head1, OwnerGroupID: f.m1.ID}))
}

// TestModelTablesExistInMigrations guards the one thing the SQLite-backed
// tests cannot: they build tables from the Go models, so a model whose GORM
// table name differs from the migration's (as access_audit once did) only
// fails against real Postgres.
func TestModelTablesExistInMigrations(t *testing.T) {
	sql, err := migrations.FS.ReadFile("0036_group_rbac.up.sql")
	require.NoError(t, err)
	db := testutil.SetupDB(t)
	for _, m := range rbac.AccessModels() {
		stmt := &gorm.Statement{DB: db}
		require.NoError(t, stmt.Parse(m))
		table := stmt.Schema.Table
		switch table {
		case "roles", "permissions", "role_permissions", "assignments", "groups":
			continue // created by 0002; 0036 only alters groups
		}
		require.Contains(t, string(sql), "CREATE TABLE IF NOT EXISTS public."+table+" ", "migration 0036 must create %s", table)
	}
}
