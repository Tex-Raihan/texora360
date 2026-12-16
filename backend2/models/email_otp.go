package models

import "time"

// EmailOTP is one issued email one-time code (internal/platform/otp,
// controllers/otp_controller.go). Only a keyed hash of the code is stored —
// never the code itself.
//
// At most one unconsumed row exists per email (ux_email_otps_active): issuing
// a new code deletes the previous unconsumed one, so an old code stops
// working the moment a newer one is sent. A consumed row is kept until it
// ages out, so the resend cooldown still sees it.
//
// The table is created by migration 0044; the tags below mirror it so tests
// (which AutoMigrate) get the same indexes.
type EmailOTP struct {
	ID uint `gorm:"primaryKey"`

	// Email is stored normalized (trimmed, lowercased) — see otp.NormalizeEmail.
	Email string `gorm:"size:254;not null;index:idx_email_otps_email_created,priority:1;uniqueIndex:ux_email_otps_active,where:consumed_at IS NULL"`

	// CodeHash is the hex HMAC-SHA256 of the code, bound to Email.
	CodeHash string `gorm:"size:64;not null"`

	ExpiresAt time.Time `gorm:"not null;index:idx_email_otps_expires_at"`

	// Attempts counts guesses made against this code, including the correct
	// one: an attempt is reserved before the code is compared.
	Attempts int `gorm:"not null;default:0"`

	// ConsumedAt is set exactly once, by the verification that succeeded.
	ConsumedAt *time.Time

	CreatedAt time.Time `gorm:"not null;index:idx_email_otps_email_created,priority:2"`
}

func (EmailOTP) TableName() string { return "email_otps" }
