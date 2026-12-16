package utils

import (
	"errors"
	"fmt"
	"net/textproto"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

func TestTemporarySMTPRejection(t *testing.T) {
	for _, tc := range []struct {
		err   error
		retry bool
	}{
		{&textproto.Error{Code: 432, Msg: "connection limit"}, true},
		{fmt.Errorf("dial: %w", &textproto.Error{Code: 421, Msg: "busy"}), true},
		{errors.New(`gomail: could not send email 1: 432 4.3.2 Concurrent connections limit exceeded`), true},
		{errors.New(`gomail: could not send email 1: 550 mailbox unavailable`), false},
		{errors.New("EOF"), false},
		{errors.New("invalid address"), false},
	} {
		if got := temporarySMTPRejection(tc.err); got != tc.retry {
			t.Errorf("%v: got %v, want %v", tc.err, got, tc.retry)
		}
	}
}

func TestSMTPDispatcherPacingAndRetry(t *testing.T) {
	now := time.Unix(0, 0)
	var sleeps []time.Duration
	d := smtpDispatcher{now: func() time.Time { return now }, sleep: func(delay time.Duration) { sleeps = append(sleeps, delay); now = now.Add(delay) }}
	calls := 0
	err := d.send("smtp.office365.com", func() error {
		calls++
		if calls == 1 {
			return &textproto.Error{Code: 432, Msg: "busy"}
		}
		return nil
	})
	if err != nil || calls != 2 {
		t.Fatalf("calls=%d err=%v", calls, err)
	}
	if err := d.send("smtp.office365.com", func() error { return nil }); err != nil {
		t.Fatal(err)
	}
	if len(sleeps) != 2 || sleeps[0] != 5*time.Second || sleeps[1] != 2100*time.Millisecond {
		t.Fatalf("unexpected sleeps: %v", sleeps)
	}
}

func TestSMTPDispatcherRetryExhaustion(t *testing.T) {
	for _, code := range []int{432, 550} {
		d := smtpDispatcher{now: time.Now, sleep: func(time.Duration) {}}
		calls := 0
		original := &textproto.Error{Code: code, Msg: "rejected"}
		err := d.send("smtp.example.com", func() error { calls++; return original })
		want := 1
		if code == 432 {
			want = 5
		}
		if calls != want || !errors.Is(err, original) {
			t.Fatalf("code=%d calls=%d err=%v", code, calls, err)
		}
	}
}

func TestSMTPDispatcherSerializesConcurrentSenders(t *testing.T) {
	d := smtpDispatcher{now: time.Now, sleep: time.Sleep}
	var active, maximum atomic.Int32
	var wg sync.WaitGroup
	for i := 0; i < 12; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if err := d.send("smtp.example.com", func() error {
				current := active.Add(1)
				for old := maximum.Load(); current > old; old = maximum.Load() {
					if maximum.CompareAndSwap(old, current) {
						break
					}
				}
				time.Sleep(time.Millisecond)
				active.Add(-1)
				return nil
			}); err != nil {
				t.Error(err)
			}
		}()
	}
	wg.Wait()
	if maximum.Load() != 1 {
		t.Fatalf("concurrent SMTP connections: %d", maximum.Load())
	}
}
