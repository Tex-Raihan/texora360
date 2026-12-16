package rbac_test

import (
	"context"
	"testing"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

type accessGroupFixture struct {
	db                  *gorm.DB
	ctx                 context.Context
	head                uint // makes the groups
	merchRole, ieRole   uint
	m1, m2, m3, ie1     uint // users
	hm, zara, gap, uniq uint // buyers
	fa, fb              uint // factories ("Alpha Knit" / AK, "Beta Wovens" / BW)
}

func newAccessGroupFixture(t *testing.T) *accessGroupFixture {
	t.Helper()
	ctx := context.Background()
	db := testutil.SetupDB(t, append(append(rbac.AccessModels(), rbac.AccessGroupModels()...),
		&models.User{}, &models.Buyer{}, &models.Factory{})...)
	require.NoError(t, rbac.Seed(ctx, db))

	raw := db.Session(&gorm.Session{SkipHooks: true})
	user := func(name, role string) uint {
		u := models.User{Name: name, Email: name + "@example.test", Role: role}
		require.NoError(t, raw.Create(&u).Error)
		return u.ID
	}
	buyer := func(name string) uint {
		b := models.Buyer{BuyerName: name}
		require.NoError(t, raw.Create(&b).Error)
		return b.ID
	}
	f := &accessGroupFixture{db: db, ctx: ctx}
	f.merchRole = roleID(t, db, "Merchandiser")
	f.ieRole = roleID(t, db, "IE")
	f.head = user("head", "Head of Merchant")
	f.m1 = user("m1", "Merchandiser")
	f.m2 = user("m2", "Merchandiser")
	f.m3 = user("m3", "Merchandiser")
	f.ie1 = user("ie1", "IE")
	f.hm = buyer("H&M")
	f.zara = buyer("Zara")
	f.gap = buyer("Gap")
	f.uniq = buyer("Uniqlo")
	factory := func(full, short string) uint {
		fc := models.Factory{FullName: full, ShortName: short}
		require.NoError(t, raw.Create(&fc).Error)
		return fc.ID
	}
	f.fa = factory("Alpha Knit", "AK")
	f.fb = factory("Beta Wovens", "BW")
	return f
}

func roleID(t *testing.T, db *gorm.DB, name string) uint {
	t.Helper()
	var r rbac.Role
	require.NoError(t, db.Where("name = ?", name).First(&r).Error)
	return r.ID
}

func (f *accessGroupFixture) create(t *testing.T, name string, role uint, buyers, members []uint) rbac.AccessGroupView {
	t.Helper()
	g, err := rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{
		Name: name, MemberRoleID: role, BuyerIDs: buyers, MemberIDs: members,
	})
	require.NoError(t, err)
	return g
}

func (f *accessGroupFixture) scope(t *testing.T, userID uint) rbac.AccessScope {
	t.Helper()
	s, err := rbac.UserAccessScope(f.ctx, f.db, userID)
	require.NoError(t, err)
	return s
}

func requireInvalid(t *testing.T, err error) {
	t.Helper()
	require.Error(t, err)
	require.True(t, dbmodel.IsInvalid(err), "want a 422 validation error, got %v", err)
}

func TestAccessGroup_CreateGivesGIDAndView(t *testing.T) {
	f := newAccessGroupFixture(t)
	g := f.create(t, "  Team A ", f.merchRole, []uint{f.zara, f.hm, f.hm}, []uint{f.m2, f.m1})

	require.Equal(t, rbac.GroupCodeFor(g.ID), g.GroupCode)
	require.Regexp(t, `^GID-\d{4,}$`, g.GroupCode)
	require.Equal(t, "Team A", g.Name)
	require.Equal(t, "Merchandiser", g.MemberRoleName)
	require.True(t, g.IsActive)
	require.Equal(t, []uint{f.hm, f.zara}, g.BuyerIDs, "deduplicated and sorted")
	require.Len(t, g.Members, 2)

	var audits int64
	require.NoError(t, f.db.Model(&rbac.AccessAudit{}).Where("action = ?", rbac.AuditAccessGroupCreate).Count(&audits).Error)
	require.EqualValues(t, 1, audits)
}

