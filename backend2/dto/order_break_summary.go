package dto

import "backend2/models"

// OrderBreakSummaryDTO is the list-row shape for OrderBreak.
type OrderBreakSummaryDTO struct {
	ID          uint   `json:"id"`
	Version     int    `json:"version"`
	CostSheetID uint   `json:"costSheetId"`
	Po          string `json:"po"`
	Color       string `json:"color"`
	Qty         int    `json:"qty"`
	Status      string `json:"status"`
}

func ToOrderBreakSummaryDTO(o *models.OrderBreak) OrderBreakSummaryDTO {
	return OrderBreakSummaryDTO{
		ID:          o.ID,
		Version:     o.Version,
		CostSheetID: o.CostSheetID,
		Po:          o.Po,
		Color:       o.Color,
		Qty:         o.Qty,
		Status:      o.Status,
	}
}

// ItemSetsSummaryDTO is the list-row shape for ItemSets.
type ItemSetsSummaryDTO struct {
	ID          uint    `json:"id"`
	Version     int     `json:"version"`
	CostSheetID uint    `json:"costSheetId"`
	ItemName    string  `json:"itemName"`
	SetSMV      float64 `json:"setSMV"`
	SetMC       float64 `json:"setMC"`
	Target      float64 `json:"target"`
}

func ToItemSetsSummaryDTO(i *models.ItemSets) ItemSetsSummaryDTO {
	return ItemSetsSummaryDTO{
		ID:          i.ID,
		Version:     i.Version,
		CostSheetID: i.CostSheetID,
		ItemName:    i.ItemName,
		SetSMV:      i.SetSMV,
		SetMC:       i.SetMC,
		Target:      i.Target,
	}
}
