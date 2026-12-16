package models_test

import (
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"log"
	"math/rand"
	"os"
	"path/filepath"
	"strconv"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/joho/godotenv"
	"github.com/stretchr/testify/assert"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

var DB *gorm.DB

func TestMain(m *testing.M) {
	err := loadEnvFromRoot()
	if err != nil {
		log.Fatalf("Error loading .env file: %v", err)
	}

	host := os.Getenv("DB_HOST")
	port := os.Getenv("DB_PORT")
	password := os.Getenv("DB_PASS")
	dbname := os.Getenv("DB_NAME")
	user := "postgres"

	// CRITICAL SANITY CHECK: Stop early if Go reads an empty file
	if dbname == "" || password == "" {
		log.Fatalf("CRITICAL: .env variables are empty! Read values -> HOST: %s, DB: %s, PWD: %s", host, dbname, password)
	}

	dsn := fmt.Sprintf("host=%s user=%s password=%s dbname=%s port=%s sslmode=disable",
		host, user, password, dbname, port,
	)

	DB, err = gorm.Open(postgres.Open(dsn), &gorm.Config{})
	if err != nil {
		log.Fatalf("Failed to connect to the real database: %v", err)
	}

	if DB == nil {
		log.Fatalf("Database connection 'DB' is nil.")
	}

	code := m.Run()
	os.Exit(code)
}

// Helper function to find the .env file from any subfolder depth
func loadEnvFromRoot() error {
	dir, err := os.Getwd()
	if err != nil {
		return err
	}

	for {
		// Explicitly looking for standard local .env
		envPath := filepath.Join(dir, ".env")
		if _, err := os.Stat(envPath); err == nil {
			log.Printf("SUCCESS: Found and loading env file at: %s", envPath)
			return godotenv.Load(envPath)
		}

		parent := filepath.Dir(dir)
		if parent == dir {
			return fmt.Errorf(".env file not found in project tree")
		}
		dir = parent
	}
}
func TestActivity(t *testing.T) {
	type Given struct {
		status   string
		activity string
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}

	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				status:   "Active",
				activity: "Daily activity",
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist in database",
			},
		},
	}
	for _, test := range testCases {
		input := models.Activity{
			Status:   test.given.status,
			Activity: test.given.activity,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrievedCase models.Activity
		err = DB.Where("id = ?", input.ID).Find(&retrievedCase).Error
		assert.NoError(t, err)
		uuid := uuid.New()
		retrievedCase.SetUserId(uuid)
		// assert.True(t, DB.Where("id = ?", input.UserId).Find(&retrievedCase).RowsAffected > 0, test.expected.messageTwo)
		assert.Equal(t, uuid, retrievedCase.UserId)
	}
}

func TestBookingData(t *testing.T) {
	type Given struct {
		supplier string
		buyer    string
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}

	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				supplier: "Shahbuddin",
				buyer:    "Tahmid",
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist on database",
			},
		},
	}
	for _, test := range testCases {
		input := models.BookingData{
			Supplier: test.given.supplier,
			Buyer:    test.given.buyer,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.BookingData
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error
		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)
	}

}

func TestBookingDataSameForeignKeys(t *testing.T) {
	type Given struct {
		fabricID  uint
		trimID    uint
		packingID uint
		misID     uint
		otherID   uint
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}

	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				fabricID:  84,
				trimID:    48,
				packingID: 48,
				misID:     48,
				otherID:   48,
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist on database",
			},
		},
	}
	for _, test := range testCases {
		input := models.BookingData{
			FabricID:  &test.given.fabricID,
			TrimID:    &test.given.trimID,
			PackingID: &test.given.packingID,
			MisID:     &test.given.misID,
			OtherID:   &test.given.otherID,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.BookingData
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error
		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)
	}
}

func TestCADInformation(t *testing.T) {
	type Given struct {
		specificComments string
		comments         string
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}

	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				specificComments: "Test",
				comments:         "Test",
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist",
			},
		},
		{
			given: Given{
				specificComments: "Test 2",
				comments:         "Test 2",
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist",
			},
		},
	}
	for _, test := range testCases {
		input := models.CADInformation{
			SpecificComments: test.given.specificComments,
			Comment:          test.given.comments,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.CADInformation
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error
		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)
	}
}

