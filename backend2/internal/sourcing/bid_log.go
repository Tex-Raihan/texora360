package sourcing

import (
	"time"

	"gorm.io/gorm"

	"backend2/models"
)

// bid_log.go keeps each bidding event's on/off log (models.BiddingEventLog):
// started, Bid Off (paused), Bid On (resumed), closed and cancelled, with
// when and by whom.

// BidLogEntry is one step of an event's log, as the details page shows it.
type BidLogEntry struct {
	Action string    `json:"action"`
	At     time.Time `json:"at"`
	ByName string    `json:"byName"`
	ByRole string    `json:"byRole"`
}

// BidStep is the part of an event its log follows.
type BidStep struct {
	Status   string
	PausedAt *time.Time
}

// BidStepOf is e's status and pause.
func BidStepOf(e *models.BiddingEvent) BidStep {
	return BidStep{Status: e.Status, PausedAt: e.PausedAt}
}

// BidLogActions is what changed from before to after, in the order it
// happened: going live is "started", a pause set "paused", a pause cleared
// on a live event "resumed", live to closed "closed" and any move to
// cancelled "cancelled".
func BidLogActions(before, after BidStep) []string {
	var out []string
	live := models.BiddingStatusLive
	if after.Status == live && before.Status != live {
		out = append(out, models.BidLogStarted)
	}
	if after.Status == live && before.PausedAt == nil && after.PausedAt != nil {
		out = append(out, models.BidLogPaused)
	}
	if after.Status == live && before.PausedAt != nil && after.PausedAt == nil {
		out = append(out, models.BidLogResumed)
	}
	if before.Status == live && after.Status == models.BiddingStatusClosed {
		out = append(out, models.BidLogClosed)
	}
	if before.Status != models.BiddingStatusCancelled && after.Status == models.BiddingStatusCancelled {
		out = append(out, models.BidLogCancelled)
	}
	return out
}

// RecordBidLog adds the steps from before to after (BidLogActions) to event
// eventID's log, at at, by name (role).
func RecordBidLog(tx *gorm.DB, eventID uint, before, after BidStep, at time.Time, name, role string) error {
	for _, action := range BidLogActions(before, after) {
		entry := models.BiddingEventLog{
			BiddingEventID: eventID, Action: action, At: at, ByName: name, ByRole: role,
		}
		entry.Visibility = true
		entry.CreatedByName, entry.CreatedByRole = name, role
		if err := tx.Create(&entry).Error; err != nil {
			return err
		}
	}
	return nil
}

// BidLog is event e's log, oldest first. An event that went live before the
// log was kept has no "started" entry; one is filled in from its launch
// time, with nobody named.
func BidLog(db *gorm.DB, e *models.BiddingEvent) ([]BidLogEntry, error) {
	var rows []models.BiddingEventLog
	if err := db.Where("bidding_event_id = ?", e.ID).Order("at ASC, id ASC").Find(&rows).Error; err != nil {
		return nil, err
	}
	out := make([]BidLogEntry, 0, len(rows)+1)
	started := false
	for _, r := range rows {
		started = started || r.Action == models.BidLogStarted
		out = append(out, BidLogEntry{Action: r.Action, At: r.At, ByName: r.ByName, ByRole: r.ByRole})
	}
	if !started && e.LaunchedAt != nil {
		out = append([]BidLogEntry{{Action: models.BidLogStarted, At: *e.LaunchedAt}}, out...)
	}
	return out, nil
}
