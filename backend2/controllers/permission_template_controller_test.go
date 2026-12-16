package controllers_test

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"sort"
	"strconv"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
)

// withIfMatch sets the record version the client loaded, as FetchApi does.
func withIfMatch(req *http.Request, version int) *http.Request {
	req.Header.Set("If-Match", strconv.Itoa(version))
	return req
}

// The Role Permission page's whole contract with /rbac/permission-templates:
// seeded rows are listed with scope=all, a template can be created, edited
// against its version, deleted, and a stale or code-changing write is
// refused.
func TestPermissionTemplates_HTTPLifecycle(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db := testutil.SetupDB(t, &rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{},
		&rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{},
		&rbac.RolePermissionTemplate{})
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
	require.NoError(t, rbac.InitCache(ctx, db))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	router := gin.New()
	protected := router.Group("/api")
	protected.Use(authz.AuthMiddleware(issuer))
	controllers.NewGenericControllers(db).RegisterRoutes(protected)

	do := func(req *http.Request) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		return w
	}

	// Seeded rows have ou_id 0, so only scope=all lists them.
	w := do(authedRequest(issuer, 1, "ADMIN", http.MethodGet, "/api/rbac/permission-templates", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var mine struct {
		Items      []rbac.RolePermissionTemplate `json:"items"`
		TotalCount int64                         `json:"totalCount"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &mine))
	require.Zero(t, mine.TotalCount, "the default scope is 'rows I created'")

	w = do(authedRequest(issuer, 1, "ADMIN", http.MethodGet, "/api/rbac/permission-templates?scope=all&pageSize=100", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var all struct {
		Items      []rbac.RolePermissionTemplate `json:"items"`
		TotalCount int64                         `json:"totalCount"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &all))
	require.NotZero(t, all.TotalCount)
	require.Equal(t, 1, all.Items[0].Version)

	// Create.
	w = do(authedRequest(issuer, 1, "ADMIN", http.MethodPost, "/api/rbac/permission-templates", map[string]any{
		"code": "sys_demo_flag", "name": "Can demo?", "description": "", "section": "system", "subSection": "sys_demo", "value": true,
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var created rbac.RolePermissionTemplate
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &created))
	require.Equal(t, 1, created.Version)
	path := "/api/rbac/permission-templates/" + itoa(created.ID)

	// Bad code and duplicate code.
	w = do(authedRequest(issuer, 1, "ADMIN", http.MethodPost, "/api/rbac/permission-templates", map[string]any{
		"code": "Bad-Code", "name": "x", "section": "system",
	}))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	w = do(authedRequest(issuer, 1, "ADMIN", http.MethodPost, "/api/rbac/permission-templates", map[string]any{
		"code": "sys_demo_flag", "name": "dup", "section": "system",
	}))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())

	// Edit with the loaded version (PATCH body = what toPatchJson sends).
	patch := map[string]any{"name": "Can demo it?", "description": "d", "section": "system", "subSection": "sys_demo", "value": false}
	w = do(withIfMatch(authedRequest(issuer, 1, "ADMIN", http.MethodPatch, path, patch), 1))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var edited rbac.RolePermissionTemplate
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &edited))
	require.Equal(t, 2, edited.Version)
	require.False(t, edited.Value, "a false value must be saved, not dropped")
	require.Equal(t, "sys_demo_flag", edited.Code)

	// A second edit sending the version the server just returned is fine —
	// the false-conflict case the version bug caused.
	patch["name"] = "Can demo it again?"
	w = do(withIfMatch(authedRequest(issuer, 1, "ADMIN", http.MethodPatch, path, patch), 2))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	// Same field edited from a stale copy: conflict, carrying the record.
	w = do(withIfMatch(authedRequest(issuer, 1, "ADMIN", http.MethodPatch, path, patch), 1))
	require.Equal(t, http.StatusConflict, w.Code, w.Body.String())
	require.Contains(t, w.Body.String(), "version_conflict")

	// The code is immutable.
	w = do(authedRequest(issuer, 1, "ADMIN", http.MethodPatch, path, map[string]any{"code": "sys_other_flag"}))
	require.Equal(t, http.StatusBadRequest, w.Code, w.Body.String())

	// Delete (current version is 3), then it is gone.
	w = do(withIfMatch(authedRequest(issuer, 1, "ADMIN", http.MethodDelete, path, nil), 3))
	require.Equal(t, http.StatusNoContent, w.Code, w.Body.String())
	w = do(authedRequest(issuer, 1, "ADMIN", http.MethodGet, path, nil))
	require.Equal(t, http.StatusNotFound, w.Code)

	// A role without rbac:manage cannot even list.
	w = do(authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/api/rbac/permission-templates?scope=all", nil))
	require.Equal(t, http.StatusForbidden, w.Code)
}

