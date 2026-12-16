package controllers

import (
	"errors"
	"log"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"

	"backend2/config"
	"backend2/internal/platform/activity"
	"backend2/internal/platform/dbmodel"
	"backend2/internal/platform/httpx"
	"backend2/internal/sourcing"
	"backend2/models"
)

// bidding_event_controller.go is Launch Bidding: USNs picked in the USN
// Pool, or whole groups picked in Item's Groups, saved as a bidding event —
// a draft, scheduled for a start time, or launched now. Saving reserves the
// lines (internal/sourcing/bidding.go); cancelling or deleting releases
// them. Scheduled events go live, and live ones close, on their dates
// (AdvanceBidding, run every minute from main.go).
//
// Any staff token reads events; writes need rbac.PermSourcingBidWrite
// (routes.go).

var biddingEventResource = dbmodel.ResourceName[models.BiddingEvent]()

const biddingEventDefaultPageSize = 20

// Bidding actions a save or a step asks for.
const (
	biddingActionDraft    = "draft"
	biddingActionSchedule = "schedule"
	biddingActionLaunch   = "launch"
)

var (
	errBiddingNoLines    = errors.New("pick at least one USN or group")
	errBiddingStart      = errors.New("startAt must be in the future")
	errBiddingNotAllowed = errors.New("the bidding event's status doesn't allow this")
	errBiddingStale      = errors.New("this bidding event was changed by someone else; reload and try again")
)

// biddingNow is the clock; tests replace it.
var biddingNow = time.Now

// writeBiddingError answers bidding's own errors, else the usual ones.
func writeBiddingError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, errBiddingNoLines):
		httpx.Fail(c, http.StatusBadRequest, "no_lines", err.Error())
	case errors.Is(err, sourcing.ErrNoInvitees):
		httpx.Fail(c, http.StatusBadRequest, "no_invitees", err.Error())
	case errors.Is(err, errOfferSupplier):
		httpx.Fail(c, http.StatusBadRequest, "invalid_supplier", err.Error())
	case errors.Is(err, errBiddingStart):
		httpx.Fail(c, http.StatusBadRequest, "invalid_start", err.Error())
	case errors.Is(err, errOfferAboveTarget):
		httpx.Fail(c, http.StatusBadRequest, "above_target", err.Error())
	case errors.Is(err, errBiddingStale):
		httpx.Fail(c, http.StatusConflict, "version_conflict", err.Error())
	case errors.Is(err, errBiddingNotAllowed):
		httpx.Fail(c, http.StatusConflict, "illegal_transition", err.Error())
	case errors.Is(err, sourcing.ErrNotInPool):
		httpx.Fail(c, http.StatusConflict, "not_in_pool", err.Error())
	case errors.Is(err, sourcing.ErrGroupNotOpen):
		httpx.Fail(c, http.StatusConflict, "group_locked", err.Error())
	case errors.Is(err, sourcing.ErrLastLine):
		httpx.Fail(c, http.StatusConflict, "last_line", err.Error())
	case errors.Is(err, gorm.ErrDuplicatedKey):
		httpx.Fail(c, http.StatusConflict, "already_reserved", "a picked USN was just reserved by another bidding event; reload and try again")
	default:
		writeServiceError(c, err)
	}
}

// biddingEventDTO is an event as Launch Bidding shows it: its settings, its
// lines (detail only), their totals and how many supplier offers it has.
type biddingEventDTO struct {
	models.BiddingEvent
	Items      []sourcing.EventLine `json:"items,omitempty"`
	LineCount  int                  `json:"lineCount"`
	GroupCount int                  `json:"groupCount"`
	TotalValue float64              `json:"totalValue"`
	TotalQty   float64              `json:"totalQty"`
	OfferCount int                  `json:"offerCount"`
	// InviteCount is how many suppliers are invited (the Active Bids List's
	// "Invited Suppliers").
	InviteCount int `json:"inviteCount"`
	// The three labels a bid list shows for the whole bid, so it needs no
	// second read per row: what it is for (its group code or USN, or how
	// many of them), whether its lines are nominated, and their common
	// item name. They follow the quotation lists' rules, so both agree.
	GroupLabel string `json:"groupLabel"`
	SourceType string `json:"sourceType"`
	Item       string `json:"item"`
}

