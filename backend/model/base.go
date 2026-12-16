package models

import (
	"github.com/google/uuid"
	"gorm.io/gorm"
	"time"
)

type BaseModel struct {
	ID            uint           `gorm:"primaryKey;autoIncrement" json:"id"`
	UserId        uuid.UUID      `json:"user_id" gorm:"type:uuid"`
	CreatedAt     time.Time      `json:"created_at"`
	UpdatedAt     time.Time      `json:"updated_at"`
	DeletedAt     gorm.DeletedAt `gorm:"index" json:"deleted_at,omitempty"`
	Visibility    bool           `json:"visibility" default:"true"`
	CreatedByName string         `json:"createdByName"   gorm:"column:created_by_name"`
	CreatedByRole string         `json:"createdByRole"   gorm:"column:created_by_role"`
	UpdatedByName string         `json:"updatedByName"   gorm:"column:updated_by_name"`
	UpdatedByRole string         `json:"updatedByRole"   gorm:"column:updated_by_role"`
	Version       int            `json:"version"         gorm:"default:1"`
	ChangeReason  string         `json:"changeReason"    gorm:"column:change_reason"`
}

// 👇 This allows BaseController to set the userId
// func (b *BaseModel) SetUserId(id uuid.UUID) {
// 	b.UserId = id
// }

// func (b *BaseModel) SetID(id uint) {
// 	b.ID = id
// }

// package models

// import (
// 	"time"

// 	"gorm.io/gorm"
// 	"github.com/google/uuid"

// )

// type BaseModel struct {
// 	ID        uuid.UUID      `gorm:"type:uuid;primaryKey;default:uuid_generate_v4()" json:"id"`
// 	CreatedAt time.Time      `json:"created_at"`
// 	UpdatedAt time.Time      `json:"updated_at"`
// 	DeletedAt gorm.DeletedAt `gorm:"index" json:"deleted_at,omitempty"`
// 	Visibility  bool         `json:"visibility" validate:"required"`
// 	UserId string `json:"user_id" gorm:"column:user_id"`
// }

// // 👇 This allows BaseController to set the userId
// func (b *BaseModel) SetUserId(id string) {
// 	b.UserId = id
// }

// func (b *BaseModel) SetID(id uuid.UUID) {
//     b.ID = id
// }