func TestAccessGroup_CreateValidation(t *testing.T) {
	f := newAccessGroupFixture(t)
	f.create(t, "Team A", f.merchRole, nil, nil)

	_, err := rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{Name: "team a", MemberRoleID: f.merchRole})
	requireInvalid(t, err) // name taken, ignoring case

	_, err = rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{Name: " ", MemberRoleID: f.merchRole})
	requireInvalid(t, err)

	_, err = rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{Name: "X", MemberRoleID: 9999})
	requireInvalid(t, err) // unknown role

	_, err = rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{Name: "X", MemberRoleID: f.merchRole, BuyerIDs: []uint{9999}})
	requireInvalid(t, err) // unknown buyer

	_, err = rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{Name: "X", MemberRoleID: f.merchRole, MemberIDs: []uint{f.m1, f.ie1}})
	requireInvalid(t, err) // IE user in a Merchandiser group

	_, err = rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{Name: "X", MemberRoleID: f.merchRole, MemberIDs: []uint{f.head}})
	requireInvalid(t, err) // a head role is a different role

	var n int64
	require.NoError(t, f.db.Model(&rbac.AccessGroup{}).Count(&n).Error)
	require.EqualValues(t, 1, n, "failed creates leave nothing behind")
}

func TestAccessGroup_HeadWhenInNoGroup(t *testing.T) {
	f := newAccessGroupFixture(t)
	f.create(t, "Team A", f.merchRole, []uint{f.hm}, []uint{f.m1})

	s := f.scope(t, f.m2)
	require.True(t, s.IsHead())
	require.Equal(t, rbac.AccessLevelHead, s.Level)
	require.True(t, s.AllowsBuyer(f.zara))

	require.True(t, f.scope(t, f.head).IsHead())
	require.True(t, f.scope(t, f.ie1).IsHead())
}

func TestAccessGroup_PartialUnionAcrossGroups(t *testing.T) {
	f := newAccessGroupFixture(t)
	a := f.create(t, "Team A", f.merchRole, []uint{f.hm, f.zara}, []uint{f.m1})
	b := f.create(t, "Team B", f.merchRole, []uint{f.zara, f.gap}, []uint{f.m1, f.m2})

	s := f.scope(t, f.m1)
	require.Equal(t, rbac.AccessLevelPartial, s.Level)
	require.Equal(t, []uint{a.ID, b.ID}, s.GroupIDs)
	require.Equal(t, []uint{f.hm, f.zara, f.gap}, s.BuyerIDs)
	require.False(t, s.AllowsBuyer(f.uniq))

	// Zara is in both groups; m2 reaches it through Team B alone.
	s2 := f.scope(t, f.m2)
	require.Equal(t, []uint{f.zara, f.gap}, s2.BuyerIDs)
	require.True(t, s2.AllowsBuyer(f.zara))
	require.False(t, s2.AllowsBuyer(f.hm))
}

func TestAccessGroup_EmptyGroupLimitsNothing(t *testing.T) {
	f := newAccessGroupFixture(t)
	f.create(t, "Empty", f.merchRole, nil, []uint{f.m1})

	// Partial (in a group), but a group holding no buyer and no factory does
	// not narrow either kind.
	s := f.scope(t, f.m1)
	require.False(t, s.IsHead())
	require.False(t, s.BuyersRestricted)
	require.False(t, s.FactoriesRestricted)
	require.True(t, s.AllowsBuyer(f.hm))
	require.True(t, s.AllowsFactory(f.fa))
}

