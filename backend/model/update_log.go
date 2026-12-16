package models

import (
    "time"
    "github.com/google/uuid"
)

type UpdateLog struct {
    ID          uint      `gorm:"primaryKey;autoIncrement"`
    EntityName  string    `gorm:"not null;index:idx_entity"`  // Model name (e.g., "Product", "User")
    EntityID    string    `gorm:"not null;index:idx_entity"`  // Reference ID of the updated entity
    UpdatedAt   time.Time `gorm:"not null;index:idx_time"`
    
    // Metadata for targeting updates
    Metadata    UpdateMetadata `gorm:"embedded;embeddedPrefix:meta_"`
}

type UpdateMetadata struct {
    UserID    *uuid.UUID `gorm:"type:uuid;index" json:"user_id,omitempty"`        // Specific user to notify (optional)
    Role      string     `gorm:"type:varchar(50);index" json:"role,omitempty"` // Role to notify (e.g., "admin", "manager")
    UserName  string     `gorm:"type:varchar(255)" json:"user_name,omitempty"`      // User who made the change
    ProductID string     `gorm:"type:varchar(50);index" json:"product_id,omitempty"` // Parent product ID
}

func (UpdateLog) TableName() string {
    return "update_logs"
}