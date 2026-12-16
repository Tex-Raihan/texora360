package controllers_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/stretchr/testify/require"
	"golang.org/x/crypto/bcrypt"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

// TestLogin_ReturnsRolePermissionCodes: /login carries the codes switched on
// for the user's role, which is what the frontend's can('code') reads.
func TestLogin_ReturnsRolePermissionCodes(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db := testutil.SetupDB(t, &models.User{}, &models.RefreshToken{}, &rbac.Role{}, &rbac.RolePermissionTemplate{})
	config.DB = db
	controllers.InitAuth(authn.NewTokenIssuer("test-secret", time.Hour))

	hashed, err := bcrypt.GenerateFromPassword([]byte("secret123"), bcrypt.MinCost)
	require.NoError(t, err)
	require.NoError(t, db.Create(&models.User{
		UserId: uuid.New(), Name: "Mer", Email: "mer@example.com", Password: string(hashed),
		Role: "Merchandiser", Status: "active", IsVerified: true,
	}).Error)
	require.NoError(t, db.Create(&rbac.Role{
		Name:        "Merchandiser",
		Permissions: []byte(`[{"code":"ob_view_list","value":true},{"code":"ob_delete_order","value":false}]`),
	}).Error)

	router := gin.New()
	router.POST("/login", controllers.Login)
	body, _ := json.Marshal(map[string]string{"email": "mer@example.com", "password": "secret123"})
	req := httptest.NewRequest(http.MethodPost, "/login", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var resp struct {
		Role        string   `json:"role"`
		Permissions []string `json:"permissions"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &resp))
	require.Equal(t, "Merchandiser", resp.Role)
	require.Equal(t, []string{"ob_view_list"}, resp.Permissions)
}
