package authz

import (
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/stretchr/testify/require"

	"backend2/internal/platform/authn"
)

// whoAmI runs one GET through AuthMiddleware and reports the status and,
// on success, the claims a handler would see.
func whoAmI(t *testing.T, issuer *authn.TokenIssuer, bearer string) (int, *authn.Claims) {
	t.Helper()
	gin.SetMode(gin.TestMode)
	var seen *authn.Claims
	router := gin.New()
	router.GET("/me", AuthMiddleware(issuer), func(c *gin.Context) {
		seen, _ = ClaimsFromContext(c)
		c.Status(http.StatusOK)
	})

	req := httptest.NewRequest(http.MethodGet, "/me", nil)
	if bearer != "" {
		req.Header.Set("Authorization", "Bearer "+bearer)
	}
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	return w.Code, seen
}

func TestAuthMiddleware_VerifiesTokenByDefault(t *testing.T) {
	t.Setenv(AuthDisabledEnv, "")
	issuer := authn.NewTokenIssuer("test-secret", time.Hour)

	code, _ := whoAmI(t, issuer, "")
	require.Equal(t, http.StatusUnauthorized, code, "no token")

	code, _ = whoAmI(t, issuer, "not-a-jwt")
	require.Equal(t, http.StatusUnauthorized, code, "bad token")

	token, err := issuer.IssueAccessToken(authn.IssueClaims{UserID: 7, Role: "Merchandiser"})
	require.NoError(t, err)
	code, claims := whoAmI(t, issuer, token)
	require.Equal(t, http.StatusOK, code)
	require.Equal(t, uint(7), claims.UserID)
	require.Equal(t, "Merchandiser", claims.Role)
}

func TestStrictAuthMiddleware_IgnoresTheDisableSwitch(t *testing.T) {
	t.Setenv(AuthDisabledEnv, "true")
	gin.SetMode(gin.TestMode)
	issuer := authn.NewTokenIssuer("test-secret", time.Hour)

	var seen *authn.Claims
	router := gin.New()
	router.GET("/portal", StrictAuthMiddleware(issuer), func(c *gin.Context) {
		seen, _ = ClaimsFromContext(c)
		c.Status(http.StatusOK)
	})
	get := func(bearer string) int {
		req := httptest.NewRequest(http.MethodGet, "/portal", nil)
		if bearer != "" {
			req.Header.Set("Authorization", "Bearer "+bearer)
		}
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		return w.Code
	}

	require.Equal(t, http.StatusUnauthorized, get(""), "no token is refused even with AUTH_DISABLED=true")
	require.Equal(t, http.StatusUnauthorized, get("not-a-jwt"))

	token, err := issuer.IssueAccessToken(authn.IssueClaims{UserID: 9, Role: "Supplier"})
	require.NoError(t, err)
	require.Equal(t, http.StatusOK, get(token))
	require.Equal(t, "Supplier", seen.Role, "the real token's role, not the ADMIN stand-in")
	require.Equal(t, uint(9), seen.UserID)
}

func TestAuthMiddleware_UnparseableFlagKeepsAuthOn(t *testing.T) {
	t.Setenv(AuthDisabledEnv, "yes please")
	code, _ := whoAmI(t, authn.NewTokenIssuer("test-secret", time.Hour), "")
	require.Equal(t, http.StatusUnauthorized, code)
}

func TestAuthMiddleware_DisabledStampsAdmin(t *testing.T) {
	t.Setenv(AuthDisabledEnv, "true")
	code, claims := whoAmI(t, authn.NewTokenIssuer("test-secret", time.Hour), "")
	require.Equal(t, http.StatusOK, code)
	require.Equal(t, uint(1), claims.UserID)
	require.Equal(t, "ADMIN", claims.Role)
}

// With auth disabled a token is still honoured, so a signed-in developer's
// writes carry their own name; a bad one is a 401 (so the client refreshes
// it) rather than a silent switch to disabledClaims.
func TestAuthMiddleware_DisabledStillHonoursAValidToken(t *testing.T) {
	t.Setenv(AuthDisabledEnv, "true")
	issuer := authn.NewTokenIssuer("test-secret", time.Hour)

	token, err := issuer.IssueAccessToken(authn.IssueClaims{UserID: 7, Name: "Sanjana", Role: "Merchandiser"})
	require.NoError(t, err)
	code, claims := whoAmI(t, issuer, token)
	require.Equal(t, http.StatusOK, code)
	require.Equal(t, uint(7), claims.UserID)
	require.Equal(t, "Sanjana", claims.Name)
	require.Equal(t, "Merchandiser", claims.Role)

	code, _ = whoAmI(t, issuer, "not-a-jwt")
	require.Equal(t, http.StatusUnauthorized, code)
}
