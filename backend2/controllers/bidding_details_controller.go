package controllers

import (
	"context"
	"errors"
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/authn"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/sourcing"
	"backend2/models"
)

// bidding_details_controller.go backs the Active Bidding details page: one
// read with everything the page shows (GetBiddingEventDetails — summary
// cards, supplier ranking, price matrix, price trend, invites and each
// supplier's comment counts), and the event's invited suppliers.
// Pause / resume live in bidding_event_controller.go; comments on a
// supplier's bid are stored in bidding_invite_messages and mirrored as
// activity comments on entity type "biddinginvite"
// (bidding_message_controller.go/activity_comment_controller.go). See
// docs/bidding-details.md.
//
// Any staff token reads; inviting and un-inviting need
// rbac.PermSourcingBidWrite (routes.go).

var biddingInviteResource = dbmodel.ResourceName[models.BiddingInvite]()

// maxInvitesPerAdd caps one invite request.
const maxInvitesPerAdd = 50

var errInviteHasOffers = errors.New("this supplier has offers on the event; delete them before taking the invite back")

// writeInviteError answers the invites' own errors, else the offers'.
func writeInviteError(c *gin.Context, err error) {
	if errors.Is(err, errInviteHasOffers) {
		httpx.Fail(c, http.StatusConflict, "has_offers", err.Error())
		return
	}
	if errors.Is(err, sourcing.ErrNoInvitees) {
		httpx.Fail(c, http.StatusBadRequest, "no_invitees", err.Error())
		return
	}
	writeOfferError(c, err)
}

// biddingInviteView is an invite as the details page shows it: whether the
// supplier has bid, and their comment thread's counts for the caller.
type biddingInviteView struct {
	models.BiddingInvite
	HasBid         bool `json:"hasBid"`
	CommentCount   int  `json:"commentCount"`
	UnreadComments int  `json:"unreadComments"`
}

// biddingSupplierView is a ranked supplier bid with its comment thread
// (InviteID is the thread's entity id; 0 if the supplier has no invite).
type biddingSupplierView struct {
	sourcing.SupplierBid
	InviteID       uint `json:"inviteId"`
	CommentCount   int  `json:"commentCount"`
	UnreadComments int  `json:"unreadComments"`
}

// biddingDetailsDTO is GET /bidding-events/:id/details.
type biddingDetailsDTO struct {
	Event     biddingEventDTO       `json:"event"`
	Summary   sourcing.BidSummary   `json:"summary"`
	Suppliers []biddingSupplierView `json:"suppliers"`
	Invites   []biddingInviteView   `json:"invites"`
	Matrix    sourcing.BidMatrix    `json:"matrix"`
	Trend     sourcing.BidTrend     `json:"trend"`
	// Log is the event's on/off log, oldest first: started, each Bid Off
	// and Bid On, closed or cancelled — with when and by whom.
	Log []sourcing.BidLogEntry `json:"log"`
}

// inviteViews is event eventID's invites with, for the caller, their comment
// counts; bidders are the suppliers with an offer.
func inviteViews(ctx context.Context, claims *authn.Claims, eventID uint, bidders map[uint]bool) ([]biddingInviteView, error) {
	invites, err := sourcing.EventInvites(config.DB, eventID)
	if err != nil {
		return nil, err
	}
	ids := make([]uint, len(invites))
	for i, inv := range invites {
		ids[i] = inv.ID
	}
	counts, err := commentCounts(ctx, claims, biddingInviteResource, ids)
	if err != nil {
		return nil, err
	}
	out := make([]biddingInviteView, len(invites))
	for i, inv := range invites {
		n := counts[inv.ID]
		out[i] = biddingInviteView{
			BiddingInvite: inv, HasBid: bidders[inv.SupplierID],
			CommentCount: n.Total, UnreadComments: n.Unread,
		}
	}
	return out, nil
}

// eventBidders is the suppliers with any offer on event eventID.
func eventBidders(db *gorm.DB, eventID uint) (map[uint]bool, error) {
	var ids []uint
	if err := db.Model(&models.BiddingOffer{}).Where("bidding_event_id = ?", eventID).
		Distinct().Pluck("supplier_id", &ids).Error; err != nil {
		return nil, err
	}
	out := make(map[uint]bool, len(ids))
	for _, id := range ids {
		out[id] = true
	}
	return out, nil
}

