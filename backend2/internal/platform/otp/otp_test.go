package otp_test

import (
	"context"
	"regexp"
	"sync"
	"testing"
	"time"

	"github.com/stretchr/testify/require"
	"gorm.io/gorm"

	"backend2/internal/platform/otp"
	"backend2/internal/platform/testutil"
	"backend2/models"
)

const testEmail = "user@example.com"

var testSecret = []byte("0123456789abcdef0123456789abcdef-test")

// fakeClock is a settable clock.
type fakeClock struct {
	mu  sync.Mutex
	now time.Time
}

func (c *fakeClock) Now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.now
}

func (c *fakeClock) Advance(d time.Duration) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.now = c.now.Add(d)
}

func newService(t *testing.T, opts ...otp.Option) (*otp.Service, *gorm.DB, *fakeClock) {
	t.Helper()
	db := testutil.SetupDB(t, &models.EmailOTP{})
	// One connection serializes the racing statements of the concurrency test;
	// the atomicity under test is the conditional UPDATE, which Postgres
	// provides per statement.
	sqlDB, err := db.DB()
	require.NoError(t, err)
	sqlDB.SetMaxOpenConns(1)

	clock := &fakeClock{now: time.Date(2026, 1, 2, 3, 4, 5, 0, time.UTC)}
	svc, err := otp.New(db, otp.Config{Secret: testSecret}, append([]otp.Option{otp.WithClock(clock.Now)}, opts...)...)
	require.NoError(t, err)
	return svc, db, clock
}

func TestNew_RejectsShortSecret(t *testing.T) {
	_, err := otp.New(nil, otp.Config{Secret: []byte("too short")})
	require.Error(t, err)
	_, err = otp.New(nil, otp.Config{})
	require.Error(t, err)
}

func TestGenerateCode_SixDigitsIncludingLeadingZeros(t *testing.T) {
	digits := regexp.MustCompile(`^[0-9]{6}$`)
	for i := 0; i < 200; i++ {
		code, err := otp.GenerateCode()
		require.NoError(t, err)
		require.Regexp(t, digits, code)
	}
}

func TestNormalizeEmail(t *testing.T) {
	got, err := otp.NormalizeEmail("  User@Example.COM \n")
	require.NoError(t, err)
	require.Equal(t, "user@example.com", got)

	for _, bad := range []string{"", "   ", "not-an-email", "a@b.com, c@d.com", "Name <a@b.com>", "a@"} {
		_, err := otp.NormalizeEmail(bad)
		require.ErrorIs(t, err, otp.ErrInvalidEmail, bad)
	}
}

func TestIssue_StoresOnlyAKeyedHashWithFiveMinuteExpiry(t *testing.T) {
	svc, db, clock := newService(t)

	code, err := svc.Issue(context.Background(), testEmail)
	require.NoError(t, err)
	require.Regexp(t, `^[0-9]{6}$`, code)

	var rec models.EmailOTP
	require.NoError(t, db.Where("email = ?", testEmail).Take(&rec).Error)
	require.NotEqual(t, code, rec.CodeHash, "the plaintext code must not be stored")
	require.Len(t, rec.CodeHash, 64)
	require.Equal(t, clock.Now().Add(5*time.Minute), rec.ExpiresAt)
	require.Zero(t, rec.Attempts)
	require.Nil(t, rec.ConsumedAt)
}

