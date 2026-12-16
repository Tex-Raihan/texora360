package controllers

import (
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/glebarez/sqlite"
	"github.com/google/uuid"
	"gorm.io/gorm"
)

// testModel is a concrete type that satisfies the requirements of GetAllByUser:
// it has a "user_id" column and a "visibility" column.
type testModel struct {
	ID         uint      `gorm:"primarykey"`
	UserID     uuid.UUID `gorm:"column:user_id;type:uuid"`
	Visibility bool
	Name       string
	Email      string `gorm:"column:email;type:string"`
}

// setupTestDB creates an in‑memory SQLite database, auto‑migrates the testModel,
// and returns the *gorm.DB instance.
func setupTestDBNew() *gorm.DB {
	db, err := gorm.Open(sqlite.Open(":memory:"), &gorm.Config{})
	if err != nil {
		panic("failed to connect to test database: " + err.Error())
	}
	if err := db.AutoMigrate(&testModel{}, &models.User{}); err != nil {
		panic("failed to migrate test model: " + err.Error())
	}
	config.DB = db
	return db
}

func TestGetAllByUser(t *testing.T) {
	// 1. Setup database and seed data
	db := setupTestDBNew()

	userA := uuid.New()
	userB := uuid.New()

	// Insert records: two for userA (one invisible), one for userB
	records := []testModel{
		{UserID: userA, Visibility: true, Name: "UserA_Visible_1"},
		{UserID: userA, Visibility: false, Name: "UserA_Invisible"},
		{UserID: userB, Visibility: true, Name: "UserB_Visible"},
	}
	for _, r := range records {
		if err := db.Create(&r).Error; err != nil {
			t.Fatalf("failed to seed test data: %v", err)
		}
	}

	// 2. Create controller instance
	ctrl := BaseController[testModel]{DB: db}

	// 3. Create Gin context with userId set to userA
	gin.SetMode(gin.TestMode)
	w := httptest.NewRecorder()
	ctx, _ := gin.CreateTestContext(w)

	// Simulate the value that AuthMiddleware would put into the context
	ctx.Set("userId", userA.String())

	// 4. Call the handler
	ctrl.GetAllByUser(ctx)

	// 5. Assert response
	if w.Code != http.StatusOK {
		t.Fatalf("expected status 200, got %d", w.Code)
	}

	var result []testModel
	if err := json.Unmarshal(w.Body.Bytes(), &result); err != nil {
		t.Fatalf("failed to parse response JSON: %v", err)
	}

	// Expect only the visible record for userA
	if len(result) != 1 {
		t.Fatalf("expected 1 record, got %d", len(result))
	}
	if result[0].Name != "UserA_Visible_1" {
		t.Errorf("expected record name 'UserA_Visible_1', got '%s'", result[0].Name)
	}
	if result[0].UserID != userA {
		t.Errorf("expected userID %s, got %s", userA, result[0].UserID)
	}
}

func TestGetAllByUser_InvalidUserID(t *testing.T) {
	db := setupTestDBNew()
	ctrl := BaseController[testModel]{DB: db}

	w := httptest.NewRecorder()
	ctx, _ := gin.CreateTestContext(w)

	// Set an invalid UUID string
	ctx.Set("userId", "not-a-uuid")

	ctrl.GetAllByUser(ctx)

	if w.Code != http.StatusBadRequest {
		t.Errorf("expected status 400 for invalid user ID, got %d", w.Code)
	}

	var resp map[string]interface{}
	json.Unmarshal(w.Body.Bytes(), &resp)
	errMsg, ok := resp["error"]
	if !ok || errMsg != "Invalid user ID format" {
		t.Errorf("expected error 'Invalid user ID format', got %v", resp)
	}
}

func TestGetByID_Success_NonProduct(t *testing.T) {
	db := setupTestDBNew()
	ctrl := BaseController[testModel]{DB: db}

	// Insert a record
	record := testModel{UserID: uuid.New(), Visibility: true, Name: "Visible"}
	db.Create(&record)

	// Create Gin context with ID param
	w := httptest.NewRecorder()
	ctx, _ := gin.CreateTestContext(w)
	ctx.Params = gin.Params{{Key: "id", Value: "1"}} // SQLite auto‑increment starts at 1

	ctrl.GetByID(ctx)

	// Assert response
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d", w.Code)
	}
	var result testModel
	json.Unmarshal(w.Body.Bytes(), &result)
	if result.Name != "Visible" {
		t.Errorf("expected name 'Visible', got '%s'", result.Name)
	}
}
