package models

import (
	"fmt"
	"time"

	"gorm.io/gorm"
)

// bidding_event.go holds Sourcing's bidding events: USN lines sent out to
// bid together from Launch Bidding — picked line by line in the USN Pool, or
// as whole item groups. An event reserves its lines from the moment it is
// saved, a draft included: they leave the pool and their groups lock
// (ItemGroupStatusBidding) until the event is cancelled or deleted
// (internal/sourcing/bidding.go).

// Bidding event statuses. A draft has no dates; a scheduled event goes live
// at StartAt and a live one closes at EndAt (sourcing.Advance).
const (
	BiddingStatusDraft     = "6200_bid_draft"
	BiddingStatusScheduled = "6210_bid_scheduled"
	BiddingStatusLive      = "6220_bid_live"
	BiddingStatusClosed    = "6230_bid_closed"
	BiddingStatusCancelled = "6240_bid_cancelled"
)

// Where an event's lines were picked.
const (
	BiddingSourceUnsPool    = "uns_pool"
	BiddingSourceItemGroups = "item_groups"
)

// BiddingEvent is one bidding round. Code is its human id, BE-<id padded to
// 4>, e.g. BE-0007, set right after insert.
type BiddingEvent struct {
	BaseModel
	Code        string     `json:"code" gorm:"size:40;index"`
	Source      string     `json:"source" gorm:"size:20;not null" validate:"required,oneof=uns_pool item_groups"`
	Status      string     `json:"status" gorm:"size:20;not null;index" validate:"required,oneof=6200_bid_draft 6210_bid_scheduled 6220_bid_live 6230_bid_closed 6240_bid_cancelled"`
	TargetPrice float64    `json:"targetPrice" gorm:"type:numeric(18,4);not null;default:0" validate:"gte=0"`
	Currency    string     `json:"currency" gorm:"size:3;not null" validate:"required,len=3,uppercase"`
	BiddingDays int        `json:"biddingDays" gorm:"not null" validate:"gte=1,lte=60"`
	StartAt     *time.Time `json:"startAt" gorm:"index"`
	EndAt       *time.Time `json:"endAt" gorm:"index"`
	LaunchedAt  *time.Time `json:"launchedAt"`
	// DocumentsSnapshotAt is when the buyer documents the event is
	// published with were taken (BiddingEventDocument, when it went live);
	// nil before, and again once it is reset to a draft.
	DocumentsSnapshotAt *time.Time `json:"documentsSnapshotAt"`
	// DeliveryDate (YYYY-MM-DD) is what suppliers are asked to deliver by,
	// fixed when the event goes live (internal/sourcing/delivery_date.go); ""
	// before, again once it is reset to a draft, and when no PCD date was
	// known.
	DeliveryDate string `json:"deliveryDate" gorm:"size:10"`
	// PausedAt is set while a live event is paused (the details page's
	// "Bid Off"): it takes no offer changes, its countdown is frozen and it
	// doesn't close; resuming pushes EndAt out by the time it was paused.
	// The status stays live throughout.
	PausedAt *time.Time `json:"pausedAt"`
	// EndingReminderAt is when this round's "closes in 2 hours" email went
	// to the bid's suppliers (controllers' remindClosingBids); nil until then.
	// A new round (launch, re-bid) or a deadline pushed well out clears it.
	EndingReminderAt *time.Time `json:"endingReminderAt"`
	// RelaunchedEventID is set on a closed event whose lines "Re-Launch
	// Bidding" moved into a new draft event (that event's id): it leaves
	// the Complete Bid List and stays as history.
	RelaunchedEventID *uint `json:"relaunchedEventId" gorm:"index"`
	// CeoComment is the note the CEO wrote when re-bidding this event (the
	// Re-Bid popup's "Add a note"); shown on Launch Bidding's Quotation
	// Overview. Empty when the bid was never re-bid with a note.
	CeoComment string `json:"ceoComment" gorm:"type:text" validate:"max=2000"`
}

func (BiddingEvent) TableName() string { return "bidding_events" }

func (e *BiddingEvent) Validate() error               { return validateStruct(e) }
func (e *BiddingEvent) BeforeCreate(_ *gorm.DB) error { return e.Validate() }
func (e *BiddingEvent) BeforeUpdate(_ *gorm.DB) error { return e.Validate() }

// Editable is whether the event's settings and lines may still change: a
// draft or a scheduled event that has not started.
func (e *BiddingEvent) Editable() bool {
	return e.Status == BiddingStatusDraft || e.Status == BiddingStatusScheduled
}

// Paused is whether a live event is paused (see PausedAt).
func (e *BiddingEvent) Paused() bool {
	return e.Status == BiddingStatusLive && e.PausedAt != nil
}

// SetWindow starts the event at start and ends it BiddingDays later.
func (e *BiddingEvent) SetWindow(start time.Time) {
	end := start.AddDate(0, 0, e.BiddingDays)
	e.StartAt, e.EndAt = &start, &end
}

// BiddingEventCode is BE-<id padded to 4>, e.g. BE-0007.
func BiddingEventCode(id uint) string { return fmt.Sprintf("BE-%04d", id) }

// BiddingEventItem puts one cost sheet line in an event. A line is in at
// most one event at a time (the partial unique index); releasing it
// soft-deletes the row. ItemGroupID is the group the line was launched with
// (nil for a line launched straight from the pool).
type BiddingEventItem struct {
	BaseModel
	BiddingEventID uint  `json:"biddingEventId" gorm:"not null;index"`
	ItemID         uint  `json:"itemId" gorm:"not null;uniqueIndex:ux_bidding_event_items_item,where:deleted_at IS NULL"`
	ItemGroupID    *uint `json:"itemGroupId" gorm:"index"`
}

func (BiddingEventItem) TableName() string { return "bidding_event_items" }