func toBiddingEventDTO(e models.BiddingEvent, lines []sourcing.EventLine, withItems bool) biddingEventDTO {
	dto := biddingEventDTO{BiddingEvent: e, LineCount: len(lines)}
	groups := map[uint]bool{}
	for _, l := range lines {
		dto.TotalValue += l.TotalValue
		dto.TotalQty += l.Qty
		if l.ItemGroupID != nil {
			groups[*l.ItemGroupID] = true
		}
	}
	dto.GroupCount = len(groups)
	dto.GroupLabel = sourcing.LinesGroupLabel(lines)
	dto.SourceType = sourcing.LinesSourceLabel(lines)
	dto.Item = sourcing.LinesItemLabel(lines)
	if withItems {
		dto.Items = lines
		if dto.Items == nil {
			dto.Items = []sourcing.EventLine{}
		}
	}
	return dto
}

// loadBiddingEventDTO reads event id with its lines.
func loadBiddingEventDTO(db *gorm.DB, id uint) (biddingEventDTO, error) {
	var e models.BiddingEvent
	if err := db.First(&e, id).Error; err != nil {
		return biddingEventDTO{}, err
	}
	lines, err := sourcing.EventLines(db, []uint{id})
	if err != nil {
		return biddingEventDTO{}, err
	}
	offers, err := sourcing.ResponseCounts(db, []uint{id})
	if err != nil {
		return biddingEventDTO{}, err
	}
	invites, err := sourcing.InviteCounts(db, []uint{id})
	if err != nil {
		return biddingEventDTO{}, err
	}
	dto := toBiddingEventDTO(e, lines[id], true)
	dto.OfferCount = offers[id]
	dto.InviteCount = invites[id]
	return dto, nil
}

// GetBiddingEvents handles GET /api/v0.1/bidding-events?status=&search=&tabSearch=&factory=&dates=&page=&pageSize=
// — newest first; status may list several, comma-separated. tabSearch is
// the Procurement Dashboard tab table's own search, ANDed with search.
func GetBiddingEvents(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	page, pageSize, ok := sapPaging(c)
	if !ok {
		return
	}
	if c.Query("pageSize") == "" {
		pageSize = biddingEventDefaultPageSize
	}
	query := config.DB.Model(&models.BiddingEvent{})
	if raw := strings.TrimSpace(c.Query("status")); raw != "" {
		query = query.Where("status IN ?", strings.Split(raw, ","))
	}
	query = sourcing.EventSearch(query, c.Query("search"))
	query = sourcing.EventSearch(query, c.Query("tabSearch"))
	// The Procurement Dashboard's header filters: a bid holding a line of
	// the factory, and starting or ending on a selected day.
	query = sourcing.EventFactory(query, "bidding_events.id", c.Query("factory"))
	dates, ok := datesQuery(c)
	if !ok {
		return
	}
	query = dates.Apply(query, "bidding_events.start_at", "bidding_events.end_at")
	var total int64
	if err := query.Count(&total).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	var events []models.BiddingEvent
	if err := query.Order("id DESC").Offset((page - 1) * pageSize).Limit(pageSize).Find(&events).Error; err != nil {
		writeServiceError(c, err)
		return
	}
	out, err := biddingEventRows(events)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, dbmodel.Page[biddingEventDTO]{Items: out, Page: page, PageSize: pageSize, TotalCount: total})
}

// biddingEventRows is the bid lists' row for each event: its lines'
// totals and labels, offer count and invite count.
func biddingEventRows(events []models.BiddingEvent) ([]biddingEventDTO, error) {
	ids := make([]uint, len(events))
	for i, e := range events {
		ids[i] = e.ID
	}
	byEvent, err := sourcing.EventLines(config.DB, ids)
	if err != nil {
		return nil, err
	}
	offers, err := sourcing.ResponseCounts(config.DB, ids)
	if err != nil {
		return nil, err
	}
	invites, err := sourcing.InviteCounts(config.DB, ids)
	if err != nil {
		return nil, err
	}
	out := make([]biddingEventDTO, len(events))
	for i, e := range events {
		out[i] = toBiddingEventDTO(e, byEvent[e.ID], false)
		out[i].OfferCount = offers[e.ID]
		out[i].InviteCount = invites[e.ID]
	}
	return out, nil
}

// GetBiddingEvent handles GET /api/v0.1/bidding-events/:id — the event with
// its lines.
func GetBiddingEvent(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	dto, err := loadBiddingEventDTO(config.DB, id)
	if err != nil {
		writeServiceError(c, err)
		return
	}
	c.JSON(http.StatusOK, dto)
}

