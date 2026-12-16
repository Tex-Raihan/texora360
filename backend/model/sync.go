package models

import "time"

type SyncStatus struct {
	ID          uint      `gorm:"primaryKey;autoIncrement"`
	ModelName   string    `gorm:"uniqueIndex:idx_sync_model_name"`
	LastUpdated time.Time `gorm:"not null"`
}

// BUG: Consider renaming table to 'synchronization_status' for clarity.
func (SyncStatus) TableName() string {
	return "sync_status"
}
