package models

import "time"

// CostingAccess is a short-lived, one-time bridge from the public cost page to
// the authenticated scan_qr_mer application. Only the hash is persisted.
type CostingAccess struct {
	ID         uint       `gorm:"primaryKey;autoIncrement" json:"id"`
	CodeHash   string     `gorm:"size:64;uniqueIndex;not null" json:"-"`
	UserId     string     `gorm:"index;not null" json:"user_id"`
	ProductID  uint       `gorm:"index;not null" json:"product_id"`
	ExpiresAt  time.Time  `gorm:"index;not null" json:"expires_at"`
	ConsumedAt *time.Time `gorm:"index" json:"consumed_at,omitempty"`
	CreatedAt  time.Time  `json:"created_at"`
}
//
