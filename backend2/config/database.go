package config

import (
	"context"
	"fmt"
	"log"
	"os"
	"strings"

	"backend2/internal/costing"
	"backend2/internal/devseed"
	"backend2/internal/platform/migrate"
	"backend2/internal/rbac"
	"backend2/migrations"
	"backend2/models"
	_ "github.com/jackc/pgx/v5/stdlib" // registers the "pgx" database/sql driver migrate.Up's *sql.DB needs
	"github.com/joho/godotenv"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"

	"google.golang.org/api/oauth2/v2"
	"google.golang.org/api/option"
)

var DB *gorm.DB
var GoogleOauth2Client *oauth2.Service

func ConnectDB() {
	// Load environment variables from .env file
	err := godotenv.Load(".env")
	if err != nil {
		log.Fatal("Error loading .env file")
	}

	dsn := fmt.Sprintf(
		"host=%s user=%s password=%s dbname=%s port=%s sslmode=disable TimeZone=Asia/Dhaka",
		os.Getenv("DB_HOST"),
		os.Getenv("DB_USER"),
		os.Getenv("DB_PASS"),
		os.Getenv("DB_NAME"),
		os.Getenv("DB_PORT"),
	)
	db, err := gorm.Open(postgres.Open(dsn), &gorm.Config{
		// TranslateError lets a unique/foreign-key violation surface as
		// gorm.ErrDuplicatedKey/gorm.ErrForeignKeyViolated instead of a raw
		// driver error — writeServiceError (controllers/generic.go) maps
		// those to 409/422 instead of leaking SQL details as a 500.
		TranslateError: true,
	})
	if err != nil {
		log.Fatal("Failed to connect to database:", err)
	}

	DB = db
	fmt.Println("Database connected successfully")

	// Schema is now managed entirely by versioned migrations
	// (backend2/migrations, applied via internal/platform/migrate) instead
	// of DB.AutoMigrate(...) — this used to also run a hand-rolled
	// migrateImagePath1ToJSONArray backfill that re-inspected
	// information_schema on every boot; that column doesn't even exist in
	// the current schema any more; the equivalent one-time
	// CREATE EXTENSION "uuid-ossp" now lives in 0001_initial_schema.up.sql.
	sqlDB, err := db.DB()
	if err != nil {
		log.Fatalf("failed to get underlying *sql.DB: %v", err)
	}
	if err := migrate.Up(sqlDB, migrations.FS, "."); err != nil {
		log.Fatalf("database migration failed: %v", err)
	}

	// Access group tables (0075_access_groups). schema_migrations only
	// tracks the version number, so a database that already recorded 75
	// — from dev's 0075_buyer_groups, or an earlier 0075_access_groups
	// without access_group_factories — never runs the current file and is
	// left without those tables (the Access Group page then fails to load).
	// Every statement in the file is IF NOT EXISTS, so re-applying it on
	// each boot fills in whatever is missing and is a no-op otherwise.
	if accessGroupSQL, err := migrations.FS.ReadFile("0075_access_groups.up.sql"); err != nil {
		log.Fatalf("read access group migration: %v", err)
	} else if _, err := sqlDB.Exec(string(accessGroupSQL)); err != nil {
		log.Fatalf("ensure access group tables failed: %v", err)
	}

	// AutoMigrate for column additions that would otherwise need a new
	// numbered .sql file — numbering clashes when two branches both claim
	// the next number, so plain new columns on an existing table are added
	// here instead. GORM only adds what's missing (it never drops or
	// narrows a column), so this is idempotent and safe on every boot.
	// Structural changes (new tables, renames, data backfills, anything
	// needing a down path) still belong in backend2/migrations.
	//
	// Every persisted model in models/ is listed, so adding a field to any
	// of them gets its column without a migration. Request/response DTOs
	// and the structs stored inside a jsonb column (Order, Financials,
	// PoOrderBookMatrixEntry, ...) are deliberately absent —
	// they aren't tables. Keep this list in sync when a new model is added.
	//
	// The Buyer table and every buyer grid table come from the grid
	// registry (models.BuyerModels, models/buyer_registry.go), so a new grid
	// gets its table without an edit here.
	if err := db.AutoMigrate(append(models.BuyerModels(),
		&models.User{},
		&models.RefreshToken{},
		&models.EmailOTP{},
		&models.Factory{},
		&models.Supplier{},
		&models.SupplierBusinessConfig{},
		// A supplier's own Business Configuration changes, waiting on
		// Source -> Audit -> CEO (controllers/supplier_business_change_controller.go).
		&models.SupplierBusinessConfigChange{},
		&models.SupplierBusinessConfigChangeStep{},
		&models.SupplierCertification{},
		&models.SupplierNomination{},
		&models.SapBom{},
		&models.SapMaterial{},
		&models.MaterialRequest{},
		&models.ItemGroup{},
		&models.ItemGroupMember{},
		&models.BiddingEvent{},
		&models.BiddingEventItem{},
		&models.BiddingOffer{},
		&models.BiddingOfferPrice{},
		&models.BiddingEventLog{},
		&models.BiddingEventDocument{},
		&models.BiddingInvite{},
		&models.CommentRead{},
		&models.BidQuotation{},
		&models.BidQuotationAward{},
		&models.BidQuotationStep{},
		// Materials Booking (models/material_booking.go): a new table with
		// nothing to back-fill, so AutoMigrate creates it and its indexes.
		&models.MaterialBooking{},
		// The PIs suppliers issue for those bookings (models/supplier_pi.go).
		&models.SupplierPI{}, &models.SupplierPILine{}, &models.SupplierPIStep{},
		&models.MaterialMasterList{},
		&models.Efficiency{},
		&models.EfficiencyOther{},
		&models.Uploader{},
		&models.OrderBook{},
		&models.PoOrderBook{},
		// Edit requests on approved POs (models/po_change_request.go);
		// created by migration 0061, listed so later field additions
		// still get their column.
		&models.PoChangeRequest{},
		&models.OrderProjection{},
		&models.OrderBreak{},
		&models.CostSheet{},
		&models.CostSheetMessage{},
		// One-to-one staff chat (internal/directchat): a new table with
		// nothing to back-fill, so AutoMigrate creates it and its indexes.
		&models.DirectMessage{},
		&models.Item{},
		&models.ItemSets{},
		// The Revision Log’s "Update Order Information" rows
		// (models/revision_log_update_order.go). Its table is created here
		// rather than by a numbered migration on purpose: it is a new table
		// with no existing data to back-fill and nothing to undo, so
		// AutoMigrate — which creates it, and its indexes from the model’s
		// own gorm tags — is the whole story.
		&models.RevisionLogUpdateOrder{},
		&models.PI{},
		&models.PriceQuotation{},
		&models.ReviewInformation{},
		&models.TrimsReview{},
		&models.FabricReview{},
		&models.FabricReviewDocument{},
		&models.ItemQuery{},
		&models.FeasibilityModel{},
		&models.FeasibilitySubModel{},
		&models.FileApproval{},
		&models.MonthlyCapacity{},
		&models.MonthlyPerformance{},
		// The audit log (see internal/platform/activity). Its table is
		// created here rather than by a numbered migration on purpose —
		// it's append-only, written only by the server, and has no data to
		// backfill or down path, so AutoMigrate is the whole story.
		&models.Activity{},
		&models.BiddingInviteMessage{},
	)...); err != nil {
		log.Fatalf("auto-migration failed: %v", err)
	}

	// AutoMigrate creates an index it can't find, but never redefines one
	// whose definition changed — so a database that predates the cost
	// sheet soft-delete change keeps the old index and needs this.
	if err := repairCostSheetSoftDelete(db); err != nil {
		log.Fatalf("cost sheet soft-delete repair failed: %v", err)
	}

	// Same reason: items.usn stopped being unique across every row when
	// Revision Log "Change Existing Item" rows started reusing the usn of
	// the line they change.
	if err := repairItemUsnIndex(db); err != nil {
		log.Fatalf("item usn index repair failed: %v", err)
	}

	// The activity feeds read newest-first, per record and across records;
	// created_at lives on the embedded BaseModel, so these can't be struct
	// tags on models.Activity.
	if err := ensureActivityIndexes(db); err != nil {
		log.Fatalf("activity index setup failed: %v", err)
	}

	// AutoMigrate adds orderbook.fob_history above but leaves it NULL on
	// every row that predates it, which the column's Go type can't read
	// back — so this has to run before anything serves an order.
	if err := seedOrderBookFobHistory(db); err != nil {
		log.Fatalf("orderbook fob history seed failed: %v", err)
	}

	// Cost sheet quantities (cost_sheets.qty, each line's Total Required
	// Quantity / cost / per-pc value) follow the order's POs; PO writes
	// keep them current from now on, and this brings sheets whose POs
	// changed before that up to date. It writes only what differs, so it is
	// cheap on every boot. Not fatal: stale figures shouldn't stop the API.
	//
	// First, POs stuck in Draft by the pre-#1881 size check (order qty
	// typed, sizes left at 0) are approved, so the refresh costs them.
	if n, err := models.ApproveStuckDraftPos(db); err != nil {
		log.Printf("stuck draft PO approval failed: %v", err)
	} else if n > 0 {
		log.Printf("approved %d draft PO(s) left by the old size check", n)
	}
	if err := costing.RefreshAll(db); err != nil {
		log.Printf("cost sheet quantity refresh failed: %v", err)
	}

	// Idempotent — safe to run on every boot alongside the migration above.
	if err := rbac.Seed(context.Background(), DB); err != nil {
		log.Fatalf("RBAC seed failed: %v", err)
	}
	// Per-user permission overrides (internal/rbac/user_permission.go): a
	// new table with nothing to back-fill.
	if err := rbac.MigrateUserPermissions(DB); err != nil {
		log.Fatalf("RBAC user permission migration failed: %v", err)
	}
	if err := rbac.SeedPermissionTemplates(context.Background(), DB); err != nil {
		log.Fatalf("RBAC permission template seed failed: %v", err)
	}
	if err := rbac.BackfillRoleDefinitions(context.Background(), DB); err != nil {
		log.Fatalf("RBAC role definition backfill failed: %v", err)
	}
	if err := rbac.SeedRoleTemplateDefaults(context.Background(), DB); err != nil {
		log.Fatalf("RBAC role template defaults failed: %v", err)
	}
	if err := rbac.SeedNewTemplateCodesFromGrants(context.Background(), DB); err != nil {
		log.Fatalf("RBAC new template codes failed: %v", err)
	}
	if err := rbac.SeedSidebarDefaults(context.Background(), DB); err != nil {
		log.Fatalf("RBAC sidebar defaults failed: %v", err)
	}

	// There's no sign-up UI yet — this guarantees one working login exists
	// (devseed.DevEmail/DevPassword) so the app is usable end-to-end
	// without it. See that package's doc comment for the security caveat.
	if err := devseed.Seed(context.Background(), DB); err != nil {
		log.Fatalf("dev user seed failed: %v", err)
	}

	// After Seed (roles must exist) and devseed (so the dev user is
	// covered): attach every user to a group and carry legacy assignments
	// over to grants. Idempotent.
	if err := rbac.Backfill(context.Background(), DB, nil); err != nil {
		log.Fatalf("RBAC backfill failed: %v", err)
	}

	fmt.Println("Database migrated.")
}