// applyBiddingAction sets e's status and dates for action. startAt is the
// schedule's start (required for schedule only).
func applyBiddingAction(e *models.BiddingEvent, action string, startAt *time.Time) error {
	now := biddingNow()
	// A new window: its closing reminder hasn't gone out.
	e.EndingReminderAt = nil
	switch action {
	case biddingActionDraft:
		e.Status, e.StartAt, e.EndAt = models.BiddingStatusDraft, nil, nil
	case biddingActionSchedule:
		if startAt == nil || !startAt.After(now) {
			return errBiddingStart
		}
		e.Status = models.BiddingStatusScheduled
		e.SetWindow(*startAt)
	case biddingActionLaunch:
		e.Status = models.BiddingStatusLive
		e.SetWindow(now)
		e.LaunchedAt = &now
	default:
		return dbmodel.Invalid("action must be draft, schedule or launch")
	}
	return nil
}

// publishBiddingChange tells open pages an event changed — and the pool
// and groups, whose lines it reserves or releases.
func publishBiddingChange(action string, dto any, id uint) {
	publishResourceChange("bidding_event", id, 0, action, dto)
	publishResourceChange("uns_pool", 0, 0, "update", nil)
	publishResourceChange("item_group", 0, 0, "update", nil)
}

// createBiddingBody is POST /bidding-events.
type createBiddingBody struct {
	Source      string     `json:"source"`
	ItemIDs     []uint     `json:"itemIds"`
	GroupIDs    []uint     `json:"groupIds"`
	TargetPrice float64    `json:"targetPrice"`
	Currency    string     `json:"currency"`
	BiddingDays int        `json:"biddingDays"`
	Action      string     `json:"action"`
	StartAt     *time.Time `json:"startAt"`
	// InviteSupplierIDs are the suppliers Sourcing ticked before the bid
	// existed: invited (by hand) as it is created, so a bid of
	// non-verified lines (sourcing.InviteModePick) may go out at once.
	InviteSupplierIDs []uint `json:"inviteSupplierIds"`
}

// CreateBiddingEvent handles POST /api/v0.1/bidding-events — saves picked
// USNs (itemIds, from the pool) and groups (groupIds, from Item's Groups)
// as a draft, a scheduled event (startAt) or a live one, reserving them.
func CreateBiddingEvent(c *gin.Context) {
	claims, ok := requireClaims(c)
	if !ok {
		return
	}
	var body createBiddingBody
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	if len(body.ItemIDs)+len(body.GroupIDs) == 0 {
		writeBiddingError(c, errBiddingNoLines)
		return
	}
	event := models.BiddingEvent{
		Source:      body.Source,
		TargetPrice: body.TargetPrice,
		Currency:    strings.ToUpper(strings.TrimSpace(body.Currency)),
		BiddingDays: body.BiddingDays,
	}
	if err := applyBiddingAction(&event, body.Action, body.StartAt); err != nil {
		writeBiddingError(c, err)
		return
	}
	stampNew(&event.BaseModel, c, claims)
	var dto biddingEventDTO
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&event).Error; err != nil {
			return err
		}
		event.Code = models.BiddingEventCode(event.ID)
		if err := tx.Model(&event).UpdateColumn("code", event.Code).Error; err != nil {
			return err
		}
		stamp := func(b *models.BaseModel) { stampNew(b, c, claims) }
		if err := sourcing.Reserve(tx, event.ID, body.ItemIDs, body.GroupIDs, stamp); err != nil {
			return err
		}
		if err := sourcing.UpdateEventItemSourcingStatus(tx, event.ID, event.Status); err != nil {
			return err
		}
		// Suppliers added to these groups (Item's Groups' Add Supplier) join the bid.
		if err := sourcing.MoveGroupOffers(tx, &event, body.GroupIDs, stamp, claims.Name, claims.Role, biddingNow()); err != nil {
			return err
		}
		// Suppliers a cancelled bid left behind for these USNs join this one.
		if err := sourcing.AdoptHeldOffers(tx, &event, stamp, claims.Name, claims.Role, biddingNow()); err != nil {
			return err
		}
		// The suppliers ticked on the page before the bid existed.
		for _, sid := range body.InviteSupplierIDs {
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
		// Nothing is saved when an offer is above the target price.
		if err := checkEventTargets(tx, &event); err != nil {
			return err
		}
		if event.Status == models.BiddingStatusLive {
			// The buyer documents it goes out with stay as they are now.
			if err := sourcing.SnapshotBidDocuments(tx, &event, biddingNow()); err != nil {
				return err
			}
			if err := sourcing.SnapshotDeliveryDate(tx, &event); err != nil {
				return err
			}
			if _, err := sourcing.InviteMatching(tx, &event); err != nil {
				return err
			}
		}
		// A bid going out (now or at its start) needs somebody to go to.
		if event.Status != models.BiddingStatusDraft {
			if err := sourcing.CheckInvitees(tx, event.ID); err != nil {
				return err
			}
		}
		// Launched straight away: the log's "started".
		if err := sourcing.RecordBidLog(tx, event.ID, sourcing.BidStep{Status: models.BiddingStatusDraft},
			sourcing.BidStepOf(&event), biddingNow(), claims.Name, claims.Role); err != nil {
			return err
		}
		var err error
		dto, err = loadBiddingEventDTO(tx, event.ID)
		return err
	})
	if err != nil {
		writeBiddingError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: biddingEventResource, EntityID: event.ID, Action: activity.ActionCreate,
		After: &dto.BiddingEvent, OwnerID: event.OUId, OwnerGroupID: event.OUGid, RecordVersion: event.Version,
	})
	publishBiddingChange("create", dto, event.ID)
	c.JSON(http.StatusCreated, dto)
	// Launched straight away: everyone invited gets the email.
	if event.Status == models.BiddingStatusLive {
		mailBidInvitations(config.DB, event.ID)
	}
}

