// Package authn issues and verifies JWTs and hashes/verifies passwords.
//
// backend2's old middleware/auth.go put only userId (a UUID) and role in
// the JWT claims, then did a DB lookup by that UUID on every single
// authenticated request just to resolve the numeric primary key. Claims
// here carries the numeric UserID (plus Name/GroupID/Role) directly, so
// AuthMiddleware never touches the database at all on the common path —
// and every domain that needs to stamp a dbmodel.Origin at Create time
// already has everything it needs from the token, with no extra lookup.
package authn

import (
	"errors"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"golang.org/x/crypto/bcrypt"
)

var (
	ErrInvalidToken = errors.New("authn: invalid or expired token")
)

// Claims is what backend2 puts in every access token going forward. UserID
// is the numeric primary key (not a UUID) specifically so AuthMiddleware
// can use it with zero extra DB round-trips.
type Claims struct {
	UserID  uint   `json:"uid"`
	UUID    string `json:"uuid"`
	Name    string `json:"name"`
	Role    string `json:"role"`
	GroupID uint   `json:"gid"`
	jwt.RegisteredClaims
}

// IssueClaims is the input to IssueAccessToken — a struct rather than five
// positional params of the same few types (uint/string), which is
// error-prone to call correctly.
type IssueClaims struct {
	UserID  uint
	UUID    string
	Name    string
	Role    string
	GroupID uint
}

type TokenIssuer struct {
	secret    []byte
	accessTTL time.Duration
}

func NewTokenIssuer(secret string, accessTTL time.Duration) *TokenIssuer {
	return &TokenIssuer{secret: []byte(secret), accessTTL: accessTTL}
}

// IssueAccessToken signs a short-lived access token carrying the given claims.
func (i *TokenIssuer) IssueAccessToken(c IssueClaims) (string, error) {
	now := time.Now()
	claims := Claims{
		UserID:  c.UserID,
		UUID:    c.UUID,
		Name:    c.Name,
		Role:    c.Role,
		GroupID: c.GroupID,
		RegisteredClaims: jwt.RegisteredClaims{
			IssuedAt:  jwt.NewNumericDate(now),
			ExpiresAt: jwt.NewNumericDate(now.Add(i.accessTTL)),
		},
	}
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, claims)
	return token.SignedString(i.secret)
}

// ParseAccessToken verifies signature + expiry and returns the claims.
// Only HMAC signing methods are accepted (matching backend2's existing
// convention, and closing off the classic "alg: none" JWT bypass).
func (i *TokenIssuer) ParseAccessToken(tokenString string) (*Claims, error) {
	claims := &Claims{}
	token, err := jwt.ParseWithClaims(tokenString, claims, func(t *jwt.Token) (any, error) {
		if _, ok := t.Method.(*jwt.SigningMethodHMAC); !ok {
			return nil, ErrInvalidToken
		}
		return i.secret, nil
	})
	if err != nil || !token.Valid {
		return nil, ErrInvalidToken
	}
	return claims, nil
}

// HashPassword bcrypt-hashes a plaintext password for storage.
func HashPassword(plaintext string) (string, error) {
	hash, err := bcrypt.GenerateFromPassword([]byte(plaintext), bcrypt.DefaultCost)
	if err != nil {
		return "", err
	}
	return string(hash), nil
}

// VerifyPassword reports whether plaintext matches the stored bcrypt hash.
func VerifyPassword(hash, plaintext string) bool {
	return bcrypt.CompareHashAndPassword([]byte(hash), []byte(plaintext)) == nil
}
