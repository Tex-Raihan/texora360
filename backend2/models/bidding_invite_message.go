package models

import "time"

// BiddingInviteMessage is one chat message exchanged between a supplier and
// staff for a single bidding invitation. ActivityID links the same write to
// the activity feed; the chat row remains the source used by the conversation
// UI while the activity row keeps dashboards and audit history complete.
type BiddingInviteMessage struct {
	ID              uint      `json:"id" gorm:"primaryKey;autoIncrement;index:idx_bidding_invite_messages_invite_id,priority:2,sort:desc"`
	BiddingInviteID uint      `json:"biddingInviteId" gorm:"not null;index:idx_bidding_invite_messages_invite_id,priority:1"`
	SenderID        uint      `json:"senderId" gorm:"not null;index"`
	SenderName      string    `json:"senderName" gorm:"type:varchar(150);not null"`
	SenderRole      string    `json:"senderRole" gorm:"type:varchar(100)"`
	ActivityID      uint      `json:"activityId" gorm:"not null;uniqueIndex"`
	Body            string    `json:"message" gorm:"type:text;not null"`
	CreatedAt       time.Time `json:"createdAt" gorm:"not null"`

	BiddingInvite BiddingInvite `json:"-" gorm:"foreignKey:BiddingInviteID;constraint:OnUpdate:CASCADE,OnDelete:CASCADE"`
	Activity      Activity      `json:"-" gorm:"foreignKey:ActivityID;constraint:OnUpdate:CASCADE,OnDelete:RESTRICT"`
}

func (BiddingInviteMessage) TableName() string { return "bidding_invite_messages" }
