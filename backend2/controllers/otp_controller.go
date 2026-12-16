package controllers

import (
	"context"
	"errors"
	"log"
	"net/http"
	"regexp"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/internal/platform/otp"
	"backend2/internal/platform/ratelimit"
	"backend2/models"
	"backend2/utils"
)

// otp_controller.go: email one-time-code login.
//
//	POST /auth/request-otp {"email"}        -> 202, always the same body
//	POST /auth/verify-otp  {"email","otp"}  -> the /login response
//
// Policy: this signs in an EXISTING account whose owner can read its mailbox.
// It never creates accounts (Register / the supplier sign-up do that), and a
// successful code also marks the account's email verified. Anyone who can
// read the mailbox gets in without the password, which is the point of the
// feature, but it means the mailbox is as sensitive as the password.
//
// Account enumeration: request-otp answers 202 with the same body whether or
// not the account exists, and the limiters count either way. verify-otp
// answers the same "invalid code" for an unknown email and a wrong code.

var otpCodePattern = regexp.MustCompile(`^[0-9]{6}$`)

const (
	otpRequestIPLimit     = 10
	otpRequestIPWindow    = 10 * time.Minute
	otpRequestEmailLimit  = 5
	otpRequestEmailWindow = time.Hour
	otpVerifyIPLimit      = 30
	otpVerifyIPWindow     = 10 * time.Minute
	otpVerifyEmailLimit   = 10
	otpVerifyEmailWindow  = 10 * time.Minute

	otpRequestedMessage = "If an account exists for this email, a verification code has been sent"
)

// otpHandler is the wired-up OTP login; nil until InitOTP runs, in which case
// both endpoints answer 503 instead of running unkeyed.
var otpHandler *OTPHandler

// OTPHandler holds what the two endpoints need.
type OTPHandler struct {
	svc   *otp.Service
	send  func(to, code string, validFor time.Duration) error
	async func(func())

	requestIP    *ratelimit.Limiter
	requestEmail *ratelimit.Limiter
	// resendCooldown applies per email whether or not the account exists, so
	// a 429 does not reveal which emails are registered. The database also
	// enforces a cooldown, as a backstop across instances.
	resendCooldown *ratelimit.Limiter
	verifyIP       *ratelimit.Limiter
	verifyEmail    *ratelimit.Limiter
}

// OTPOption customises the handler; exported for tests.
type OTPOption func(*OTPHandler)

// WithOTPMailer replaces the SMTP sender.
func WithOTPMailer(send func(to, code string, validFor time.Duration) error) OTPOption {
	return func(h *OTPHandler) { h.send = send }
}

// WithOTPAsync replaces how the delivery runs (default: a goroutine).
func WithOTPAsync(run func(func())) OTPOption { return func(h *OTPHandler) { h.async = run } }

// InitOTP wires the OTP login. Called once at startup (main.go) with a
// service built from OTP_HMAC_SECRET.
func InitOTP(svc *otp.Service, resendCooldown time.Duration, opts ...OTPOption) {
	h := &OTPHandler{
		svc:            svc,
		send:           utils.SendLoginOtpEmail,
		async:          func(f func()) { go f() },
		requestIP:      ratelimit.New(otpRequestIPLimit, otpRequestIPWindow),
		requestEmail:   ratelimit.New(otpRequestEmailLimit, otpRequestEmailWindow),
		resendCooldown: ratelimit.New(1, resendCooldown),
		verifyIP:       ratelimit.New(otpVerifyIPLimit, otpVerifyIPWindow),
		verifyEmail:    ratelimit.New(otpVerifyEmailLimit, otpVerifyEmailWindow),
	}
	for _, opt := range opts {
		opt(h)
	}
	otpHandler = h
}

// tooManyOTPRequests answers 429 with Retry-After.
func tooManyOTPRequests(c *gin.Context, retryAfter time.Duration) {
	seconds := int(retryAfter.Seconds()) + 1
	c.Header("Retry-After", strconv.Itoa(seconds))
	httpx.Fail(c, http.StatusTooManyRequests, "rate_limited", "too many requests; try again later")
}

// otpHandlerOrFail returns the handler, or answers 503 when OTP login is not
// configured.
func otpHandlerOrFail(c *gin.Context) (*OTPHandler, bool) {
	if otpHandler == nil {
		httpx.Fail(c, http.StatusServiceUnavailable, "otp_unavailable", "email code sign-in is not available")
		return nil, false
	}
	return otpHandler, true
}