func TestAccessGroup_FactoriesNarrowSeparately(t *testing.T) {
	f := newAccessGroupFixture(t)
	// Factory only: m1 is limited by factory, not by buyer.
	g, err := rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{
		Name: "Alpha floor", MemberRoleID: f.merchRole,
		FactoryIDs: []uint{f.fa, f.fa}, MemberIDs: []uint{f.m1},
	})
	require.NoError(t, err)
	require.Equal(t, []uint{f.fa}, g.FactoryIDs, "deduplicated")
	require.Empty(t, g.BuyerIDs)

	s := f.scope(t, f.m1)
	require.False(t, s.BuyersRestricted)
	require.True(t, s.AllowsBuyer(f.zara))
	require.True(t, s.FactoriesRestricted)
	require.Equal(t, []uint{f.fa}, s.FactoryIDs)
	require.False(t, s.AllowsFactory(f.fb))

	// A buyer-only group added on top limits buyers without widening the
	// factories: each kind is the union of the groups that hold it.
	f.create(t, "Zara desk", f.merchRole, []uint{f.zara}, []uint{f.m1})
	s = f.scope(t, f.m1)
	require.True(t, s.BuyersRestricted)
	require.Equal(t, []uint{f.zara}, s.BuyerIDs)
	require.True(t, s.FactoriesRestricted)
	require.Equal(t, []uint{f.fa}, s.FactoryIDs)

	// Both kinds in one group.
	both, err := rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{
		Name: "Both", MemberRoleID: f.merchRole,
		BuyerIDs: []uint{f.hm}, FactoryIDs: []uint{f.fb}, MemberIDs: []uint{f.m2},
	})
	require.NoError(t, err)
	require.Equal(t, []uint{f.hm}, both.BuyerIDs)
	require.Equal(t, []uint{f.fb}, both.FactoryIDs)
	s2 := f.scope(t, f.m2)
	require.True(t, s2.AllowsBuyer(f.hm))
	require.False(t, s2.AllowsBuyer(f.zara))
	require.True(t, s2.AllowsFactory(f.fb))
	require.False(t, s2.AllowsFactory(f.fa))
}

func TestAccessGroup_SetFactories(t *testing.T) {
	f := newAccessGroupFixture(t)
	g := f.create(t, "Team A", f.merchRole, []uint{f.hm}, []uint{f.m1})

	g2, err := rbac.SetAccessGroupFactories(f.ctx, f.db, f.head, g.ID, []uint{f.fb, f.fa})
	require.NoError(t, err)
	require.Equal(t, []uint{f.fa, f.fb}, g2.FactoryIDs)
	require.Equal(t, []uint{f.hm}, g2.BuyerIDs, "buyers untouched")
	require.Greater(t, g2.Version, g.Version)
	require.Equal(t, []uint{f.fa, f.fb}, f.scope(t, f.m1).FactoryIDs)

	// Same set again: no version bump.
	g3, err := rbac.SetAccessGroupFactories(f.ctx, f.db, f.head, g.ID, []uint{f.fa, f.fb})
	require.NoError(t, err)
	require.Equal(t, g2.Version, g3.Version)

	_, err = rbac.SetAccessGroupFactories(f.ctx, f.db, f.head, g.ID, []uint{9999})
	requireInvalid(t, err) // unknown factory
	_, err = rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{
		Name: "X", MemberRoleID: f.merchRole, FactoryIDs: []uint{9999},
	})
	requireInvalid(t, err)
	_, err = rbac.SetAccessGroupFactories(f.ctx, f.db, f.head, 9999, nil)
	require.ErrorIs(t, err, dbmodel.ErrNotFound)

	// Clearing them lifts the factory limit.
	_, err = rbac.SetAccessGroupFactories(f.ctx, f.db, f.head, g.ID, []uint{})
	require.NoError(t, err)
	require.False(t, f.scope(t, f.m1).FactoriesRestricted)

	var audits int64
	require.NoError(t, f.db.Model(&rbac.AccessAudit{}).Where("action = ?", rbac.AuditAccessGroupFactories).Count(&audits).Error)
	require.EqualValues(t, 2, audits)

	// Delete removes the group's factory rows too.
	_, err = rbac.SetAccessGroupFactories(f.ctx, f.db, f.head, g.ID, []uint{f.fa})
	require.NoError(t, err)
	require.NoError(t, rbac.DeleteAccessGroup(f.ctx, f.db, f.head, g.ID))
	var left int64
	require.NoError(t, f.db.Model(&rbac.AccessGroupFactory{}).Where("access_group_id = ?", g.ID).Count(&left).Error)
	require.Zero(t, left)
}

