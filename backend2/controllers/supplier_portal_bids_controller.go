package controllers

import (
	"net/http"
	"sort"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/httpx"
	"backend2/internal/sourcing"
	"backend2/models"
)

// supplier_portal_bids_controller.go is the supplier portal's bid lists
// (texora360/lib/external_supplier/portal): the bids a signed-in, approved
// supplier is invited to or has bid on.
//
//	GET /supplier-portal/bids/waiting     invited, not bid yet, not opted out
//	GET /supplier-portal/bids/opted-out   invitations the supplier declined
//	GET /supplier-portal/bids/active      live bids the supplier has bid on
//
// A bid is a bidding event, listed by its id; its code (BE-0007) is what
// the supplier sees. What staff alone see — CS budget prices and values, CS
// numbers, the nominated supplier — never leaves the portal: every answer
// is a portal DTO.

// ── Who is asking ───────────────────────────────────────────────────────

// portalBidder is the caller's own supplier row.
type portalBidder struct {
	ID   uint
	Name string
}

// loadPortalBidder is the caller's supplier, which must be approved
// (32_supplier_active) to see or place bids. It answers errors itself.
func loadPortalBidder(c *gin.Context) (*authn.Claims, portalBidder, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return nil, portalBidder{}, false
	}
	var s models.Supplier
	if err := config.DB.Select("id", "supplier_name", "status").
		Where("portal_user_id = ?", claims.UserID).Take(&s).Error; err != nil {
		writeServiceError(c, err)
		return nil, portalBidder{}, false
	}
	if s.Status != models.SupplierStatusActive {
		httpx.Fail(c, http.StatusForbidden, "not_approved",
			"your supplier account must be approved before you can see or place bids")
		return nil, portalBidder{}, false
	}
	return claims, portalBidder{ID: s.ID, Name: s.SupplierName}, true
}

// ── The list row ────────────────────────────────────────────────────────

// portalBidRow is one row of the bid lists (and the head of a bid's
// details). Buyer / Category / ItemName / Unit are the lines' common value;
// Category is "Mixed" and ItemName "N items" when the lines differ.
type portalBidRow struct {
	ID               uint       `json:"id"`
	BidID            string     `json:"bidId"` // the event code, e.g. BE-0007
	Status           string     `json:"status"`
	Paused           bool       `json:"paused"`
	PausedAt         *time.Time `json:"pausedAt"`
	Buyer            string     `json:"buyer"`
	Category         string     `json:"category"`
	ItemName         string     `json:"itemName"`
	Quantity         float64    `json:"quantity"`
	Unit             string     `json:"unit"`
	LineCount        int        `json:"lineCount"`
	TargetPrice      float64    `json:"targetPrice"`
	Currency         string     `json:"currency"`
	StartAt          *time.Time `json:"startAt"`
	EndAt            *time.Time `json:"endAt"`
	Deadline         *time.Time `json:"deadline"`
	RemainingSeconds int64      `json:"remainingSeconds"`
	InvitedSuppliers int        `json:"invitedSuppliers"`
	// ResponseSuppliers is how many suppliers have bid; LowestPrice the
	// rank-1 bid price (0 with no bids).
	ResponseSuppliers int     `json:"responseSuppliers"`
	LowestPrice       float64 `json:"lowestPrice"`
	// MyRank is the caller's place (0 = no bid yet); MyLastBidPrice its
	// current bid price.
	MyRank         int        `json:"myRank"`
	MyLastBidPrice float64    `json:"myLastBidPrice"`
	OptedOutAt     *time.Time `json:"optedOutAt"`
	OptOutReason   string     `json:"optOutReason"`
	AcceptedAt     *time.Time `json:"acceptedAt"`
}

type portalBidList struct {
	Items []portalBidRow `json:"items"`
}

// linesBuyer is the lines' buyers, comma-separated, in first-seen order.
func linesBuyer(lines []sourcing.EventLine) string {
	seen := map[string]bool{}
	var out []string
	for _, l := range lines {
		b := strings.TrimSpace(l.Buyer)
		if b == "" || seen[strings.ToLower(b)] {
			continue
		}
		seen[strings.ToLower(b)] = true
		out = append(out, b)
	}
	return strings.Join(out, ", ")
}

