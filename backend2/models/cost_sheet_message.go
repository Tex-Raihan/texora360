package models

import "time"

// CostSheetMessage is a chat message attached to one cost sheet. Chat is
// intentionally not an association on CostSheet: list/detail reads must not
// accidentally preload chat history.
type CostSheetMessage struct {
	ID          uint      `json:"id" gorm:"primaryKey;autoIncrement;index:idx_cost_sheet_messages_sheet_id,priority:2,sort:desc"`
	CostSheetID uint      `json:"costSheetId" gorm:"not null;index:idx_cost_sheet_messages_sheet_id,priority:1"`
	SenderID    uint      `json:"senderId" gorm:"not null;index"`
	Body        string    `json:"message" gorm:"type:text;not null"`
	CreatedAt   time.Time `json:"createdAt" gorm:"not null"`

	CostSheet CostSheet `json:"-" gorm:"foreignKey:CostSheetID;constraint:OnUpdate:CASCADE,OnDelete:CASCADE"`
	Sender    User      `json:"-" gorm:"foreignKey:SenderID;constraint:OnUpdate:CASCADE,OnDelete:RESTRICT"`
}

func (CostSheetMessage) TableName() string { return "cost_sheet_messages" }