func TestChangeModel(t *testing.T) {
	type Given struct {
		workDayMonth float64
		workHrsDay   float64
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}

	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				workDayMonth: 7.8,
				workHrsDay:   7.8,
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist in database",
			},
		},
		{
			given: Given{
				workDayMonth: 6.8,
				workHrsDay:   6.8,
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist in database",
			},
		},
	}
	for _, test := range testCases {
		input := models.ChangeModel{
			WorkDayMonth: test.given.workDayMonth,
			WorkHrsDay:   test.given.workHrsDay,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.ChangeModel
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error
		assert.NoError(t, err)
		uuid := uuid.New()
		retrieved.SetUserId(uuid)
		assert.Equal(t, uuid, retrieved.UserId)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)
	}
}

func TestEfficiencyReqModel(t *testing.T) {
	type Given struct {
		minSMV float64
		maxSMV float64
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}

	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				minSMV: 44.5,
				maxSMV: 55.5,
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist",
			},
		},
		{
			given: Given{
				minSMV: 54.5,
				maxSMV: 65.5,
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist",
			},
		},
		{
			given: Given{},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist",
			},
		},
	}
	for _, test := range testCases {
		input := models.EfficiencyReqModel{
			MinSMV: test.given.minSMV,
			MaxSMV: test.given.maxSMV,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.EfficiencyReqModel
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error
		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)
	}
}

func TestFabric(t *testing.T) {
	product := createProduct("def")
	type Given struct {
		approvedPrices  float64
		totalPiPriceArr map[string]interface{}
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}

	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				approvedPrices: 44.4,
				totalPiPriceArr: map[string]interface{}{
					"data": map[string]interface{}{
						"name":        "Test",
						"description": "Test",
					},
				},
			},
		},
	}
	for _, test := range testCases {
		contentJSON, _ := json.Marshal(test.given.totalPiPriceArr)
		input := models.Fabric{
			ApprovedPrices:  &test.given.approvedPrices,
			TotalPiPriceArr: contentJSON,
			ProductID:       product.ID,
			Usn:             uuid.New().String(),
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.Fabric
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error
		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)
	}
}

func TestSapBomModel(t *testing.T) {
	type Given struct {
		fgSfgMaterial  string
		consumptionQty float64
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}
	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				fgSfgMaterial:  "Test",
				consumptionQty: 44.5,
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist into database",
			},
		},
		{
			given: Given{
				fgSfgMaterial:  "Test 2",
				consumptionQty: 443.5,
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist into database",
			},
		},
	}
	for _, test := range testCases {
		input := models.SapBomModel{
			FgSfgMaterial:  &test.given.fgSfgMaterial,
			ConsumptionQty: &test.given.consumptionQty,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.SapBomModel
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error

		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)
		tableName := retrieved.TableName()
		assert.Equal(t, tableName, "sap_bom")
	}

}
func TestSapMaterialMasterModel(t *testing.T) {
	type Given struct {
		plant string
		price float64
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}
	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				plant: "Test plan",
				price: 99.9,
			},
			expected: Expected{
				messageOne: "Couldn't post into the database",
				messageTwo: "Data doesn't exist into database",
			},
		},
		{
			given: Given{
				plant: "Test plan",
				price: 99.9,
			},
			expected: Expected{
				messageOne: "Couldn't post into the database",
				messageTwo: "Data doesn't exist into database",
			},
		},
		{
			given: Given{
				plant: "Test plan",
				price: 99.9,
			},
			expected: Expected{
				messageOne: "Couldn't post into the database",
				messageTwo: "Data doesn't exist into database",
			},
		},
	}
	for _, test := range testCases {
		input := models.SapMaterialMasterModel{
			Plant: &test.given.plant,
			Price: &test.given.price,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.SapMaterialMasterModel
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error
		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)
	}
}

func TestSupplier(t *testing.T) {
	type Given struct {
		name    string
		comment string
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}
	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				name:    "Test name",
				comment: "Test comment",
			},
			expected: Expected{
				messageOne: "Couldn't post into the database",
				messageTwo: "Data doesn't exist into database",
			},
		},
		{
			given: Given{
				name:    "Test name 2",
				comment: "Test comment 2",
			},
			expected: Expected{
				messageOne: "Couldn't post into the database",
				messageTwo: "Data doesn't exist into database",
			},
		},
		{
			given: Given{
				name:    "Test name 2",
				comment: "Test comment 2",
			},
			expected: Expected{
				messageOne: "Couldn't post into the database",
				messageTwo: "Data doesn't exist into database",
			},
		},
	}
	for _, test := range testCases {
		input := models.Supplier{
			Name:    test.given.name,
			Comment: test.given.comment,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.Supplier
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error
		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)
	}
}