// repairCostSheetSoftDelete brings a database created before cost sheet
// rows were soft-deleted up to the current behaviour (see
// controllers/cost_sheet_order_controller.go's deleteItemSets /
// deleteItems). Two things need fixing, neither of which AutoMigrate can
// do:
//
//   - ux_itemsets_costsheet_item only skipped hidden rows. A soft-deleted
//     row still has visibility = true, so re-adding a breakdown row with a
//     deleted row's name failed on the unique index. AutoMigrate leaves an
//     existing index alone however its definition has changed, so the
//     index is dropped and recreated here when it still lacks the
//     deleted_at clause.
//   - Rows "deleted" by the old path carry visibility = false and no
//     deleted_at; they get the stamp, so one rule explains every gone row.
//     Only item_sets and items: migration 0031 set every live row of those
//     two visible, so a false there means an old delete, while the child
//     tables (price_quotations, pis, review_informations) never had that
//     backfill and a false there may be a live row.
//
// Both steps are checked first and skipped when already done, so this is
// a no-op on a fresh database and on every boot after the first.
func repairCostSheetSoftDelete(db *gorm.DB) error {
	const indexName = "ux_itemsets_costsheet_item"
	var def string
	err := db.Raw(`SELECT indexdef FROM pg_indexes WHERE schemaname = current_schema() AND indexname = ?`,
		indexName).Scan(&def).Error
	if err != nil {
		return fmt.Errorf("read %s: %w", indexName, err)
	}
	// No index yet: AutoMigrate builds it from the model tag, already
	// scoped to live rows.
	if def != "" && !strings.Contains(def, "deleted_at IS NULL") {
		if err := db.Exec(`DROP INDEX IF EXISTS ` + indexName).Error; err != nil {
			return fmt.Errorf("drop %s: %w", indexName, err)
		}
		if err := db.Exec(`CREATE UNIQUE INDEX ` + indexName + ` ON item_sets
			USING btree (cost_sheet_id, item_name)
			WHERE visibility = true AND deleted_at IS NULL`).Error; err != nil {
			return fmt.Errorf("recreate %s: %w", indexName, err)
		}
	}

	// updated_at is left alone: this corrects how a delete was recorded,
	// it is not a new edit of the row.
	for _, table := range []string{"item_sets", "items"} {
		if err := db.Exec(`UPDATE ` + table + ` SET deleted_at = now()
			WHERE visibility = false AND deleted_at IS NULL`).Error; err != nil {
			return fmt.Errorf("stamp deleted_at on %s: %w", table, err)
		}
	}
	return nil
}

