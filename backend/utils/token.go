package utils

import (
    "crypto/rand"
    "encoding/hex"
    "time"
)

// Generate a secure random token with expiry
func GenerateInviteToken() (string, *time.Time, error) {
    // Generate 32 random bytes
    b := make([]byte, 32)
    if _, err := rand.Read(b); err != nil {
        return "", nil, err
    }

    token := hex.EncodeToString(b)

    // Set expiry (e.g., 24 hours from now)
    expiry := time.Now().Add(24 * time.Hour)

    return token, &expiry, nil
}