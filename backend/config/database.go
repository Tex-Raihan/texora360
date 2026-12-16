package config

import (
	"fmt"
	"log"
	"os"

	// "crud-api/migration"
	models "crud-api/model"

	"github.com/joho/godotenv"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"

	"context"

	"google.golang.org/api/oauth2/v2"
	"google.golang.org/api/option"
)
//

var DB *gorm.DB
var GoogleOauth2Client *oauth2.Service

func ConnectDB() {
	// Load environment variables from .env file
	err := godotenv.Load(".env")
	// fmt.Println("DB_USER:", os.Getenv("DB_USER"))
	// fmt.Println("DB_PASS:", os.Getenv("DB_PASS"))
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
	db, err := gorm.Open(postgres.Open(dsn), &gorm.Config{})
	db.Exec(`CREATE EXTENSION IF NOT EXISTS "uuid-ossp"`)
	if err != nil {
		log.Fatal("Failed to connect to database:", err)
	}

	DB = db
	fmt.Println("Database connected successfully")

	// image_path1 changed from a plain string column to a jsonb array
	// (ImagePath1 datatypes.JSON) to support multiple style images. Existing
	// rows still hold raw strings ('' or a URL), which AutoMigrate's
	// ALTER COLUMN ... TYPE JSONB USING image_path1::jsonb cannot cast, since
	// e.g. a bare URL isn't valid JSON. Reshape them into JSON arrays first,
	// while the column is still text, so the type change below succeeds.
	if err := migrateImagePath1ToJSONArray(db); err != nil {
		log.Fatalf("image_path1 JSON backfill failed: %v", err)
	}

	// AutoMigrate models
	err = DB.AutoMigrate(&models.User{}, &models.Product{}, &models.Fabric{},
		&models.Trim{},
		&models.Packing{},
		&models.Mis{},
		&models.Other{}, &models.PI{}, &models.PIData{}, &models.CADInformation{}, &models.IEInformation{}, &models.ItemSets{}, &models.OrderBreak{}, &models.FeasibilityModel{}, &models.FeasibilitySubModel{}, &models.MerchantDashboard{},
		&models.UserProduct{}, &models.Activity{}, &models.BuyerAllInfo{}, &models.Supplier{},
		&models.EfficiencyReqModel{}, &models.ChangeModel{}, &models.SyncStatus{}, &models.UpdateLog{}, &models.Performance{}, &models.SapBomModel{},
		&models.SapMaterialMasterModel{}, models.MaterialRequest{}, models.BookingData{}, models.POData{}, models.GroupItem{}, models.PriceQuotation{}, models.AssignActivity{}, &models.RefreshToken{}, &models.QuoteScan{}, &models.CostingAccess{})

	// if err := migration.MigrateItemsFromJSON(db); err != nil {
	// 	log.Fatal("Migration failed:", err)
	// }

	if err != nil {
		log.Fatalf("AutoMigrate failed: %v", err)
	}

	// Existing products predate public QR URLs. Assign each a stable, random
	// identifier once; new products receive one in Product.BeforeCreate.
	// if err := DB.Exec(`UPDATE products
	// 	SET public_id = uuid_generate_v4()
	// 	WHERE public_id IS NULL OR public_id = '00000000-0000-0000-0000-000000000000'`).Error; err != nil {
	// 	log.Fatalf("Public product ID backfill failed: %v", err)
	// }

	fmt.Println("Table migrated.")
}

// migrateImagePath1ToJSONArray rewrites products.image_path1 in place from a
// plain string ('' or a URL) into a JSON array (e.g. '[]' or '["url"]'), but
// only while the column is still a text-family type — once it's jsonb this
// is a no-op, so it's safe to run on every startup.
func migrateImagePath1ToJSONArray(db *gorm.DB) error {
	var dataType string
	row := db.Raw(`
		SELECT data_type FROM information_schema.columns
		WHERE table_name = 'products' AND column_name = 'image_path1'
	`).Row()
	if err := row.Scan(&dataType); err != nil {
		// Table/column doesn't exist yet (fresh database) — AutoMigrate will
		// create it directly as jsonb, nothing to backfill.
		return nil
	}

	if dataType != "character varying" && dataType != "text" {
		return nil
	}

	return db.Exec(`
		UPDATE products
		SET image_path1 = CASE
			WHEN image_path1 IS NULL OR image_path1 = '' THEN '[]'
			ELSE jsonb_build_array(image_path1)::text
		END
	`).Error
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
