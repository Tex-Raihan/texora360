package controllers

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/httpx"
	"backend2/internal/sourcing"
	"backend2/models"
)

// supplier_portal_bid_details_controller.go is one bid on the supplier
// portal (Bid Details, Active Bidding details) and the supplier's own bid
// on it:
//
//	GET    /supplier-portal/bids/:id          the bid, its lines, the ranking, what may be done
//	PUT    /supplier-portal/bids/:id/offer    join or revise: {price, currency}
//	DELETE /supplier-portal/bids/:id/offer    withdraw
//	POST   /supplier-portal/bids/:id/opt-out  decline the invitation: {reason}
//
// :id is the bidding event's id. A supplier sees an event once it is
// scheduled, live or closed, and only if it is invited or has an offer on
// it. The supplier's own bid is an event-level offer (models.BiddingOffer
// with no USN) — the same row Launch Bidding's Add Supplier popup writes —
// so staff pages see it, rank it and price-trend it as any other offer.
// Competitors are listed with name, country, rank and price (as the
// portal's design shows them).

var (
	errBidNotStarted  = errors.New("bidding on this item hasn't started yet")
	errBidCurrency    = errors.New("bid in the bidding event's currency")
	errBidPrice       = errors.New("price must be greater than 0")
	errNoMyBid        = errors.New("you have no bid on this item")
	errOptOutHasBid   = errors.New("withdraw your bid before opting out")
	errOptOutEnded    = errors.New("this bidding has ended")
	errOptOutReason   = errors.New("reason must be at most 500 characters")
	errNotInvitedToBe = errors.New("you are not invited to this bidding")
)

// portalVisibleStatuses are the event statuses a supplier may see.
var portalVisibleStatuses = []string{
	models.BiddingStatusDraft,
	models.BiddingStatusScheduled, models.BiddingStatusLive, models.BiddingStatusClosed,
}

// writePortalBidError answers the portal bidding errors, else the offers'.
func writePortalBidError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, errBidNotStarted):
		httpx.Fail(c, http.StatusConflict, "bidding_not_started", err.Error())
	case errors.Is(err, errBidCurrency):
		httpx.Fail(c, http.StatusUnprocessableEntity, "invalid_currency", err.Error())
	case errors.Is(err, errBidPrice):
		httpx.Fail(c, http.StatusBadRequest, "invalid_price", err.Error())
	case errors.Is(err, errNoMyBid):
		httpx.Fail(c, http.StatusNotFound, "no_bid", err.Error())
	case errors.Is(err, errOptOutHasBid):
		httpx.Fail(c, http.StatusConflict, "has_bid", err.Error())
	case errors.Is(err, errOptOutEnded):
		httpx.Fail(c, http.StatusConflict, "bidding_ended", err.Error())
	case errors.Is(err, errOptOutReason):
		httpx.Fail(c, http.StatusBadRequest, "invalid_reason", err.Error())
	case errors.Is(err, errNotInvitedToBe):
		httpx.Fail(c, http.StatusForbidden, "not_invited", err.Error())
	default:
		writeOfferError(c, err)
	}
}

// ── Response shapes ─────────────────────────────────────────────────────

// portalBidSpecField is one line of the Item Information panel. Its label,
// value and column come from the item's category-specific Add Item fields.
type portalBidSpecField struct {
	Key   string `json:"key"`
	Label string `json:"label"`
	Value string `json:"value"`
	Side  string `json:"side"`
}

// portalBidLine is one USN the bid covers.
type portalBidLine struct {
	ItemID      uint                 `json:"itemId"`
	Usn         string               `json:"usn"`
	ItemName    string               `json:"itemName"`
	Description string               `json:"description"`
	Category    string               `json:"category"`
	Buyer       string               `json:"buyer"`
	Quantity    float64              `json:"quantity"`
	Unit        string               `json:"unit"`
	Spec        []portalBidSpecField `json:"spec"`
}

// portalBidAttachment is an item picture (Kind "image") or one of the
// buyer's documents shared with suppliers (Kind "buyerDocument").
type portalBidAttachment struct {
	Name string `json:"name"`
	URL  string `json:"url"`
	Kind string `json:"kind"`
}