// repairItemUsnIndex narrows idx_items_usn to every category but
// revision_old.
//
// A Revision Log "Change Existing Item" row (items.category =
// 'revision_old') is not a line of its own — it records a change to a line
// already on the cost sheet and carries that line's usn rather than being
// issued one (see models.Item.BeforeCreate and
// controllers.revisionOldUsn). The two rows therefore share a usn, which
// the original unqualified unique index forbids. usn stays unique for
// every other category, where it is still the row's own identity.
//
// This lives here rather than in backend2/migrations for the same reason
// repairCostSheetSoftDelete does: it redefines an existing index, which
// AutoMigrate will not do on its own. The current definition is read
// first and the rewrite skipped once it is in place, so this is a no-op on
// every boot after the first.
func repairItemUsnIndex(db *gorm.DB) error {
	const indexName = "idx_items_usn"
	var def string
	err := db.Raw(`SELECT indexdef FROM pg_indexes WHERE schemaname = current_schema() AND indexname = ?`,
		indexName).Scan(&def).Error
	if err != nil {
		return fmt.Errorf("read %s: %w", indexName, err)
	}
	// No index yet: AutoMigrate builds it from the model tag, which is a
	// plain (non-unique) index and so allows the shared usn already.
	if def == "" || strings.Contains(def, "revision_old") {
		return nil
	}
	if err := db.Exec(`DROP INDEX IF EXISTS ` + indexName).Error; err != nil {
		return fmt.Errorf("drop %s: %w", indexName, err)
	}
	if err := db.Exec(`CREATE UNIQUE INDEX ` + indexName + ` ON items
		USING btree (usn)
		WHERE category <> 'revision_old'`).Error; err != nil {
		return fmt.Errorf("recreate %s: %w", indexName, err)
	}
	return nil
}

