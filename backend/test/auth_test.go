package test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"os"

	"crud-api/controllers"
	"crud-api/config"
	"crud-api/middleware"
	"crud-api/model"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/assert"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/driver/postgres"
    "gorm.io/gorm"
	"github.com/google/uuid"

)

func setupRouter() *gin.Engine {
	r := gin.Default()
	r.Use(middleware.RequestLogger())

	// Add your routes
	r.POST("/api/login", controllers.Login)                                   
	r.GET("/api/user", middleware.AuthMiddleware(), controllers.GetCurrentUser)

	return r
}


func TestMain(m *testing.M) {
    dsn := "host=localhost user=postgres password=" + os.Getenv("TEST_DB_PASSWORD") + " dbname=go_backend_test port=5432 sslmode=disable TimeZone=Asia/Kolkata"
	

    testDB, err := gorm.Open(postgres.Open(dsn), &gorm.Config{})
	
    if err != nil {
        panic("failed to connect to test database: " + err.Error())
    }

    config.DB = testDB

    // Clean & migrate
    //testDB.Exec("DROP SCHEMA public CASCADE; CREATE SCHEMA public;")
	testDB.Exec(`CREATE EXTENSION IF NOT EXISTS "uuid-ossp"`)
    testDB.AutoMigrate(&models.User{}) // Add more models as needed

	var existingUser models.User
	if err := testDB.Where("email = ?", "user@example.com").First(&existingUser).Error; err != nil {
		hashedPassword, _ := bcrypt.GenerateFromPassword([]byte("softlight"), bcrypt.DefaultCost)
		testDB.Create(&models.User{
			BaseModel: models.BaseModel{
				UserId: uuid.New(),
			},
			Name:     "Sanjana",
			Email:    "user@example.com",
			Password: string(hashedPassword),
		})
	}

    os.Exit(m.Run())
}

func TestUserLoginSuccess(t *testing.T) {
	router := setupRouter()

	body := map[string]string{
		"email":    "user@example.com",
		"password": "softlight",
	}
	jsonBody, _ := json.Marshal(body)

	req, _ := http.NewRequest("POST", "/api/login", bytes.NewBuffer(jsonBody))
	req.Header.Set("Content-Type", "application/json")

	resp := httptest.NewRecorder()
	router.ServeHTTP(resp, req)

	assert.Equal(t, http.StatusOK, resp.Code)

	var response map[string]string
	err := json.Unmarshal(resp.Body.Bytes(), &response)
	assert.Nil(t, err)
	assert.Contains(t, response["token"], ".")
}

func TestGetUserDataWithJWT(t *testing.T) {
	router := setupRouter()

	// First login to get the JWT
	loginBody := map[string]string{
		"email":    "user@example.com",
		"password": "softlight",
	}
	loginJSON, _ := json.Marshal(loginBody)

	loginReq, _ := http.NewRequest("POST", "/api/login", bytes.NewBuffer(loginJSON))
	loginReq.Header.Set("Content-Type", "application/json")

	loginResp := httptest.NewRecorder()
	router.ServeHTTP(loginResp, loginReq)

	assert.Equal(t, http.StatusOK, loginResp.Code)

	var loginRespBody map[string]string
	_ = json.Unmarshal(loginResp.Body.Bytes(), &loginRespBody)
	token := loginRespBody["token"]

	// Now access protected endpoint
	req, _ := http.NewRequest("GET", "/api/user", nil)
	req.Header.Set("Authorization", "Bearer "+token)

	resp := httptest.NewRecorder()
	router.ServeHTTP(resp, req)

	assert.Equal(t, http.StatusOK, resp.Code)

	var user models.User
	_ = json.Unmarshal(resp.Body.Bytes(), &user)
	assert.Equal(t, "user@example.com", user.Email)
	assert.NotEmpty(t, user.ID)
}
