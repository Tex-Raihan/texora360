package authn_test

import (
	"testing"
	"time"

	"github.com/stretchr/testify/require"

	"backend2/internal/platform/authn"
)

func TestTokenIssuer_IssueAndParseRoundTrip(t *testing.T) {
	issuer := authn.NewTokenIssuer("test-secret", time.Hour)

	token, err := issuer.IssueAccessToken(authn.IssueClaims{
		UserID: 42, UUID: "u-1", Name: "Alice", Role: "ADMIN", GroupID: 3,
	})
	require.NoError(t, err)
	require.NotEmpty(t, token)

	claims, err := issuer.ParseAccessToken(token)
	require.NoError(t, err)
	require.Equal(t, uint(42), claims.UserID)
	require.Equal(t, "ADMIN", claims.Role)
	require.Equal(t, uint(3), claims.GroupID)
}

func TestTokenIssuer_RejectsExpiredToken(t *testing.T) {
	issuer := authn.NewTokenIssuer("test-secret", -time.Hour) // already expired
	token, err := issuer.IssueAccessToken(authn.IssueClaims{UserID: 1})
	require.NoError(t, err)

	_, err = issuer.ParseAccessToken(token)
	require.ErrorIs(t, err, authn.ErrInvalidToken)
}

func TestTokenIssuer_RejectsWrongSecret(t *testing.T) {
	issuer := authn.NewTokenIssuer("secret-a", time.Hour)
	token, err := issuer.IssueAccessToken(authn.IssueClaims{UserID: 1})
	require.NoError(t, err)

	other := authn.NewTokenIssuer("secret-b", time.Hour)
	_, err = other.ParseAccessToken(token)
	require.ErrorIs(t, err, authn.ErrInvalidToken)
}

func TestHashPasswordAndVerify(t *testing.T) {
	hash, err := authn.HashPassword("correct horse battery staple")
	require.NoError(t, err)
	require.True(t, authn.VerifyPassword(hash, "correct horse battery staple"))
	require.False(t, authn.VerifyPassword(hash, "wrong password"))
}

func TestHashToken_Deterministic(t *testing.T) {
	raw, err := authn.GenerateOpaqueToken()
	require.NoError(t, err)
	require.Equal(t, authn.HashToken(raw), authn.HashToken(raw))
	require.NotEqual(t, raw, authn.HashToken(raw))
}
