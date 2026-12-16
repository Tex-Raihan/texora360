package controllers

import (
	"bytes"
	"crud-api/config"
	models "crud-api/model"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/glebarez/sqlite"
	"github.com/stretchr/testify/assert"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)
//

func setupTestDB() {
	gin.SetMode(gin.TestMode)
	db, _ := gorm.Open(sqlite.Open("file::memory:?cache=shared"), &gorm.Config{})
	// if err != nil {
	// 	t.Fatalf("Failed to open in-memory test database: %v", err)
	// }
	err := db.AutoMigrate(
		&models.User{},
		&models.RefreshToken{},
	)
	if err != nil {
		// t.Fatalf("Failed to migrate test database: %v", err)
		fmt.Print("Failed to migrate")
	}
	config.DB = db
	jwtSecret = []byte("test_secret_key_12345")
}

func TestLogin(t *testing.T) {
	setupTestDB()
	hashedPassword, _ := bcrypt.GenerateFromPassword([]byte("123456"), 14)
	// 1. Create a user in the database
	validUser := models.User{
		Name:       "John Doe",
		Email:      "john@example.com",
		Password:   string(hashedPassword),
		Role:       "admin",
		IsVerified: true,
	}
	config.DB.Create(&validUser)
	// 2. Hit the api
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	jsonBody := `{"email": "john@example.com", "password": "123456"}`
	c.Request, _ = http.NewRequest("POST", "/login", bytes.NewBufferString(jsonBody))
	c.Request.Header.Set("Content-type", "application/json")
	Login(c)
	assert.Equal(t, http.StatusOK, w.Code)
}

func TestRegister(t *testing.T) {
	setupTestDB()

	// Set required environment variable for the registration URL builder
	t.Setenv("WEB_URL", "http://localhost:8080")

	// 1. Clean JSON body (removed the trailing comma)
	jsonBody := `{
		"name": "John Doe",
		"role": "admin",
		"email": "john@test.com",
		"password": "123456"
	}`

	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)

	c.Request, _ = http.NewRequest("POST", "/register", bytes.NewBufferString(jsonBody))
	c.Request.Header.Set("Content-Type", "application/json")

	// 2. Execute target controller
	Register(c)

	// 3. Assert Response Code is 200 OK
	assert.Equal(t, http.StatusOK, w.Code)

	// 4. Verify the message inside the response body
	var response map[string]interface{}
	err := json.Unmarshal(w.Body.Bytes(), &response)
	assert.NoError(t, err)
	assert.Equal(t, "Verification email sent", response["message"])

	// 5. Verify the user actually got saved to your database
	var savedUser models.User
	err = config.DB.Where("email = ?", "john@test.com").First(&savedUser).Error
	assert.NoError(t, err)
	assert.Equal(t, "John Doe", savedUser.Name)
	assert.False(t, savedUser.IsVerified) // Should be false until they hit verify route
}
