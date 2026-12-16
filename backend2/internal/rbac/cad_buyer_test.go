package rbac_test

import (
	"context"
	"testing"

	"github.com/google/uuid"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

type cadFixture struct {
	db                 *gorm.DB
	policy             dbmodel.AccessPolicy
	head, cad, merch   uint
	hm, zara           uint
	hmSheet, zaraSheet models.CostSheet
}

func newCadFixture(t *testing.T) *cadFixture {
	t.Helper()
	ctx := context.Background()
	db := testutil.SetupDB(t, append(rbac.AccessModels(), &models.User{}, &models.CostSheet{}, &models.Buyer{})...)
	require.NoError(t, rbac.Seed(ctx, db))
	cache, err := rbac.LoadPermissionCache(ctx, db)
	require.NoError(t, err)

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
	sheet := func(buyerName string, owner uint) models.CostSheet {
		cs := models.CostSheet{Order: models.Order{Buyer: buyerName}, PublicID: uuid.New()}
		cs.OUId = owner
		require.NoError(t, raw.Create(&cs).Error)
		return cs
	}

	f := &cadFixture{db: db}
	f.head = user("head", rbac.RoleHeadOfCAD)
	f.cad = user("cad", rbac.RoleCAD)
	f.merch = user("merch", "Merchandiser")
	f.hm = buyer("H&M")
	f.zara = buyer("Zara")
	// The sheet's buyer text differs in case and spacing from the buyer row.
	f.hmSheet = sheet("  h&m ", f.merch)
	f.zaraSheet = sheet("Zara", f.merch)
	f.policy = cache.AccessPolicyFor(rbac.ResourceCostSheet, rbac.NewAssignmentRepo(db))
	return f
}

func (f *cadFixture) can(action string, row dbmodel.RowRef) bool {
	return dbmodel.AllowRow(context.Background(), f.policy, action, "", row, f.cad, rbac.RoleCAD)
}

func sheetRef(cs models.CostSheet) dbmodel.RowRef {
	return dbmodel.RowRef{ID: cs.ID, GrantID: cs.ID, OwnerID: cs.OUId, OwnerGroupID: cs.OUGid}
}

func (f *cadFixture) listedSheets(t *testing.T) []uint {
	t.Helper()
	sub := rbac.CadBuyerSheetIDs(context.Background(), f.db, f.cad)
	if sub == nil {
		return nil
	}
	var ids []uint
	require.NoError(t, f.db.Model(&models.CostSheet{}).Where("id IN (?)", sub).Order("id").Pluck("id", &ids).Error)
	return ids
}

func TestCadBuyer_AssignedBuyerSheetsOnly(t *testing.T) {
	f := newCadFixture(t)
	ctx := context.Background()

	require.False(t, f.can(dbmodel.ActionViewAll, sheetRef(f.hmSheet)), "nothing assigned yet")
	require.Nil(t, f.listedSheets(t))

	user, err := rbac.SetCadUserBuyers(ctx, f.db, f.head, f.cad, []uint{f.hm})
	require.NoError(t, err)
	require.Equal(t, []uint{f.hm}, user.BuyerIDs)

	require.True(t, f.can(dbmodel.ActionViewAll, sheetRef(f.hmSheet)), "assigned buyer: full view")
	require.True(t, f.can(dbmodel.ActionPatchAll, sheetRef(f.hmSheet)), "assigned buyer: edit")
	require.True(t, f.can(dbmodel.ActionUpdateAny, sheetRef(f.hmSheet)), "assigned buyer: save")
	require.False(t, f.can(dbmodel.ActionDeleteAny, sheetRef(f.hmSheet)), "never delete")
	require.False(t, f.can(dbmodel.ActionShareAny, sheetRef(f.hmSheet)), "never share")
	require.False(t, f.can(dbmodel.ActionViewAll, sheetRef(f.zaraSheet)), "other buyer stays hidden")

	// A row that is not the sheet itself (the order book behind it).
	require.True(t, f.can(dbmodel.ActionViewAll, dbmodel.RowRef{ID: 999, OwnerID: f.merch, CostSheetID: f.hmSheet.ID}))

	require.Equal(t, []uint{f.hmSheet.ID}, f.listedSheets(t))

	// Replacing the set swaps access.
	_, err = rbac.SetCadUserBuyers(ctx, f.db, f.head, f.cad, []uint{f.zara})
	require.NoError(t, err)
	require.False(t, f.can(dbmodel.ActionViewAll, sheetRef(f.hmSheet)))
	require.True(t, f.can(dbmodel.ActionViewAll, sheetRef(f.zaraSheet)))

	// Re-adding a removed buyer works (rows are hard-deleted), and every
	// change is audited.
	_, err = rbac.SetCadUserBuyers(ctx, f.db, f.head, f.cad, []uint{f.zara, f.hm})
	require.NoError(t, err)
	require.Equal(t, []uint{f.hmSheet.ID, f.zaraSheet.ID}, f.listedSheets(t))
	var audits int64
	require.NoError(t, f.db.Model(&rbac.AccessAudit{}).Where("action = ?", rbac.AuditCadBuyerSet).Count(&audits).Error)
	require.EqualValues(t, 3, audits)

	// Clearing removes everything.
	_, err = rbac.SetCadUserBuyers(ctx, f.db, f.head, f.cad, []uint{})
	require.NoError(t, err)
	require.Nil(t, f.listedSheets(t))
	require.False(t, f.can(dbmodel.ActionViewAll, sheetRef(f.zaraSheet)))
}

func TestCadBuyer_OnlyWhileUserIsCAD(t *testing.T) {
	f := newCadFixture(t)
	_, err := rbac.SetCadUserBuyers(context.Background(), f.db, f.head, f.cad, []uint{f.hm})
	require.NoError(t, err)
	require.True(t, f.can(dbmodel.ActionViewAll, sheetRef(f.hmSheet)))

	require.NoError(t, f.db.Model(&models.User{}).Where("id = ?", f.cad).UpdateColumn("role", "Merchandiser").Error)
	require.False(t, f.can(dbmodel.ActionViewAll, sheetRef(f.hmSheet)), "assignment stops counting once the role changes")
	require.Empty(t, f.listedSheets(t))
}

func TestCadBuyer_SetValidates(t *testing.T) {
	f := newCadFixture(t)
	ctx := context.Background()

	_, err := rbac.SetCadUserBuyers(ctx, f.db, f.head, f.merch, []uint{f.hm})
	require.True(t, dbmodel.IsInvalid(err), "only CAD users get buyers: %v", err)

	_, err = rbac.SetCadUserBuyers(ctx, f.db, f.head, f.cad, []uint{f.hm, 4242})
	require.True(t, dbmodel.IsInvalid(err), "unknown buyer: %v", err)

	_, err = rbac.SetCadUserBuyers(ctx, f.db, f.head, 4242, []uint{f.hm})
	require.ErrorIs(t, err, dbmodel.ErrNotFound)

	var n int64
	require.NoError(t, f.db.Model(&rbac.Assignment{}).Count(&n).Error)
	require.Zero(t, n, "a refused change writes nothing")
}

func TestCadBuyer_ListAssignments(t *testing.T) {
	f := newCadFixture(t)
	_, err := rbac.SetCadUserBuyers(context.Background(), f.db, f.head, f.cad, []uint{f.zara, f.hm})
	require.NoError(t, err)

	out, err := rbac.ListCadBuyerAssignments(context.Background(), f.db)
	require.NoError(t, err)
	require.Len(t, out.Users, 1, "CAD users only")
	require.Equal(t, f.cad, out.Users[0].ID)
	require.Equal(t, []uint{f.hm, f.zara}, out.Users[0].BuyerIDs)
	require.Len(t, out.Buyers, 2)
	require.Equal(t, "H&M", out.Buyers[0].BuyerName)
}

// In production every user has a group membership (rbac.Backfill), so the
// group-aware authorizer decides first; buyer access must widen it too.
func TestCadBuyer_GroupMember(t *testing.T) {
	f := newCadFixture(t)
	ctx := context.Background()
	cache, err := rbac.LoadPermissionCache(ctx, f.db)
	require.NoError(t, err)
	prev := rbac.Auth
	rbac.Auth = rbac.NewAuthorizer(f.db, cache)
	t.Cleanup(func() { rbac.Auth = prev })
	policy := cache.AccessPolicyFor(rbac.ResourceCostSheet, rbac.NewAssignmentRepo(f.db))

	group := rbac.Group{Name: "Default", Path: "/1/"}
	require.NoError(t, f.db.Create(&group).Error)
	var cadRole rbac.Role
	require.NoError(t, f.db.Where("name = ?", rbac.RoleCAD).First(&cadRole).Error)
	require.NoError(t, f.db.Create(&rbac.GroupMember{UserID: f.cad, GroupID: group.ID, RoleID: cadRole.ID}).Error)
	require.NoError(t, f.db.Model(&models.CostSheet{}).Where("id IN ?", []uint{f.hmSheet.ID, f.zaraSheet.ID}).
		UpdateColumn("ou_gid", group.ID).Error)
	hm, zara := sheetRef(f.hmSheet), sheetRef(f.zaraSheet)
	hm.OwnerGroupID, zara.OwnerGroupID = group.ID, group.ID

	allow := func(row dbmodel.RowRef) bool {
		return dbmodel.AllowRow(ctx, policy, dbmodel.ActionViewAll, "", row, f.cad, rbac.RoleCAD)
	}
	require.False(t, allow(hm), "a CAD member no longer sees every sheet in its group")

	_, err = rbac.SetCadUserBuyers(ctx, f.db, f.head, f.cad, []uint{f.hm})
	require.NoError(t, err)
	require.True(t, allow(hm))
	require.False(t, allow(zara))
}
