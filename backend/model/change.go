package models

import "github.com/google/uuid"

type ChangeModel struct {
	DollarRate              float64 `json:"dollarRate"`
	ProdCostMachinePerMonth float64 `json:"prodCostMachinePerMonth"`
	WorkDayMonth            float64 `json:"workDayMonth"`
	WorkHrsDay              float64 `json:"workHrsDay"`
	BaseModel
}

func (b *ChangeModel) SetUserId(id uuid.UUID) {
	b.UserId = id
}