func TestIssue_HashDependsOnSecretAndEmail(t *testing.T) {
	fixed := func() (string, error) { return "123456", nil }
	a, dbA, _ := newService(t, otp.WithGenerator(fixed))
	_, err := a.Issue(context.Background(), "a@example.com")
	require.NoError(t, err)
	_, err = a.Issue(context.Background(), "b@example.com")
	require.NoError(t, err)

	var recA, recB models.EmailOTP
	require.NoError(t, dbA.Where("email = ?", "a@example.com").Take(&recA).Error)
	require.NoError(t, dbA.Where("email = ?", "b@example.com").Take(&recB).Error)
	require.NotEqual(t, recA.CodeHash, recB.CodeHash, "same code, different email, must hash differently")

	dbOther := testutil.SetupDB(t, &models.EmailOTP{})
	svc2, err := otp.New(dbOther, otp.Config{Secret: []byte("another-secret-another-secret-another")},
		otp.WithGenerator(fixed))
	require.NoError(t, err)
	_, err = svc2.Issue(context.Background(), "a@example.com")
	require.NoError(t, err)
	var recOther models.EmailOTP
	require.NoError(t, dbOther.Where("email = ?", "a@example.com").Take(&recOther).Error)
	require.NotEqual(t, recA.CodeHash, recOther.CodeHash, "same code and email, different secret, must hash differently")
}

func TestVerify_SucceedsOnceThenCodeIsDead(t *testing.T) {
	svc, db, _ := newService(t)
	ctx := context.Background()
	code, err := svc.Issue(ctx, testEmail)
	require.NoError(t, err)

	require.NoError(t, svc.Verify(ctx, testEmail, code, nil))

	var rec models.EmailOTP
	require.NoError(t, db.Where("email = ?", testEmail).Take(&rec).Error)
	require.NotNil(t, rec.ConsumedAt)

	// Reuse of a consumed code.
	require.ErrorIs(t, svc.Verify(ctx, testEmail, code, nil), otp.ErrInvalid)
}

func TestVerify_WrongCodeAndUnknownEmailAreIndistinguishable(t *testing.T) {
	svc, _, _ := newService(t)
	ctx := context.Background()
	code, err := svc.Issue(ctx, testEmail)
	require.NoError(t, err)

	wrong := "000000"
	if code == wrong {
		wrong = "000001"
	}
	require.ErrorIs(t, svc.Verify(ctx, testEmail, wrong, nil), otp.ErrInvalid)
	require.ErrorIs(t, svc.Verify(ctx, "nobody@example.com", wrong, nil), otp.ErrInvalid)

	// The real code still works after one wrong guess.
	require.NoError(t, svc.Verify(ctx, testEmail, code, nil))
}

func TestVerify_ExpiredCode(t *testing.T) {
	svc, _, clock := newService(t)
	ctx := context.Background()
	code, err := svc.Issue(ctx, testEmail)
	require.NoError(t, err)

	// Just inside the window a wrong guess is "invalid", not "expired".
	clock.Advance(4*time.Minute + 59*time.Second)
	wrong := "000000"
	if code == wrong {
		wrong = "000001"
	}
	require.ErrorIs(t, svc.Verify(ctx, testEmail, wrong, nil), otp.ErrInvalid)

	clock.Advance(2 * time.Second)
	require.ErrorIs(t, svc.Verify(ctx, testEmail, code, nil), otp.ErrExpired)
}

func TestVerify_FiveWrongAttemptsKillTheCode(t *testing.T) {
	svc, _, _ := newService(t)
	ctx := context.Background()
	code, err := svc.Issue(ctx, testEmail)
	require.NoError(t, err)
	wrong := "000000"
	if code == wrong {
		wrong = "000001"
	}

	for i := 1; i <= 4; i++ {
		require.ErrorIs(t, svc.Verify(ctx, testEmail, wrong, nil), otp.ErrInvalid, "attempt %d", i)
	}
	require.ErrorIs(t, svc.Verify(ctx, testEmail, wrong, nil), otp.ErrTooManyAttempts, "fifth wrong attempt")

	// The correct code is refused too: the code is dead, not just counted.
	require.ErrorIs(t, svc.Verify(ctx, testEmail, code, nil), otp.ErrTooManyAttempts)
}

