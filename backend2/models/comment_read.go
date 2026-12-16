package models

import "time"

// CommentRead is how far one user has read one record's comment thread
// (activities rows with action=comment on EntityType/EntityID): comments
// by someone else created after LastReadAt are unread for them. One row
// per user and record, moved forward by
// POST /activities/:entityType/:entityId/read. Works for any commentable
// record (cost sheet, item line, bidding invite).
type CommentRead struct {
	ID         uint      `json:"id" gorm:"primaryKey;autoIncrement"`
	UserID     uint      `json:"userId" gorm:"not null;uniqueIndex:ux_comment_reads_user_entity"`
	EntityType string    `json:"entityType" gorm:"size:60;not null;uniqueIndex:ux_comment_reads_user_entity"`
	EntityID   uint      `json:"entityId" gorm:"not null;uniqueIndex:ux_comment_reads_user_entity"`
	LastReadAt time.Time `json:"lastReadAt" gorm:"not null"`
	CreatedAt  time.Time `json:"createdAt"`
	UpdatedAt  time.Time `json:"updatedAt"`
}

func (CommentRead) TableName() string { return "comment_reads" }
