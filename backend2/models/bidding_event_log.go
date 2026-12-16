package models

import "time"

// bidding_event_log.go is a bidding event's on/off log: when it started,
// each time it was turned off and on again, and when it ended — and who did
// each, so the Active Bids page can show the bid's history (its (i) button).

// What a BiddingEventLog entry records.
const (
	BidLogStarted   = "started"
	BidLogPaused    = "paused"
	BidLogResumed   = "resumed"
	BidLogClosed    = "closed"
	BidLogCancelled = "cancelled"
)

// BidLogSystemName is ByName for a step the server took on its own (a
// scheduled start, a deadline reached).
const BidLogSystemName = "System"

// BiddingEventLog is one step in a bidding event's life: Action at At, by
// ByName (ByRole).
type BiddingEventLog struct {
	BaseModel
	BiddingEventID uint      `json:"biddingEventId" gorm:"not null;index"`
	Action         string    `json:"action" gorm:"size:20;not null"`
	At             time.Time `json:"at" gorm:"not null"`
	ByName         string    `json:"byName" gorm:"size:150"`
	ByRole         string    `json:"byRole" gorm:"size:60"`
}

func (BiddingEventLog) TableName() string { return "bidding_event_logs" }
