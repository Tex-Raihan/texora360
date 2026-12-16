package models

import "github.com/google/uuid"

type MaterialRequest struct {
    BaseModel
    Material            *string `json:"material,omitempty" gorm:"type:varchar(255)"`
    MaterialDescription *string `json:"material_description,omitempty" gorm:"type:text"`
    RequestedBy         *string `json:"requested_by,omitempty" gorm:"type:varchar(255)"`
    RequestDate         *string `json:"request_date,omitempty" gorm:"type:varchar(255)"`
    Status              *string `json:"status,omitempty" gorm:"type:varchar(50)"`
    Quantity            *int    `json:"quantity,omitempty" gorm:"type:int"`
}

// TableName specifies the table name for GORM
func (MaterialRequest) TableName() string {
    return "material_requests"
}

func (p *MaterialRequest) SetUserId(id uuid.UUID) {
	p.UserId = id
}