// The grouped and bulk endpoints sit beside the generic /:id routes, so a
// static segment must win over :id, and only a manager may bulk-write.
func TestPermissionTemplates_GroupedAndBulk(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db := testutil.SetupDB(t, &rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{},
		&rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{},
		&rbac.RolePermissionTemplate{})
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
	require.NoError(t, rbac.InitCache(ctx, db))
	prev := config.DB
	config.DB = db
	t.Cleanup(func() { config.DB = prev })

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	router := gin.New()
	protected := router.Group("/api")
	protected.Use(authz.AuthMiddleware(issuer))
	controllers.NewGenericControllers(db).RegisterRoutes(protected)

	do := func(req *http.Request) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		return w
	}

	w := do(authedRequest(issuer, 9, "Merchandiser", http.MethodGet, "/api/rbac/permission-templates/grouped", nil))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var grouped struct {
		Sections []rbac.PermissionTemplateSection `json:"sections"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &grouped))
	require.GreaterOrEqual(t, len(grouped.Sections), 2)
	names := []string{}
	total := 0
	for _, s := range grouped.Sections {
		names = append(names, s.Section)
		for _, ss := range s.SubSections {
			require.NotEmpty(t, ss.Templates)
			total += len(ss.Templates)
		}
	}
	require.Contains(t, names, "cost_sheet")
	require.Contains(t, names, "system")
	require.True(t, sort.StringsAreSorted(names), "sections are ordered by name")
	var count int64
	require.NoError(t, db.Model(&rbac.RolePermissionTemplate{}).Count(&count).Error)
	require.Equal(t, int(count), total)

	body := []map[string]any{
		{"code": "sys_create_group", "name": "Renamed?", "section": "system", "subSection": "sys_group", "value": true},
		{"code": "cs_new_flag", "name": "New flag?", "section": "cost_sheet", "subSection": "cs_action_permission"},
	}
	w = do(authedRequest(issuer, 9, "Merchandiser", http.MethodPut, "/api/rbac/permission-templates/bulk", body))
	require.Equal(t, http.StatusForbidden, w.Code, w.Body.String())

	w = do(authedRequest(issuer, 1, "ADMIN", http.MethodPut, "/api/rbac/permission-templates/bulk", body))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	var saved struct {
		Items []rbac.RolePermissionTemplate `json:"items"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &saved))
	require.Len(t, saved.Items, 2)
	var edited rbac.RolePermissionTemplate
	require.NoError(t, db.Where("code = ?", "sys_create_group").First(&edited).Error)
	require.Equal(t, "Renamed?", edited.Name)
	require.True(t, edited.Value)
	require.Equal(t, 2, edited.Version)

	bad := []map[string]any{
		{"code": "cs_ok_flag", "name": "Ok?", "section": "cost_sheet"},
		{"code": "BadCode", "name": "Bad?", "section": "cost_sheet"},
	}
	w = do(authedRequest(issuer, 1, "ADMIN", http.MethodPut, "/api/rbac/permission-templates/bulk", bad))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	require.ErrorIs(t, db.Where("code = ?", "cs_ok_flag").First(&rbac.RolePermissionTemplate{}).Error, gorm.ErrRecordNotFound)
}

