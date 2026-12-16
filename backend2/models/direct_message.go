package models

import (
	"time"

	"gorm.io/datatypes"
)

// DirectMessage is one message of a one-to-one chat between two staff
// users: the Merchant Dashboard's Conversation panel
// (internal/directchat, controllers/direct_message_controller.go). A
// conversation is not a row of its own — it is every message between the
// same two users, in either direction.
//
// ReadAt is when the recipient read it; nil while unread. Attachments is a
// JSON array of directchat.Attachment (files uploaded first through
// POST /upload/firebase), nil when there are none.
type DirectMessage struct {
	ID          uint           `json:"id" gorm:"primaryKey;autoIncrement"`
	SenderID    uint           `json:"senderId" gorm:"not null;index:idx_direct_messages_pair,priority:1"`
	RecipientID uint           `json:"recipientId" gorm:"not null;index:idx_direct_messages_pair,priority:2;index:idx_direct_messages_unread,priority:1"`
	Body        string         `json:"message" gorm:"type:text;not null;default:''"`
	Attachments datatypes.JSON `json:"attachments,omitempty"`
	ReadAt      *time.Time     `json:"readAt" gorm:"index:idx_direct_messages_unread,priority:2"`
	CreatedAt   time.Time      `json:"createdAt" gorm:"not null"`

	Sender    User `json:"-" gorm:"foreignKey:SenderID;constraint:OnUpdate:CASCADE,OnDelete:RESTRICT"`
	Recipient User `json:"-" gorm:"foreignKey:RecipientID;constraint:OnUpdate:CASCADE,OnDelete:RESTRICT"`
}

func (DirectMessage) TableName() string { return "direct_messages" }
