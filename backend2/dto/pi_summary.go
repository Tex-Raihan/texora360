package dto

import "backend2/models"

// PISummaryDTO is the list-row shape for PI (proforma invoice) rows.
type PISummaryDTO struct {
	ID           uint    `json:"id"`
	Version      int     `json:"version"`
	ItemID       uint    `json:"itemId"`
	PINumber     string  `json:"piNumber"`
	SupplierName string  `json:"supplierName"`
	Status       string  `json:"status"`
	AllPIQty     float64 `json:"allPiQty"`
	AllPiValue   float64 `json:"allPiValue"`
	Currency     string  `json:"currency"`
}

func ToPISummaryDTO(p *models.PI) PISummaryDTO {
	return PISummaryDTO{
		ID:           p.ID,
		Version:      p.Version,
		ItemID:       p.ItemID,
		PINumber:     p.PINumber,
		SupplierName: p.SupplierName,
		Status:       p.Status,
		AllPIQty:     p.AllPIQty,
		AllPiValue:   p.AllPiValue,
		Currency:     p.Currency,
	}
}
