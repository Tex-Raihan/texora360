package models

import (
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/internal/platform/testutil"
)

// An "Update Order Information" row is tagged OI<cost sheet number>-, is
// named and costed by the server rather than by the client, and is raised
// at 500 like every other Revision Log row.
func TestRevisionLogUpdateOrder_FobRowIsIssuedAndCosted(t *testing.T) {
	db := testutil.SetupDB(t, &CostSheet{}, &RevisionLogUpdateOrder{})
	require.NoError(t, db.Exec("INSERT INTO cost_sheets (id, order_no) VALUES (2, 'G26-1047')").Error)

	row := RevisionLogUpdateOrder{
		CostSheetID: 2,
		ChangeType:  RevisionOrderFobUpcharge,
		Image:       "https://files/buyer-email.webp",
		Source:      "Email",
		Reason:      "Buyer upcharge for wash",
		TotalQty:    48000,
		CurrentFob:  5.15,
		LatestFob:   5.25,
		// Sent by a client that shouldn't be: an FOB row has no SMV.
		LatestSmv: 19,
	}
	require.NoError(t, db.Create(&row).Error)

	require.Regexp(t, `^OI1047-[A-Z2-9]{8}$`, row.Usn)
	require.Equal(t, "FOB Upcharge", row.ItemName)
	require.Equal(t, RevisionOrderStatusDraft, row.Status)
	require.InDelta(t, 252000, row.Value, 0.0001)    // 48,000 × 5.25
	require.InDelta(t, 4800, row.DeltaValue, 0.0001) // (5.25 − 5.15) × 48,000
	require.Zero(t, row.LatestSmv)                   // zeroed: wrong measure
}

// An SMV change moves CM efficiency, not money: its FOB columns, price,
// value and delta all stay empty, and it is named the same whichever way
// it goes.
func TestRevisionLogUpdateOrder_SmvRowCarriesNoMoney(t *testing.T) {
	db := testutil.SetupDB(t, &CostSheet{}, &RevisionLogUpdateOrder{})
	require.NoError(t, db.Exec("INSERT INTO cost_sheets (id, order_no) VALUES (2, 'G26-1047')").Error)

	for _, changeType := range []string{RevisionOrderSmvIncrease, RevisionOrderSmvDecrease} {
		row := RevisionLogUpdateOrder{
			CostSheetID: 2,
			ChangeType:  changeType,
			Image:       "https://files/ie-sheet.webp",
			Source:      "As per Garments",
			TotalQty:    48000,
			CurrentSmv:  18,
			LatestSmv:   19,
			CurrentFob:  5.15,
			LatestFob:   5.25,
		}
		if changeType == RevisionOrderSmvDecrease {
			row.LatestSmv = 17
		}
		require.NoError(t, db.Create(&row).Error, changeType)

		require.Equal(t, "SMV Change", row.ItemName, changeType)
		require.Zero(t, row.CurrentFob, changeType)
		require.Zero(t, row.LatestFob, changeType)
		require.Zero(t, row.Value, changeType)
		require.Zero(t, row.DeltaValue, changeType)
	}
}

// The one rule the struct tags can't express: an upcharge / increase only
// goes up and a deduction / decrease only down, so a figure entered the
// wrong way round is rejected rather than left for an approver to catch.
func TestRevisionLogUpdateOrder_RejectsAChangeRunningTheWrongWay(t *testing.T) {
	for _, tc := range []struct {
		name       string
		changeType string
		current    float64
		latest     float64
		wantErr    bool
	}{
		{"upcharge above", RevisionOrderFobUpcharge, 5.15, 5.25, false},
		{"upcharge below", RevisionOrderFobUpcharge, 5.15, 5.00, true},
		{"upcharge equal", RevisionOrderFobUpcharge, 5.15, 5.15, true},
		{"deduction below", RevisionOrderFobDeduction, 5.15, 5.00, false},
		{"deduction above", RevisionOrderFobDeduction, 5.15, 5.25, true},
		{"increase above", RevisionOrderSmvIncrease, 18, 19, false},
		{"increase below", RevisionOrderSmvIncrease, 18, 17, true},
		{"decrease below", RevisionOrderSmvDecrease, 18, 17, false},
		{"decrease above", RevisionOrderSmvDecrease, 18, 19, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			row := RevisionLogUpdateOrder{
				CostSheetID: 2,
				ChangeType:  tc.changeType,
				Image:       "https://files/evidence.webp",
				TotalQty:    48000,
				Status:      RevisionOrderStatusDraft,
			}
			if row.IsFob() {
				row.CurrentFob, row.LatestFob = tc.current, tc.latest
			} else {
				row.CurrentSmv, row.LatestSmv = tc.current, tc.latest
			}
			row.Recalculate()

			if tc.wantErr {
				require.Error(t, row.Validate())
				return
			}
			require.NoError(t, row.Validate())
		})
	}
}

// The evidence behind the change is mandatory on both measures.
func TestRevisionLogUpdateOrder_RequiresItsImage(t *testing.T) {
	row := RevisionLogUpdateOrder{
		CostSheetID: 2,
		ChangeType:  RevisionOrderFobUpcharge,
		TotalQty:    48000,
		CurrentFob:  5.15,
		LatestFob:   5.25,
		Status:      RevisionOrderStatusDraft,
	}
	row.Recalculate()
	require.Error(t, row.Validate())

	row.Image = "https://files/buyer-email.webp"
	require.NoError(t, row.Validate())
}