// portalBidCompany is who posted the bid: the lines' factory. Address is ""
// when the factory isn't on file or has none.
type portalBidCompany struct {
	Name    string `json:"name"`
	Address string `json:"address"`
}

// portalMyOffer is the caller's own bid: its event-level offer.
// NegotiatedPrice is set when staff negotiated it down; UnitPrice is what
// it is ranked on.
type portalMyOffer struct {
	OfferID         uint      `json:"offerId"`
	Price           float64   `json:"price"`
	NegotiatedPrice float64   `json:"negotiatedPrice"`
	UnitPrice       float64   `json:"unitPrice"`
	Currency        string    `json:"currency"`
	SubmittedAt     time.Time `json:"submittedAt"`
	UpdatedAt       time.Time `json:"updatedAt"`
}

// portalBidSupplier is one supplier's bid in the ranking, cheapest first.
type portalBidSupplier struct {
	Rank         int     `json:"rank"`
	SupplierName string  `json:"supplierName"`
	Country      string  `json:"country"`
	BidPrice     float64 `json:"bidPrice"`
	TotalValue   float64 `json:"totalValue"`
	IsLowest     bool    `json:"isLowest"`
	IsMine       bool    `json:"isMine"`
}

// portalBidActions is which buttons the caller may use now.
type portalBidActions struct {
	CanBid      bool `json:"canBid"`      // join: no bid yet, bidding open
	CanRevise   bool `json:"canRevise"`   // has a bid, bidding open
	CanWithdraw bool `json:"canWithdraw"` // has a bid, bidding open
	CanOptOut   bool `json:"canOptOut"`   // invited, no bid, not ended, not opted out
}

// portalBidDetail is GET /supplier-portal/bids/:id — Bid Details and
// Active Bidding details in one shape. DeliveryDate (YYYY-MM-DD) comes from
// the cost sheets' Order Breakdown PCD dates, and PaymentTerms from the cost
// sheets' Payment Term; each is "" when there is none. Delivery Address and
// Note have no source in the system yet, so they are always empty.
type portalBidDetail struct {
	portalBidRow
	Source           string                `json:"source"` // Nominated / Non-Nominated / Mixed
	PostedOn         *time.Time            `json:"postedOn"`
	Company          portalBidCompany      `json:"company"`
	Lines            []portalBidLine       `json:"lines"`
	TestRequirements []string              `json:"testRequirements"`
	Certificates     []string              `json:"certificates"`
	PaymentTerms     string                `json:"paymentTerms"`
	DeliveryDate     string                `json:"deliveryDate"`
	DeliveryAddress  string                `json:"deliveryAddress"`
	Note             string                `json:"note"`
	Attachments      []portalBidAttachment `json:"attachments"`
	Invited          bool                  `json:"invited"`
	MyOffer          *portalMyOffer        `json:"myOffer"`
	Suppliers        []portalBidSupplier   `json:"suppliers"`
	Actions          portalBidActions      `json:"actions"`
}

// ── Building them ───────────────────────────────────────────────────────

// biddingOpen is whether event e takes a supplier's bid changes now: live
// and not paused.
func biddingOpen(e *models.BiddingEvent) bool {
	return e.Status == models.BiddingStatusLive && !e.Paused()
}

// portalEvent loads event id as supplierID may see it: scheduled, live or
// closed, and invited or holding an offer — else gorm.ErrRecordNotFound
// (a 404, so ids of other bids don't leak). inv is nil when not invited.
func portalEvent(db *gorm.DB, id, supplierID uint) (models.BiddingEvent, *models.BiddingInvite, error) {
	var e models.BiddingEvent
	if err := db.Where("status IN ?", portalVisibleStatuses).First(&e, id).Error; err != nil {
		return e, nil, err
	}
	var inv models.BiddingInvite
	err := db.Where("bidding_event_id = ? AND supplier_id = ?", id, supplierID).Take(&inv).Error
	switch {
	case err == nil:
		return e, &inv, nil
	case !errors.Is(err, gorm.ErrRecordNotFound):
		return e, nil, err
	}
	var n int64
	if err := db.Model(&models.BiddingOffer{}).
		Where("bidding_event_id = ? AND supplier_id = ?", id, supplierID).Count(&n).Error; err != nil {
		return e, nil, err
	}
	if n == 0 {
		return e, nil, gorm.ErrRecordNotFound
	}
	return e, nil, nil
}

