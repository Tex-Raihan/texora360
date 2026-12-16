package controllers_test

import (
	"fmt"
	"net/http"
	"sort"
	"sync"
	"testing"
	"time"

	"github.com/stretchr/testify/require"

	"backend2/config"
	"backend2/controllers"
	"backend2/models"
	"backend2/utils"
)

// sentInvitations collects the bid invitation emails a test sends (they go
// out off the request path).
type sentInvitations struct {
	mu   sync.Mutex
	sent map[string][]utils.BidInvitation
}

func stubInvitations(t *testing.T) *sentInvitations {
	t.Helper()
	s := &sentInvitations{sent: map[string][]utils.BidInvitation{}}
	t.Cleanup(controllers.StubBidInvitationEmails(func(email string, inv utils.BidInvitation) {
		s.mu.Lock()
		defer s.mu.Unlock()
		s.sent[email] = append(s.sent[email], inv)
	}))
	return s
}

// count is how many invitations each address got.
func (s *sentInvitations) count() map[string]int {
	s.mu.Lock()
	defer s.mu.Unlock()
	out := map[string]int{}
	for email, list := range s.sent {
		out[email] = len(list)
	}
	return out
}

// waitFor waits until the addresses have got the counts in want, then checks
// nobody else got one.
func (s *sentInvitations) waitFor(t *testing.T, want map[string]int) {
	t.Helper()
	require.Eventually(t, func() bool {
		got := s.count()
		for email, n := range want {
			if got[email] != n {
				return false
			}
		}
		return true
	}, 2*time.Second, 10*time.Millisecond, "invitations: %v", s.count())
	time.Sleep(50 * time.Millisecond) // a stray send would have landed by now
	require.Equal(t, want, s.count())
}

func (s *sentInvitations) last(email string) utils.BidInvitation {
	s.mu.Lock()
	defer s.mu.Unlock()
	list := s.sent[email]
	return list[len(list)-1]
}

func setSupplierEmail(t *testing.T, id uint, email string) {
	t.Helper()
	require.NoError(t, config.DB.Exec(`UPDATE suppliers SET email = ? WHERE id = ?`, email, id).Error)
}

// Launching a bid emails everyone invited to it who deals in one of its
// lines' Item Category: the approved external suppliers matched by category
// and matching approved internal suppliers. A draft sends nothing.
func TestBidInvitationEmails_OnLaunch(t *testing.T) {
	t.Setenv("SUPPLIER_WEB_URL", "https://suppliers.test/")
	sent := stubInvitations(t)
	router, issuer := setupSourcingRouter(t)
	now := time.Date(2026, 11, 25, 10, 0, 0, 0, time.Local)
	pinClock(t, &now)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	b := seedLine(t, 1, "trim", "T1-BBBB", "Button", 100, 0.1, true)

	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive, [2]string{"fabric", "Denim"}) // matched
	setSupplierEmail(t, 1, " Sales@Etasia.test ")
	seedSupplierWith(t, 2, "No Email Mill", models.SupplierStatusActive, [2]string{"fabric", "Denim"}) // matched, no address
	seedSupplierOfType(t, 3, "In-house Trims", models.SupplierStatusActive, models.SupplierTypeInternal, [2]string{"Stitching Trims", "Zipper"})
	setSupplierEmail(t, 3, "trims@inhouse.test")
	seedSupplierOfType(t, 4, "Declined Co", models.SupplierStatusActive, models.SupplierTypeInternal, [2]string{"trim", "Button"})
	setSupplierEmail(t, 4, "declined@co.test")
	seedSupplierOfType(t, 5, "In-house Not Added", models.SupplierStatusActive, models.SupplierTypeInternal, [2]string{"fabric", "Denim"})
	setSupplierEmail(t, 5, "notadded@inhouse.test")
	// Added by hand, but deals in no line's category: invited, not emailed.
	seedSupplierOfType(t, 6, "Carton Co", models.SupplierStatusActive, models.SupplierTypeInternal, [2]string{"packing", "Carton"})
	setSupplierEmail(t, 6, "carton@co.test")
	seedSupplierOfType(t, 7, "No Config Co", models.SupplierStatusActive, models.SupplierTypeInternal)
	setSupplierEmail(t, 7, "noconfig@co.test")

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{a, b}, "currency": "USD", "biddingDays": 3, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d", e.ID)
	// Source keys in an internal supplier's offer and adds another by hand,
	// who then opts out.
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/offers",
		map[string]any{"offers": []map[string]any{{"itemId": b, "supplierId": 3, "offerPrice": 0.1}}}), http.StatusCreated)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/invites",
		map[string]any{"supplierIds": []uint{4, 6, 7}}), http.StatusOK)
	require.NoError(t, config.DB.Exec(`UPDATE bidding_invites SET opted_out_at = ? WHERE supplier_id = 4`, now).Error)
	sent.waitFor(t, map[string]int{})

	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/launch", nil), http.StatusOK)
	sent.waitFor(t, map[string]int{
		"sales@etasia.test": 1, "trims@inhouse.test": 1, "notadded@inhouse.test": 1,
	})

	inv := sent.last("sales@etasia.test")
	require.Equal(t, "Etasia", inv.SupplierName)
	require.Equal(t, e.Code, inv.BidCode)
	items := append([]string(nil), inv.Items...)
	sort.Strings(items)
	require.Equal(t, []string{"100% Cotton (Fabric)", "Button (Stitching Trims)"}, items)
	require.NotNil(t, inv.Deadline)
	require.True(t, now.AddDate(0, 0, 3).Equal(*inv.Deadline))
	// The link opens the bid: Waiting for Bidding for an external supplier,
	// Active Bidding for an internal one.
	require.Equal(t, fmt.Sprintf("https://suppliers.test/index.html#/supplier/waiting-for-bidding/details?id=%d", e.ID), inv.Link)
	internal := sent.last("trims@inhouse.test")
	require.Equal(t, "In-house Trims", internal.SupplierName)
	require.Equal(t, "https://suppliers.test/index.html#/supplier/active-bidding/details?id="+e.Code, internal.Link)
}