// changeBiddingEvent loads event :id in a transaction, checks the If-Match
// version when one is sent, lets change edit it, then saves it and answers
// it with its lines. It answers the saved event, and false when it answered
// an error instead.
func changeBiddingEvent(c *gin.Context, change func(tx *gorm.DB, e *models.BiddingEvent) error, release bool) (biddingEventDTO, bool) {
	claims, ok := requireClaims(c)
	if !ok {
		return biddingEventDTO{}, false
	}
	id, ok := parseIDParam(c)
	if !ok {
		return biddingEventDTO{}, false
	}
	_, info, ok := writeContext(c, claims)
	if !ok {
		return biddingEventDTO{}, false
	}
	var before []byte
	var dto biddingEventDTO
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		var e models.BiddingEvent
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).First(&e, id).Error; err != nil {
			return err
		}
		if info.ExpectedVersion != 0 && info.ExpectedVersion != e.Version {
			return errBiddingStale
		}
		before = activity.Snapshot(&e)
		step := sourcing.BidStepOf(&e)
		if err := change(tx, &e); err != nil {
			return err
		}
		if step.Status != e.Status {
			if err := sourcing.UpdateEventItemSourcingStatus(tx, e.ID, e.Status); err != nil {
				return err
			}
		}
		// Launch, Bid Off/On, close and cancel go in the event's log.
		if err := sourcing.RecordBidLog(tx, e.ID, step, sourcing.BidStepOf(&e), biddingNow(), claims.Name, claims.Role); err != nil {
			return err
		}
		if release {
			if err := sourcing.Release(tx, e.ID); err != nil {
				return err
			}
		}
		e.UpdatedByName, e.UpdatedByRole = claims.Name, claims.Role
		e.Version++
		if err := tx.Save(&e).Error; err != nil {
			return err
		}
		var err error
		dto, err = loadBiddingEventDTO(tx, e.ID)
		return err
	})
	if err != nil {
		writeBiddingError(c, err)
		return biddingEventDTO{}, false
	}
	logRequestActivity(c, activityEntry{
		EntityType: biddingEventResource, EntityID: dto.ID, Action: activity.ActionUpdate,
		BeforeJSON: before, After: &dto.BiddingEvent, RecordVersion: dto.Version,
	})
	publishBiddingChange("update", dto, dto.ID)
	publishPortalBidState(&dto.BiddingEvent)
	c.JSON(http.StatusOK, dto)
	return dto, true
}

// updateBiddingBody is PUT /bidding-events/:id: the settings, a new start
// for a scheduled event, and lines to put back in the pool.
type updateBiddingBody struct {
	TargetPrice   *float64   `json:"targetPrice"`
	Currency      *string    `json:"currency"`
	BiddingDays   *int       `json:"biddingDays"`
	StartAt       *time.Time `json:"startAt"`
	RemoveItemIDs []uint     `json:"removeItemIds"`
}

