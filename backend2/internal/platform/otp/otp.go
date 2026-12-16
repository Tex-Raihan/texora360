// Package otp issues and verifies six-digit email one-time codes.
//
// Design, in the order the guarantees are needed:
//
//   - Codes come from crypto/rand and only an HMAC-SHA256 of the code (keyed
//     with a secret that is separate from the JWT secret, and bound to the
//     email) is stored. A six-digit code is only 10^6 values, so an unkeyed
//     hash would fall to a dictionary in milliseconds if the table leaked.
//   - A code lives for TTL (5 minutes) and can be guessed at MaxAttempts
//     (5) times. An attempt is reserved with one conditional UPDATE *before*
//     the code is compared, so parallel guesses cannot exceed the cap.
//   - A code is consumed by one conditional UPDATE (consumed_at IS NULL), so
//     however many requests race, exactly one wins.
//   - At most one unconsumed code exists per email (partial unique index);
//     issuing a new one invalidates the old one, and a resend cooldown stops
//     a mailbox being flooded.
//
// The package knows nothing about HTTP, users or SMTP.
package otp

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"math/big"
	"net/mail"
	"strings"
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

const (
	// CodeLength is the number of digits in a code.
	CodeLength = 6
	// MinSecretLength is the shortest HMAC secret New accepts, in bytes.
	MinSecretLength = 32

	DefaultTTL            = 5 * time.Minute
	DefaultMaxAttempts    = 5
	DefaultResendCooldown = time.Minute

	// maxEmailLength is the longest valid address (RFC 5321).
	maxEmailLength = 254

	// staleAfter is how long after expiry a row is kept before Issue sweeps it.
	staleAfter = 24 * time.Hour
)

var (
	// ErrInvalidEmail: the address is not a single, plain email address.
	ErrInvalidEmail = errors.New("otp: invalid email address")
	// ErrCooldown: a code was issued too recently to issue another.
	ErrCooldown = errors.New("otp: resend too soon")
	// ErrInvalid: no live code matches — wrong code, no code, already used.
	// Deliberately one error for all of those.
	ErrInvalid = errors.New("otp: invalid code")
	// ErrExpired: the code's time is up.
	ErrExpired = errors.New("otp: code expired")
	// ErrTooManyAttempts: the code used up its guesses and is dead.
	ErrTooManyAttempts = errors.New("otp: too many attempts")
)

// Config configures a Service. Zero values take the defaults above.
type Config struct {
	// Secret keys the code hash. Required, at least MinSecretLength bytes,
	// and it must not be the JWT signing secret.
	Secret         []byte
	TTL            time.Duration
	MaxAttempts    int
	ResendCooldown time.Duration
}

// Option customises a Service; the exported ones exist for tests.
type Option func(*Service)

// WithClock replaces time.Now.
func WithClock(now func() time.Time) Option { return func(s *Service) { s.now = now } }

// WithGenerator replaces the random code generator.
func WithGenerator(generate func() (string, error)) Option {
	return func(s *Service) { s.generate = generate }
}

// Service issues and verifies codes against the email_otps table.
type Service struct {
	db       *gorm.DB
	cfg      Config
	now      func() time.Time
	generate func() (string, error)
}

// New builds a Service. It fails, rather than running with a weak key, when
// the secret is missing or short.
func New(db *gorm.DB, cfg Config, opts ...Option) (*Service, error) {
	if len(cfg.Secret) < MinSecretLength {
		return nil, fmt.Errorf("otp: secret must be at least %d bytes", MinSecretLength)
	}
	if cfg.TTL <= 0 {
		cfg.TTL = DefaultTTL
	}
	if cfg.MaxAttempts <= 0 {
		cfg.MaxAttempts = DefaultMaxAttempts
	}
	if cfg.ResendCooldown <= 0 {
		cfg.ResendCooldown = DefaultResendCooldown
	}
	s := &Service{db: db, cfg: cfg, now: time.Now, generate: GenerateCode}
	for _, opt := range opts {
		opt(s)
	}
	return s, nil
}

// TTL is how long an issued code stays valid.
func (s *Service) TTL() time.Duration { return s.cfg.TTL }

// NormalizeEmail trims and lowercases email and checks it is one plain
// address (no display name, no list). Every email the package stores or
// compares goes through it, so "A@x.com" and "a@x.com " are one account.
func NormalizeEmail(email string) (string, error) {
	email = strings.ToLower(strings.TrimSpace(email))
	if email == "" || len(email) > maxEmailLength {
		return "", ErrInvalidEmail
	}
	addr, err := mail.ParseAddress(email)
	if err != nil || addr.Address != email {
		return "", ErrInvalidEmail
	}
	return email, nil
}

// GenerateCode returns a uniformly random six-digit code, leading zeros kept.
func GenerateCode() (string, error) {
	n, err := rand.Int(rand.Reader, big.NewInt(1_000_000))
	if err != nil {
		return "", err
	}
	return fmt.Sprintf("%0*d", CodeLength, n.Int64()), nil
}