// Launching straight from the pool, and a scheduled bid reaching its start,
// email the invited suppliers too.
func TestBidInvitationEmails_LaunchOnCreateAndScheduledStart(t *testing.T) {
	sent := stubInvitations(t)
	router, issuer := setupSourcingRouter(t)
	now := time.Date(2026, 11, 25, 10, 0, 0, 0, time.Local)
	pinClock(t, &now)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)
	b := seedLine(t, 1, "fabric", "F1-BBBB", "Twill", 10, 2, true)
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive, [2]string{"fabric", "Denim"})
	setSupplierEmail(t, 1, "sales@etasia.test")

	live := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 3, "action": "launch"}
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", live), http.StatusCreated)
	sent.waitFor(t, map[string]int{"sales@etasia.test": 1})

	start := now.Add(time.Hour)
	sched := map[string]any{"source": "uns_pool", "itemIds": []uint{b}, "currency": "USD", "biddingDays": 3, "action": "schedule", "startAt": start}
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", sched), http.StatusCreated)
	require.NoError(t, controllers.AdvanceBidding())
	sent.waitFor(t, map[string]int{"sales@etasia.test": 1}) // not started yet

	now = start.Add(time.Minute)
	require.NoError(t, controllers.AdvanceBidding())
	sent.waitFor(t, map[string]int{"sales@etasia.test": 2})
	require.Equal(t, []string{"Twill (Fabric)"}, sent.last("sales@etasia.test").Items)
}

// A re-bid goes back to draft and is launched again: its suppliers are
// emailed again for the new round.
func TestBidInvitationEmails_Rebid(t *testing.T) {
	sent := stubInvitations(t)
	router, issuer := setupSourcingRouter(t)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "Twill", 10, 2, true)
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive, [2]string{"fabric", "Twill"})
	setSupplierEmail(t, 1, "sales@etasia.test")
	seedSupplierOfType(t, 2, "In-house Mill", models.SupplierStatusActive, models.SupplierTypeInternal, [2]string{"fabric", "Denim"})
	setSupplierEmail(t, 2, "mill@inhouse.test")

	path, _ := launchAndClose(t, router, issuer, []uint{a}, map[string]any{"itemId": a, "supplierId": 2, "offerPrice": 3})
	// The first launch emails both matched suppliers, including the internal
	// one; recording its offer afterward keeps the existing system invite.
	sent.waitFor(t, map[string]int{"sales@etasia.test": 1, "mill@inhouse.test": 1})

	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/relaunch", nil), http.StatusOK)
	sent.waitFor(t, map[string]int{"sales@etasia.test": 1, "mill@inhouse.test": 1}) // a draft again: nothing yet
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/launch", nil), http.StatusOK)
	sent.waitFor(t, map[string]int{"sales@etasia.test": 2, "mill@inhouse.test": 2})
}

func stubReminders(t *testing.T) *sentInvitations {
	t.Helper()
	s := &sentInvitations{sent: map[string][]utils.BidInvitation{}}
	t.Cleanup(controllers.StubBidClosingReminderEmails(func(email string, inv utils.BidInvitation) {
		s.mu.Lock()
		defer s.mu.Unlock()
		s.sent[email] = append(s.sent[email], inv)
	}))
	return s
}

