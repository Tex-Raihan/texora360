// Package merchantdashboard builds the Merchandising Dashboard's data from
// the records the merchant already works with: cost sheets and their
// approval chain, the Order Book and its POs, the USN lines' bid quotation
// stage, and the cost sheet chat. It reads only; every write stays on the
// existing endpoints. Callers pass a Scope (the cost sheets and orders the
// caller may see) built by the controller from the cost sheet access
// policy, so this package never decides who sees what.
package merchantdashboard

import (
	"strings"

	"backend2/models"
)

// Cost sheet stages: where a sheet is in draft -> IE -> Audit -> CEO ->
// approved, with a send-back from any reviewer as its own stage.
const (
	StageDraft    = "draft"
	StageIE       = "ie"
	StageAudit    = "audit"
	StageCeo      = "ceo"
	StageSentBack = "sent_back"
	StageApproved = "approved"
)

// CostSheetStages is every stage, in flow order.
var CostSheetStages = []string{StageDraft, StageIE, StageAudit, StageCeo, StageSentBack, StageApproved}

var stageLabels = map[string]string{
	StageDraft:    "Draft",
	StageIE:       "With IE",
	StageAudit:    "With Audit",
	StageCeo:      "With CEO",
	StageSentBack: "Sent Back",
	StageApproved: "Approved",
}

// StageLabel is how the dashboard names stage.
func StageLabel(stage string) string { return stageLabels[stage] }

// CostSheetStage is the stage a sheet in status is at, and for a send-back
// the role ("ie", "audit", "ceo") that sent it back. An unknown status
// (or none) counts as a draft: the sheet is still with the merchant.
func CostSheetStage(status string) (stage, sentBackBy string) {
	switch {
	case models.IsCostSheetApprovedStatus(status):
		return StageApproved, ""
	case models.CostSheetStageSentBackFrom(status) != nil:
		return StageSentBack, models.CostSheetStageSentBackFrom(status).Role
	}
	if s := models.CostSheetStageAwaitingReview(status); s != nil {
		switch s.Role {
		case "ie":
			return StageIE, ""
		case "audit":
			return StageAudit, ""
		case "ceo":
			return StageCeo, ""
		}
	}
	return StageDraft, ""
}

// StageStatuses is every cost sheet status code at stage, for filtering in
// SQL. A draft also matches a sheet with no status at all.
func StageStatuses(stage string) []string {
	switch stage {
	case StageDraft:
		return []string{models.CostSheetStatusCreated, models.CostSheetStatusDraft, ""}
	case StageApproved:
		return []string{models.CostSheetStatusCeoApproved, models.CostSheetStatusApproved}
	case StageSentBack:
		out := []string{}
		for _, s := range models.CostSheetApprovalStages {
			out = append(out, s.SentBack)
		}
		return out
	}
	for _, s := range models.CostSheetApprovalStages {
		if s.Role == stage {
			return s.AllReview()
		}
	}
	return nil
}

// Price statuses of a USN line, following its bid quotation: the Flutter
// PriceQuotationStatus enum (waitingForBidding, waitingForAudit,
// waitingForCeo, approved).
const (
	PriceWaitingBidding = "waiting_bidding"
	PriceWaitingAudit   = "waiting_audit"
	PriceWaitingCeo     = "waiting_ceo"
	PriceApproved       = "approved"
)

// PriceStatuses is every price status, in flow order.
var PriceStatuses = []string{PriceWaitingBidding, PriceWaitingAudit, PriceWaitingCeo, PriceApproved}

var priceLabels = map[string]string{
	PriceWaitingBidding: "Waiting for bidding",
	PriceWaitingAudit:   "Waiting for the Audit",
	PriceWaitingCeo:     "Waiting for the CEO",
	PriceApproved:       "Approved",
}

// PriceLabel is how the dashboard names a price status.
func PriceLabel(status string) string { return priceLabels[status] }

// PriceStatus maps a line's items.sourcing_status to its price status. Only
// a quotation with Audit, with the CEO or approved moves it past "waiting
// for bidding": a line in the pool, in a group, out to bid, in a draft
// quotation or one sent back is still waiting on Sourcing.
func PriceStatus(sourcingStatus string) string {
	switch strings.TrimSpace(sourcingStatus) {
	case models.BidQuotationStatusApproved:
		return PriceApproved
	case models.BidQuotationStatusCeoReview:
		return PriceWaitingCeo
	case models.BidQuotationStatusAuditReview:
		return PriceWaitingAudit
	default:
		return PriceWaitingBidding
	}
}

// priceStatusSQL is PriceStatus as a SQL CASE over column, for filtering
// and counting without loading the lines.
func priceStatusSQL(column string) string {
	return "CASE COALESCE(" + column + ", '')" +
		" WHEN '" + models.BidQuotationStatusApproved + "' THEN '" + PriceApproved + "'" +
		" WHEN '" + models.BidQuotationStatusCeoReview + "' THEN '" + PriceWaitingCeo + "'" +
		" WHEN '" + models.BidQuotationStatusAuditReview + "' THEN '" + PriceWaitingAudit + "'" +
		" ELSE '" + PriceWaitingBidding + "' END"
}

// Order Track step states, which the Order Track List draws as complete
// (tick), warning (in progress or sent back) and pending icons.
const (
	TrackPending    = "pending"
	TrackInProgress = "in_progress"
	TrackSentBack   = "sent_back"
	TrackComplete   = "complete"
)

// CostingTrackState is the Order Track "Costing Submitted" state of a sheet
// at stage; an order with no sheet is pending.
func CostingTrackState(stage string, hasSheet bool) string {
	switch {
	case !hasSheet || stage == StageDraft:
		return TrackPending
	case stage == StageApproved:
		return TrackComplete
	case stage == StageSentBack:
		return TrackSentBack
	default:
		return TrackInProgress
	}
}

// PriceTrackState is the Order Track "Price Approval" state: pending until
// the cost sheet is approved and has USNs, complete once every USN's price
// is approved, in progress in between.
func PriceTrackState(sheetApproved bool, total, approved int) string {
	switch {
	case !sheetApproved || total == 0:
		return TrackPending
	case approved >= total:
		return TrackComplete
	default:
		return TrackInProgress
	}
}
