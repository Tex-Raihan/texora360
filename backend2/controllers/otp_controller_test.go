package controllers_test

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/controllers"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/authz"
	"backend2/internal/platform/otp"
	"backend2/internal/platform/testutil"
	"backend2/internal/rbac"
	"backend2/models"
)

const otpTestEmail = "alice@example.com"

type sentMail struct {
	to, code string
	validFor time.Duration
}

// otpEnv is the OTP endpoints plus a protected /me, over an in-memory
// database, with the SMTP sender replaced by a recorder.
type otpEnv struct {
	router *gin.Engine
	db     *gorm.DB
	issuer *authn.TokenIssuer
	clock  *otpClock

	mu       sync.Mutex
	mails    []sentMail
	sendErr  error
	user     models.User
	password string
}

type otpClock struct {
	mu  sync.Mutex
	now time.Time
}

func (c *otpClock) Now() time.Time { c.mu.Lock(); defer c.mu.Unlock(); return c.now }
func (c *otpClock) Advance(d time.Duration) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.now = c.now.Add(d)
}

func (e *otpEnv) mailer(to, code string, validFor time.Duration) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	if e.sendErr != nil {
		return e.sendErr
	}
	e.mails = append(e.mails, sentMail{to: to, code: code, validFor: validFor})
	return nil
}

func (e *otpEnv) sent() []sentMail {
	e.mu.Lock()
	defer e.mu.Unlock()
	return append([]sentMail(nil), e.mails...)
}

func (e *otpEnv) lastCode(t *testing.T) string {
	t.Helper()
	mails := e.sent()
	require.NotEmpty(t, mails, "an email should have been sent")
	return mails[len(mails)-1].code
}

func setupOTP(t *testing.T) *otpEnv {
	t.Helper()
	gin.SetMode(gin.TestMode)

	gdb := testutil.SetupDB(t, &models.User{}, &models.RefreshToken{}, &models.EmailOTP{},
		&rbac.Role{}, &rbac.Permission{}, &rbac.RolePermission{}, &rbac.Group{}, &rbac.GroupPermission{},
		&rbac.GroupMember{}, &rbac.ResourceGrant{}, &rbac.AccessAudit{}, &rbac.RolePermissionTemplate{})
	sqlDB, err := gdb.DB()
	require.NoError(t, err)
	sqlDB.SetMaxOpenConns(1)

	config.DB = gdb
	ctx := context.Background()
	require.NoError(t, rbac.Seed(ctx, gdb))
	require.NoError(t, rbac.InitCache(ctx, gdb))

	e := &otpEnv{
		db:       gdb,
		issuer:   authn.NewTokenIssuer("test-jwt-secret", time.Hour),
		clock:    &otpClock{now: time.Now()},
		password: "secret123",
	}
	controllers.InitAuth(e.issuer)

	svc, err := otp.New(gdb, otp.Config{Secret: []byte("otp-test-secret-otp-test-secret-0000")},
		otp.WithClock(e.clock.Now))
	require.NoError(t, err)
	controllers.InitOTP(svc, otp.DefaultResendCooldown,
		controllers.WithOTPMailer(e.mailer),
		controllers.WithOTPAsync(func(f func()) { f() }))
	// Unwire at the end so this test's handler never leaks into another one.
	t.Cleanup(func() { controllers.ResetOTP() })

	// An existing, not-yet-verified account (Register creates these).
	hash, err := authn.HashPassword(e.password)
	require.NoError(t, err)
	e.user = models.User{
		UserId: uuid.New(), Name: "Alice", Email: otpTestEmail, Role: "Merchandiser",
		Password: hash, IsVerified: false, BaseModel: models.BaseModel{Visibility: true},
	}
	require.NoError(t, gdb.Create(&e.user).Error)

	e.router = gin.New()
	e.router.POST("/auth/request-otp", controllers.RequestOTP)
	e.router.POST("/auth/verify-otp", controllers.VerifyOTP)
	protected := e.router.Group("")
	protected.Use(authz.AuthMiddleware(e.issuer))
	protected.GET("/me", controllers.GetCurrentUser)
	return e
}

func (e *otpEnv) post(path string, body any) *httptest.ResponseRecorder {
	b, _ := json.Marshal(body)
	req := httptest.NewRequest(http.MethodPost, path, bytes.NewReader(b))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	e.router.ServeHTTP(w, req)
	return w
}

