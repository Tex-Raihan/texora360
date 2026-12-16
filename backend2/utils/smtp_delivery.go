package utils

import (
	"errors"
	"fmt"
	"log"
	"net/textproto"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Serialize SMTP connections across all email flows in this process. Multiple
// replicas using the same mailbox still need a shared queue or separate mailbox.
var smtpDelivery = smtpDispatcher{now: time.Now, sleep: time.Sleep}

type smtpDispatcher struct {
	mu          sync.Mutex
	nextAttempt time.Time
	now         func() time.Time
	sleep       func(time.Duration)
}

func (d *smtpDispatcher) send(host string, send func() error) error {
	d.mu.Lock()
	defer d.mu.Unlock()

	// Leave a small margin below Exchange Online's 30 messages/minute.
	var interval time.Duration
	if strings.EqualFold(strings.TrimSpace(host), "smtp.office365.com") ||
		strings.EqualFold(strings.TrimSpace(host), "smtp-mail.outlook.com") {
		interval = 2100 * time.Millisecond
	}
	const attempts = 5
	for attempt := 1; attempt <= attempts; attempt++ {
		if wait := d.nextAttempt.Sub(d.now()); wait > 0 {
			d.sleep(wait)
		}
		d.nextAttempt = d.now().Add(interval)
		err := send()
		if err == nil {
			return nil
		}
		if !temporarySMTPRejection(err) || attempt == attempts {
			return fmt.Errorf("SMTP delivery failed after %d attempt(s): %w", attempt, err)
		}
		delay := time.Duration(1<<uint(attempt-1)) * 5 * time.Second
		log.Printf("Temporary SMTP rejection; retrying in %s (attempt %d/%d): %v", delay, attempt+1, attempts, err)
		d.sleep(delay)
	}
	return nil
}

// Retry explicit 4xx rejections only. A network failure after DATA can mean
// the server accepted the message, so retrying ambiguous failures risks duplicates.
func temporarySMTPRejection(err error) bool {
	var smtpErr *textproto.Error
	if errors.As(err, &smtpErr) {
		return smtpErr.Code >= 400 && smtpErr.Code < 500
	}
	// gomail formats Send errors with %v, losing the original error type.
	message := strings.TrimPrefix(err.Error(), "gomail: could not send email 1: ")
	if len(message) < 4 || message[3] != ' ' {
		return false
	}
	code, parseErr := strconv.Atoi(message[:3])
	return parseErr == nil && code >= 400 && code < 500
}
