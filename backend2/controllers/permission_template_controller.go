package controllers

// permission_template_controller.go serves the Role Permission page's view of
// the RolePermissionTemplate catalog: the whole catalog nested by section, and
// a bulk upsert for an admin. Plain per-row CRUD stays on the generic
// /rbac/permission-templates routes in registry.go.

import (
	"net/http"

	"github.com/gin-gonic/gin"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/internal/rbac"
)

// GetGroupedPermissionTemplates handles GET /rbac/permission-templates/grouped.
func GetGroupedPermissionTemplates(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	sections, err := rbac.GroupedPermissionTemplates(c.Request.Context(), config.DB)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"sections": sections})
}

// BulkUpsertPermissionTemplates handles PUT /rbac/permission-templates/bulk,
// a JSON array of templates matched by code. Needs rbac:manage over every group.
func BulkUpsertPermissionTemplates(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok || !requireManage(c, claims, 0) {
		return
	}
	var req []rbac.RolePermissionTemplate
	if err := c.ShouldBindJSON(&req); err != nil || len(req) == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "a non-empty array of templates is required")
		return
	}
	saved, err := rbac.UpsertPermissionTemplates(c.Request.Context(), config.DB, req)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"items": saved})
}
