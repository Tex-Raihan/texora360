package models

// Buyer statuses. They share the numbered-code style of the other flows.
// 10-19 belong to the buyer: suppliers moved to 30-39 for exactly this
// reason (migration 0043).
//
// There is no approval step: a merchant or admin activates a buyer once its
// minimum setup is complete (BuyerSetup).
//
//	10_buyer_draft ──activate──▶ 11_buyer_add (Active) ──deactivate (reason)──▶ 12_buyer_inactive
//	                                    ▲                                            │
//	                                    └──────────────────activate──────────────────┘
//
// 10 and 11 are the codes the old Add Buyer form already used ("Save as
// Draft" / "Add Now"), so existing buyers keep their status.
const (
	BuyerStatusDraft    = "10_buyer_draft"
	BuyerStatusActive   = "11_buyer_add"
	BuyerStatusInactive = "12_buyer_inactive"
)

// BuyerStatusTransitions lists the moves each status allows.
var BuyerStatusTransitions = map[string][]string{
	BuyerStatusDraft:    {BuyerStatusActive},
	BuyerStatusActive:   {BuyerStatusInactive},
	BuyerStatusInactive: {BuyerStatusActive},
}

// CanBuyerTransition reports whether a buyer may move from one status to
// another.
func CanBuyerTransition(from, to string) bool {
	for _, s := range BuyerStatusTransitions[NormalizeBuyerStatus(from)] {
		if s == to {
			return true
		}
	}
	return false
}

// NormalizeBuyerStatus reads an empty status as Draft.
func NormalizeBuyerStatus(s string) string {
	if s == "" {
		return BuyerStatusDraft
	}
	return s
}

// BuyerStatusLabel is the status as the Buyer List shows it.
func BuyerStatusLabel(s string) string {
	switch NormalizeBuyerStatus(s) {
	case BuyerStatusDraft:
		return "Draft"
	case BuyerStatusActive:
		return "Active"
	case BuyerStatusInactive:
		return "Inactive"
	}
	return s
}

// BuyerDeletable reports whether a buyer in status s may be deleted. Only a
// buyer nothing can have used yet may go: a Draft, or an Inactive one taken
// out of use. An Active buyer must be deactivated first.
func BuyerDeletable(s string) bool {
	s = NormalizeBuyerStatus(s)
	return s == BuyerStatusDraft || s == BuyerStatusInactive
}