func TestVerify_ConcurrentAttemptsConsumeExactlyOnce(t *testing.T) {
	svc, _, _ := newService(t)
	ctx := context.Background()
	code, err := svc.Issue(ctx, testEmail)
	require.NoError(t, err)

	const racers = 12
	var wg sync.WaitGroup
	results := make(chan error, racers)
	var consumed sync.Mutex
	onVerifiedCalls := 0
	for i := 0; i < racers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			results <- svc.Verify(ctx, testEmail, code, func(*gorm.DB) error {
				consumed.Lock()
				onVerifiedCalls++
				consumed.Unlock()
				return nil
			})
		}()
	}
	wg.Wait()
	close(results)

	successes := 0
	for err := range results {
		if err == nil {
			successes++
		} else {
			require.ErrorIs(t, err, otp.ErrInvalid)
		}
	}
	require.Equal(t, 1, successes, "exactly one concurrent verification may succeed")
	require.Equal(t, 1, onVerifiedCalls)
}

func TestVerify_FailedCallbackDoesNotBurnTheCode(t *testing.T) {
	svc, _, _ := newService(t)
	ctx := context.Background()
	code, err := svc.Issue(ctx, testEmail)
	require.NoError(t, err)

	boom := context.DeadlineExceeded
	require.ErrorIs(t, svc.Verify(ctx, testEmail, code, func(*gorm.DB) error { return boom }), boom)

	// Rolled back: the code is still usable.
	require.NoError(t, svc.Verify(ctx, testEmail, code, nil))
}

func TestIssue_CooldownThenNewCodeInvalidatesTheOldOne(t *testing.T) {
	codes := []string{"111111", "222222"}
	next := 0
	svc, _, clock := newService(t, otp.WithGenerator(func() (string, error) {
		code := codes[next]
		next++
		return code, nil
	}))
	ctx := context.Background()

	first, err := svc.Issue(ctx, testEmail)
	require.NoError(t, err)

	_, err = svc.Issue(ctx, testEmail)
	require.ErrorIs(t, err, otp.ErrCooldown)

	clock.Advance(61 * time.Second)
	second, err := svc.Issue(ctx, testEmail)
	require.NoError(t, err)
	require.NotEqual(t, first, second)

	require.ErrorIs(t, svc.Verify(ctx, testEmail, first, nil), otp.ErrInvalid, "the older code must stop working")
	require.NoError(t, svc.Verify(ctx, testEmail, second, nil))
}

func TestInvalidate_DropsTheCodeAndClearsTheCooldown(t *testing.T) {
	svc, _, _ := newService(t)
	ctx := context.Background()
	code, err := svc.Issue(ctx, testEmail)
	require.NoError(t, err)

	require.NoError(t, svc.Invalidate(ctx, testEmail))
	require.ErrorIs(t, svc.Verify(ctx, testEmail, code, nil), otp.ErrInvalid)

	_, err = svc.Issue(ctx, testEmail)
	require.NoError(t, err, "a code that was never delivered must not block a retry")
}

func TestIssue_SweepsStaleRowsOfOtherEmails(t *testing.T) {
	svc, db, clock := newService(t)
	ctx := context.Background()
	_, err := svc.Issue(ctx, "old@example.com")
	require.NoError(t, err)

	clock.Advance(25 * time.Hour)
	_, err = svc.Issue(ctx, testEmail)
	require.NoError(t, err)

	var count int64
	require.NoError(t, db.Model(&models.EmailOTP{}).Where("email = ?", "old@example.com").Count(&count).Error)
	require.Zero(t, count)
}

func TestDatabaseFailureIsReportedNotSwallowed(t *testing.T) {
	svc, db, _ := newService(t)
	sqlDB, err := db.DB()
	require.NoError(t, err)
	require.NoError(t, sqlDB.Close())

	_, err = svc.Issue(context.Background(), testEmail)
	require.Error(t, err)
	require.NotErrorIs(t, err, otp.ErrCooldown)

	err = svc.Verify(context.Background(), testEmail, "123456", nil)
	require.Error(t, err)
	require.NotErrorIs(t, err, otp.ErrInvalid)
}
