package controllers

import (
	"errors"
	"fmt"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/config"
	"backend2/internal/platform/httpx"
	"backend2/internal/sourcing"
	"backend2/models"
)

// supplier_portal_dashboard_controller.go is the supplier portal's
// Dashboard (texora360/lib/external_supplier/portal/pages/dashboard):
//
//	GET  /supplier-portal/dashboard           header, KPI cards, bidding items, approved prices
//	GET  /supplier-portal/notifications       the Notifications panel
//	POST /supplier-portal/notifications/read  "Mark all read"
//
// Bookings, PI, LC and payments are not built yet: their KPIs answer 0 with
// upcoming set, and they raise no notifications.

const (
	// dashboardBiddingItems is how many invitations "Current Price Bidding
	// Items" shows; dashboardApprovedPrices how many approved prices.
	dashboardBiddingItems   = 5
	dashboardApprovedPrices = 10
	// maxPortalNotifications caps the Notifications panel.
	maxPortalNotifications = 30
	// portalNotificationsReadEntity is the comment_reads entity type that
	// keeps how far a supplier user has read its notifications (entity id =
	// the supplier's id).
	portalNotificationsReadEntity = "supplier_notifications"
	// approvedPriceAwaitingBooking is every approved price's status until
	// bookings exist.
	approvedPriceAwaitingBooking = "awaiting_booking"
)

// ── Dashboard ───────────────────────────────────────────────────────────

// dashboardKpi is one KPI card. Upcoming marks a figure whose module is not
// built yet (Value is then 0).
type dashboardKpi struct {
	Key      string  `json:"key"`
	Label    string  `json:"label"`
	Value    float64 `json:"value"`
	Upcoming bool    `json:"upcoming"`
}

// portalApprovedPrice is one row of "Approved prices List": one of the
// supplier's awards on an approved quotation.
type portalApprovedPrice struct {
	QuotationID string     `json:"quotationId"` // the quotation code, e.g. PQ-0003
	EventID     uint       `json:"eventId"`
	BidID       string     `json:"bidId"` // the bidding event's code
	Buyer       string     `json:"buyer"`
	Category    string     `json:"category"`
	ItemName    string     `json:"itemName"`
	Usn         string     `json:"usn"`
	Factory     string     `json:"factory"`
	UnitPrice   float64    `json:"unitPrice"`
	Currency    string     `json:"currency"`
	TotalQty    float64    `json:"totalQty"`
	Unit        string     `json:"unit"`
	TotalValue  float64    `json:"totalValue"`
	ApprovedAt  *time.Time `json:"approvedAt"`
	// Status is "awaiting_booking" until bookings are built.
	Status      string `json:"status"`
	StatusLabel string `json:"statusLabel"`
}

type supplierDashboard struct {
	SupplierName   string                `json:"supplierName"`
	Kpis           []dashboardKpi        `json:"kpis"`
	BiddingItems   []portalBidRow        `json:"biddingItems"`
	ApprovedPrices []portalApprovedPrice `json:"approvedPrices"`
}

// approvedAwardRow is one of a supplier's awards on an approved quotation.
type approvedAwardRow struct {
	ID            uint
	ItemID        uint
	Qty           float64
	ApprovedPrice float64
	Value         float64
	QuotationCode string
	Currency      string
	ApprovedAt    *time.Time
	EventID       uint
	EventCode     string
}

// myApprovedPrices is every award of supplierID on an approved quotation,
// newest first, with its line's details.
func myApprovedPrices(db *gorm.DB, supplierID uint) ([]portalApprovedPrice, error) {
	var rows []approvedAwardRow
	if err := db.Table("bid_quotation_awards AS a").
		Joins("JOIN bid_quotations AS q ON q.id = a.bid_quotation_id AND q.deleted_at IS NULL").
		Joins("JOIN bidding_events AS e ON e.id = q.bidding_event_id").
		Where("a.deleted_at IS NULL AND a.supplier_id = ? AND q.status = ?", supplierID, models.BidQuotationStatusApproved).
		Select(`a.id AS id, a.item_id AS item_id, a.qty AS qty, a.approved_price AS approved_price,
			a.value AS value, q.code AS quotation_code, q.currency AS currency,
			q.approved_at AS approved_at, q.bidding_event_id AS event_id, e.code AS event_code`).
		Order("q.approved_at DESC, a.id DESC").Scan(&rows).Error; err != nil {
		return nil, err
	}
	out := make([]portalApprovedPrice, 0, len(rows))
	if len(rows) == 0 {
		return out, nil
	}
	eventIDs := make([]uint, 0, len(rows))
	seen := map[uint]bool{}
	for _, r := range rows {
		if !seen[r.EventID] {
			seen[r.EventID] = true
			eventIDs = append(eventIDs, r.EventID)
		}
	}
	lines, err := sourcing.EventLines(db, eventIDs)
	if err != nil {
		return nil, err
	}
	byItem := map[uint]sourcing.EventLine{}
	for _, ls := range lines {
		for _, l := range ls {
			byItem[l.ItemID] = l
		}
	}
	for _, r := range rows {
		l := byItem[r.ItemID]
		value := r.Value
		if value == 0 {
			value = r.Qty * r.ApprovedPrice
		}
		out = append(out, portalApprovedPrice{
			QuotationID: r.QuotationCode, EventID: r.EventID, BidID: r.EventCode,
			Buyer: l.Buyer, Category: sourcing.SectionLabel(l.Category), ItemName: l.ItemName,
			Usn: l.Usn, Factory: l.Factory,
			UnitPrice: r.ApprovedPrice, Currency: r.Currency, TotalQty: r.Qty, Unit: l.Unit,
			TotalValue: value, ApprovedAt: r.ApprovedAt,
			Status: approvedPriceAwaitingBooking, StatusLabel: "Awaiting booking",
		})
	}
	return out, nil
}

