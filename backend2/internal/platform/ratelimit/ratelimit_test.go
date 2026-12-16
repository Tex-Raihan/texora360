package ratelimit_test

import (
	"fmt"
	"testing"
	"time"

	"github.com/stretchr/testify/require"

	"backend2/internal/platform/ratelimit"
)

func TestLimiter_AllowsUpToLimitThenBlocksUntilWindowPasses(t *testing.T) {
	now := time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)
	l := ratelimit.NewWithClock(3, time.Minute, func() time.Time { return now })

	for i := 0; i < 3; i++ {
		ok, _ := l.Allow("k")
		require.True(t, ok, "event %d", i)
		now = now.Add(10 * time.Second)
	}

	ok, retry := l.Allow("k")
	require.False(t, ok)
	require.Equal(t, 30*time.Second, retry, "the first event leaves the window 30s from now")

	now = now.Add(31 * time.Second)
	ok, _ = l.Allow("k")
	require.True(t, ok)
}

func TestLimiter_KeysAreIndependent(t *testing.T) {
	l := ratelimit.New(1, time.Hour)
	ok, _ := l.Allow("a")
	require.True(t, ok)
	ok, _ = l.Allow("a")
	require.False(t, ok)
	ok, _ = l.Allow("b")
	require.True(t, ok)
}

func TestLimiter_BlockedEventsAreNotRecorded(t *testing.T) {
	now := time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)
	l := ratelimit.NewWithClock(1, time.Minute, func() time.Time { return now })
	ok, _ := l.Allow("k")
	require.True(t, ok)

	// Hammering while blocked must not push the unblock time back.
	for i := 0; i < 20; i++ {
		now = now.Add(2 * time.Second)
		ok, _ = l.Allow("k")
		require.False(t, ok)
	}
	now = now.Add(21 * time.Second) // 61s after the one counted event
	ok, _ = l.Allow("k")
	require.True(t, ok)
}

func TestLimiter_ForgetsIdleKeys(t *testing.T) {
	now := time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC)
	l := ratelimit.NewWithClock(1, time.Minute, func() time.Time { return now })
	for i := 0; i < 100; i++ {
		l.Allow(fmt.Sprintf("ip-%d", i))
	}
	now = now.Add(2 * time.Minute)
	l.Allow("fresh") // triggers the sweep; must not panic or leak
	ok, _ := l.Allow("ip-0")
	require.True(t, ok)
}