// seedOrderBookFobHistory fills in orderbook.fob_history for the rows that
// predate the column, and makes sure nothing can leave it NULL again.
//
// The order's FOB is append-only: fob_history holds every value it has
// been booked at, oldest first, with orderbook.fob as the latest entry
// (see models.OrderBook.appendFob). AutoMigrate adds the column from the
// model tag, but an existing row gets a NULL rather than a history — and
// NULL is not something datatypes.JSONSlice[float64] can scan, so those
// orders would fail to read at all. Hence a seed rather than just a
// column addition:
//
//  1. Each row with a FOB gets that FOB as its single entry, so an order
//     booked before today has a one-entry history instead of an empty one.
//  2. Everything left — an order saved as a draft before any price was
//     entered — gets an empty array.
//  3. The column gets a '[]'::jsonb default, so a row inserted by
//     anything that doesn't go through GORM can't reintroduce a NULL.
//
// Idempotent, and a no-op once there are no NULLs left, so it's safe on
// every boot alongside the repairs above. updated_at is deliberately left
// alone: this is backfilling how a FOB was recorded, not a new edit of
// the order.
func seedOrderBookFobHistory(db *gorm.DB) error {
	if !db.Migrator().HasColumn(&models.OrderBook{}, "fob_history") {
		return nil // AutoMigrate adds it; nothing to seed on a fresh DB
	}

	if err := db.Exec(`UPDATE orderbook SET fob_history = to_jsonb(ARRAY[fob])
		WHERE fob_history IS NULL AND fob IS NOT NULL AND fob > 0`).Error; err != nil {
		return fmt.Errorf("seed fob_history from fob: %w", err)
	}
	if err := db.Exec(`UPDATE orderbook SET fob_history = '[]'::jsonb
		WHERE fob_history IS NULL`).Error; err != nil {
		return fmt.Errorf("seed empty fob_history: %w", err)
	}
	if err := db.Exec(`ALTER TABLE orderbook
		ALTER COLUMN fob_history SET DEFAULT '[]'::jsonb`).Error; err != nil {
		return fmt.Errorf("default fob_history: %w", err)
	}
	return nil
}

// InitializeOauth2Client initializes the OAuth2 client using a credentials file
func InitializeOauth2Client() error {
	// Context for OAuth2 client
	ctx := context.Background()

	// Create the OAuth2 client using credentials
	oauth2Client, err := oauth2.NewService(ctx, option.WithCredentialsFile("firebase/serviceAccountKey.json"))
	if err != nil {
		return err
	}

	// Assign the client to the global variable
	GoogleOauth2Client = oauth2Client
	return nil
}

// ensureActivityIndexes adds the two indexes the activity feeds page by:
// one record's timeline (entity, newest first) and the cross-record feed
// (newest first). Idempotent.
func ensureActivityIndexes(db *gorm.DB) error {
	for _, stmt := range []string{
		`CREATE INDEX IF NOT EXISTS idx_activity_entity_created ON activities (entity_type, entity_id, created_at DESC)`,
		`CREATE INDEX IF NOT EXISTS idx_activity_created ON activities (created_at DESC)`,
	} {
		if err := db.Exec(stmt).Error; err != nil {
			return err
		}
	}
	return nil
}
