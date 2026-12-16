package controllers_test

import (
	"context"
	"encoding/json"
	"net/http"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

func TestMaterialMasterList_ReadsOneSection(t *testing.T) {
	gin.SetMode(gin.TestMode)
	gdb := testutil.SetupDB(t, append(rbac.AccessModels(), &models.MaterialMasterList{})...)
	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	router := gin.New()
	staff := router.Group("")
	staff.Use(authz.AuthMiddleware(issuer), authz.DenyRole(rbac.RoleSupplier))
	staff.GET("/material-master-list", controllers.GetMaterialMasterList)

	for _, row := range []models.MaterialMasterList{
		{MaterialCode: "BT-01-004", Section: "trim", Category: "Button", Construction: "4 Hole"},
		{MaterialCode: "BT-01-003", Section: "trim", Category: "Button", Type: "Natural Horn", Construction: "2 Hole"},
		{MaterialCode: "TG-09-003", Section: "packing", Category: "Waist Card / Band Roll"},
		{MaterialCode: "VA-01-001", Section: "mis", Category: "Embroidery", Type: "Chain Stitch"},
	} {
		require.NoError(t, gdb.Create(&row).Error)
	}

	w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/material-master-list?section=trim", nil), http.StatusOK)
	var rows []struct {
		MaterialCode string `json:"materialCode"`
		Category     string `json:"category"`
		Type         string `json:"type"`
		Construction string `json:"construction"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 2)
	// In the sheet's order: by material code.
	require.Equal(t, "BT-01-003", rows[0].MaterialCode)
	require.Equal(t, "Natural Horn", rows[0].Type)
	require.Equal(t, "2 Hole", rows[0].Construction)

	// Value Addition's own rows, for its cost sheet popup.
	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/material-master-list?section=mis", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 1)
	require.Equal(t, "Embroidery", rows[0].Category)

	w = sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/material-master-list", nil), http.StatusOK)
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &rows))
	require.Len(t, rows, 4)

	sapDo(t, router, authedRequest(issuer, 9, rbac.RoleSupplier, http.MethodGet, "/material-master-list", nil), http.StatusForbidden)
}
