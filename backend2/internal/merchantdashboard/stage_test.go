package merchantdashboard

import (
	"slices"
	"testing"

	"backend2/models"
)

func TestCostSheetStage(t *testing.T) {
	cases := []struct {
		status, stage, by string
	}{
		{"", StageDraft, ""},
		{"something_unknown", StageDraft, ""},
		{models.CostSheetStatusCreated, StageDraft, ""},
		{models.CostSheetStatusDraft, StageDraft, ""},
		{models.CostSheetStatusIeReview, StageIE, ""},
		{models.CostSheetStatusIeResend, StageIE, ""},
		{models.CostSheetStatusSubmitted, StageIE, ""}, // legacy, still IE's to act on
		{models.CostSheetStatusAuditReview, StageAudit, ""},
		{models.CostSheetStatusAuditResend, StageAudit, ""},
		{models.CostSheetStatusCeoReview, StageCeo, ""},
		{models.CostSheetStatusCeoResend, StageCeo, ""},
		{models.CostSheetStatusIeSentBack, StageSentBack, "ie"},
		{models.CostSheetStatusAuditSentBack, StageSentBack, "audit"},
		{models.CostSheetStatusCeoSentBack, StageSentBack, "ceo"},
		{models.CostSheetStatusCeoApproved, StageApproved, ""},
		{models.CostSheetStatusApproved, StageApproved, ""},
	}
	for _, tc := range cases {
		stage, by := CostSheetStage(tc.status)
		if stage != tc.stage || by != tc.by {
			t.Errorf("CostSheetStage(%q) = %q, %q; want %q, %q", tc.status, stage, by, tc.stage, tc.by)
		}
		// StageStatuses is the inverse, so SQL filters agree with the map.
		if !slices.Contains(StageStatuses(tc.stage), tc.status) && tc.status != "something_unknown" {
			t.Errorf("StageStatuses(%q) does not hold %q", tc.stage, tc.status)
		}
	}
	for _, stage := range CostSheetStages {
		if StageLabel(stage) == "" {
			t.Errorf("stage %q has no label", stage)
		}
		for _, status := range StageStatuses(stage) {
			if got, _ := CostSheetStage(status); got != stage {
				t.Errorf("StageStatuses(%q) holds %q, which maps to %q", stage, status, got)
			}
		}
	}
}

func TestPriceStatus(t *testing.T) {
	cases := map[string]string{
		"":                                      PriceWaitingBidding,
		models.BiddingStatusLive:                PriceWaitingBidding,
		models.BidQuotationStatusNone:           PriceWaitingBidding,
		models.BidQuotationStatusDraft:          PriceWaitingBidding,
		models.BidQuotationStatusSentBack:       PriceWaitingBidding,
		models.BidQuotationStatusAuditReview:    PriceWaitingAudit,
		models.BidQuotationStatusCeoReview:      PriceWaitingCeo,
		models.BidQuotationStatusApproved:       PriceApproved,
		" " + models.BidQuotationStatusApproved: PriceApproved,
	}
	for in, want := range cases {
		if got := PriceStatus(in); got != want {
			t.Errorf("PriceStatus(%q) = %q, want %q", in, got, want)
		}
		if PriceLabel(want) == "" {
			t.Errorf("price status %q has no label", want)
		}
	}
}

func TestTrackStates(t *testing.T) {
	costing := []struct {
		stage    string
		hasSheet bool
		want     string
	}{
		{"", false, TrackPending},
		{StageDraft, true, TrackPending},
		{StageIE, true, TrackInProgress},
		{StageAudit, true, TrackInProgress},
		{StageCeo, true, TrackInProgress},
		{StageSentBack, true, TrackSentBack},
		{StageApproved, true, TrackComplete},
	}
	for _, tc := range costing {
		if got := CostingTrackState(tc.stage, tc.hasSheet); got != tc.want {
			t.Errorf("CostingTrackState(%q, %v) = %q, want %q", tc.stage, tc.hasSheet, got, tc.want)
		}
	}
	price := []struct {
		approved        bool
		total, approves int
		want            string
	}{
		{false, 3, 3, TrackPending},
		{true, 0, 0, TrackPending},
		{true, 3, 0, TrackInProgress},
		{true, 3, 2, TrackInProgress},
		{true, 3, 3, TrackComplete},
	}
	for _, tc := range price {
		if got := PriceTrackState(tc.approved, tc.total, tc.approves); got != tc.want {
			t.Errorf("PriceTrackState(%v, %d, %d) = %q, want %q", tc.approved, tc.total, tc.approves, got, tc.want)
		}
	}
}

func TestPreview(t *testing.T) {
	short := "hello"
	if preview(short) != short {
		t.Errorf("preview cut a short message")
	}
	long := ""
	for range previewRunes + 10 {
		long += "ক"
	}
	got := []rune(preview(long))
	if len(got) != previewRunes+1 || got[len(got)-1] != '…' {
		t.Errorf("preview(long) has %d runes, want %d ending in an ellipsis", len(got), previewRunes+1)
	}
}
