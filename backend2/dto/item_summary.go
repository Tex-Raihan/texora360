package dto

import "backend2/models"

// ItemSummaryDTO is the list-row shape for Item — one of the ~9 models that
// had no summary DTO at all before (see CostSheetSummaryDTO for the
// established convention this follows).
type ItemSummaryDTO struct {
	ID            uint                `json:"id"`
	Version       int                 `json:"version"`
	CostSheetID   uint                `json:"costSheetId"`
	Category      models.ItemCategory `json:"category"`
	ItemName      string              `json:"itemName"`
	Status        string              `json:"status"`
	Price         float64             `json:"price"`
	Total         float64             `json:"total"`
	ApprovedPrice *float64            `json:"approvedPrice,omitempty"`
}

func ToItemSummaryDTO(i *models.Item) ItemSummaryDTO {
	return ItemSummaryDTO{
		ID:            i.ID,
		Version:       i.Version,
		CostSheetID:   i.CostSheetID,
		Category:      i.Category,
		ItemName:      i.ItemName,
		Status:        i.Status,
		Price:         i.Price,
		Total:         i.Total,
		ApprovedPrice: i.ApprovedPrice,
	}
}
