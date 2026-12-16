package dto

import "backend2/models"

// PriceQuotationSummaryDTO is the list-row shape for PriceQuotation rows.
type PriceQuotationSummaryDTO struct {
	ID            uint    `json:"id"`
	Version       int     `json:"version"`
	ItemID        uint    `json:"itemId"`
	Category      string  `json:"category"`
	Item          string  `json:"item"`
	Supplier      string  `json:"supplier"`
	Status        string  `json:"status"`
	OfferPrice    string  `json:"offerPrice"`
	ApprovedPrice float64 `json:"approvedPrice"`
}

func ToPriceQuotationSummaryDTO(p *models.PriceQuotation) PriceQuotationSummaryDTO {
	return PriceQuotationSummaryDTO{
		ID:            p.ID,
		Version:       p.Version,
		ItemID:        p.ItemID,
		Category:      p.Category,
		Item:          p.Item,
		Supplier:      p.Supplier,
		Status:        p.Status,
		OfferPrice:    p.OfferPrice,
		ApprovedPrice: p.ApprovedPrice,
	}
}
