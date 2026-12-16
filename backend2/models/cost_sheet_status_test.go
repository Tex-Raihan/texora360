package models

import (
	"testing"

	"backend2/internal/platform/dbmodel"
)

func statusOf(s string) dbmodel.Status { return dbmodel.Status(s) }

// The approval chain is generated from CostSheetApprovalStages (see
// buildCostSheetTransitions), so these walk the generated table rather than
// re-listing it: the thing worth protecting is that each stage sends a
// sheet back to itself and never to an earlier one.

func allowed(from, to string) bool {
	for _, next := range costSheetTransitions[statusOf(from)] {
		if string(next) == to {
			return true
		}
	}
	return false
}

func TestCostSheetFlowForwards(t *testing.T) {
	for _, tc := range []struct{ from, to string }{
		{CostSheetStatusCreated, CostSheetStatusIeReview},
		{CostSheetStatusIeReview, CostSheetStatusAuditReview},
		{CostSheetStatusAuditReview, CostSheetStatusCeoReview},
		{CostSheetStatusCeoReview, CostSheetStatusCeoApproved},
	} {
		if !allowed(tc.from, tc.to) {
			t.Errorf("%s -> %s must be allowed", tc.from, tc.to)
		}
	}
	if len(costSheetTransitions[statusOf(CostSheetStatusCeoApproved)]) != 0 {
		t.Error("400_cs_ceo_approved must be terminal")
	}
}

// Every stage reviews its own resend code.
var resendReviewer = map[string]string{"ie": "ie", "audit": "audit", "ceo": "ceo"}

// A send-back goes to exactly one resend code, and that code is reviewed by
// the stage resendReviewer names — never by an earlier stage than that.
func TestCostSheetSendBackResendIsReviewed(t *testing.T) {
	for _, stage := range CostSheetApprovalStages {
		next := costSheetTransitions[statusOf(stage.SentBack)]
		if len(next) != 1 || string(next[0]) != stage.Resend {
			t.Errorf("%s (%s send-back) must lead only to %s, got %v",
				stage.SentBack, stage.Role, stage.Resend, next)
		}
		want := resendReviewer[stage.Role]
		if got := CostSheetStageAwaitingReview(stage.Resend); got == nil || got.Role != want {
			t.Errorf("%s must be reviewed by %s, got %v", stage.Resend, want, got)
		}
		// Sent back means the merchant can edit again; under review it cannot.
		if !IsCostSheetEditableStatus(stage.SentBack) {
			t.Errorf("%s must be editable", stage.SentBack)
		}
		for _, review := range stage.Review {
			if IsCostSheetEditableStatus(review) {
				t.Errorf("%s is with %s, so it must be locked", review, stage.Role)
			}
		}
	}
}

// Each stage's Review is what puts a sheet on that role's cost sheet list,
// so it holds exactly the flow codes — IE's list is 101 and 150, not the
// legacy 125 it can still act on when one is opened directly.
func TestCostSheetStageReviewHoldsOnlyFlowStatuses(t *testing.T) {
	want := map[string][]string{
		"ie":    {CostSheetStatusIeReview, CostSheetStatusIeResend},
		"audit": {CostSheetStatusAuditReview, CostSheetStatusAuditResend},
		"ceo":   {CostSheetStatusCeoReview, CostSheetStatusCeoResend},
	}
	for _, stage := range CostSheetApprovalStages {
		expected := want[stage.Role]
		if len(stage.Review) != len(expected) {
			t.Errorf("%s reviews %v on its list, want %v", stage.Role, stage.Review, expected)
			continue
		}
		for i, status := range expected {
			if stage.Review[i] != status {
				t.Errorf("%s list status %d is %q, want %q", stage.Role, i, stage.Review[i], status)
			}
		}
		// A legacy status is still actionable, just not listed.
		for _, legacy := range stage.LegacyReview {
			if got := CostSheetStageAwaitingReview(legacy); got == nil || got.Role != stage.Role {
				t.Errorf("%s must still be able to act on %q", stage.Role, legacy)
			}
			if !allowed(legacy, stage.Approve) || !allowed(legacy, stage.SentBack) {
				t.Errorf("%q must still allow %s to approve or send back", legacy, stage.Role)
			}
		}
	}
}

// A CEO send-back is resubmitted to 350 and reviewed directly by the CEO.
func TestCostSheetCeoSendBackReturnsDirectlyToCeo(t *testing.T) {
	if !allowed(CostSheetStatusCeoSentBack, CostSheetStatusCeoResend) {
		t.Errorf("%s must resubmit to %s", CostSheetStatusCeoSentBack, CostSheetStatusCeoResend)
	}
	stage := CostSheetStageAwaitingReview(CostSheetStatusCeoResend)
	if stage == nil || stage.Role != "ceo" {
		t.Fatalf("%s must be reviewed by CEO, got %v", CostSheetStatusCeoResend, stage)
	}
	if !allowed(CostSheetStatusCeoResend, CostSheetStatusCeoApproved) {
		t.Errorf("CEO must be able to approve %s", CostSheetStatusCeoResend)
	}
	if !allowed(CostSheetStatusCeoResend, CostSheetStatusCeoSentBack) {
		t.Errorf("CEO must be able to send back %s again", CostSheetStatusCeoResend)
	}
	// It is still a merchant Submit target, so Submitdate is stamped.
	if !IsCostSheetMerchantSubmitStatus(CostSheetStatusCeoResend) {
		t.Errorf("%s must be a merchant submit status", CostSheetStatusCeoResend)
	}
	// And it is locked while it sits with the CEO.
	if IsCostSheetEditableStatus(CostSheetStatusCeoResend) {
		t.Errorf("%s is with CEO, so it must be locked", CostSheetStatusCeoResend)
	}
}

// An earlier stage's send-back must not be reachable from a later stage:
// Audit sending a sheet back must not put it in front of IE again.
func TestCostSheetSendBackNeverReentersEarlierStage(t *testing.T) {
	for i, stage := range CostSheetApprovalStages {
		for _, earlier := range CostSheetApprovalStages[:i] {
			for _, review := range stage.Review {
				if allowed(review, earlier.Resend) || allowed(review, earlier.Review[0]) {
					t.Errorf("%s (%s) must not go back to %s", review, stage.Role, earlier.Role)
				}
			}
		}
	}
}
