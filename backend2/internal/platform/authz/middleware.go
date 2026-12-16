package authz

import (
	"log"
	"net/http"
	"os"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"

	"backend2/internal/platform/authn"
	"backend2/internal/platform/httpx"
)

// AuthDisabledEnv names the env var that switches token enforcement off
// for local development (AUTH_DISABLED=true): a request without a token is
// treated as disabledClaims, an ADMIN caller, while a request carrying one
// is still verified as that user. Unset, empty or any false
// value keeps verification on — auth is secure by default, and turning it
// off has to be an explicit per-environment choice.
const AuthDisabledEnv = "AUTH_DISABLED"

// disabledClaims is the caller a request without a token becomes when auth
// is disabled.
var disabledClaims = authn.Claims{UserID: 1, UUID: "auth-disabled", Name: "Auth Disabled", Role: "ADMIN"}

// AuthDisabled reads AuthDisabledEnv. An unparseable value keeps auth on
// rather than guessing.
func AuthDisabled() bool {
	disabled, err := strconv.ParseBool(strings.TrimSpace(os.Getenv(AuthDisabledEnv)))
	return err == nil && disabled
}

// AuthMiddleware verifies the request's JWT (Authorization: Bearer header,
// falling back to a jwt_token cookie — same two sources backend2's old
// middleware accepted) and stores its claims on the context for RequireRole
// and handlers to read. Unlike backend2's old middleware/auth.go, it never
// touches the database: the numeric user ID lives directly in the token
// claims (see authn.Claims), so there is no per-request lookup on the hot
// path.
//
// With AUTH_DISABLED=true (read once, when the middleware is built) a
// request with no token at all is let through as disabledClaims. One that
// carries a token is verified exactly as usual, so a signed-in developer's
// writes, activity rows and comments carry their own name and id — and an
// expired token gets the 401 that makes the client refresh it, rather than
// silently turning its user into disabledClaims.
func AuthMiddleware(issuer *authn.TokenIssuer) gin.HandlerFunc {
	if AuthDisabled() {
		log.Printf("⚠️ %s=true: a request without a token is treated as an ADMIN caller. Never set this outside local development.", AuthDisabledEnv)
		return func(c *gin.Context) {
			if token := requestToken(c); token != "" {
				claims, err := issuer.ParseAccessToken(token)
				if err != nil {
					httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "invalid or expired token")
					c.Abort()
					return
				}
				c.Set(ClaimsContextKey, claims)
				c.Next()
				return
			}
			claims := disabledClaims
			c.Set(ClaimsContextKey, &claims)
			c.Next()
		}
	}

	return StrictAuthMiddleware(issuer)
}

// StrictAuthMiddleware is AuthMiddleware that always verifies the token, even
// with AUTH_DISABLED=true.
//
// It is for routes that act on the caller's own identity rather than on shared
// staff data — the supplier portal. There the ADMIN stand-in that
// AUTH_DISABLED makes of every request is useless (it has no supplier row and
// fails the Supplier role gate with a 403), so those routes need the real
// supplier token whatever the dev switch says.
func StrictAuthMiddleware(issuer *authn.TokenIssuer) gin.HandlerFunc {
	return func(c *gin.Context) {
		if c.Request.Method == http.MethodOptions {
			c.Next()
			return
		}

		tokenString := requestToken(c)
		if tokenString == "" {
			httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "missing bearer token")
			c.Abort()
			return
		}

		claims, err := issuer.ParseAccessToken(tokenString)
		if err != nil {
			httpx.Fail(c, http.StatusUnauthorized, "unauthenticated", "invalid or expired token")
			c.Abort()
			return
		}

		c.Set(ClaimsContextKey, claims)
		c.Next()
	}
}

// requestToken is the request's JWT: the Authorization: Bearer header,
// falling back to the jwt_token cookie. Empty when there is neither.
func requestToken(c *gin.Context) string {
	if token := bearerToken(c.GetHeader("Authorization")); token != "" {
		return token
	}
	if cookie, err := c.Cookie("jwt_token"); err == nil {
		return cookie
	}
	return ""
}

func bearerToken(header string) string {
	const prefix = "Bearer "
	if !strings.HasPrefix(header, prefix) {
		return ""
	}
	return strings.TrimSpace(strings.TrimPrefix(header, prefix))
}

// ClaimsFromContext retrieves the claims AuthMiddleware set, for handlers
// that need the current user's identity/role.
func ClaimsFromContext(c *gin.Context) (*authn.Claims, bool) {
	raw, ok := c.Get(ClaimsContextKey)
	if !ok {
		return nil, false
	}
	claims, ok := raw.(*authn.Claims)
	return claims, ok
}
