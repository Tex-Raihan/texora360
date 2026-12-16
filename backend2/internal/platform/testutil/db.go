// Package testutil provides the one shared way backend2's new platform
// tests spin up a database — a properly isolated, unique-DSN in-memory
// SQLite instance per test, ported from backend3's internal/platform/testutil.
package testutil

import (
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"strings"
	"testing"
	"time"

	"github.com/glebarez/sqlite"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"

	"backend2/internal/platform/dbmodel"
)

// SetupDB opens a fresh, isolated in-memory SQLite database, migrates the
// given models into it, and registers cleanup. Each call gets its own
// database (a unique shared-cache DSN, not a bare ":memory:", so GORM's
// connection pool can open more than one connection to it without losing
// tables) — safe to call once per test, including under t.Parallel().
func SetupDB(t *testing.T, models ...any) *gorm.DB {
	t.Helper()

	safeName := strings.NewReplacer("/", "_", " ", "_").Replace(t.Name())
	// _pragma=foreign_keys(1): SQLite doesn't enforce foreign keys by
	// default, so a test exercising a CheckCreate parent-exists hook (see
	// registry.go) would pass here and only fail against real Postgres —
	// this makes the two agree.
	dsn := fmt.Sprintf("file:%s_%s?mode=memory&cache=shared&_pragma=foreign_keys(1)", safeName, randHex(8))
	gdb, err := gorm.Open(sqlite.Open(dsn), &gorm.Config{
		Logger:         logger.Default.LogMode(logger.Silent),
		TranslateError: true,
	})
	require.NoError(t, err, "testutil: open in-memory sqlite")

	// record_revisions backs optimistic-concurrency conflict detection, so
	// every write path needs it whichever models a test lists.
	models = append(models, &dbmodel.RecordRevision{})
	// Access groups (internal/rbac/access_group.go) are read by every cost
	// sheet access check, so every test database has their tables, as every
	// migrated one does. A test listing rbac.AccessGroupModels() itself gets
	// the same tables; AutoMigrate is idempotent.
	models = append(models, &accessGroupTable{}, &accessGroupBuyerTable{}, &accessGroupFactoryTable{}, &accessGroupMemberTable{})
	require.NoError(t, gdb.AutoMigrate(models...), "testutil: migrate test models")

	t.Cleanup(func() {
		sqlDB, err := gdb.DB()
		if err == nil {
			_ = sqlDB.Close()
		}
	})

	return gdb
}

func randHex(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

// accessGroupTable, accessGroupBuyerTable, accessGroupFactoryTable and
// accessGroupMemberTable mirror migration 0075 (rbac.AccessGroup and its
// join tables). They are copied
// here rather than imported because models' own tests use this package and
// rbac imports models.
type accessGroupTable struct {
	ID           uint `gorm:"primaryKey;autoIncrement"`
	OUId         uint `gorm:"column:ou_id;not null;default:0"`
	OUName       string
	OUGid        uint `gorm:"column:ou_gid"`
	Version      int  `gorm:"not null;default:1"`
	CreatedAt    time.Time
	UpdatedAt    time.Time
	DeletedAt    gorm.DeletedAt `gorm:"index"`
	GroupCode    string         `gorm:"size:20;not null;default:''"`
	Name         string         `gorm:"size:100;not null"`
	Description  string         `gorm:"not null;default:''"`
	MemberRoleID uint           `gorm:"not null"`
	IsActive     bool           `gorm:"not null;default:true"`
}

func (accessGroupTable) TableName() string { return "access_groups" }

type accessGroupBuyerTable struct {
	ID            uint `gorm:"primaryKey;autoIncrement"`
	AccessGroupID uint `gorm:"uniqueIndex:ux_access_group_buyer;not null"`
	BuyerID       uint `gorm:"uniqueIndex:ux_access_group_buyer;not null"`
	OUId          uint `gorm:"column:ou_id;not null;default:0"`
	CreatedAt     time.Time
}

func (accessGroupBuyerTable) TableName() string { return "access_group_buyers" }

type accessGroupFactoryTable struct {
	ID            uint `gorm:"primaryKey;autoIncrement"`
	AccessGroupID uint `gorm:"uniqueIndex:ux_access_group_factory;not null"`
	FactoryID     uint `gorm:"uniqueIndex:ux_access_group_factory;not null"`
	OUId          uint `gorm:"column:ou_id;not null;default:0"`
	CreatedAt     time.Time
}

func (accessGroupFactoryTable) TableName() string { return "access_group_factories" }

type accessGroupMemberTable struct {
	ID            uint `gorm:"primaryKey;autoIncrement"`
	AccessGroupID uint `gorm:"uniqueIndex:ux_access_group_member;not null"`
	UserID        uint `gorm:"uniqueIndex:ux_access_group_member;not null"`
	OUId          uint `gorm:"column:ou_id;not null;default:0"`
	CreatedAt     time.Time
}

func (accessGroupMemberTable) TableName() string { return "access_group_members" }