// The flow: created with the merchant, checked by Audit, then by the CEO.
// A send-back returns the row to the merchant, whose resubmission goes
// back to the stage that sent it back rather than restarting the chain.
func TestRevisionOrderTransitions_TheTwoStageFlow(t *testing.T) {
	allowed := [][2]string{
		// The merchant submits.
		{RevisionOrderStatusDraft, RevisionOrderStatusAudit},
		// Audit passes it on, or sends it back.
		{RevisionOrderStatusAudit, RevisionOrderStatusCeo},
		{RevisionOrderStatusAudit, RevisionOrderStatusAuditSentBack},
		// Sent back by Audit: edit, resubmit to Audit, decided again.
		{RevisionOrderStatusAuditSentBack, RevisionOrderStatusResendAudit},
		{RevisionOrderStatusResendAudit, RevisionOrderStatusCeo},
		{RevisionOrderStatusResendAudit, RevisionOrderStatusAuditSentBack},
		// The CEO approves, or sends it back.
		{RevisionOrderStatusCeo, RevisionOrderStatusApproved},
		{RevisionOrderStatusCeo, RevisionOrderStatusCeoSentBack},
		// Sent back by the CEO: edit, resubmit to the CEO.
		{RevisionOrderStatusCeoSentBack, RevisionOrderStatusResendCeo},
		{RevisionOrderStatusResendCeo, RevisionOrderStatusApproved},
		{RevisionOrderStatusResendCeo, RevisionOrderStatusCeoSentBack},
	}
	for _, move := range allowed {
		require.True(t, CanTransitionRevisionOrder(move[0], move[1]),
			"%s -> %s should be allowed", move[0], move[1])
	}

	refused := [][2]string{
		// The merchant cannot skip a stage, or decide their own change.
		{RevisionOrderStatusDraft, RevisionOrderStatusCeo},
		{RevisionOrderStatusDraft, RevisionOrderStatusApproved},
		{RevisionOrderStatusAudit, RevisionOrderStatusApproved},
		// A CEO send-back does not reopen Audit's decision.
		{RevisionOrderStatusCeoSentBack, RevisionOrderStatusResendAudit},
		// Approved is the end of it.
		{RevisionOrderStatusApproved, RevisionOrderStatusCeoSentBack},
		{RevisionOrderStatusApproved, RevisionOrderStatusAudit},
		// Nothing moves to where it already is.
		{RevisionOrderStatusAudit, RevisionOrderStatusAudit},
	}
	for _, move := range refused {
		require.False(t, CanTransitionRevisionOrder(move[0], move[1]),
			"%s -> %s should be refused", move[0], move[1])
	}

	// A row stored before the flow existed is read as a draft.
	require.True(t, CanTransitionRevisionOrder("", RevisionOrderStatusAudit))
}

// Which approver each status sits with — what puts the sheet carrying the
// row on that approver's list.
func TestRevisionOrderStageOf_WhoHasTheRow(t *testing.T) {
	withMerchant := []string{
		RevisionOrderStatusDraft,
		RevisionOrderStatusAuditSentBack,
		RevisionOrderStatusCeoSentBack,
		RevisionOrderStatusApproved,
	}
	for _, status := range withMerchant {
		require.Empty(t, RevisionOrderStageOf(status), status)
	}
	for _, status := range RevisionOrderWithAudit {
		require.Equal(t, RevisionOrderStageAudit, RevisionOrderStageOf(status), status)
	}
	for _, status := range RevisionOrderWithCeo {
		require.Equal(t, RevisionOrderStageCeo, RevisionOrderStageOf(status), status)
	}
}

// Submitting is one-way: the row stays on the record from then on,
// whatever is decided. It stays editable only while it is the merchant's
// to correct.
func TestRevisionLogUpdateOrder_DeletableAndEditable(t *testing.T) {
	for _, tc := range []struct {
		status            string
		deletable, editab bool
	}{
		{"", true, true}, // never saved
		{RevisionOrderStatusDraft, true, true},
		{RevisionOrderStatusAudit, false, false},
		{RevisionOrderStatusAuditSentBack, false, true},
		{RevisionOrderStatusResendAudit, false, false},
		{RevisionOrderStatusCeo, false, false},
		{RevisionOrderStatusCeoSentBack, false, true},
		{RevisionOrderStatusResendCeo, false, false},
		{RevisionOrderStatusApproved, false, false},
	} {
		row := RevisionLogUpdateOrder{Status: tc.status}
		require.Equal(t, tc.deletable, row.Deletable(), "deletable at %q", tc.status)
		require.Equal(t, tc.editab, row.Editable(), "editable at %q", tc.status)
	}

	// Only the end of the flow counts towards the order.
	require.True(t, (&RevisionLogUpdateOrder{Status: RevisionOrderStatusApproved}).Approved())
	require.False(t, (&RevisionLogUpdateOrder{Status: RevisionOrderStatusCeo}).Approved())
}

// Every status the flow names is one Validate accepts, and every one it
// accepts is named — so neither list can drift from the other.
func TestRevisionOrderStatuses_MatchTheValidationTag(t *testing.T) {
	require.Len(t, RevisionOrderStatuses, 8)
	for _, status := range RevisionOrderStatuses {
		row := RevisionLogUpdateOrder{
			CostSheetID: 2,
			ChangeType:  RevisionOrderFobUpcharge,
			Image:       "https://files/buyer-email.webp",
			TotalQty:    48000,
			CurrentFob:  5.15,
			LatestFob:   5.25,
			Status:      status,
		}
		row.Recalculate()
		require.NoError(t, row.Validate(), status)
		// Every status is reachable: it is either the start, or
		// something moves to it.
		if status == RevisionOrderStatusDraft {
			continue
		}
		reachable := false
		for _, moves := range RevisionOrderTransitions {
			for _, to := range moves {
				if to == status {
					reachable = true
				}
			}
		}
		require.True(t, reachable, "nothing moves to %s", status)
	}
}
