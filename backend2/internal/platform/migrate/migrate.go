// Package migrate applies versioned SQL migrations from backend2/migrations
// at boot. Ported from backend3's internal/platform/migrate, unchanged —
// this replaces backend2's old config/database.go approach entirely:
// DB.AutoMigrate(...) on every startup (schema shape is whatever GORM's
// diffing decides that run) plus a hand-rolled runtime backfill function
// that re-checked information_schema on every boot to decide if it still
// needed to run. Here, every schema change is a numbered, reviewable
// .up.sql/.down.sql pair, applied exactly once and tracked in the
// schema_migrations table.
package migrate

import (
	"database/sql"
	"embed"
	"errors"
	"fmt"
	"os"

	"github.com/golang-migrate/migrate/v4"
	"github.com/golang-migrate/migrate/v4/database/postgres"
	"github.com/golang-migrate/migrate/v4/source"
	"github.com/golang-migrate/migrate/v4/source/iofs"
)

// Up applies every pending migration found in migrationsFS (rooted at dir,
// typically "migrations") to the database reachable via sqlDB. It is a
// no-op if the schema is already at the latest version.
func Up(sqlDB *sql.DB, migrationsFS embed.FS, dir string) error {
	sourceDriver, err := iofs.New(migrationsFS, dir)
	if err != nil {
		return fmt.Errorf("migrate: load migration source: %w", err)
	}

	dbDriver, err := postgres.WithInstance(sqlDB, &postgres.Config{})
	if err != nil {
		return fmt.Errorf("migrate: init postgres driver: %w", err)
	}

	m, err := migrate.NewWithInstance("iofs", sourceDriver, "postgres", dbDriver)
	if err != nil {
		return fmt.Errorf("migrate: init migrator: %w", err)
	}

	if err := repairRenumberedMonthlyTables(sqlDB); err != nil {
		return fmt.Errorf("migrate: repair stale schema_migrations version: %w", err)
	}

	if err := repairVersionAheadOfSource(sqlDB, sourceDriver); err != nil {
		return fmt.Errorf("migrate: repair version ahead of source: %w", err)
	}

	if err := m.Up(); err != nil && !errors.Is(err, migrate.ErrNoChange) {
		return fmt.Errorf("migrate: apply migrations: %w", err)
	}
	return nil
}

// repairVersionAheadOfSource handles a database whose schema_migrations
// points at a version this binary has no file for — what happens when a
// branch's migration was applied locally and then dropped (its schema
// change moved into config.ConnectDB's AutoMigrate/repair step instead),
// or when a deploy is rolled back to older code. migrate then refuses to
// do anything at all ("no migration found for version N"), including the
// migrations that do exist, so the server won't boot.
//
// The schema itself is fine in that case — it is the ledger that is
// ahead — so the version is moved back to the newest migration this
// binary carries, which is the last one it can reason about. Nothing is
// re-applied: every file up to that version already ran. A database at or
// below the newest version, and a fresh one with no schema_migrations
// table, are left alone.
func repairVersionAheadOfSource(sqlDB *sql.DB, src source.Driver) error {
	var version int
	var dirty bool
	if err := sqlDB.QueryRow("select version, dirty from schema_migrations").Scan(&version, &dirty); err != nil {
		// Fresh database: no table, nothing to repair.
		return nil
	}

	newest, err := newestVersion(src)
	if err != nil {
		return err
	}
	if newest == 0 || version <= newest {
		return nil
	}

	if _, err := sqlDB.Exec("update schema_migrations set version = $1, dirty = false", newest); err != nil {
		return fmt.Errorf("reset schema_migrations to version %d: %w", newest, err)
	}
	return nil
}

// newestVersion is the highest migration version in src, or 0 when it has
// none.
func newestVersion(src source.Driver) (int, error) {
	first, err := src.First()
	if errors.Is(err, os.ErrNotExist) {
		return 0, nil
	}
	if err != nil {
		return 0, fmt.Errorf("read first migration version: %w", err)
	}
	newest := first
	for {
		next, err := src.Next(newest)
		if errors.Is(err, os.ErrNotExist) {
			return int(newest), nil
		}
		if err != nil {
			return 0, fmt.Errorf("read migration version after %d: %w", newest, err)
		}
		newest = next
	}
}

