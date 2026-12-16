package controllers

import (
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/stretchr/testify/require"

	"backend2/internal/platform/authn"
	"backend2/models"
)

// TestGenerateAccessToken_RoundTrip is the regression test for Phase 3's
// core change: generateAccessToken/tokenIssuer must actually round-trip a
// real user through the shared authn.TokenIssuer (previously this package
// hand-rolled jwt.NewWithClaims with a package-level jwtSecret var; a
// missing InitAuth call, or a claims-shape mismatch, should fail loudly
// here rather than surface as a 401 in production).
func TestGenerateAccessToken_RoundTrip(t *testing.T) {
	InitAuth(authn.NewTokenIssuer("test-secret", time.Hour))

	user := models.User{
		Name:    "Alice",
		Role:    "ADMIN",
		GroupID: 3,
		UserId:  uuid.New(),
	}
	user.ID = 42

	token, err := generateAccessToken(user)
	require.NoError(t, err)
	require.NotEmpty(t, token)

	claims, err := tokenIssuer.ParseAccessToken(token)
	require.NoError(t, err)
	require.Equal(t, uint(42), claims.UserID)
	require.Equal(t, "ADMIN", claims.Role)
	require.Equal(t, uint(3), claims.GroupID)
	require.Equal(t, user.UserId.String(), claims.UUID)
}