// RequestOTP handles POST /api/v0.1/auth/request-otp (public).
func RequestOTP(c *gin.Context) {
	h, ok := otpHandlerOrFail(c)
	if !ok {
		return
	}

	var req struct {
		Email string `json:"email"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "request body must be JSON")
		return
	}
	email, err := otp.NormalizeEmail(req.Email)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_email", "email must be a valid email address")
		return
	}

	if allowed, retry := h.requestIP.Allow(c.ClientIP()); !allowed {
		tooManyOTPRequests(c, retry)
		return
	}
	if allowed, retry := h.resendCooldown.Allow(email); !allowed {
		tooManyOTPRequests(c, retry)
		return
	}
	if allowed, retry := h.requestEmail.Allow(email); !allowed {
		tooManyOTPRequests(c, retry)
		return
	}

	// Count the account's existence only to decide whether to send; the
	// response below is the same either way.
	var user models.User
	err = config.DB.WithContext(c.Request.Context()).Select("id").Where("email = ?", email).Take(&user).Error
	switch {
	case errors.Is(err, gorm.ErrRecordNotFound):
		c.JSON(http.StatusAccepted, gin.H{"message": otpRequestedMessage})
		return
	case err != nil:
		log.Printf("otp: account lookup failed: %v", err)
		httpx.Fail(c, http.StatusServiceUnavailable, "service_unavailable", "could not process the request")
		return
	}

	code, err := h.svc.Issue(c.Request.Context(), email)
	switch {
	case errors.Is(err, otp.ErrCooldown):
		// The database cooldown fired (another instance sent one a moment
		// ago): nothing more to send, and still the same answer.
		c.JSON(http.StatusAccepted, gin.H{"message": otpRequestedMessage})
		return
	case err != nil:
		log.Printf("otp: issuing a code failed: %v", err)
		httpx.Fail(c, http.StatusServiceUnavailable, "service_unavailable", "could not process the request")
		return
	}

	// Delivery runs off the request path, so the response time does not tell
	// an existing account from an unknown one. If it fails the code is
	// invalidated: nobody holds it, and the user can ask again.
	validFor := h.svc.TTL()
	h.async(func() {
		if err := h.send(email, code, validFor); err != nil {
			log.Printf("otp: delivery to %s failed: %v", email, err)
			if invErr := h.svc.Invalidate(context.Background(), email); invErr != nil {
				log.Printf("otp: invalidating the undelivered code for %s failed: %v", email, invErr)
			}
		}
	})
	c.JSON(http.StatusAccepted, gin.H{"message": otpRequestedMessage})
}

// VerifyOTP handles POST /api/v0.1/auth/verify-otp (public). On success it
// answers exactly like /login, so the client stores the same tokens.
func VerifyOTP(c *gin.Context) {
	h, ok := otpHandlerOrFail(c)
	if !ok {
		return
	}

	var req struct {
		Email string `json:"email"`
		OTP   string `json:"otp"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "request body must be JSON")
		return
	}
	email, err := otp.NormalizeEmail(req.Email)
	if err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_email", "email must be a valid email address")
		return
	}
	if !otpCodePattern.MatchString(req.OTP) {
		httpx.Fail(c, http.StatusBadRequest, "invalid_code", "the code must be 6 digits")
		return
	}

	if allowed, retry := h.verifyIP.Allow(c.ClientIP()); !allowed {
		tooManyOTPRequests(c, retry)
		return
	}
	if allowed, retry := h.verifyEmail.Allow(email); !allowed {
		tooManyOTPRequests(c, retry)
		return
	}

	// The account is marked verified in the same transaction that consumes
	// the code, so a failure leaves the code usable instead of burnt.
	var user models.User
	err = h.svc.Verify(c.Request.Context(), email, req.OTP, func(tx *gorm.DB) error {
		if err := tx.Where("email = ?", email).Take(&user).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return otp.ErrInvalid
			}
			return err
		}
		now := time.Now()
		if err := tx.Model(&models.User{}).Where("id = ?", user.ID).UpdateColumns(map[string]any{
			"is_verified": true, "email_verified_at": now, "verification_code": "",
			"verification_attempts": 0,
		}).Error; err != nil {
			return err
		}
		user.IsVerified = true
		return nil
	})
	switch {
	case err == nil:
	case errors.Is(err, otp.ErrInvalid):
		httpx.Fail(c, http.StatusBadRequest, "invalid_code", "invalid or expired code")
		return
	case errors.Is(err, otp.ErrExpired):
		httpx.Fail(c, http.StatusBadRequest, "code_expired", "the code has expired; request a new one")
		return
	case errors.Is(err, otp.ErrTooManyAttempts):
		httpx.Fail(c, http.StatusTooManyRequests, "too_many_attempts", "too many wrong codes; request a new one")
		return
	default:
		log.Printf("otp: verification failed: %v", err)
		httpx.Fail(c, http.StatusServiceUnavailable, "service_unavailable", "could not process the request")
		return
	}

	// Only now — the code is consumed and the account update committed — is a
	// token issued.
	writeLoginResponse(c, user, "Login successful")
}