// Two hours before a live bid ends, its suppliers — the same ones the
// invitation goes to — get one closing reminder.
func TestBidClosingReminder_TwoHoursBeforeEnd(t *testing.T) {
	t.Setenv("SUPPLIER_WEB_URL", "https://suppliers.test")
	stubInvitations(t)
	reminded := stubReminders(t)
	router, issuer := setupSourcingRouter(t)
	now := time.Date(2026, 11, 25, 10, 0, 0, 0, time.Local)
	pinClock(t, &now)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "100% Cotton", 10, 2, true)

	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive, [2]string{"fabric", "Denim"})
	setSupplierEmail(t, 1, "sales@etasia.test")
	seedSupplierOfType(t, 2, "In-house Mill", models.SupplierStatusActive, models.SupplierTypeInternal, [2]string{"fabric", "Twill"})
	setSupplierEmail(t, 2, "mill@inhouse.test")
	seedSupplierWith(t, 3, "Declined Mill", models.SupplierStatusActive, [2]string{"fabric", "Denim"})
	setSupplierEmail(t, 3, "declined@mill.test")
	seedSupplierOfType(t, 4, "Carton Co", models.SupplierStatusActive, models.SupplierTypeInternal, [2]string{"packing", "Carton"})
	setSupplierEmail(t, 4, "carton@co.test")

	draft := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 3, "action": "draft"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", draft), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d", e.ID)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/offers",
		map[string]any{"offers": []map[string]any{{"itemId": a, "supplierId": 2, "offerPrice": 2}}}), http.StatusCreated)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/invites",
		map[string]any{"supplierIds": []uint{4}}), http.StatusOK)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/launch", nil), http.StatusOK)
	end := *decodeEvent(t, w.Body.Bytes()).EndAt
	require.NoError(t, config.DB.Exec(`UPDATE bidding_invites SET opted_out_at = ? WHERE supplier_id = 3`, now).Error)

	// Three hours to go: not yet.
	now = end.Add(-3 * time.Hour)
	require.NoError(t, controllers.AdvanceBidding())
	reminded.waitFor(t, map[string]int{})

	// Inside the last two hours: once each.
	now = end.Add(-119 * time.Minute)
	require.NoError(t, controllers.AdvanceBidding())
	reminded.waitFor(t, map[string]int{"sales@etasia.test": 1, "mill@inhouse.test": 1})
	require.NoError(t, controllers.AdvanceBidding())
	now = now.Add(time.Hour)
	require.NoError(t, controllers.AdvanceBidding())
	reminded.waitFor(t, map[string]int{"sales@etasia.test": 1, "mill@inhouse.test": 1})

	r := reminded.last("sales@etasia.test")
	require.Equal(t, e.Code, r.BidCode)
	require.Equal(t, []string{"100% Cotton (Fabric)"}, r.Items)
	require.True(t, end.Equal(*r.Deadline))
	require.Equal(t, fmt.Sprintf("https://suppliers.test/index.html#/supplier/waiting-for-bidding/details?id=%d", e.ID), r.Link)
	require.Equal(t, "https://suppliers.test/index.html#/supplier/active-bidding/details?id="+e.Code,
		reminded.last("mill@inhouse.test").Link)
	var stored models.BiddingEvent
	require.NoError(t, config.DB.First(&stored, e.ID).Error)
	require.NotNil(t, stored.EndingReminderAt)
}

// A paused bid isn't reminded until it runs again; a re-bid's new round is
// reminded again.
func TestBidClosingReminder_PausedAndRebid(t *testing.T) {
	stubInvitations(t)
	reminded := stubReminders(t)
	router, issuer := setupSourcingRouter(t)
	now := time.Date(2026, 11, 25, 10, 0, 0, 0, time.Local)
	pinClock(t, &now)
	seedSheet(t, 1, models.CostSheetStatusCeoApproved, "Factory 1", "")
	a := seedLine(t, 1, "fabric", "F1-AAAA", "Twill", 10, 2, true)
	seedSupplierWith(t, 1, "Etasia", models.SupplierStatusActive, [2]string{"fabric", "Twill"})
	setSupplierEmail(t, 1, "sales@etasia.test")

	live := map[string]any{"source": "uns_pool", "itemIds": []uint{a}, "currency": "USD", "biddingDays": 3, "action": "launch"}
	w := sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, "/bidding-events", live), http.StatusCreated)
	e := decodeEvent(t, w.Body.Bytes())
	path := fmt.Sprintf("/bidding-events/%d", e.ID)

	// Bid Off inside the window: no reminder while paused.
	now = e.EndAt.Add(-90 * time.Minute)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/pause", nil), http.StatusOK)
	require.NoError(t, controllers.AdvanceBidding())
	reminded.waitFor(t, map[string]int{})
	// Bid On: still 90 minutes to go, so it is reminded.
	now = now.Add(4 * time.Hour)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/resume", nil), http.StatusOK)
	require.NoError(t, controllers.AdvanceBidding())
	reminded.waitFor(t, map[string]int{"sales@etasia.test": 1})

	// The round closes and is re-bid: the new round gets its own reminder.
	require.NoError(t, config.DB.Exec(`UPDATE bidding_events SET status = ? WHERE id = ?`, models.BiddingStatusClosed, e.ID).Error)
	sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/relaunch", nil), http.StatusOK)
	w = sapDo(t, router, authedRequest(issuer, 7, "Source", http.MethodPost, path+"/launch", nil), http.StatusOK)
	end := *decodeEvent(t, w.Body.Bytes()).EndAt
	now = end.Add(-time.Hour)
	require.NoError(t, controllers.AdvanceBidding())
	reminded.waitFor(t, map[string]int{"sales@etasia.test": 2})
}