// GetMyDashboard handles GET /api/v0.1/supplier-portal/dashboard — the
// header's supplier name, the six KPI cards, the first invitations
// ("Current Price Bidding Items", the Waiting for Bidding rows) and the
// latest approved prices.
func GetMyDashboard(c *gin.Context) {
	_, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	waiting, err := myBidRows(config.DB, me.ID, waitingStatuses, waitingPick)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	approved, err := myApprovedPrices(config.DB, me.ID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out := supplierDashboard{
		SupplierName: me.Name,
		Kpis: []dashboardKpi{
			{Key: "biddingInvitations", Label: "Bidding invitations", Value: float64(len(waiting))},
			{Key: "approvedPrices", Label: "Approved prices", Value: float64(len(approved))},
			{Key: "bookingsToAction", Label: "Bookings to action", Upcoming: true},
			{Key: "piAwaitingApproval", Label: "PI awaiting approval", Upcoming: true},
			{Key: "openLcs", Label: "Open LCs", Upcoming: true},
			{Key: "paymentDue", Label: "Payment due to you", Upcoming: true},
		},
		BiddingItems:   waiting,
		ApprovedPrices: approved,
	}
	if len(out.BiddingItems) > dashboardBiddingItems {
		out.BiddingItems = out.BiddingItems[:dashboardBiddingItems]
	}
	if len(out.ApprovedPrices) > dashboardApprovedPrices {
		out.ApprovedPrices = out.ApprovedPrices[:dashboardApprovedPrices]
	}
	c.JSON(http.StatusOK, out)
}

// ── Notifications ───────────────────────────────────────────────────────

// Notification types.
const (
	portalNoticeInvite   = "bid_invitation"
	portalNoticeApproved = "price_approved"
	portalNoticeAccount  = "account_approved"
	// A Business Configuration change the CEO approved or someone rejected.
	portalNoticeBusinessChange = "business_config_change"
	// A booking the merchandiser made with the supplier.
	portalNoticeBooking = "material_booking"
)

// portalNotification is one row of the Notifications panel. EventID is the
// bid it is about (0 when none), for opening it.
type portalNotification struct {
	ID        string    `json:"id"`
	Type      string    `json:"type"`
	Title     string    `json:"title"`
	Message   string    `json:"message"`
	CreatedAt time.Time `json:"createdAt"`
	IsRead    bool      `json:"isRead"`
	EventID   uint      `json:"eventId"`
}

type portalNotifications struct {
	Items      []portalNotification `json:"items"`
	HasUnread  bool                 `json:"hasUnread"`
	LastReadAt *time.Time           `json:"lastReadAt"`
}

// noticeDate is a notification's date, e.g. "5 Aug 2026".
func noticeDate(t *time.Time) string {
	if t == nil {
		return "-"
	}
	return t.Format("2 Jan 2006")
}

// noticePrice is a price with at least two decimals, e.g. 1.2 → "1.20".
func noticePrice(p float64) string {
	s := strconv.FormatFloat(p, 'f', -1, 64)
	switch dot := strings.IndexByte(s, '.'); {
	case dot < 0:
		return s + ".00"
	case len(s)-dot == 2:
		return s + "0"
	}
	return s
}

// noticeQty is a quantity with thousands separators, e.g. 6000 → "6,000".
func noticeQty(q float64) string {
	if q != float64(int64(q)) {
		return strconv.FormatFloat(q, 'f', 2, 64)
	}
	digits := strconv.FormatInt(int64(q), 10)
	neg := strings.HasPrefix(digits, "-")
	digits = strings.TrimPrefix(digits, "-")
	var b strings.Builder
	for i, d := range digits {
		if i > 0 && (len(digits)-i)%3 == 0 {
			b.WriteByte(',')
		}
		b.WriteRune(d)
	}
	if neg {
		return "-" + b.String()
	}
	return b.String()
}

// inviteNoticeRow is one of the supplier's invites with its event.
type inviteNoticeRow struct {
	ID        uint
	CreatedAt time.Time
	EventID   uint
	Code      string
	Status    string
	StartAt   *time.Time
	EndAt     *time.Time
}

// myNotifications builds the supplier's notifications from what happened
// to it: invitations, approved prices and its account's approval —
// newest first, at most maxPortalNotifications.
func myNotifications(db *gorm.DB, supplierID uint) ([]portalNotification, error) {
	var out []portalNotification

	// Bid invitations, on bids it can see.
	var invites []inviteNoticeRow
	if err := db.Table("bidding_invites AS i").
		Joins("JOIN bidding_events AS e ON e.id = i.bidding_event_id AND e.deleted_at IS NULL").
		Where("i.deleted_at IS NULL AND i.supplier_id = ? AND e.status IN ?", supplierID, portalVisibleStatuses).
		Select("i.id AS id, i.created_at AS created_at, e.id AS event_id, e.code AS code, e.status AS status, e.start_at AS start_at, e.end_at AS end_at").
		Scan(&invites).Error; err != nil {
		return nil, err
	}
	if len(invites) > 0 {
		ids := make([]uint, len(invites))
		for i, r := range invites {
			ids[i] = r.EventID
		}
		lines, err := sourcing.EventLines(db, ids)
		if err != nil {
			return nil, err
		}
		for _, r := range invites {
			what := strings.TrimSpace(r.Code + " " + sourcing.LinesItemLabel(lines[r.EventID]))
			var when string
			switch r.Status {
			case models.BiddingStatusScheduled:
				when = "bidding opens " + noticeDate(r.StartAt)
			case models.BiddingStatusLive:
				when = "bidding closes " + noticeDate(r.EndAt)
			default:
				when = "bidding closed " + noticeDate(r.EndAt)
			}
			out = append(out, portalNotification{
				ID: fmt.Sprintf("invite-%d", r.ID), Type: portalNoticeInvite,
				Title: "Bid invitation.", Message: what + ": " + when + ".",
				CreatedAt: r.CreatedAt, EventID: r.EventID,
			})
		}
	}

	// Pause/resume notices use the durable bid history and invitation visibility.
	var steps []struct {
		ID             uint
		BiddingEventID uint
		Action         string
		At             time.Time
		Code           string
	}
	if err := db.Table("bidding_event_logs AS l").
		Joins("JOIN bidding_events AS e ON e.id = l.bidding_event_id AND e.deleted_at IS NULL").
		Where("l.deleted_at IS NULL AND l.action IN ?", []string{models.BidLogPaused, models.BidLogResumed}).
		Where("EXISTS (SELECT 1 FROM bidding_invites i WHERE i.bidding_event_id = e.id AND i.supplier_id = ? AND i.deleted_at IS NULL AND i.created_at <= l.created_at)", supplierID).
		Select("l.id, l.bidding_event_id, l.action, l.at, e.code").
		Order("l.at DESC").Limit(maxPortalNotifications).Scan(&steps).Error; err != nil {
		return nil, err
	}
	for _, step := range steps {
		title := "Bidding paused by buyer"
		if step.Action == models.BidLogResumed {
			title = "Bidding resumed by buyer"
		}
		out = append(out, portalNotification{
			ID: fmt.Sprintf("bid-state-%d", step.ID), Type: "bid_" + step.Action,
			Title: title, Message: step.Code + ": " + title + ".",
			CreatedAt: step.At, EventID: step.BiddingEventID,
		})
	}

	// Approved prices.
	approved, err := myApprovedPrices(db, supplierID)
	if err != nil {
		return nil, err
	}
	for i, a := range approved {
		if a.ApprovedAt == nil {
			continue
		}
		item := a.ItemName
		if item == "" {
			item = a.BidID
		}
		out = append(out, portalNotification{
			ID: fmt.Sprintf("award-%s-%d", a.QuotationID, i), Type: portalNoticeApproved,
			Title: "Price approved.",
			Message: fmt.Sprintf("%s at %s %s for %s %s was approved (%s).",
				item, a.Currency, noticePrice(a.UnitPrice), noticeQty(a.TotalQty), a.Unit, a.QuotationID),
			CreatedAt: *a.ApprovedAt, EventID: a.EventID,
		})
	}

	// Bookings made with the supplier.
	var bookings []models.MaterialBooking
	if err := db.Where("supplier_id = ?", supplierID).Order("created_at DESC").
		Limit(maxPortalNotifications).Find(&bookings).Error; err != nil {
		return nil, err
	}
	for _, b := range bookings {
		message := fmt.Sprintf("%s: %s %s was booked with you.", b.BookingNo, noticeQty(b.Qty), b.Unit)
		if b.Status == models.MaterialBookingStatusWaitingSupplier {
			message += " Please confirm or reject it."
		}
		out = append(out, portalNotification{
			ID: fmt.Sprintf("booking-%d", b.ID), Type: portalNoticeBooking,
			Title:     "New booking.",
			Message:   message,
			CreatedAt: b.CreatedAt,
		})
	}

	// The account's own approval.
	var s models.Supplier
	if err := db.Select("id", "approved_at").First(&s, supplierID).Error; err != nil {
		return nil, err
	}
	if s.ApprovedAt != nil {
		out = append(out, portalNotification{
			ID: "account", Type: portalNoticeAccount, Title: "Account approved.",
			Message:   "Your supplier account was approved. You will now receive bidding invitations.",
			CreatedAt: *s.ApprovedAt,
		})
	}

	// Its Business Configuration changes, once decided.
	var decided []models.SupplierBusinessConfigChange
	if err := db.Where("supplier_id = ? AND status IN ? AND decided_at IS NOT NULL", supplierID,
		[]string{models.BusinessChangeApproved, models.BusinessChangeRejected, models.BusinessChangeDismissed}).
		Order("decided_at DESC").Limit(maxPortalNotifications).Find(&decided).Error; err != nil {
		return nil, err
	}
	for i := range decided {
		ch := &decided[i]
		what := businessChangeVerb(ch.Action) + " " + businessChangeLabel(ch)
		n := portalNotification{
			ID: fmt.Sprintf("business-change-%d", ch.ID), Type: portalNoticeBusinessChange,
			Title:     "Business configuration change approved.",
			Message:   "Your request to " + what + " was approved.",
			CreatedAt: *ch.DecidedAt,
		}
		if ch.Status != models.BusinessChangeApproved {
			n.Title = "Business configuration change rejected."
			n.Message = "Your request to " + what + " was rejected: " + ch.RejectionReason
		}
		out = append(out, n)
	}

	sort.SliceStable(out, func(i, j int) bool { return out[i].CreatedAt.After(out[j].CreatedAt) })
	if len(out) > maxPortalNotifications {
		out = out[:maxPortalNotifications]
	}
	return out, nil
}

// notificationsReadAt is how far user userID has read supplierID's
// notifications; nil when never.
func notificationsReadAt(db *gorm.DB, userID, supplierID uint) (*time.Time, error) {
	var r models.CommentRead
	err := db.Where("user_id = ? AND entity_type = ? AND entity_id = ?",
		userID, portalNotificationsReadEntity, supplierID).Take(&r).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &r.LastReadAt, nil
}

// GetMyNotifications handles GET /api/v0.1/supplier-portal/notifications —
// the Notifications panel. A notification is read once "Mark all read" was
// pressed after it happened.
func GetMyNotifications(c *gin.Context) {
	claims, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	items, err := myNotifications(config.DB, me.ID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	readAt, err := notificationsReadAt(config.DB, claims.UserID, me.ID)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	out := portalNotifications{Items: []portalNotification{}, LastReadAt: readAt}
	for _, n := range items {
		n.IsRead = readAt != nil && !n.CreatedAt.After(*readAt)
		if !n.IsRead {
			out.HasUnread = true
		}
		out.Items = append(out.Items, n)
	}
	c.JSON(http.StatusOK, out)
}

// MarkMyNotificationsRead handles POST
// /api/v0.1/supplier-portal/notifications/read — "Mark all read": every
// notification up to now is read.
func MarkMyNotificationsRead(c *gin.Context) {
	claims, me, ok := loadPortalBidder(c)
	if !ok {
		return
	}
	now := time.Now()
	row := models.CommentRead{
		UserID: claims.UserID, EntityType: portalNotificationsReadEntity, EntityID: me.ID, LastReadAt: now,
	}
	if err := config.DB.WithContext(c.Request.Context()).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "user_id"}, {Name: "entity_type"}, {Name: "entity_id"}},
		DoUpdates: clause.AssignmentColumns([]string{"last_read_at", "updated_at"}),
	}).Create(&row).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	httpx.OK(c, gin.H{"lastReadAt": now})
}
