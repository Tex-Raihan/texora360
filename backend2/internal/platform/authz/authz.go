// Package authz centralizes role-based route authorization. backend2's old
// controllers scattered no role checks at all (its AuthMiddleware was never
// even wired into routes/routes.go — see routes.go's commented-out
// protected group); this puts coarse, route-level role checks in one
// RequireRole middleware instead. Row-level ownership checks (e.g. "can
// this merchandiser edit this specific row") still belong in each domain's
// service layer (see dbmodel.GenericService.canAccess), since they need
// domain data RequireRole doesn't have.
package authz

import (
	"net/http"

	"github.com/gin-gonic/gin"

	"backend2/internal/platform/authn"
	"backend2/internal/platform/httpx"
)

const ClaimsContextKey = "authn.claims"

// RequireRole allows the request through only if the authenticated user's
// role (set on the context by an upstream auth middleware) is one of
// allowed. It must run after a middleware that sets ClaimsContextKey;
// finding nothing there is a 401 (not authenticated), finding the wrong
// role is a 403 (authenticated, not permitted).
func RequireRole(allowed ...string) gin.HandlerFunc {
	allowedSet := make(map[string]struct{}, len(allowed))
	for _, r := range allowed {
		allowedSet[r] = struct{}{}
	}

	return func(c *gin.Context) {
		raw, ok := c.Get(ClaimsContextKey)
		if !ok {
			httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "authentication required")
			c.Abort()
			return
		}
		claims, ok := raw.(*authn.Claims)
		if !ok {
			httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "authentication required")
			c.Abort()
			return
		}
		if _, permitted := allowedSet[claims.Role]; !permitted {
			httpx.Fail(c, http.StatusForbidden, "forbidden", "you do not have permission to perform this action")
			c.Abort()
			return
		}
		c.Next()
	}
}

// DenyRole is RequireRole's inverse: it rejects (403) a caller whose role is
// one of denied and lets everyone else through. routes.go uses it to keep
// external Supplier accounts off every staff route, since many of those
// reads need only a valid token. Missing claims are a 401, as in RequireRole.
func DenyRole(denied ...string) gin.HandlerFunc {
	deniedSet := make(map[string]struct{}, len(denied))
	for _, r := range denied {
		deniedSet[r] = struct{}{}
	}

	return func(c *gin.Context) {
		// AuthMiddleware lets preflights through without claims; so does this.
		if c.Request.Method == http.MethodOptions {
			c.Next()
			return
		}
		claims, ok := ClaimsFromContext(c)
		if !ok {
			httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "authentication required")
			c.Abort()
			return
		}
		if _, blocked := deniedSet[claims.Role]; blocked {
			httpx.Fail(c, http.StatusForbidden, "forbidden", "you do not have permission to perform this action")
			c.Abort()
			return
		}
		c.Next()
	}
}
