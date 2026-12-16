package models

import (
	"testing"
	"time"
)

// CeoSubmittedAt is the CEO list's Due Since start: set when a sheet arrives
// at the CEO, including merchant resubmissions, restarted by a send-back, and
// kept once approved.
func TestStampCeoSubmit(t *testing.T) {
	first := time.Date(2026, 11, 18, 9, 30, 0, 0, time.UTC)
	later := first.Add(72 * time.Hour)

	cs := &CostSheet{}
	cs.Status = CostSheetStatusAuditReview
	if StampCeoSubmit(cs, first) || cs.CeoSubmittedAt != "" {
		t.Fatalf("with Audit it must stay empty, got %q", cs.CeoSubmittedAt)
	}

	// Audit approves: the wait starts.
	cs.Status = CostSheetStatusCeoReview
	if !StampCeoSubmit(cs, first) || cs.CeoSubmittedAt != first.Format(time.RFC3339) {
		t.Fatalf("arriving at the CEO must stamp, got %q", cs.CeoSubmittedAt)
	}

	// A later save while still with the CEO does not move the date.
	if StampCeoSubmit(cs, later) || cs.CeoSubmittedAt != first.Format(time.RFC3339) {
		t.Fatalf("a re-save must keep the date, got %q", cs.CeoSubmittedAt)
	}

	// The CEO sends it back: cleared, the next arrival counts afresh.
	cs.Status = CostSheetStatusCeoSentBack
	if !StampCeoSubmit(cs, later) || cs.CeoSubmittedAt != "" {
		t.Fatalf("a send-back must clear, got %q", cs.CeoSubmittedAt)
	}
	cs.Status = CostSheetStatusCeoResend
	StampCeoSubmit(cs, later)
	if cs.CeoSubmittedAt != later.Format(time.RFC3339) {
		t.Fatalf("a merchant resubmission must stamp afresh, got %q", cs.CeoSubmittedAt)
	}

	// Approved: the date stays as a record.
	cs.Status = CostSheetStatusCeoApproved
	if StampCeoSubmit(cs, later.Add(time.Hour)) || cs.CeoSubmittedAt != later.Format(time.RFC3339) {
		t.Fatalf("approval must keep the date, got %q", cs.CeoSubmittedAt)
	}
}

// CeoApprovedAt / CeoApprovedBy are the Fabric Review's "Task created":
// stamped with ApprovedDate on the first CEO approval, never rewritten.
func TestStampCeoApprovalBy(t *testing.T) {
	at := time.Date(2026, 12, 1, 10, 15, 0, 0, time.UTC)

	cs := &CostSheet{}
	cs.Status = CostSheetStatusCeoReview
	if StampCeoApprovalBy(cs, "Karim", at) || cs.CeoApprovedAt != "" {
		t.Fatalf("before approval it must stay empty, got %q", cs.CeoApprovedAt)
	}

	cs.Status = CostSheetStatusCeoApproved
	if !StampCeoApprovalBy(cs, " Karim ", at) {
		t.Fatal("approval must stamp")
	}
	if cs.ApprovedDate != "2026-12-01" || cs.CeoApprovedAt != at.Format(time.RFC3339) || cs.CeoApprovedBy != "Karim" {
		t.Fatalf("got %q %q %q", cs.ApprovedDate, cs.CeoApprovedAt, cs.CeoApprovedBy)
	}

	// A later save of the approved sheet by someone else keeps the approver.
	if StampCeoApprovalBy(cs, "Sabbir", at.Add(time.Hour)) || cs.CeoApprovedBy != "Karim" {
		t.Fatalf("a re-save must keep the approver, got %q", cs.CeoApprovedBy)
	}
}
