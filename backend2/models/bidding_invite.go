package models

import (
	"time"

	"gorm.io/gorm"
)

// bidding_invite.go holds the suppliers invited to a bidding event — the bid
// details page's "System Invited Supplier". Launching an event invites every
// active supplier whose Business Configuration matches one of its lines
// (internal/sourcing/invites.go); staff can invite more or take an invite
// back; and a supplier whose offer is recorded is invited then, so the
// invited count never trails Bids Received. An invite is also the anchor of
// the supplier/staff chat (bidding_invite_messages), mirrored into the staff
// activity comment thread under entity type "biddinginvite".

// Where an invite came from.
const (
	BiddingInviteSourceSystem = "system" // matched on launch
	BiddingInviteSourceManual = "manual" // added by staff
	BiddingInviteSourceOffer  = "offer"  // the supplier's offer was recorded
)

// BiddingInvite is one supplier invited to one bidding event; a supplier is
// invited at most once per event (the partial unique index). SupplierName
// is the name when invited, so it still reads right after a rename. The row
// carries the event's ownership stamp, so its comment thread is visible to
// whoever can see the event's activity.
type BiddingInvite struct {
	BaseModel
	BiddingEventID uint   `json:"biddingEventId" gorm:"not null;index;uniqueIndex:ux_bidding_invites_supplier,where:deleted_at IS NULL"`
	SupplierID     uint   `json:"supplierId" gorm:"not null;index;uniqueIndex:ux_bidding_invites_supplier,where:deleted_at IS NULL"`
	SupplierName   string `json:"supplierName" gorm:"size:150"`
	Source         string `json:"source" gorm:"size:20;not null" validate:"required,oneof=system manual offer"`
	// AcceptedAt is set when the supplier confirms that they intend to join
	// the bid. It is separate from an offer because acceptance happens from
	// the Waiting for Bidding list before a price is submitted.
	AcceptedAt *time.Time `json:"acceptedAt"`
	// OptedOutAt is set when the supplier declined the invitation on the
	// supplier portal ("Opt out"), with its optional reason. Joining the bid
	// later clears both.
	OptedOutAt   *time.Time `json:"optedOutAt"`
	OptOutReason string     `json:"optOutReason" gorm:"size:500" validate:"max=500"`
}

func (BiddingInvite) TableName() string { return "bidding_invites" }

func (i *BiddingInvite) Validate() error               { return validateStruct(i) }
func (i *BiddingInvite) BeforeCreate(_ *gorm.DB) error { return i.Validate() }
func (i *BiddingInvite) BeforeUpdate(_ *gorm.DB) error { return i.Validate() }
