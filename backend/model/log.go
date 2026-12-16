package models

import (
	"time"

	"github.com/google/uuid"
	"gorm.io/datatypes"
)

type LoggedChange struct {
	ID         uint           `gorm:"primaryKey"`
	EntityType string         `json:"entity_type"`
	EntityID   int            `json:"entity_id"`
	UserID     uuid.UUID      `json:"user_id"`
	UserName   string         `json:"user_name"`
	Changes    datatypes.JSON `json:"changes"` // full list of changes
	CreatedAt  time.Time      `json:"created_at"`
}