// myEventOffer is the supplier's own bid on event eventID (its event-level
// offer); found is false when it has none.
func myEventOffer(db *gorm.DB, eventID, supplierID uint) (models.BiddingOffer, bool, error) {
	var o models.BiddingOffer
	err := db.Where("bidding_event_id = ? AND supplier_id = ? AND item_id IS NULL", eventID, supplierID).Take(&o).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return o, false, nil
	}
	return o, err == nil, err
}

// buildPortalBidDetail is event e's details for supplier me.
func buildPortalBidDetail(db *gorm.DB, e *models.BiddingEvent, inv *models.BiddingInvite, me portalBidder) (portalBidDetail, error) {
	data, err := loadPortalEventData(db, []models.BiddingEvent{*e}, biddingNow())
	if err != nil {
		return portalBidDetail{}, err
	}
	lines, d := data[e.ID].lines, data[e.ID].details
	out := portalBidDetail{
		portalBidRow:     portalRow(e, lines, d, me.ID, inv),
		Source:           d.Summary.Source,
		PostedOn:         e.LaunchedAt,
		DeliveryDate:     d.Summary.DeliveryDate,
		TestRequirements: []string{},
		Certificates:     []string{},
		Lines:            make([]portalBidLine, 0, len(lines)),
		Attachments:      []portalBidAttachment{},
		Suppliers:        make([]portalBidSupplier, 0, len(d.Suppliers)),
		Invited:          inv != nil,
	}
	if out.PaymentTerms, err = sourcing.PaymentTerms(db, e.ID); err != nil {
		return out, err
	}
	if out.PostedOn == nil {
		out.PostedOn = e.StartAt
	}

	itemIDs := make([]uint, 0, len(lines))
	factories := []string{}
	for _, l := range lines {
		itemIDs = append(itemIDs, l.ItemID)
		if f := strings.TrimSpace(l.Factory); f != "" {
			factories = append(factories, f)
		}
		spec := []portalBidSpecField{}
		for _, f := range l.CategoryStatus().Fields {
			spec = append(spec, portalBidSpecField{
				Key: f.Key, Label: f.Label, Value: f.Value, Side: f.Side,
			})
		}
		out.Lines = append(out.Lines, portalBidLine{
			ItemID: l.ItemID, Usn: l.Usn, ItemName: l.ItemName, Description: l.Description,
			Category: sourcing.SectionLabel(l.Category), Buyer: l.Buyer,
			Quantity: l.Qty, Unit: l.Unit, Spec: spec,
		})
	}
	if out.Company, err = bidCompany(db, factories); err != nil {
		return out, err
	}
	if out.Attachments, err = bidAttachments(db, itemIDs); err != nil {
		return out, err
	}
	// What the items' buyer asks of a supplier: its documents (the revisions
	// the bid went live with), tests and certificates.
	docs, err := sourcing.LoadBidDocuments(db, e, itemIDs, biddingNow())
	if err != nil {
		return out, err
	}
	for _, doc := range docs {
		out.Attachments = append(out.Attachments, portalBidAttachment{Name: doc.Name(), URL: doc.FileURL, Kind: "buyerDocument"})
	}
	reqs, err := sourcing.LoadBidRequirements(db, itemIDs)
	if err != nil {
		return out, err
	}
	out.TestRequirements, out.Certificates = reqs.Tests, reqs.Certificates

	// The ranking, with each supplier's country.
	ids := make([]uint, len(d.Suppliers))
	for i, s := range d.Suppliers {
		ids[i] = s.SupplierID
	}
	countries := map[uint]string{}
	if len(ids) > 0 {
		var rows []models.Supplier
		if err := db.Select("id", "country").Where("id IN ?", ids).Find(&rows).Error; err != nil {
			return out, err
		}
		for _, r := range rows {
			countries[r.ID] = r.Country
		}
	}
	for _, s := range d.Suppliers {
		out.Suppliers = append(out.Suppliers, portalBidSupplier{
			Rank: s.Rank, SupplierName: s.SupplierName, Country: countries[s.SupplierID],
			BidPrice: s.BidPrice, TotalValue: s.TotalBidValue,
			IsLowest: s.Rank == 1, IsMine: s.SupplierID == me.ID,
		})
	}

	o, found, err := myEventOffer(db, e.ID, me.ID)
	if err != nil {
		return out, err
	}
	if found {
		out.MyOffer = &portalMyOffer{
			OfferID: o.ID, Price: o.OfferPrice, NegotiatedPrice: o.NegotiatedPrice,
			UnitPrice: o.UnitPrice(), Currency: e.Currency,
			SubmittedAt: o.CreatedAt, UpdatedAt: o.UpdatedAt,
		}
	}
	open := biddingOpen(e)
	notOptedOut := inv == nil || inv.OptedOutAt == nil
	out.Actions = portalBidActions{
		CanBid:      open && inv != nil && inv.OptedOutAt == nil && !found,
		CanRevise:   open && notOptedOut && found,
		CanWithdraw: open && notOptedOut && found,
		CanOptOut: inv != nil && inv.OptedOutAt == nil &&
			(e.Status == models.BiddingStatusScheduled || e.Status == models.BiddingStatusLive),
	}
	return out, nil
}