// UpdateBiddingEvent handles PUT /api/v0.1/bidding-events/:id — edits a
// draft or a scheduled event that has not started.
func UpdateBiddingEvent(c *gin.Context) {
	var body updateBiddingBody
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	changeBiddingEvent(c, func(tx *gorm.DB, e *models.BiddingEvent) error {
		if !e.Editable() {
			return errBiddingNotAllowed
		}
		if body.TargetPrice != nil {
			e.TargetPrice = *body.TargetPrice
			if err := checkEventTargets(tx, e); err != nil {
				return err
			}
		}
		if body.Currency != nil {
			e.Currency = strings.ToUpper(strings.TrimSpace(*body.Currency))
		}
		if body.BiddingDays != nil {
			e.BiddingDays = *body.BiddingDays
		}
		if e.Status == models.BiddingStatusScheduled {
			if body.StartAt != nil {
				// A new start must still be in the future.
				if err := applyBiddingAction(e, biddingActionSchedule, body.StartAt); err != nil {
					return err
				}
			} else if e.StartAt != nil {
				// The saved start stays as it is (it may have just passed, e.g.
				// when the bid is launched now); only the end follows the timeline.
				e.SetWindow(*e.StartAt)
			}
		}
		for _, itemID := range body.RemoveItemIDs {
			if err := sourcing.RemoveLine(tx, e.ID, itemID); err != nil {
				return err
			}
		}
		return nil
	}, false)
}