func TestAccessGroup_DeletedFactoryStillLimits(t *testing.T) {
	f := newAccessGroupFixture(t)
	_, err := rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{
		Name: "Alpha floor", MemberRoleID: f.merchRole, FactoryIDs: []uint{f.fa}, MemberIDs: []uint{f.m1},
	})
	require.NoError(t, err)
	require.NoError(t, f.db.Delete(&models.Factory{}, f.fa).Error)

	// The group still limits by factory; it just reaches none now, rather
	// than every factory.
	s := f.scope(t, f.m1)
	require.True(t, s.FactoriesRestricted)
	require.Empty(t, s.FactoryIDs)
	require.False(t, s.AllowsFactory(f.fb))
}

func TestFactoryNameMatching(t *testing.T) {
	f := newAccessGroupFixture(t)

	for _, tc := range []struct {
		name  string
		id    uint
		known bool
	}{
		{"", 0, false},
		{"   ", 0, false},
		{"AK", f.fa, true},
		{" alpha knit ", f.fa, true},
		{"bw", f.fb, true},
		{"Gamma", 0, true},
	} {
		id, known := rbac.FactoryIDByName(f.db, tc.name)
		require.Equal(t, tc.known, known, tc.name)
		require.Equal(t, tc.id, id, tc.name)
	}

	// The list filter keeps rows naming an allowed factory by short or full
	// name, and rows naming none; it drops other and unknown factories.
	require.NoError(t, f.db.Exec(`CREATE TABLE fx_rows (id integer primary key, factory text)`).Error)
	require.NoError(t, f.db.Exec(`INSERT INTO fx_rows (id, factory) VALUES
(1, 'AK'), (2, ' Alpha Knit '), (3, 'BW'), (4, ''), (5, NULL), (6, 'Gamma')`).Error)
	ids := func(factoryIDs []uint) []uint {
		var out []uint
		q := rbac.FactoryNameFilter("fx_rows.factory")(f.db.Table("fx_rows"), factoryIDs)
		require.NoError(t, q.Order("id").Pluck("id", &out).Error)
		return out
	}
	require.Equal(t, []uint{1, 2, 4, 5}, ids([]uint{f.fa}))
	require.Equal(t, []uint{3, 4, 5}, ids([]uint{f.fb}))
	require.Equal(t, []uint{4, 5}, ids([]uint{}), "no factory reachable: only rows naming none")
}

func TestAccessGroup_SetBuyersAndMembers(t *testing.T) {
	f := newAccessGroupFixture(t)
	g := f.create(t, "Team A", f.merchRole, []uint{f.hm}, []uint{f.m1})

	g2, err := rbac.SetAccessGroupBuyers(f.ctx, f.db, f.head, g.ID, []uint{f.zara, f.gap})
	require.NoError(t, err)
	require.Equal(t, []uint{f.zara, f.gap}, g2.BuyerIDs)
	require.Greater(t, g2.Version, g.Version)

	g3, err := rbac.SetAccessGroupMembers(f.ctx, f.db, f.head, g.ID, []uint{f.m2, f.m3})
	require.NoError(t, err)
	require.Len(t, g3.Members, 2)
	require.True(t, f.scope(t, f.m1).IsHead(), "m1 was removed")
	require.Equal(t, []uint{f.zara, f.gap}, f.scope(t, f.m2).BuyerIDs)

	_, err = rbac.SetAccessGroupMembers(f.ctx, f.db, f.head, g.ID, []uint{f.ie1})
	requireInvalid(t, err)

	// Same set again: nothing changes, no version bump.
	g4, err := rbac.SetAccessGroupBuyers(f.ctx, f.db, f.head, g.ID, []uint{f.gap, f.zara})
	require.NoError(t, err)
	require.Equal(t, g3.Version, g4.Version)

	_, err = rbac.SetAccessGroupBuyers(f.ctx, f.db, f.head, 9999, nil)
	require.ErrorIs(t, err, dbmodel.ErrNotFound)
}

