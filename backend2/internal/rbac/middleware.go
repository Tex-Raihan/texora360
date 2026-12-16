package rbac

import (
	"net/http"

	"github.com/gin-gonic/gin"

	"backend2/internal/platform/authz"
	"backend2/internal/platform/httpx"
)

// RequirePermission is authz.RequireRole's fine-grained counterpart: instead
// of a fixed set of role names, it allows the request through only if the
// authenticated caller's role has been granted every one of the given
// permission keys (see PermissionCache/RolePermission). Like RequireRole,
// it must run after authz.AuthMiddleware — missing claims is a 401, present
// but insufficiently-permitted claims is a 403.
func RequirePermission(cache *PermissionCache, keys ...string) gin.HandlerFunc {
	return func(c *gin.Context) {
		claims, ok := authz.ClaimsFromContext(c)
		if !ok {
			httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "authentication required")
			c.Abort()
			return
		}
		for _, key := range keys {
			if !cache.HasFor(claims.UserID, claims.Role, key) {
				httpx.Fail(c, http.StatusForbidden, "forbidden", "you do not have permission to perform this action")
				c.Abort()
				return
			}
		}
		c.Next()
	}
}

// RequireAnyPermission is RequirePermission's "any of" form: the caller
// passes when their role holds at least one of keys.
func RequireAnyPermission(cache *PermissionCache, keys ...string) gin.HandlerFunc {
	return func(c *gin.Context) {
		claims, ok := authz.ClaimsFromContext(c)
		if !ok {
			httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "authentication required")
			c.Abort()
			return
		}
		for _, key := range keys {
			if cache.HasFor(claims.UserID, claims.Role, key) {
				c.Next()
				return
			}
		}
		httpx.Fail(c, http.StatusForbidden, "forbidden", "you do not have permission to perform this action")
		c.Abort()
	}
}
