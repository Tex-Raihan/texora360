package controllers

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"

	models "crud-api/model"

	"github.com/gin-gonic/gin"
	"github.com/glebarez/sqlite"
	"github.com/google/uuid"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)
//

func setupCostingAccessTestDB(t *testing.T) *gorm.DB {
	t.Helper()
	dsn := fmt.Sprintf("file:%s?mode=memory&cache=shared", uuid.NewString())
	db, err := gorm.Open(sqlite.Open(dsn), &gorm.Config{})
	if err != nil {
		t.Fatalf("open test database: %v", err)
	}
	if err := db.AutoMigrate(
		&models.User{},
		&models.Product{},
		&models.RefreshToken{},
		&models.CostingAccess{},
	); err != nil {
		t.Fatalf("migrate test database: %v", err)
	}
	jwtSecret = []byte("costing-access-test-secret")
	return db
}

func createCostingAccessUser(t *testing.T, db *gorm.DB, role string) models.User {
	t.Helper()
	hashedPassword, err := bcrypt.GenerateFromPassword([]byte("merchant-pass"), bcrypt.MinCost)
	if err != nil {
		t.Fatalf("hash password: %v", err)
	}
	user := models.User{
		BaseModel:  models.BaseModel{UserId: uuid.New(), Visibility: true},
		Name:       "DN Merchant",
		Email:      fmt.Sprintf("%s-%s@example.com", role, uuid.NewString()),
		Password:   string(hashedPassword),
		Role:       role,
		IsVerified: true,
	}
	if err := db.Create(&user).Error; err != nil {
		t.Fatalf("create user: %v", err)
	}
	return user
}

func beginCostingAccessRequest(t *testing.T, db *gorm.DB, publicID, email, password string) *httptest.ResponseRecorder {
	t.Helper()
	body, err := json.Marshal(map[string]string{"email": email, "password": password})
	if err != nil {
		t.Fatalf("marshal request: %v", err)
	}
	recorder := httptest.NewRecorder()
	context, _ := gin.CreateTestContext(recorder)
	context.Request = httptest.NewRequest(http.MethodPost, "/", bytes.NewReader(body))
	context.Request.Header.Set("Content-Type", "application/json")
	context.Params = gin.Params{{Key: "public_id", Value: publicID}}
	BeginCostingAccess(db)(context)
	return recorder
}

func exchangeCostingAccessRequest(t *testing.T, db *gorm.DB, code string) *httptest.ResponseRecorder {
	t.Helper()
	body, err := json.Marshal(map[string]string{"code": code})
	if err != nil {
		t.Fatalf("marshal request: %v", err)
	}
	recorder := httptest.NewRecorder()
	context, _ := gin.CreateTestContext(recorder)
	context.Request = httptest.NewRequest(http.MethodPost, "/", bytes.NewReader(body))
	context.Request.Header.Set("Content-Type", "application/json")
	ExchangeCostingAccess(db)(context)
	return recorder
}

func TestCostingAccessCreatesFullSessionForDNMerchant(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db := setupCostingAccessTestDB(t)
	user := createCostingAccessUser(t, db, "dn_merchant")
	product := models.Product{
		BaseModel: models.BaseModel{Visibility: true},
		PublicID:  uuid.New(),
		Order:     models.Order{Style: "DN-860"},
	}
	if err := db.Create(&product).Error; err != nil {
		t.Fatalf("create product: %v", err)
	}

	begin := beginCostingAccessRequest(t, db, product.PublicID.String(), user.Email, "merchant-pass")
	if begin.Code != http.StatusOK {
		t.Fatalf("expected begin 200, got %d: %s", begin.Code, begin.Body.String())
	}
	var beginBody map[string]any
	if err := json.Unmarshal(begin.Body.Bytes(), &beginBody); err != nil {
		t.Fatalf("decode begin response: %v", err)
	}
	code, _ := beginBody["code"].(string)
	if code == "" {
		t.Fatal("expected one-time code")
	}

	exchange := exchangeCostingAccessRequest(t, db, code)
	if exchange.Code != http.StatusOK {
		t.Fatalf("expected exchange 200, got %d: %s", exchange.Code, exchange.Body.String())
	}
	var session map[string]any
	if err := json.Unmarshal(exchange.Body.Bytes(), &session); err != nil {
		t.Fatalf("decode session response: %v", err)
	}
	if session["role"] != "dn_merchant" || session["productId"] != float64(product.ID) {
		t.Fatalf("unexpected session target: %#v", session)
	}
	if session["token"] == "" || session["refreshToken"] == "" || session["userId"] != user.UserId.String() {
		t.Fatalf("incomplete session response: %#v", session)
	}

	replay := exchangeCostingAccessRequest(t, db, code)
	if replay.Code != http.StatusUnauthorized {
		t.Fatalf("expected replay rejection, got %d: %s", replay.Code, replay.Body.String())
	}
}

func TestCostingAccessRejectsWrongPasswordAndRole(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db := setupCostingAccessTestDB(t)
	merchant := createCostingAccessUser(t, db, "dn_merchant")
	otherRole := createCostingAccessUser(t, db, "admin")
	product := models.Product{
		BaseModel: models.BaseModel{Visibility: true},
		PublicID:  uuid.New(),
	}
	if err := db.Create(&product).Error; err != nil {
		t.Fatalf("create product: %v", err)
	}

	wrongPassword := beginCostingAccessRequest(t, db, product.PublicID.String(), merchant.Email, "wrong-pass")
	if wrongPassword.Code != http.StatusUnauthorized {
		t.Fatalf("expected wrong password 401, got %d", wrongPassword.Code)
	}
	wrongRole := beginCostingAccessRequest(t, db, product.PublicID.String(), otherRole.Email, "merchant-pass")
	if wrongRole.Code != http.StatusForbidden {
		t.Fatalf("expected role rejection 403, got %d", wrongRole.Code)
	}
}