// repairRenumberedMonthlyTables fixes schema_migrations on databases that
// ran the original 0018_create_monthly_capacity_and_performance /
// 0019_fix_..._schema / 0020_add_basemodel_... / 0021_add_total_... before
// those four files were renamed to 0022-0025 (to make room for new,
// unrelated 0018-0021 order-projection migrations). Those databases
// already have monthly_capacity/monthly_performance in their final
// (post-0025) shape, but schema_migrations still points at an old-numbered
// (and sometimes dirty, from a failed re-run against the new file names)
// version, which makes migrate try to re-run CREATE TABLE against tables
// that already exist. Detected by checking for monthly_capacity's
// total_monthly_capacity column, added by the migration now numbered
// 0025 — if it's present, the schema is already fully caught up and
// schema_migrations just needs to say so. No-op for fresh databases
// (table doesn't exist yet) and for databases that migrated entirely
// after the rename (version is already correct).
//
// Bumping straight to version 25 also implicitly marks the renumbered
// 0019_order_projection_cancellation / 0020_order_projection_action_status /
// 0021_order_projection_type migrations as applied, even though they touch
// an unrelated table (order_projections) that the monthly_capacity check
// says nothing about. On databases where those ALTER TABLEs never actually
// ran, this used to leave order_projections.is_cancelled/action_status/type
// permanently missing while schema_migrations claimed everything through
// 25 was done. So before bumping the version, also make sure those three
// columns exist, applying them here if they don't.
func repairRenumberedMonthlyTables(sqlDB *sql.DB) error {
	var version int
	var dirty bool
	err := sqlDB.QueryRow("select version, dirty from schema_migrations").Scan(&version, &dirty)
	if errors.Is(err, sql.ErrNoRows) {
		return nil
	}
	if err != nil {
		// schema_migrations doesn't exist yet on a fresh database.
		return nil
	}
	// Only the renumbered range (an old 0018-0021 version, or a dirty
	// 0022-0025 from re-running against the new names) is this repair's
	// business. A database past 25 — dirty or not — is left to migrate:
	// resetting it to 25 would re-run every migration from 0026 on
	// against tables that already have those columns.
	if version > 25 || (version == 25 && !dirty) {
		return nil
	}

	var caughtUp bool
	err = sqlDB.QueryRow(`select exists (
		select 1 from information_schema.columns
		where table_schema = 'public'
		and table_name = 'monthly_capacity'
		and column_name = 'total_monthly_capacity'
	)`).Scan(&caughtUp)
	if err != nil {
		return fmt.Errorf("check monthly_capacity.total_monthly_capacity: %w", err)
	}
	if !caughtUp {
		return nil
	}

	// 'dropped' is the order projection status as it was spelled before
	// migration 0060 numbered it (2710_projection_dropped); this catch-up
	// only ever meets rows written before then, and 0060 renumbers them.
	if _, err := sqlDB.Exec(`
		ALTER TABLE order_projections
		  ADD COLUMN IF NOT EXISTS is_cancelled boolean NOT NULL DEFAULT false;
		UPDATE order_projections SET is_cancelled = true WHERE order_status = 'dropped';
		CREATE INDEX IF NOT EXISTS idx_order_projections_is_cancelled
		  ON order_projections (is_cancelled);

		ALTER TABLE order_projections
		  ADD COLUMN IF NOT EXISTS action_status text NOT NULL DEFAULT '';
		UPDATE order_projections SET action_status = '28_order_projection_cancel' WHERE is_cancelled = true;
		CREATE INDEX IF NOT EXISTS idx_order_projections_action_status
		  ON order_projections (action_status);

		ALTER TABLE order_projections
		  ADD COLUMN IF NOT EXISTS type TEXT NOT NULL DEFAULT 'projection';
		CREATE INDEX IF NOT EXISTS idx_order_projections_type
		  ON order_projections (type);
	`); err != nil {
		return fmt.Errorf("backfill order_projections is_cancelled/action_status/type: %w", err)
	}

	if _, err := sqlDB.Exec("update schema_migrations set version = 25, dirty = false"); err != nil {
		return fmt.Errorf("reset schema_migrations to version 25: %w", err)
	}
	return nil
}