func TestSyncStatus(t *testing.T) {
	type Given struct {
		modelName string
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}
	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				modelName: "Test 1",
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist into database",
			},
		},
		{
			given: Given{
				modelName: "Test 2",
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist into database",
			},
		},
	}
	for _, test := range testCases {
		input := models.SyncStatus{
			ModelName: test.given.modelName,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.SyncStatus
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error

		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)
		tableName := retrieved.TableName()
		assert.Equal(t, tableName, "sync_status")
	}
}

func TestTrim(t *testing.T) {
	type Given struct {
		item        string
		perPcsValue float64
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}
	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				item:        "Apple",
				perPcsValue: 5.7,
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist into database",
			},
		},
		{
			given: Given{
				item:        "Apple",
				perPcsValue: 5.7,
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist into database",
			},
		},
	}
	for _, test := range testCases {
		product := createProduct("Dummy product")
		rand.Seed(time.Now().UnixNano())

		randomInt := rand.Intn(1000000)
		usnID := strconv.Itoa(randomInt)
		input := models.Trim{
			ProductID:   product.ID,
			Item:        test.given.item,
			PerPcsValue: test.given.perPcsValue,
			Usn:         usnID,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.Trim
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error

		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)

	}
}

// --------------------------
// Helper function
func createProduct(createdByName string) models.Product {
	// 1. Initialize the struct with the BaseModel fields
	input := models.Product{
		BaseModel: models.BaseModel{
			CreatedByName: createdByName,
			Version:       1,
		},
		Activities: []byte(`[]`), // Avoiding empty nulls for jsonb types
	}

	// 2. Post the product to the database
	err := DB.Create(&input).Error
	if err != nil {
		fmt.Printf("Couldn't create product: %v\n", err)
		os.Exit(1)
	}

	// 3. Retrieve the fully populated product using the new ID
	var product models.Product

	// We use Preload so that all the nested slices/relations are fetched too!
	err = DB.Preload("Fabrics").
		Preload("Trims").
		Preload("Packing").
		Preload("Mis").
		Preload("Other").
		First(&product, "id = ?", input.ID).Error

	if err != nil {
		fmt.Printf("Couldn't retrieve created product: %v\n", err)
		os.Exit(1)
	}

	// 4. Return the populated product model
	return product
}

// ------------------------
func TestUpdateLog(t *testing.T) {
	type Given struct {
		entityName string
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}
	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				entityName: "Test 1",
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist into database",
			},
		},
		{
			given: Given{
				entityName: "Test 2",
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist into database",
			},
		},
	}
	for _, test := range testCases {
		input := models.UpdateLog{
			EntityName: test.given.entityName,
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.UpdateLog
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error

		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)

	}
}

func TestUser(t *testing.T) {
	type Given struct {
		name        string
		address     string
		companyName string
		email       string
		password    string
	}
	type Expected struct {
		messageOne string
		messageTwo string
	}
	testCases := []struct {
		given    Given
		expected Expected
	}{
		{
			given: Given{
				name:        "Shahbuddin",
				address:     "Dublin, Ireland",
				companyName: "Tesla",
				email:       "shahbuddin@tesla.com",
				password:    "123456",
			},
			expected: Expected{
				messageOne: "Couldn't post into database",
				messageTwo: "Data doesn't exist",
			},
		},
		{
			given: Given{
				name:        "Tahmid",
				address:     "Uttara, Dhaka",
				companyName: "Software Lighthouse",
				email:       "shahbuddin@sl.com",
				password:    "654321",
			},
		},
	}

	for _, test := range testCases {
		hashedPassword, _ := bcrypt.GenerateFromPassword([]byte(test.given.password), bcrypt.DefaultCost)
		input := models.User{
			Name:        test.given.name,
			Address:     test.given.address,
			CompanyName: test.given.companyName,
			Email:       test.given.email,
			Password:    string(hashedPassword),
		}
		err := DB.Create(&input).Error
		assert.NoError(t, err, test.expected.messageOne)
		var retrieved models.User
		err = DB.Where("id = ?", input.ID).Find(&retrieved).Error

		assert.NoError(t, err)
		assert.True(t, DB.Where("id = ?", input.ID).Find(&retrieved).RowsAffected > 0, test.expected.messageTwo)
	}
}
