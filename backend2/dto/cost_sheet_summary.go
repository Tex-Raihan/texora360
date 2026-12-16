package dto

import (
	"fmt"

	"backend2/models"
)

// CostSheetSummaryDTO is exactly what the Development list table needs —
// nothing else from CostSheet, Order, OrderExtra, or Item is sent to the
// frontend for this view.
type CostSheetSummaryDTO struct {
	ID          uint   `json:"id"`
	Version     int    `json:"version"`
	DnID        string `json:"dnId"`
	BuyerID     *uint  `json:"buyerId"`
	Buyer       string `json:"buyer"`
	Style       string `json:"style"`
	Label       string `json:"label"`
	Fabric      string `json:"fabric"`
	DevType     string `json:"devType"`
	Status      string `json:"status"`
	OwnerID     uint   `json:"ownerId"`     // was UserID (uuid.UUID) — now the numeric OUId (see models.BaseModel)
	HasChildren bool   `json:"hasChildren"` // len(ChildID) > 0 — disables delete on the frontend
}

// ToCostSheetSummaryDTO builds the list-row DTO from a CostSheet. It expects
// p.Items to already be loaded (or empty) — see the controller for the
// query that loads only what this needs.
func ToCostSheetSummaryDTO(p models.CostSheet) CostSheetSummaryDTO {
	dto := CostSheetSummaryDTO{
		ID:          p.ID,
		Version:     p.Version,
		DnID:        fmt.Sprintf("DN-%d", p.ID), // matches the frontend's existing 'DN-${p.id}' convention
		BuyerID:     p.BuyerID,
		Buyer:       p.Buyer,
		Style:       p.Style,
		Label:       p.Label,
		DevType:     p.DevType,
		Status:      p.Status,
		OwnerID:     p.OUId,
		HasChildren: len(p.ChildID) > 2, // "[]" (empty array) serializes to 2 bytes
	}

	// "Fabric" in the list is the first fabric-category item's name, if any.
	// Preload orders Items by id asc (see controller) so "first" is stable.
	for _, item := range p.Items {
		if item.Category == models.ItemCategoryFabric {
			dto.Fabric = item.ItemName
			break
		}
	}

	return dto
}

func ToCostSheetSummaryDTOs(costSheets []models.CostSheet) []CostSheetSummaryDTO {
	out := make([]CostSheetSummaryDTO, 0, len(costSheets))
	for _, p := range costSheets {
		out = append(out, ToCostSheetSummaryDTO(p))
	}
	return out
}
