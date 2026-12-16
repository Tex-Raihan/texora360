// Package ratelimit is a small in-memory sliding-window limiter.
//
// State lives in this process only: with several backend instances each keeps
// its own counts, so the effective limit is (instances x limit), and a
// restart forgets everything. That is fine for the abuse it targets here
// (mailbox flooding, code guessing — the latter is also capped per code in
// the database), but a multi-instance deployment should put a shared limiter
// (Redis, or the reverse proxy) in front as well.
package ratelimit

import (
	"sync"
	"time"
)

// Limiter allows at most limit events per key in any window-long span.
type Limiter struct {
	limit  int
	window time.Duration
	now    func() time.Time

	mu        sync.Mutex
	hits      map[string][]time.Time
	lastSweep time.Time
}

// New returns a Limiter allowing limit events per key per window.
func New(limit int, window time.Duration) *Limiter {
	return NewWithClock(limit, window, time.Now)
}

// NewWithClock is New with an injectable clock, for tests.
func NewWithClock(limit int, window time.Duration, now func() time.Time) *Limiter {
	return &Limiter{limit: limit, window: window, now: now, hits: map[string][]time.Time{}}
}

// Allow records an event for key and reports whether it is within the limit.
// When it is not, nothing is recorded and retryAfter says how long until the
// oldest counted event leaves the window.
func (l *Limiter) Allow(key string) (allowed bool, retryAfter time.Duration) {
	now := l.now()
	cutoff := now.Add(-l.window)

	l.mu.Lock()
	defer l.mu.Unlock()
	l.sweep(now, cutoff)

	recent := l.hits[key][:0:0]
	for _, t := range l.hits[key] {
		if t.After(cutoff) {
			recent = append(recent, t)
		}
	}
	if len(recent) >= l.limit {
		l.hits[key] = recent
		return false, recent[0].Add(l.window).Sub(now)
	}
	l.hits[key] = append(recent, now)
	return true, 0
}

// sweep drops keys with no events left in the window, at most once a window,
// so a stream of distinct keys (spoofed IPs, random emails) cannot grow the
// map without bound.
func (l *Limiter) sweep(now, cutoff time.Time) {
	if now.Sub(l.lastSweep) < l.window {
		return
	}
	l.lastSweep = now
	for key, times := range l.hits {
		if len(times) == 0 || !times[len(times)-1].After(cutoff) {
			delete(l.hits, key)
		}
	}
}