// portalRow is event e's list row for supplierID, from its computed details.
func portalRow(e *models.BiddingEvent, lines []sourcing.EventLine, d sourcing.BidDetails,
	supplierID uint, inv *models.BiddingInvite) portalBidRow {
	s := d.Summary
	category := "Mixed"
	if s.Category != "" {
		category = sourcing.SectionLabel(s.Category)
	}
	if len(lines) == 0 {
		category = ""
	}
	itemName := s.ItemName
	if itemName == "" {
		itemName = sourcing.LinesItemLabel(lines)
	}
	row := portalBidRow{
		ID: e.ID, BidID: e.Code, Status: e.Status, Paused: e.Paused(), PausedAt: e.PausedAt,
		Buyer: linesBuyer(lines), Category: category, ItemName: itemName,
		Quantity: s.TotalRequiredQty, Unit: s.Unit, LineCount: s.LineCount,
		TargetPrice: e.TargetPrice, Currency: e.Currency,
		StartAt: e.StartAt, EndAt: e.EndAt, Deadline: s.Deadline,
		RemainingSeconds: s.RemainingSeconds, InvitedSuppliers: s.InvitedSupplierCount,
		ResponseSuppliers: s.BidsReceived, LowestPrice: s.BestBidPrice,
	}
	for _, sb := range d.Suppliers {
		if sb.SupplierID == supplierID {
			row.MyRank, row.MyLastBidPrice = sb.Rank, sb.BidPrice
			break
		}
	}
	if inv != nil {
		row.OptedOutAt, row.OptOutReason = inv.OptedOutAt, inv.OptOutReason
		row.AcceptedAt = inv.AcceptedAt
	}
	return row
}

// portalEventData is what every portal answer about one event is built
// from.
type portalEventData struct {
	lines   []sourcing.EventLine
	details sourcing.BidDetails
}

// loadPortalEventData computes events' lines and details as of now.
func loadPortalEventData(db *gorm.DB, events []models.BiddingEvent, now time.Time) (map[uint]portalEventData, error) {
	ids := make([]uint, len(events))
	for i, e := range events {
		ids[i] = e.ID
	}
	lines, err := sourcing.EventLines(db, ids)
	if err != nil {
		return nil, err
	}
	out := make(map[uint]portalEventData, len(events))
	for i := range events {
		e := &events[i]
		invites, err := sourcing.EventInvites(db, e.ID)
		if err != nil {
			return nil, err
		}
		d, err := sourcing.Details(db, e, lines[e.ID], invites, now)
		if err != nil {
			return nil, err
		}
		out[e.ID] = portalEventData{lines: lines[e.ID], details: d}
	}
	return out, nil
}

// ── The lists ───────────────────────────────────────────────────────────

// myInvites is the supplier's invites, keyed by event.
func myInvites(db *gorm.DB, supplierID uint) (map[uint]models.BiddingInvite, error) {
	var rows []models.BiddingInvite
	if err := db.Where("supplier_id = ?", supplierID).Find(&rows).Error; err != nil {
		return nil, err
	}
	out := make(map[uint]models.BiddingInvite, len(rows))
	for _, r := range rows {
		out[r.BiddingEventID] = r
	}
	return out, nil
}

// myBidEvents is the events the supplier has any offer on (its own bid,
// or a per-USN offer staff recorded for it).
func myBidEvents(db *gorm.DB, supplierID uint) (map[uint]bool, error) {
	var ids []uint
	if err := db.Model(&models.BiddingOffer{}).Where("supplier_id = ?", supplierID).
		Distinct().Pluck("bidding_event_id", &ids).Error; err != nil {
		return nil, err
	}
	out := make(map[uint]bool, len(ids))
	for _, id := range ids {
		out[id] = true
	}
	return out, nil
}

// bidPick decides whether a bid belongs on a list, from the supplier's
// invites and the events it has bid on.
type bidPick func(event models.BiddingEvent, invites map[uint]models.BiddingInvite, bids map[uint]bool) bool