// GetBiddingEventDetails handles GET /api/v0.1/bidding-events/:id/details —
// the Active Bidding details page in one read, computed server-side
// (sourcing.Details).
func GetBiddingEventDetails(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	out, err := loadBiddingDetails(c.Request.Context(), claims, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// loadBiddingDetails is GET /bidding-events/:id/details' answer for the
// caller (their comment counts); the Complete Bid and Approved Quotation
// detail reads it too (bid_quotation_controller.go).
func loadBiddingDetails(ctx context.Context, claims *authn.Claims, id uint) (biddingDetailsDTO, error) {
	event, err := loadBiddingEventDTO(config.DB, id)
	if err != nil {
		return biddingDetailsDTO{}, err
	}
	invites, err := sourcing.EventInvites(config.DB, id)
	if err != nil {
		return biddingDetailsDTO{}, err
	}
	details, err := sourcing.Details(config.DB, &event.BiddingEvent, event.Items, invites, biddingNow())
	if err != nil {
		return biddingDetailsDTO{}, err
	}
	bidders := map[uint]bool{}
	for _, s := range details.Suppliers {
		bidders[s.SupplierID] = true
	}
	views, err := inviteViews(ctx, claims, id, bidders)
	if err != nil {
		return biddingDetailsDTO{}, err
	}
	bySupplier := map[uint]biddingInviteView{}
	for _, v := range views {
		bySupplier[v.SupplierID] = v
	}
	suppliers := make([]biddingSupplierView, len(details.Suppliers))
	for i, s := range details.Suppliers {
		v := biddingSupplierView{SupplierBid: s}
		if inv, ok := bySupplier[s.SupplierID]; ok {
			v.InviteID, v.CommentCount, v.UnreadComments = inv.ID, inv.CommentCount, inv.UnreadComments
		}
		suppliers[i] = v
	}
	log, err := sourcing.BidLog(config.DB, &event.BiddingEvent)
	if err != nil {
		return biddingDetailsDTO{}, err
	}
	return biddingDetailsDTO{
		Event: event, Summary: details.Summary, Suppliers: suppliers, Invites: views,
		Matrix: details.Matrix, Trend: details.Trend, Log: log,
	}, nil
}

// invitesResponse is every invites answer: the event's invites.
type invitesResponse struct {
	Items []biddingInviteView `json:"items"`
}

func loadInvites(ctx context.Context, claims *authn.Claims, eventID uint) (invitesResponse, error) {
	bidders, err := eventBidders(config.DB, eventID)
	if err != nil {
		return invitesResponse{}, err
	}
	views, err := inviteViews(ctx, claims, eventID, bidders)
	return invitesResponse{Items: views}, err
}

// GetBiddingInvites handles GET /api/v0.1/bidding-events/:id/invites — the
// event's invited suppliers, oldest first.
func GetBiddingInvites(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	if err := config.DB.Select("id").First(&models.BiddingEvent{}, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	resp, err := loadInvites(c.Request.Context(), claims, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, resp)
}

// invitableEvent loads event id for an invite change: not closed or
// cancelled (a paused event still takes invites).
func invitableEvent(tx *gorm.DB, id uint) (models.BiddingEvent, error) {
	var e models.BiddingEvent
	if err := tx.First(&e, id).Error; err != nil {
		return e, err
	}
	if !e.Editable() && e.Status != models.BiddingStatusLive {
		return e, sourcing.ErrOfferClosed
	}
	return e, nil
}

// AddBiddingInvites handles POST /api/v0.1/bidding-events/:id/invites
// {supplierIds: [...]} — staff invite suppliers by hand; ones already
// invited are left as they are.
func AddBiddingInvites(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var body struct {
		SupplierIDs []uint `json:"supplierIds"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if len(body.SupplierIDs) == 0 || len(body.SupplierIDs) > maxInvitesPerAdd {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", "send between 1 and "+strconv.Itoa(maxInvitesPerAdd)+" supplierIds")
		return
	}
	var event models.BiddingEvent
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		var err error
		if event, err = invitableEvent(tx, id); err != nil {
			return err
		}
		for _, sid := range body.SupplierIDs {
			var s models.Supplier
			if err := tx.Select("id", "supplier_name").First(&s, sid).Error; err != nil {
				if errors.Is(err, gorm.ErrRecordNotFound) {
					return errOfferSupplier
				}
				return err
			}
			if _, err := sourcing.EnsureInvite(tx, &event, s.ID, s.SupplierName, models.BiddingInviteSourceManual, claims.Name, claims.Role); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		writeInviteError(c, err)
		return
	}
	resp, err := loadInvites(c.Request.Context(), claims, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: biddingEventResource, EntityID: id, Action: activity.ActionUpdate,
		OwnerID: event.OUId, OwnerGroupID: event.OUGid, RecordVersion: event.Version,
		Metadata: map[string]any{"invitedSupplierIds": body.SupplierIDs},
	})
	publishResourceChange("bidding_invite", id, 0, "update", resp)
	c.JSON(http.StatusOK, resp)
}

// DeleteBiddingInvite handles DELETE /api/v0.1/bidding-events/:id/invites/:supplierId
// — takes an invite back; refused while the supplier has offers on the event.
func DeleteBiddingInvite(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	n, err := strconv.ParseUint(c.Param("supplierId"), 10, 64)
	if err != nil || n == 0 {
		httpx.Fail(c, http.StatusBadRequest, "invalid_id", "supplierId must be a positive integer")
		return
	}
	supplierID := uint(n)
	var event models.BiddingEvent
	var invite models.BiddingInvite
	err = config.DB.Transaction(func(tx *gorm.DB) error {
		var err error
		if event, err = invitableEvent(tx, id); err != nil {
			return err
		}
		if err := tx.Where("bidding_event_id = ? AND supplier_id = ?", id, supplierID).First(&invite).Error; err != nil {
			return err
		}
		var offers int64
		if err := tx.Model(&models.BiddingOffer{}).
			Where("bidding_event_id = ? AND supplier_id = ?", id, supplierID).Count(&offers).Error; err != nil {
			return err
		}
		if offers > 0 {
			return errInviteHasOffers
		}
		if err := tx.Delete(&invite).Error; err != nil {
			return err
		}
		// A bid of non-verified lines that is going out keeps at least one
		// supplier: nobody else is invited automatically.
		if event.Status != models.BiddingStatusDraft {
			return sourcing.CheckInvitees(tx, id)
		}
		return nil
	})
	if err != nil {
		writeInviteError(c, err)
		return
	}
	resp, err := loadInvites(c.Request.Context(), claims, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: biddingEventResource, EntityID: id, Action: activity.ActionUpdate,
		OwnerID: event.OUId, OwnerGroupID: event.OUGid, RecordVersion: event.Version,
		Metadata: map[string]any{"uninvitedSupplierId": supplierID},
	})
	publishResourceChange("bidding_invite", id, 0, "update", resp)
	c.JSON(http.StatusOK, resp)
}

// GetBiddingSupplierSuggestions handles
// GET /api/v0.1/bidding-events/:id/supplier-suggestions?search=&page=&pageSize=
// — Launch Bidding's "System Suggest Suppliers" popup: the active suppliers
// who offered on an earlier event or have a price quotation for the event's
// items ("repeat"), and one page of every active supplier (sourcing.
// SuggestSuppliers). The ticked ones are invited with POST .../invites.
func GetBiddingSupplierSuggestions(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	if err := config.DB.Select("id").First(&models.BiddingEvent{}, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	out, err := sourcing.SuggestSuppliers(config.DB, id, c.Query("search"), page, pageSize)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// GetItemGroupSupplierSuggestions handles
// GET /api/v0.1/item-groups/:id/supplier-suggestions?search=&page=&pageSize=
// — the "System Suggest Suppliers" popup for a group that is not a bid yet
// (Launch Bidding opened from Item's Groups): the same two lists as
// GetBiddingSupplierSuggestions, worked out from the group's USNs.
func GetItemGroupSupplierSuggestions(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	if err := config.DB.Select("id").First(&models.ItemGroup{}, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	out, err := sourcing.SuggestSuppliersForGroup(config.DB, id, c.Query("search"), page, pageSize)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}

// GetUnsSupplierSuggestions handles
// GET /api/v0.1/uns-pool/:id/supplier-suggestions?search=&page=&pageSize=
// — the "System Suggest Suppliers" popup for one pool USN that is not in a
// bid yet (Launch Bidding opened from the USN Pool): the same two lists as
// GetBiddingSupplierSuggestions, worked out from that USN.
func GetUnsSupplierSuggestions(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	if err := config.DB.Select("id").First(&models.Item{}, id).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	out, err := sourcing.SuggestSuppliersForItems(config.DB, []uint{id}, c.Query("search"), page, pageSize)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, out)
}
