package controllers_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/testutil"
	"backend2/models"
)

// No SMTP_* env is set in tests, so Register's verification email fails
// fast inside the mailer and the handler carries on, as it does in prod
// when sending fails.
func setupRegisterRouter(t *testing.T) *gin.Engine {
	t.Helper()
	gin.SetMode(gin.TestMode)
	config.DB = testutil.SetupDB(t, &models.User{})
	router := gin.New()
	router.POST("/register", controllers.Register)
	return router
}

func postRegister(router *gin.Engine, body map[string]any) *httptest.ResponseRecorder {
	b, _ := json.Marshal(body)
	req := httptest.NewRequest(http.MethodPost, "/register", bytes.NewReader(b))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	return w
}

func TestRegister_StoresTrimmedName(t *testing.T) {
	router := setupRegisterRouter(t)

	w := postRegister(router, map[string]any{
		"name": "  Jane Doe  ", "email": "Jane@Example.com", "password": "secret123", "role": "ADMIN",
	})
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var user models.User
	require.NoError(t, config.DB.Where("email = ?", "jane@example.com").First(&user).Error)
	require.Equal(t, "Jane Doe", user.Name)
	require.Equal(t, "Merchandiser", user.Role, "a client-sent role must be ignored")
}

func TestRegister_RejectsMissingOrLongName(t *testing.T) {
	router := setupRegisterRouter(t)

	for _, name := range []string{"", "   ", strings.Repeat("a", 101)} {
		w := postRegister(router, map[string]any{
			"name": name, "email": "nobody@example.com", "password": "secret123",
		})
		require.Equal(t, http.StatusBadRequest, w.Code, "name %q: %s", name, w.Body.String())
	}

	var count int64
	require.NoError(t, config.DB.Model(&models.User{}).Count(&count).Error)
	require.Zero(t, count, "a rejected sign-up must not create a user")
}