// A role stores the whole catalog as {code, value}; saving it keeps the
// RolePermission grants for mapped templates in step and leaves other grants
// alone.
func TestRoles_PermissionSelections(t *testing.T) {
	gin.SetMode(gin.TestMode)
	db := testutil.SetupDB(t, &rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{},
		&rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{},
		&rbac.RolePermissionTemplate{})
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
	require.NoError(t, rbac.InitCache(ctx, db))

	issuer := authn.NewTokenIssuer("test-secret", time.Hour)
	router := gin.New()
	protected := router.Group("/api")
	protected.Use(authz.AuthMiddleware(issuer))
	controllers.NewGenericControllers(db).RegisterRoutes(protected)
	do := func(req *http.Request) *httptest.ResponseRecorder {
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		return w
	}
	keys := func(role string) map[string]bool {
		got, err := rbac.NewRolePermissionRepo(db).PermissionsForRole(ctx, role)
		require.NoError(t, err)
		m := map[string]bool{}
		for _, k := range got {
			m[k] = true
		}
		return m
	}
	var catalog int64
	require.NoError(t, db.Model(&rbac.RolePermissionTemplate{}).Count(&catalog).Error)

	w := do(authedRequest(issuer, 1, "ADMIN", http.MethodPost, "/api/rbac/roles", map[string]any{
		"name": "Planner", "description": "plans",
		"permissions": []map[string]any{
			{"code": "cs_view_all", "value": true},
			{"code": "cs_create", "value": false},
			{"code": "sys_manage_user", "value": true},
			{"code": "cs_cad_price", "value": true},
		},
	}))
	require.Equal(t, http.StatusCreated, w.Code, w.Body.String())
	var role rbac.Role
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &role))
	var stored []rbac.RolePermissionSelection
	require.NoError(t, json.Unmarshal(role.Permissions, &stored))
	require.Len(t, stored, int(catalog), "the whole catalog is stored")
	got := keys("Planner")
	require.True(t, got["costsheet:view.all"])
	require.True(t, got["user:manage"])
	require.False(t, got["costsheet:create"])
	require.True(t, rbac.Cache.Has("Planner", "costsheet:view.all"), "cache reloaded")

	w = do(authedRequest(issuer, 1, "ADMIN", http.MethodPost, "/api/rbac/roles", map[string]any{
		"name": "Bad", "permissions": []map[string]any{{"code": "nope_nothing", "value": true}},
	}))
	require.Equal(t, http.StatusUnprocessableEntity, w.Code, w.Body.String())
	var n int64
	require.NoError(t, db.Model(&rbac.Role{}).Where("name = ?", "Bad").Count(&n).Error)
	require.Zero(t, n, "a rejected role is not stored")

	// An unrelated grant survives a permission edit.
	require.NoError(t, rbac.NewRolePermissionRepo(db).Grant(ctx, "Planner", rbac.PermBuyerRead))
	path := "/api/rbac/roles/" + strconv.Itoa(int(role.ID))
	w = do(withIfMatch(authedRequest(issuer, 1, "ADMIN", http.MethodPatch, path, map[string]any{
		"permissions": []map[string]any{
			{"code": "cs_view_all", "value": false},
			{"code": "cs_create", "value": true},
		},
	}), role.Version))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())
	got = keys("Planner")
	require.False(t, got["costsheet:view.all"])
	require.True(t, got["costsheet:create"])
	require.True(t, got[rbac.PermBuyerRead])
	require.True(t, got["user:manage"], "a template left out of a patch keeps its stored value")

	w = do(withIfMatch(authedRequest(issuer, 1, "ADMIN", http.MethodPatch, path, map[string]any{"name": "Renamed"}), role.Version+1))
	require.Equal(t, http.StatusBadRequest, w.Code, "a role name is immutable")
}

// Roles created before the permissions column get it filled from their grants.
func TestRoles_BackfillFromGrants(t *testing.T) {
	db := testutil.SetupDB(t, &rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{},
		&rbac.GroupPermission{}, &rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{},
		&rbac.RolePermissionTemplate{})
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, db))
	require.NoError(t, rbac.SeedPermissionTemplates(ctx, db))
	require.NoError(t, rbac.BackfillRoleDefinitions(ctx, db))

	var role rbac.Role
	require.NoError(t, db.Where("name = ?", "Merchandiser").First(&role).Error)
	var sel []rbac.RolePermissionSelection
	require.NoError(t, json.Unmarshal(role.Permissions, &sel))
	on := map[string]bool{}
	for _, s := range sel {
		on[s.Code] = s.Value
	}
	require.True(t, on["cs_create"])
	require.True(t, on["cs_view_less"])
	require.False(t, on["cs_view_all"])
	require.False(t, on["sys_manage_user"])

	// A configured role is not overwritten on the next boot.
	require.NoError(t, db.Model(&rbac.Role{}).Where("id = ?", role.ID).
		UpdateColumn("permissions", []byte(`[{"code":"cs_create","value":false}]`)).Error)
	require.NoError(t, rbac.BackfillRoleDefinitions(ctx, db))
	require.NoError(t, db.First(&role, role.ID).Error)
	require.JSONEq(t, `[{"code":"cs_create","value":false}]`, string(role.Permissions))
}
