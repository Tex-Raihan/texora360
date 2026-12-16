package models

import (
	"time"

	"gorm.io/gorm"
)

// RefreshToken is server-generated at login, not bound from a frontend
// form, so this validation is a lighter-touch safety net (catching an
// empty hash or a zero-value ExpiresAt from a bug in the issuing code)
// rather than frontend input policing.
type RefreshToken struct {
	ID        uint      `gorm:"primaryKey;autoIncrement" json:"id"`
	UserId    string    `json:"user_id" gorm:"index;not null" validate:"required"`
	TokenHash string    `json:"-" gorm:"uniqueIndex;not null" validate:"required"`
	ExpiresAt time.Time `json:"expires_at" gorm:"not null" validate:"required"`
	Revoked   bool      `json:"revoked" gorm:"default:false"`
	CreatedAt time.Time `json:"created_at"`
}

func (r *RefreshToken) Validate() error         { return validateStruct(r) }
func (r *RefreshToken) BeforeCreate(_ *gorm.DB) error { return r.Validate() }
