package models

import (
	"github.com/google/uuid"
	"gorm.io/datatypes"
)

// Activity is a record of user/system action
type Activity struct {
	Type     string         `json:"type"`
	Status   string         `json:"status"`
	Activity string         `json:"activity"`
	Image    string         `json:"image"`
	Role     string         `json:"role"`
	Comments datatypes.JSON `json:"comments" gorm:"type:jsonb"`

	EntityID   int    `json:"entity_id" gorm:"index"`   //Add index for faster queries
	EntityType string `json:"entity_type" gorm:"index"` //Add index
	BaseModel
}

func (p *Activity) SetUserId(id uuid.UUID) {
	p.UserId = id
}

// type Comment struct {
// 	ID         int       `json:"id"`
// 	ActivityID int       `json:"activity_id"`
// 	ParentID   *int      `json:"parent_id"`
// 	Text       string    `json:"text"`
// 	Image      string    `json:"image"`
// 	CreatedAt  time.Time `json:"created_at"`
// }