// ScheduleBiddingEvent handles POST /api/v0.1/bidding-events/:id/schedule
// {startAt} — schedules (or reschedules) a draft or scheduled event.
func ScheduleBiddingEvent(c *gin.Context) {
	var body struct {
		StartAt *time.Time `json:"startAt"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		httpx.Fail(c, http.StatusBadRequest, "invalid_body", err.Error())
		return
	}
	changeBiddingEvent(c, func(tx *gorm.DB, e *models.BiddingEvent) error {
		if !e.Editable() {
			return errBiddingNotAllowed
		}
		if err := checkEventTargets(tx, e); err != nil {
			return err
		}
		if err := sourcing.CheckInvitees(tx, e.ID); err != nil {
			return err
		}
		return applyBiddingAction(e, biddingActionSchedule, body.StartAt)
	}, false)
}

// LaunchBiddingEvent handles POST /api/v0.1/bidding-events/:id/launch — a
// draft or scheduled event goes live now, inviting its matching suppliers
// and emailing everyone invited (a re-bid goes out again this way too).
func LaunchBiddingEvent(c *gin.Context) {
	dto, ok := changeBiddingEvent(c, func(tx *gorm.DB, e *models.BiddingEvent) error {
		if !e.Editable() {
			return errBiddingNotAllowed
		}
		if err := checkEventTargets(tx, e); err != nil {
			return err
		}
		if err := applyBiddingAction(e, biddingActionLaunch, nil); err != nil {
			return err
		}
		if err := sourcing.SnapshotBidDocuments(tx, e, biddingNow()); err != nil {
			return err
		}
		if err := sourcing.SnapshotDeliveryDate(tx, e); err != nil {
			return err
		}
		if _, err := sourcing.InviteMatching(tx, e); err != nil {
			return err
		}
		return sourcing.CheckInvitees(tx, e.ID)
	}, false)
	if ok {
		mailBidInvitations(config.DB, dto.ID)
	}
}

// PauseBiddingEvent handles POST /api/v0.1/bidding-events/:id/pause — the
// details page's "Bid Off": a live event stops taking offer changes, its
// countdown freezes and it won't close until resumed.
func PauseBiddingEvent(c *gin.Context) {
	changeBiddingEvent(c, func(_ *gorm.DB, e *models.BiddingEvent) error {
		if e.Status != models.BiddingStatusLive || e.PausedAt != nil {
			return errBiddingNotAllowed
		}
		now := biddingNow()
		e.PausedAt = &now
		return nil
	}, false)
}

// ResumeBiddingEvent handles POST /api/v0.1/bidding-events/:id/resume —
// "Bid On": a paused event takes offers again and its deadline moves out by
// the time it was paused.
func ResumeBiddingEvent(c *gin.Context) {
	changeBiddingEvent(c, func(_ *gorm.DB, e *models.BiddingEvent) error {
		if e.Status != models.BiddingStatusLive || e.PausedAt == nil {
			return errBiddingNotAllowed
		}
		if e.EndAt != nil {
			if paused := biddingNow().Sub(*e.PausedAt); paused > 0 {
				end := e.EndAt.Add(paused)
				e.EndAt = &end
			}
			// The deadline moved well out: its closing reminder goes again.
			if e.EndAt.Sub(biddingNow()) > bidClosingReminderLead {
				e.EndingReminderAt = nil
			}
		}
		e.PausedAt = nil
		return nil
	}, false)
}

// CancelBiddingEvent handles POST /api/v0.1/bidding-events/:id/cancel — a
// draft, scheduled or live event is cancelled and its lines released.
func CancelBiddingEvent(c *gin.Context) {
	changeBiddingEvent(c, func(_ *gorm.DB, e *models.BiddingEvent) error {
		if !e.Editable() && e.Status != models.BiddingStatusLive {
			return errBiddingNotAllowed
		}
		e.Status = models.BiddingStatusCancelled
		e.PausedAt = nil
		return nil
	}, true)
}

// CloseBiddingEvent handles POST /api/v0.1/bidding-events/:id/close — a live
// event is closed by hand before its end time: status becomes "closed" and
// end_at is set to now. Its lines stay held, as when it closes on its own.
func CloseBiddingEvent(c *gin.Context) {
	changeBiddingEvent(c, func(_ *gorm.DB, e *models.BiddingEvent) error {
		if e.Status != models.BiddingStatusLive {
			return errBiddingNotAllowed
		}
		now := biddingNow()
		e.Status = models.BiddingStatusClosed
		e.EndAt = &now
		e.PausedAt = nil
		return nil
	}, false)
}

// DeleteBiddingEvent handles DELETE /api/v0.1/bidding-events/:id — removes
// a draft, with its supplier offers, and releases its lines.
func DeleteBiddingEvent(c *gin.Context) {
	if _, ok := requireClaims(c); !ok {
		return
	}
	id, ok := parseIDParam(c)
	if !ok {
		return
	}
	var e models.BiddingEvent
	err := config.DB.Transaction(func(tx *gorm.DB) error {
		if err := tx.First(&e, id).Error; err != nil {
			return err
		}
		if e.Status != models.BiddingStatusDraft {
			return errBiddingNotAllowed
		}
		if err := sourcing.UpdateEventItemSourcingStatus(tx, e.ID, ""); err != nil {
			return err
		}
		if err := sourcing.Release(tx, e.ID); err != nil {
			return err
		}
		if err := tx.Where("bidding_event_id = ?", e.ID).Delete(&models.BiddingOffer{}).Error; err != nil {
			return err
		}
		if err := tx.Where("bidding_event_id = ?", e.ID).Delete(&models.BiddingOfferPrice{}).Error; err != nil {
			return err
		}
		if err := tx.Where("bidding_event_id = ?", e.ID).Delete(&models.BiddingInvite{}).Error; err != nil {
			return err
		}
		return tx.Delete(&e).Error
	})
	if err != nil {
		writeBiddingError(c, err)
		return
	}
	logRequestActivity(c, activityEntry{
		EntityType: biddingEventResource, EntityID: e.ID, Action: activity.ActionDelete,
		BeforeJSON: activity.Snapshot(&e),
	})
	publishBiddingChange("delete", nil, e.ID)
	c.JSON(http.StatusOK, gin.H{"deleted": true})
}

// AdvanceBidding moves bidding events along their dates (sourcing.Advance)
// and tells open pages; a scheduled bid that went live emails everyone
// invited, and a bid closing within 2 hours sends them its reminder
// (remindClosingBids). main.go runs it every minute.
func AdvanceBidding() error {
	now := biddingNow()
	changed, err := sourcing.Advance(config.DB, now)
	for _, e := range changed {
		publishResourceChange("bidding_event", e.ID, 0, "update", toBiddingEventDTO(e, nil, false))
		if e.Status == models.BiddingStatusLive {
			mailBidInvitations(config.DB, e.ID)
		}
	}
	// A reminder problem is only logged: it mustn't hold up the dates.
	if rerr := remindClosingBids(config.DB, now); rerr != nil {
		log.Printf("bid closing reminders: %v", rerr)
	}
	return err
}
