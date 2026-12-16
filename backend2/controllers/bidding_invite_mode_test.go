package controllers_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"testing"

	"github.com/stretchr/testify/require"

	"backend2/internal/sourcing"
	"backend2/models"
)

// Who a bid goes out to follows its USNs' nominations: verified ones only
// to the buyer profile's suppliers, non-verified ones to the suppliers
// Sourcing ticks (and not without one), the rest to every supplier of
// their category. The invitation emails go to the same suppliers.
//
// BE-0080 (staging, before #1961): a non-verified bid with three ticked
// suppliers was launched and every category supplier was invited by the
// system as well.
func TestBidding_InvitesByNominationKind(t *testing.T) {
	sent := stubInvitations(t)
	router, issuer := setupSourcingRouter(t)
	line := seedTwoBuyers(t) // the buyer profiles nominate Zip Co (11)
	seedSupplierWith(t, 20, "Fabric Mill", models.SupplierStatusActive, [2]string{"fabric", "Poplin"})
	seedSupplierWith(t, 21, "Other Mill", models.SupplierStatusActive, [2]string{"fabric", "Denim"})
	seedSupplierWith(t, 22, "Zeta Mill", models.SupplierStatusActive, [2]string{"Fabric", "Twill"})
	for id, email := range map[uint]string{11: "zip@co.test", 20: "fabric@mill.test", 21: "other@mill.test", 22: "zeta@mill.test"} {
		setSupplierEmail(t, id, email)
	}
	verified := line(1, "F1-V01", "Nominated", "Zip Co")
	nonVerified := line(1, "F1-N01", "Nominated", "Mill A")
	picked := line(2, "F2-N02", "Nominated", "Mill B")
	plain := line(3, "F3-P01", "Non-Nominated", "")

	suggestions := func(itemID uint) sourcing.SupplierSuggestions {
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodGet,
			fmt.Sprintf("/uns-pool/%d/supplier-suggestions", itemID), nil), http.StatusOK)
		var s sourcing.SupplierSuggestions
		require.NoError(t, json.Unmarshal(w.Body.Bytes(), &s))
		return s
	}
	create := func(itemID uint, action string, invite []uint, want int) (biddingEventJSON, string) {
		body := map[string]any{"source": "uns_pool", "itemIds": []uint{itemID}, "currency": "USD", "biddingDays": 3, "action": action}
		if invite != nil {
			body["inviteSupplierIds"] = invite
		}
		w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", body), want)
		if want != http.StatusCreated {
			return biddingEventJSON{}, w.Body.String()
		}
		return decodeEvent(t, w.Body.Bytes()), w.Body.String()
	}
	invited := func(eventID uint) map[uint]string {
		w := sapDo(t, router, authedRequest(issuer, 9, "Merchandiser", http.MethodGet, fmt.Sprintf("/bidding-events/%d/invites", eventID), nil), http.StatusOK)
		out := map[uint]string{}
		for _, i := range decodeInvites(t, w.Body.Bytes()) {
			out[i.SupplierID] = i.Source
		}
		return out
	}

	// Verified: the buyer profile's supplier only, though it lists no
	// Business Configuration; the category's supplier is not invited.
	s := suggestions(verified)
	require.Equal(t, sourcing.InviteModeNominatedOnly, s.Mode)
	require.Len(t, s.Nominated, 1)
	require.Equal(t, uint(11), s.Nominated[0].SupplierID)
	require.True(t, s.Nominated[0].Nominated)
	e, _ := create(verified, "launch", nil, http.StatusCreated)
	require.Equal(t, map[uint]string{11: models.BiddingInviteSourceSystem}, invited(e.ID))
	// Emailed, though Zip Co lists no Business Configuration.
	sent.waitFor(t, map[string]int{"zip@co.test": 1})

	// Non-verified: the regular suggestions to tick from; nobody invited by
	// the system, and it doesn't go out until somebody is.
	s = suggestions(nonVerified)
	require.Equal(t, sourcing.InviteModePick, s.Mode)
	require.EqualValues(t, 3, s.All.TotalCount)
	require.Equal(t, uint(20), s.All.Items[0].SupplierID)
	_, body := create(nonVerified, "launch", nil, http.StatusBadRequest)
	require.Contains(t, body, "no_invitees")
	draft, _ := create(nonVerified, "draft", nil, http.StatusCreated)
	path := fmt.Sprintf("/bidding-events/%d", draft.ID)
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/launch", nil), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "no_invitees")
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/schedule",
		map[string]any{"startAt": "2099-01-01T09:00:00Z"}), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "no_invitees")
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/invites", map[string]any{"supplierIds": []uint{20}}), http.StatusOK)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/launch", nil), http.StatusOK)
	// Only the ticked supplier: no other supplier of the category is
	// invited or emailed.
	require.Equal(t, map[uint]string{20: models.BiddingInviteSourceManual}, invited(draft.ID))
	sent.waitFor(t, map[string]int{"zip@co.test": 1, "fabric@mill.test": 1})
	// Live, it keeps its one supplier.
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodDelete, path+"/invites/20", nil), http.StatusBadRequest)
	require.Contains(t, w.Body.String(), "no_invitees")
	require.Equal(t, map[uint]string{20: models.BiddingInviteSourceManual}, invited(draft.ID))

	// Ticked before the bid existed: invited as it is launched.
	e, _ = create(picked, "launch", []uint{20}, http.StatusCreated)
	require.Equal(t, map[uint]string{20: models.BiddingInviteSourceManual}, invited(e.ID))
	sent.waitFor(t, map[string]int{"zip@co.test": 1, "fabric@mill.test": 2})
	_, body = create(plain, "launch", []uint{999}, http.StatusBadRequest)
	require.Contains(t, body, "invalid_supplier")

	// Non-nominated: every supplier of the category, as before.
	require.Equal(t, sourcing.InviteModeMatching, suggestions(plain).Mode)
	e, _ = create(plain, "launch", nil, http.StatusCreated)
	require.Equal(t, map[uint]string{
		20: models.BiddingInviteSourceSystem,
		21: models.BiddingInviteSourceSystem,
		22: models.BiddingInviteSourceSystem,
	}, invited(e.ID))
	sent.waitFor(t, map[string]int{"zip@co.test": 1, "fabric@mill.test": 3, "other@mill.test": 1, "zeta@mill.test": 1})
}