func (e *otpEnv) request(email string) *httptest.ResponseRecorder {
	return e.post("/auth/request-otp", map[string]string{"email": email})
}

func (e *otpEnv) verify(email, code string) *httptest.ResponseRecorder {
	return e.post("/auth/verify-otp", map[string]string{"email": email, "otp": code})
}

func (e *otpEnv) me(bearer string) *httptest.ResponseRecorder {
	req := httptest.NewRequest(http.MethodGet, "/me", nil)
	if bearer != "" {
		req.Header.Set("Authorization", "Bearer "+bearer)
	}
	w := httptest.NewRecorder()
	e.router.ServeHTTP(w, req)
	return w
}

func errorCode(t *testing.T, w *httptest.ResponseRecorder) string {
	t.Helper()
	var body struct {
		Error struct {
			Code string `json:"code"`
		} `json:"error"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &body), w.Body.String())
	return body.Error.Code
}

func wrongCode(code string) string {
	if code == "000000" {
		return "000001"
	}
	return "000000"
}

func TestOTP_RequestSendsACodeByEmailWithoutExposingIt(t *testing.T) {
	e := setupOTP(t)

	w := e.request(otpTestEmail)
	require.Equal(t, http.StatusAccepted, w.Code, w.Body.String())

	mails := e.sent()
	require.Len(t, mails, 1)
	require.Equal(t, otpTestEmail, mails[0].to)
	require.Regexp(t, `^[0-9]{6}$`, mails[0].code)
	require.Equal(t, 5*time.Minute, mails[0].validFor)
	require.NotContains(t, w.Body.String(), mails[0].code, "the response must never carry the code")

	var stored models.EmailOTP
	require.NoError(t, e.db.Where("email = ?", otpTestEmail).Take(&stored).Error)
	require.NotEqual(t, mails[0].code, stored.CodeHash)
}

func TestOTP_RequestNormalizesTheEmail(t *testing.T) {
	e := setupOTP(t)
	require.Equal(t, http.StatusAccepted, e.request("  ALICE@Example.COM ").Code)

	mails := e.sent()
	require.Len(t, mails, 1)
	require.Equal(t, otpTestEmail, mails[0].to)

	// And the code verifies under any spelling of the address.
	require.Equal(t, http.StatusOK, e.verify("Alice@EXAMPLE.com", mails[0].code).Code)
}

func TestOTP_UnknownEmailGetsTheSameAnswerAndNoMail(t *testing.T) {
	e := setupOTP(t)

	known := e.request(otpTestEmail)
	unknown := e.request("nobody@example.com")

	require.Equal(t, known.Code, unknown.Code)
	require.Equal(t, known.Body.String(), unknown.Body.String(), "no account enumeration")
	require.Len(t, e.sent(), 1, "only the existing account is emailed")
}

func TestOTP_RejectsInvalidEmailAndBody(t *testing.T) {
	e := setupOTP(t)
	for _, bad := range []string{"", "not-an-email", "a@b.com, c@d.com"} {
		w := e.request(bad)
		require.Equal(t, http.StatusBadRequest, w.Code, bad)
		require.Equal(t, "invalid_email", errorCode(t, w))
	}
	req := httptest.NewRequest(http.MethodPost, "/auth/request-otp", strings.NewReader("{not json"))
	w := httptest.NewRecorder()
	e.router.ServeHTTP(w, req)
	require.Equal(t, http.StatusBadRequest, w.Code)
	require.Empty(t, e.sent())
}

func TestOTP_ResendIsThrottled(t *testing.T) {
	e := setupOTP(t)
	require.Equal(t, http.StatusAccepted, e.request(otpTestEmail).Code)

	w := e.request(otpTestEmail)
	require.Equal(t, http.StatusTooManyRequests, w.Code)
	require.Equal(t, "rate_limited", errorCode(t, w))
	require.NotEmpty(t, w.Header().Get("Retry-After"))
	require.Len(t, e.sent(), 1)

	// The throttle is the same for an address with no account.
	require.Equal(t, http.StatusAccepted, e.request("nobody@example.com").Code)
	require.Equal(t, http.StatusTooManyRequests, e.request("nobody@example.com").Code)
}

func TestOTP_RequestsArePerIPLimited(t *testing.T) {
	e := setupOTP(t)
	for i := 0; i < 10; i++ {
		require.Equal(t, http.StatusAccepted, e.request(fmt.Sprintf("user%d@example.com", i)).Code, "request %d", i)
	}
	w := e.request("user10@example.com")
	require.Equal(t, http.StatusTooManyRequests, w.Code)
	require.NotEmpty(t, w.Header().Get("Retry-After"))
}

func TestOTP_DeliveryFailureInvalidatesTheCode(t *testing.T) {
	e := setupOTP(t)
	e.sendErr = errors.New("smtp: auth failed")

	// The caller still gets the generic answer — delivery is off the request path.
	require.Equal(t, http.StatusAccepted, e.request(otpTestEmail).Code)

	var count int64
	require.NoError(t, e.db.Model(&models.EmailOTP{}).Where("email = ?", otpTestEmail).Count(&count).Error)
	require.Zero(t, count, "an undelivered code must not stay valid")
}

func TestOTP_VerifyIssuesATokenMarksTheEmailVerifiedAndTheTokenWorks(t *testing.T) {
	e := setupOTP(t)
	require.False(t, e.user.IsVerified)
	require.Equal(t, http.StatusAccepted, e.request(otpTestEmail).Code)

	w := e.verify(otpTestEmail, e.lastCode(t))
	require.Equal(t, http.StatusOK, w.Code, w.Body.String())

	var login struct {
		Token        string `json:"token"`
		RefreshToken string `json:"refreshToken"`
		Role         string `json:"role"`
	}
	require.NoError(t, json.Unmarshal(w.Body.Bytes(), &login))
	require.NotEmpty(t, login.Token)
	require.NotEmpty(t, login.RefreshToken)
	require.Equal(t, "Merchandiser", login.Role)

	var user models.User
	require.NoError(t, e.db.First(&user, e.user.ID).Error)
	require.True(t, user.IsVerified)
	require.NotNil(t, user.EmailVerifiedAt)

	// The token is accepted by the existing protected endpoint.
	require.Equal(t, http.StatusOK, e.me(login.Token).Code)
}

func TestOTP_VerifyWithTheWrongCode(t *testing.T) {
	e := setupOTP(t)
	require.Equal(t, http.StatusAccepted, e.request(otpTestEmail).Code)

	w := e.verify(otpTestEmail, wrongCode(e.lastCode(t)))
	require.Equal(t, http.StatusBadRequest, w.Code)
	require.Equal(t, "invalid_code", errorCode(t, w))
	require.NotContains(t, w.Body.String(), "token")

	var user models.User
	require.NoError(t, e.db.First(&user, e.user.ID).Error)
	require.False(t, user.IsVerified, "a wrong code must not verify the account")
}

func TestOTP_VerifyRejectsMalformedCodes(t *testing.T) {
	e := setupOTP(t)
	for _, bad := range []string{"", "12345", "1234567", "12345a", "١٢٣٤٥٦"} {
		w := e.verify(otpTestEmail, bad)
		require.Equal(t, http.StatusBadRequest, w.Code, bad)
		require.Equal(t, "invalid_code", errorCode(t, w))
	}
}

func TestOTP_UnknownEmailLooksLikeAWrongCode(t *testing.T) {
	e := setupOTP(t)
	w := e.verify("nobody@example.com", "123456")
	require.Equal(t, http.StatusBadRequest, w.Code)
	require.Equal(t, "invalid_code", errorCode(t, w))
}

func TestOTP_ExpiredCode(t *testing.T) {
	e := setupOTP(t)
	require.Equal(t, http.StatusAccepted, e.request(otpTestEmail).Code)
	code := e.lastCode(t)

	e.clock.Advance(5*time.Minute + time.Second)
	w := e.verify(otpTestEmail, code)
	require.Equal(t, http.StatusBadRequest, w.Code)
	require.Equal(t, "code_expired", errorCode(t, w))
}

func TestOTP_FiveWrongAttemptsLockTheCode(t *testing.T) {
	e := setupOTP(t)
	require.Equal(t, http.StatusAccepted, e.request(otpTestEmail).Code)
	code := e.lastCode(t)
	wrong := wrongCode(code)

	for i := 1; i <= 4; i++ {
		require.Equal(t, http.StatusBadRequest, e.verify(otpTestEmail, wrong).Code, "attempt %d", i)
	}
	w := e.verify(otpTestEmail, wrong)
	require.Equal(t, http.StatusTooManyRequests, w.Code)
	require.Equal(t, "too_many_attempts", errorCode(t, w))

	// Even the right code is refused now.
	w = e.verify(otpTestEmail, code)
	require.Equal(t, http.StatusTooManyRequests, w.Code)
	require.Equal(t, "too_many_attempts", errorCode(t, w))
}

func TestOTP_CodeCannotBeReusedAfterSuccess(t *testing.T) {
	e := setupOTP(t)
	require.Equal(t, http.StatusAccepted, e.request(otpTestEmail).Code)
	code := e.lastCode(t)

	require.Equal(t, http.StatusOK, e.verify(otpTestEmail, code).Code)
	w := e.verify(otpTestEmail, code)
	require.Equal(t, http.StatusBadRequest, w.Code)
	require.Equal(t, "invalid_code", errorCode(t, w))
}

func TestOTP_ConcurrentVerificationSucceedsExactlyOnce(t *testing.T) {
	e := setupOTP(t)
	require.Equal(t, http.StatusAccepted, e.request(otpTestEmail).Code)
	code := e.lastCode(t)

	const racers = 8
	var wg sync.WaitGroup
	statuses := make(chan int, racers)
	for i := 0; i < racers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			statuses <- e.verify(otpTestEmail, code).Code
		}()
	}
	wg.Wait()
	close(statuses)

	ok, rejected := 0, 0
	for status := range statuses {
		switch status {
		case http.StatusOK:
			ok++
		case http.StatusBadRequest:
			rejected++
		default:
			t.Fatalf("unexpected status %d", status)
		}
	}
	require.Equal(t, 1, ok, "one login per code")
	require.Equal(t, racers-1, rejected)
}

func TestOTP_VerifyIsRateLimitedPerIP(t *testing.T) {
	e := setupOTP(t)
	// Distinct emails dodge the per-email limit, so the per-IP one is what trips.
	var last *httptest.ResponseRecorder
	for i := 0; i < 31; i++ {
		last = e.verify(fmt.Sprintf("user%d@example.com", i), "123456")
	}
	require.Equal(t, http.StatusTooManyRequests, last.Code)
	require.Equal(t, "rate_limited", errorCode(t, last))
}

func TestOTP_InvalidAndExpiredJWTsAreRejected(t *testing.T) {
	e := setupOTP(t)

	require.Equal(t, http.StatusUnauthorized, e.me("").Code, "no token")
	require.Equal(t, http.StatusUnauthorized, e.me("not.a.jwt").Code, "garbage")

	claims := authn.IssueClaims{UserID: e.user.ID, UUID: e.user.UserId.String(), Role: "Merchandiser"}

	expired, err := authn.NewTokenIssuer("test-jwt-secret", -time.Hour).IssueAccessToken(claims)
	require.NoError(t, err)
	require.Equal(t, http.StatusUnauthorized, e.me(expired).Code, "expired token")

	forged, err := authn.NewTokenIssuer("some-other-secret", time.Hour).IssueAccessToken(claims)
	require.NoError(t, err)
	require.Equal(t, http.StatusUnauthorized, e.me(forged).Code, "token signed with another secret")

	valid, err := e.issuer.IssueAccessToken(claims)
	require.NoError(t, err)
	require.Equal(t, http.StatusOK, e.me(valid).Code)
}

func TestOTP_DatabaseFailureIs503NotAFalseSuccess(t *testing.T) {
	e := setupOTP(t)
	sqlDB, err := e.db.DB()
	require.NoError(t, err)
	require.NoError(t, sqlDB.Close())

	w := e.request(otpTestEmail)
	require.Equal(t, http.StatusServiceUnavailable, w.Code)
	require.Equal(t, "service_unavailable", errorCode(t, w))
	require.Empty(t, e.sent())

	w = e.verify(otpTestEmail, "123456")
	require.Equal(t, http.StatusServiceUnavailable, w.Code)
}

func TestOTP_DisabledWithoutSecretAnswers503(t *testing.T) {
	e := setupOTP(t)
	controllers.ResetOTP() // as at startup without OTP_HMAC_SECRET

	w := e.request(otpTestEmail)
	require.Equal(t, http.StatusServiceUnavailable, w.Code)
	require.Equal(t, "otp_unavailable", errorCode(t, w))
	require.Equal(t, http.StatusServiceUnavailable, e.verify(otpTestEmail, "123456").Code)
}