// hash is the HMAC-SHA256 of the code, bound to the email so a hash cannot be
// replayed against another account's row.
func (s *Service) hash(email, code string) string {
	mac := hmac.New(sha256.New, s.cfg.Secret)
	mac.Write([]byte(email))
	mac.Write([]byte{0})
	mac.Write([]byte(code))
	return hex.EncodeToString(mac.Sum(nil))
}

// Issue creates a fresh code for email (already normalized) and returns it
// for the caller to deliver; the plaintext is never stored. Any earlier
// unconsumed code is invalidated. Returns ErrCooldown when the last code for
// this email was issued less than ResendCooldown ago.
func (s *Service) Issue(ctx context.Context, email string) (string, error) {
	now := s.now()
	var code string
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		// Housekeeping: nothing reads rows this old.
		if err := tx.Where("expires_at < ?", now.Add(-staleAfter)).Delete(&models.EmailOTP{}).Error; err != nil {
			return err
		}

		var last models.EmailOTP
		err := tx.Where("email = ?", email).Order("created_at DESC").Limit(1).Take(&last).Error
		switch {
		case err == nil:
			if now.Sub(last.CreatedAt) < s.cfg.ResendCooldown {
				return ErrCooldown
			}
		case !errors.Is(err, gorm.ErrRecordNotFound):
			return err
		}

		if err := tx.Where("email = ? AND consumed_at IS NULL", email).Delete(&models.EmailOTP{}).Error; err != nil {
			return err
		}

		var genErr error
		if code, genErr = s.generate(); genErr != nil {
			return genErr
		}
		rec := models.EmailOTP{
			Email:     email,
			CodeHash:  s.hash(email, code),
			ExpiresAt: now.Add(s.cfg.TTL),
			CreatedAt: now,
		}
		if err := tx.Create(&rec).Error; err != nil {
			// A parallel Issue won the partial unique index: same as being
			// too soon.
			if errors.Is(err, gorm.ErrDuplicatedKey) {
				return ErrCooldown
			}
			return err
		}
		return nil
	})
	if err != nil {
		return "", err
	}
	return code, nil
}

// Invalidate drops email's unconsumed code, e.g. when it could not be
// delivered. The resend cooldown is cleared with it, so the user can retry.
func (s *Service) Invalidate(ctx context.Context, email string) error {
	return s.db.WithContext(ctx).
		Where("email = ? AND consumed_at IS NULL", email).
		Delete(&models.EmailOTP{}).Error
}

// Verify checks code for email (already normalized) and consumes it.
//
// onVerified, if set, runs in the same transaction as the consumption: when
// it returns an error the code is NOT consumed, so "mark the account
// verified" and "burn the code" commit or roll back together.
//
// Errors: ErrInvalid, ErrExpired, ErrTooManyAttempts, or a database error.
func (s *Service) Verify(ctx context.Context, email, code string, onVerified func(tx *gorm.DB) error) error {
	now := s.now()
	db := s.db.WithContext(ctx)

	var rec models.EmailOTP
	err := db.Where("email = ? AND consumed_at IS NULL", email).Order("id DESC").Limit(1).Take(&rec).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return ErrInvalid
	}
	if err != nil {
		return err
	}

	// Reserve an attempt before looking at the code. Doing it first, in one
	// atomic statement, is what stops N parallel guesses from each being
	// compared against attempts=0.
	res := db.Model(&models.EmailOTP{}).
		Where("id = ? AND consumed_at IS NULL AND attempts < ? AND expires_at > ?", rec.ID, s.cfg.MaxAttempts, now).
		UpdateColumn("attempts", gorm.Expr("attempts + 1"))
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected == 0 {
		return s.classifyRefused(db, rec, now)
	}

	if !hmac.Equal([]byte(s.hash(email, code)), []byte(rec.CodeHash)) {
		if rec.Attempts+1 >= s.cfg.MaxAttempts {
			return ErrTooManyAttempts
		}
		return ErrInvalid
	}

	return db.Transaction(func(tx *gorm.DB) error {
		res := tx.Model(&models.EmailOTP{}).
			Where("id = ? AND consumed_at IS NULL", rec.ID).
			UpdateColumn("consumed_at", now)
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 { // another request consumed it first
			return ErrInvalid
		}
		if onVerified != nil {
			return onVerified(tx)
		}
		return nil
	})
}

// classifyRefused explains why the attempt could not be reserved.
func (s *Service) classifyRefused(db *gorm.DB, rec models.EmailOTP, now time.Time) error {
	if !now.Before(rec.ExpiresAt) {
		return ErrExpired
	}
	var current models.EmailOTP
	if err := db.Where("id = ?", rec.ID).Take(&current).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return ErrInvalid
		}
		return err
	}
	if current.ConsumedAt != nil {
		return ErrInvalid
	}
	return ErrTooManyAttempts
}