func TestAccessGroup_DeactivateAndDeleteMakeHeadAgain(t *testing.T) {
	f := newAccessGroupFixture(t)
	a := f.create(t, "Team A", f.merchRole, []uint{f.hm}, []uint{f.m1})
	b := f.create(t, "Team B", f.merchRole, []uint{f.zara}, []uint{f.m1})

	off := false
	_, err := rbac.UpdateAccessGroup(f.ctx, f.db, f.head, a.ID, rbac.AccessGroupUpdate{IsActive: &off})
	require.NoError(t, err)
	require.Equal(t, []uint{f.zara}, f.scope(t, f.m1).BuyerIDs, "only the active group counts")

	require.NoError(t, rbac.DeleteAccessGroup(f.ctx, f.db, f.head, b.ID))
	require.True(t, f.scope(t, f.m1).IsHead())

	var rows int64
	require.NoError(t, f.db.Model(&rbac.AccessGroupMember{}).Where("access_group_id = ?", b.ID).Count(&rows).Error)
	require.Zero(t, rows)

	// The deleted name is free again.
	f.create(t, "Team B", f.merchRole, nil, nil)
}

func TestAccessGroup_Rename(t *testing.T) {
	f := newAccessGroupFixture(t)
	a := f.create(t, "Team A", f.merchRole, nil, nil)
	f.create(t, "Team B", f.merchRole, nil, nil)

	taken := "TEAM B"
	_, err := rbac.UpdateAccessGroup(f.ctx, f.db, f.head, a.ID, rbac.AccessGroupUpdate{Name: &taken})
	requireInvalid(t, err)

	name, desc := "Knit Team", "knitwear buyers"
	g, err := rbac.UpdateAccessGroup(f.ctx, f.db, f.head, a.ID, rbac.AccessGroupUpdate{Name: &name, Description: &desc})
	require.NoError(t, err)
	require.Equal(t, "Knit Team", g.Name)
	require.Equal(t, "knitwear buyers", g.Description)
	require.Equal(t, a.GroupCode, g.GroupCode, "the GID never changes")
}

func TestAccessGroup_RoleChangeDropsMembership(t *testing.T) {
	f := newAccessGroupFixture(t)
	g := f.create(t, "Team A", f.merchRole, []uint{f.hm}, []uint{f.m1})
	require.False(t, f.scope(t, f.m1).IsHead())

	// The user's role changes: the old group stops applying at once...
	require.NoError(t, f.db.Model(&models.User{}).Where("id = ?", f.m1).UpdateColumn("role", "IE").Error)
	require.True(t, f.scope(t, f.m1).IsHead())

	// ...and the cleanup helper removes the stale row.
	left, err := rbac.RemoveUserFromOtherRoleGroups(f.db, f.head, f.m1, "IE")
	require.NoError(t, err)
	require.Equal(t, []uint{g.ID}, left)
	view, err := rbac.GetAccessGroup(f.ctx, f.db, g.ID)
	require.NoError(t, err)
	require.Empty(t, view.Members)
}

func TestAccessGroup_CustomRoleNeedsNoCode(t *testing.T) {
	f := newAccessGroupFixture(t)
	raw := f.db.Session(&gorm.Session{SkipHooks: true})
	qc := rbac.Role{Name: "Sewing QC"}
	require.NoError(t, raw.Create(&qc).Error)
	u := models.User{Name: "qc1", Email: "qc1@example.test", Role: "Sewing QC"}
	require.NoError(t, raw.Create(&u).Error)

	f.create(t, "QC Team", qc.ID, []uint{f.uniq}, []uint{u.ID})
	s := f.scope(t, u.ID)
	require.Equal(t, rbac.AccessLevelPartial, s.Level)
	require.Equal(t, []uint{f.uniq}, s.BuyerIDs)

	_, err := rbac.CreateAccessGroup(f.ctx, f.db, f.head, rbac.AccessGroupInput{Name: "QC 2", MemberRoleID: qc.ID, MemberIDs: []uint{f.m1}})
	requireInvalid(t, err)
}

func TestAccessGroup_ListFiltersByRole(t *testing.T) {
	f := newAccessGroupFixture(t)
	f.create(t, "B merch", f.merchRole, nil, nil)
	f.create(t, "a merch", f.merchRole, nil, nil)
	f.create(t, "IE team", f.ieRole, nil, []uint{f.ie1})

	all, err := rbac.ListAccessGroups(f.ctx, f.db, 0)
	require.NoError(t, err)
	require.Len(t, all, 3)

	merch, err := rbac.ListAccessGroups(f.ctx, f.db, f.merchRole)
	require.NoError(t, err)
	require.Len(t, merch, 2)
	require.Equal(t, "a merch", merch[0].Name, "ordered by name, ignoring case")
}
