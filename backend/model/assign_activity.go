package models

import (
	"time"
)

// AssignActivity is a standalone, denormalized table dedicated to
// cost-sheet assignment records. It has NO relations / joins — every
// piece of data needed to read an assignment is a plain column here,
// so queries are fast.
type AssignActivity struct {
	ID uint `json:"id" gorm:"primaryKey;autoIncrement"`

	// Fixed type for this table
	EntityType string `json:"entity_type" gorm:"type:varchar(50);index;default:'assign'"`

	// Cost sheet number being assigned
	CsNumber string `json:"cs_number" gorm:"type:varchar(150);index"`

	// Who is receiving the assignment (stored inline, no join)
	AssignedToID   uint   `json:"assigned_to_id" gorm:"index"`
	AssignedToName string `json:"assigned_to_name" gorm:"type:varchar(150)"`
	AssignedToRole string `json:"assigned_to_role" gorm:"type:varchar(100)"`

	// Who is performing the assignment (stored inline, no join)
	AssignedByID   uint   `json:"assigned_by_id" gorm:"index"`
	AssignedByName string `json:"assigned_by_name" gorm:"type:varchar(150)"`
	AssignedByRole string `json:"assigned_by_role" gorm:"type:varchar(100)"`

	// Time of assigning
	AssignedAt time.Time `json:"assigned_at" gorm:"type:timestamp;index"`
	CreatedAt  time.Time `json:"created_at"`
}

func (AssignActivity) TableName() string {
	return "assign_activities"
}
