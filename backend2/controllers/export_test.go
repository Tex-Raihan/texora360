package controllers

import (
	"time"

	"backend2/utils"
)

// SetCapacityBoardNow pins GetCapacityBoard's clock for a test and returns
// a func restoring the real one.
func SetCapacityBoardNow(now time.Time) (restore func()) {
	prev := capacityBoardNow
	capacityBoardNow = func() time.Time { return now }
	return func() { capacityBoardNow = prev }
}

// SetBiddingNow pins the bidding clock (launch, pause/resume, price history
// and the details page's countdown and trend) for a test and returns a func
// restoring the real one.
func SetBiddingNow(now func() time.Time) (restore func()) {
	prev := biddingNow
	biddingNow = now
	return func() { biddingNow = prev }
}

// ResetOTP unwires the email OTP login, as at startup without
// OTP_HMAC_SECRET, and returns a func restoring what was wired.
func ResetOTP() (restore func()) {
	prev := otpHandler
	otpHandler = nil
	return func() { otpHandler = prev }
}

// StubSupplierOtpEmail replaces the supplier sign-up code email (SMTP) for a
// test and returns a func restoring the real one.
func StubSupplierOtpEmail(send func(email, code string, validFor time.Duration) error) (restore func()) {
	prev := sendSupplierOtpEmail
	sendSupplierOtpEmail = send
	return func() { sendSupplierOtpEmail = prev }
}

// SetSupplierOtp pins every supplier sign-up code to code for a test and
// returns a func restoring the random one.
func SetSupplierOtp(code string) (restore func()) {
	prev := newSupplierOtp
	newSupplierOtp = func() string { return code }
	return func() { newSupplierOtp = prev }
}

// StubSupplierInviteEmails replaces the supplier portal invite and the
// password reset emails (SMTP) for a test, and returns a func restoring the
// real ones. Each call gets the address and the link sent.
func StubSupplierInviteEmails(invite, reset func(email, link string)) (restore func()) {
	prevInvite, prevReset := sendSupplierInviteEmail, sendPasswordResetEmail
	sendSupplierInviteEmail = func(email, _ string, link string) error {
		invite(email, link)
		return nil
	}
	sendPasswordResetEmail = func(email, link string) { reset(email, link) }
	return func() { sendSupplierInviteEmail, sendPasswordResetEmail = prevInvite, prevReset }
}

// StubBidInvitationEmails replaces the bid invitation email (SMTP) for a
// test and returns a func restoring the real one. Each call gets the address
// and the invitation sent.
func StubBidInvitationEmails(send func(email string, inv utils.BidInvitation)) (restore func()) {
	prev := sendBidInvitationEmail
	sendBidInvitationEmail = func(email string, inv utils.BidInvitation) error {
		send(email, inv)
		return nil
	}
	return func() { sendBidInvitationEmail = prev }
}

// StubBidClosingReminderEmails replaces the bid closing reminder email
// (SMTP) for a test and returns a func restoring the real one. Each call
// gets the address and the reminder sent.
func StubBidClosingReminderEmails(send func(email string, inv utils.BidInvitation)) (restore func()) {
	prev := sendBidClosingReminderEmail
	sendBidClosingReminderEmail = func(email string, inv utils.BidInvitation) error {
		send(email, inv)
		return nil
	}
	return func() { sendBidClosingReminderEmail = prev }
}