// myBidRows is one of the bid lists for supplierID: the events it is
// invited to or has bid on that pick keeps, in one of statuses, deadline
// first.
func myBidRows(db *gorm.DB, supplierID uint, statuses []string, pick bidPick) ([]portalBidRow, error) {
	rows := []portalBidRow{}
	invites, err := myInvites(db, supplierID)
	if err != nil {
		return nil, err
	}
	bids, err := myBidEvents(db, supplierID)
	if err != nil {
		return nil, err
	}
	var ids []uint
	for id := range invites {
		ids = append(ids, id)
	}
	for id := range bids {
		if _, invited := invites[id]; !invited {
			ids = append(ids, id)
		}
	}
	if len(ids) == 0 {
		return rows, nil
	}
	var events []models.BiddingEvent
	if err := db.Where("id IN ? AND status IN ?", ids, statuses).Find(&events).Error; err != nil {
		return nil, err
	}
	data, err := loadPortalEventData(db, events, biddingNow())
	if err != nil {
		return nil, err
	}
	for i := range events {
		e := &events[i]
		if !pick(*e, invites, bids) {
			continue
		}
		var inv *models.BiddingInvite
		if v, ok := invites[e.ID]; ok {
			inv = &v
		}
		rows = append(rows, portalRow(e, data[e.ID].lines, data[e.ID].details, supplierID, inv))
	}
	sort.SliceStable(rows, func(i, j int) bool {
		a, b := rows[i].Deadline, rows[j].Deadline
		switch {
		case a == nil && b == nil:
			return rows[i].ID > rows[j].ID
		case a == nil:
			return false
		case b == nil:
			return true
		}
		return a.Before(*b)
	})
	return rows, nil
}

// listMyBids answers one of the bid lists for the caller (see myBidRows).
func listMyBids(c *gin.Context, statuses []string, pick bidPick) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	rows, err := myBidRows(config.DB, me.ID, statuses, pick)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, portalBidList{Items: rows})
}

// The Waiting for Bidding rule (the list, and the dashboard's invitations):
// scheduled or live bids the supplier is invited to, hasn't bid on and
// hasn't opted out of.
var (
	waitingStatuses = []string{
		models.BiddingStatusDraft,
		models.BiddingStatusScheduled,
		models.BiddingStatusLive,
	}
	waitingPick = bidPick(func(event models.BiddingEvent, invites map[uint]models.BiddingInvite, bids map[uint]bool) bool {
		inv, invited := invites[event.ID]
		return invited && inv.OptedOutAt == nil &&
			(event.Status == models.BiddingStatusDraft || !bids[event.ID])
	})
)

// GetMyWaitingBids handles GET /api/v0.1/supplier-portal/bids/waiting —
// Waiting for Bidding.
func GetMyWaitingBids(c *gin.Context) {
	listMyBids(c, waitingStatuses, waitingPick)
}

// GetMyOptedOutBids handles GET /api/v0.1/supplier-portal/bids/opted-out —
// the invitations the supplier declined (any visible status).
func GetMyOptedOutBids(c *gin.Context) {
	listMyBids(c, portalVisibleStatuses, optedOutPick)
}

// optedOutPick: invitations the supplier declined.
var optedOutPick = bidPick(func(event models.BiddingEvent, invites map[uint]models.BiddingInvite, _ map[uint]bool) bool {
	inv, invited := invites[event.ID]
	return invited && inv.OptedOutAt != nil
})

// GetMyActiveBids handles GET /api/v0.1/supplier-portal/bids/active —
// Active Bidding: live bids the supplier has bid on, with its rank.
func GetMyActiveBids(c *gin.Context) {
	listMyBids(c, activeStatuses, activePick)
}

// Active Bidding: live bids the supplier has bid on and not opted out of.
var (
	activeStatuses = []string{models.BiddingStatusLive}
	activePick     = bidPick(func(event models.BiddingEvent, invites map[uint]models.BiddingInvite, bids map[uint]bool) bool {
		inv, invited := invites[event.ID]
		return bids[event.ID] && (!invited || inv.OptedOutAt == nil)
	})
)