// bidCompany is who posted a bid: its lines' factory (the full name when
// the factory is on file) and address, or the factories' joined when there
// are several.
func bidCompany(db *gorm.DB, factories []string) (portalBidCompany, error) {
	seen := map[string]bool{}
	var names []string
	for _, f := range factories {
		if !seen[f] {
			seen[f] = true
			names = append(names, f)
		}
	}
	if len(names) == 0 {
		return portalBidCompany{}, nil
	}
	var rows []models.Factory
	if err := db.Where("full_name IN ? OR short_name IN ?", names, names).Find(&rows).Error; err != nil {
		return portalBidCompany{}, err
	}
	onFile := map[string]models.Factory{}
	for _, r := range rows {
		onFile[r.FullName] = r
		if r.ShortName != "" {
			onFile[r.ShortName] = r
		}
	}
	var addresses []string
	added := map[uint]bool{}
	for i, n := range names {
		f, ok := onFile[n]
		if !ok {
			continue
		}
		names[i] = f.FullName
		// Lines may name one factory both ways; list its address once. The
		// card shows one line, so line breaks become spaces.
		if address := strings.Join(strings.Fields(f.Address), " "); address != "" && !added[f.ID] {
			added[f.ID] = true
			addresses = append(addresses, address)
		}
	}
	return portalBidCompany{Name: strings.Join(names, ", "), Address: strings.Join(addresses, "; ")}, nil
}

// bidAttachments is the lines' item pictures.
func bidAttachments(db *gorm.DB, itemIDs []uint) ([]portalBidAttachment, error) {
	out := []portalBidAttachment{}
	if len(itemIDs) == 0 {
		return out, nil
	}
	var items []models.Item
	if err := db.Select("id", "usn", "item_image", "image_path").Where("id IN ?", itemIDs).
		Order("id ASC").Find(&items).Error; err != nil {
		return nil, err
	}
	for _, it := range items {
		for _, url := range []string{it.ItemImage, it.ImagePath} {
			if url = strings.TrimSpace(url); url != "" {
				out = append(out, portalBidAttachment{Name: it.Usn + " image", URL: url, Kind: "image"})
			}
		}
	}
	return out, nil
}

// answerPortalBid writes event id's details for me.
func answerPortalBid(c *gin.Context, status int, id uint, me portalBidder) {
	e, inv, err := portalEvent(config.DB, id, me.ID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out, err := buildPortalBidDetail(config.DB, &e, inv, me)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(status, out)
}

// GetMyBid handles GET /api/v0.1/supplier-portal/bids/:id — one bid as
// Bid Details / Active Bidding details show it.
func GetMyBid(c *gin.Context) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	answerPortalBid(c, http.StatusOK, id, me)
}

// ── Writes ──────────────────────────────────────────────────────────────

