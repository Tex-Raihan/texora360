package authn

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
)

// GenerateOpaqueToken generates a random, high-entropy, URL-safe token
// suitable for refresh tokens, email verification links, and password
// reset links alike. The raw value is handed to the client exactly once
// (in the response, or in an emailed link) and never stored — only its
// hash is persisted (see HashToken), matching backend2's existing
// generate-then-hash-for-storage pattern in controllers/auth.go.
func GenerateOpaqueToken() (string, error) {
	b := make([]byte, 32)
	if _, err := rand.Read(b); err != nil {
		return "", err
	}
	return hex.EncodeToString(b), nil
}

// HashToken deterministically hashes a raw opaque token (refresh,
// verification, or password-reset) for storage/lookup. SHA-256 (not
// bcrypt) is deliberate here: the token is already a high-entropy random
// value, not a low-entropy human password, so a deterministic fast hash
// that supports exact-match DB lookup is correct — bcrypt's per-hash
// random salt would make "find the row for this token" impossible without
// scanning every stored hash.
func HashToken(raw string) string {
	sum := sha256.Sum256([]byte(raw))
	return hex.EncodeToString(sum[:])
}

// NewRefreshToken is GenerateOpaqueToken under the name refresh-token
// callers use; both draw from the same primitive.
func NewRefreshToken() (string, error) { return GenerateOpaqueToken() }

// HashRefreshToken is HashToken under the name refresh-token callers use.
func HashRefreshToken(raw string) string { return HashToken(raw) }
