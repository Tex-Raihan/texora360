package controllers

import (
	"bytes"
	models "crud-api/model"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/stretchr/testify/assert"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

func createTestUser(t *testing.T, db *gorm.DB, email, role string) *models.User {
	hashedPassword, err := bcrypt.GenerateFromPassword([]byte("password123"), bcrypt.DefaultCost)
	assert.NoError(t, err)

	user := &models.User{
		BaseModel: models.BaseModel{
			UserId: uuid.New(),
		},
		Email:    email,
		Password: string(hashedPassword),
		Role:     role,
	}

	err = db.Create(user).Error
	assert.NoError(t, err)

	return user
}
func TestForgotPassword(t *testing.T) {
	// Setup
	gin.SetMode(gin.TestMode)

	// Set environment variable for WEB_URL
	os.Setenv("WEB_URL", "http://localhost:8080")
	defer os.Unsetenv("WEB_URL")

	t.Run("Success - Valid email sends reset link", func(t *testing.T) {
		db := setupTestDBNew()
		user := createTestUser(t, db, "test@example.com", "Merchandiser")

		// Create request body
		requestBody := map[string]string{
			"email": "test@example.com",
		}
		jsonBody, _ := json.Marshal(requestBody)

		// Create request
		req, _ := http.NewRequest("POST", "/forget_password", bytes.NewBuffer(jsonBody))
		req.Header.Set("Content-Type", "application/json")

		// Create response recorder
		w := httptest.NewRecorder()
		ctx, _ := gin.CreateTestContext(w)
		ctx.Request = req

		// Call the handler
		ForgotPassword(ctx)

		// Assert response
		assert.Equal(t, http.StatusOK, w.Code)

		var response map[string]string
		err := json.Unmarshal(w.Body.Bytes(), &response)
		assert.NoError(t, err)
		assert.Equal(t, "If the email exists, a password reset link has been sent", response["message"])

		// Verify token was saved in database
		var updatedUser models.User
		err = db.First(&updatedUser, user.ID).Error
		assert.NoError(t, err)
		assert.NotEmpty(t, updatedUser.PasswordResetToken, "Password reset token should be set")
		assert.NotNil(t, updatedUser.PasswordResetExpires, "Password reset expiry should be set")

	})

}