// openPortalEvent loads event id for a bid change by supplierID: visible
// to it, live and not paused.
func openPortalEvent(tx *gorm.DB, id, supplierID uint) (models.BiddingEvent, *models.BiddingInvite, error) {
	var locked models.BiddingEvent
	if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).First(&locked, id).Error; err != nil {
		return locked, nil, err
	}
	e, inv, err := portalEvent(tx, id, supplierID)
	if err != nil {
		return e, nil, err
	}
	switch {
	case e.Status == models.BiddingStatusScheduled:
		return e, inv, errBidNotStarted
	case e.Paused():
		return e, inv, sourcing.ErrOfferPaused
	case e.Status != models.BiddingStatusLive:
		return e, inv, sourcing.ErrOfferClosed
	}
	return e, inv, nil
}

// myBidBody is PUT /supplier-portal/bids/:id/offer's body. Currency may be
// left out; when given it must be the event's.
type myBidBody struct {
	Price    float64 `json:"price"`
	Currency string  `json:"currency"`
}

// PutMyBid handles PUT /api/v0.1/supplier-portal/bids/:id/offer
// {price, currency} — joins the bid (201) or revises the caller's price
// (200). Joining also takes back an opt-out. A revision replaces any price
// staff negotiated: the supplier's new price is what is ranked.
func PutMyBid(c *gin.Context) {
	claims, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var body myBidBody
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if !(body.Price > 0) {
		writePortalBidError(c, errBidPrice)
		return
	}
	now := biddingNow()
	var o models.BiddingOffer
	var before []byte
	var created bool
	var resp offersResponse
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		e, inv, err := openPortalEvent(tx, id, me.ID)
		if err != nil {
			return err
		}
		if cur := strings.ToUpper(strings.TrimSpace(body.Currency)); cur != "" && cur != e.Currency {
			return errBidCurrency
		}
		if inv == nil {
			return errNotInvitedToBe
		}
		if inv.OptedOutAt != nil {
			if err := tx.Model(&models.BiddingInvite{}).Where("id = ?", inv.ID).
				UpdateColumns(map[string]any{"opted_out_at": nil, "opt_out_reason": ""}).Error; err != nil {
				return err
			}
		}
		var found bool
		if o, found, err = myEventOffer(tx, e.ID, me.ID); err != nil {
			return err
		}
		if !found {
			created = true
			o = models.BiddingOffer{
				BiddingEventID: e.ID, SupplierID: me.ID, SupplierName: me.Name,
				OfferDate: &now, OfferPrice: body.Price,
			}
			if err := checkTarget(&e, &o); err != nil {
				return err
			}
			if err := checkTarget(&e, &o); err != nil {
				return err
			}
			if err := sourcing.CheckOffer(tx, &e, &o); err != nil {
				return err
			}
			// The event's ownership, as staff-recorded offers and invites
			// carry it, so the offer reads like any other on staff pages.
			o.OUId, o.OUName, o.OUGid = e.OUId, e.OUName, e.OUGid
			o.Visibility = true
			o.CreatedByName, o.CreatedByRole = claims.Name, claims.Role
			o.UpdatedByName, o.UpdatedByRole = claims.Name, claims.Role
			if err := tx.Create(&o).Error; err != nil {
				return err
			}
		} else {
			before = activity.Snapshot(&o)
			o.OfferPrice, o.NegotiatedPrice, o.OfferDate = body.Price, 0, &now
			if err := checkTarget(&e, &o); err != nil {
				return err
			}
			if err := checkTarget(&e, &o); err != nil {
				return err
			}
			o.UpdatedByName, o.UpdatedByRole = claims.Name, claims.Role
			o.Version++
			if err := tx.Save(&o).Error; err != nil {
				return err
			}
		}
		if err := afterOfferSaved(tx, &e, &o, true, claims.Name, claims.Role); err != nil {
			return err
		}
		resp, err = loadOffers(tx, e.ID)
		return err
	})
	if err != nil {
		writePortalBidError(c, err)
		return
	}
	action, publish, status := activity.ActionUpdate, "update", http.StatusOK
	if created {
		action, publish, status = activity.ActionCreate, "create", http.StatusCreated
	}
	logRequestActivity(c, activityEntry{
		EntityType: biddingOfferResource, EntityID: o.ID, Action: action,
		BeforeJSON: before, After: &o, OwnerID: o.OUId, OwnerGroupID: o.OUGid, RecordVersion: o.Version,
	})
	publishOfferChange(publish, id, resp)
	answerPortalBid(c, status, id, me)
}

// JoinMyBid handles POST /api/v0.1/supplier-portal/bids/:id/join. It records
// the supplier's intention to participate without requiring a price offer.
func JoinMyBid(c *gin.Context) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		e, inv, err := portalEvent(tx, id, me.ID)
		if err != nil {
			return err
		}
		if inv == nil {
			return errNotInvitedToBe
		}
		if e.Status != models.BiddingStatusScheduled && e.Status != models.BiddingStatusLive {
			return errOptOutEnded
		}
		if inv.AcceptedAt != nil && inv.OptedOutAt == nil {
			return nil
		}
		now := biddingNow()
		return tx.Model(&models.BiddingInvite{}).Where("id = ?", inv.ID).UpdateColumns(map[string]any{
			"accepted_at": now, "opted_out_at": nil, "opt_out_reason": "",
		}).Error
	})
	if err != nil {
		writePortalBidError(c, err)
		return
	}
	publishResourceChange("bidding_invite", id, 0, "update",
		gin.H{"eventId": id, "supplierId": me.ID, "accepted": true})
	answerPortalBid(c, http.StatusOK, id, me)
}

// OptOutOfBid handles POST /api/v0.1/supplier-portal/bids/:id/opt-out
// {reason} — declines the invitation without deleting the supplier's offer.
// The bid leaves the supplier's active list and remains visible to staff in
// the event details/history. Refused once bidding has ended.
func OptOutOfBid(c *gin.Context) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var body struct {
		Reason string `json:"reason"`
	}
	if c.Request.ContentLength > 0 {
		if err := c.ShouldBindJSON(&body); err != nil {
			httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
			return
		}
	}
	reason := strings.TrimSpace(body.Reason)
	if len([]rune(reason)) > 500 {
		writePortalBidError(c, errOptOutReason)
		return
	}
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		e, inv, err := portalEvent(tx, id, me.ID)
		if err != nil {
			return err
		}
		if inv == nil {
			return errNotInvitedToBe
		}
		if e.Status != models.BiddingStatusScheduled && e.Status != models.BiddingStatusLive {
			return errOptOutEnded
		}
		if inv.OptedOutAt != nil {
			return nil
		}
		now := biddingNow()
		return tx.Model(&models.BiddingInvite{}).Where("id = ?", inv.ID).
			UpdateColumns(map[string]any{"opted_out_at": now, "opt_out_reason": reason}).Error
	})
	if err != nil {
		writePortalBidError(c, err)
		return
	}
	publishResourceChange("bidding_invite", id, 0, "update",
		gin.H{"eventId": id, "supplierId": me.ID, "optedOut": true})
	answerPortalBid(c, http.StatusOK, id, me)
}

// WithdrawMyBid handles DELETE /api/v0.1/supplier-portal/bids/:id/offer —
// takes the caller's own bid back while bidding is open. Offers staff
// recorded for it per USN are left alone.
func WithdrawMyBid(c *gin.Context) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var o models.BiddingOffer
	var resp offersResponse
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		e, _, err := openPortalEvent(tx, id, me.ID)
		if err != nil {
			return err
		}
		var found bool
		if o, found, err = myEventOffer(tx, e.ID, me.ID); err != nil {
			return err
		}
		if !found {
			return errNoMyBid
		}
		if err := tx.Delete(&o).Error; err != nil {
			return err
		}
		resp, err = loadOffers(tx, e.ID)
		return err
	})
	if err != nil {
		writePortalBidError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: biddingOfferResource, EntityID: o.ID, Action: activity.ActionDelete,
		BeforeJSON: activity.Snapshot(&o), OwnerID: o.OUId, OwnerGroupID: o.OUGid,
	})
	publishOfferChange("delete", id, resp)
	answerPortalBid(c, http.StatusOK, id, me)
}
