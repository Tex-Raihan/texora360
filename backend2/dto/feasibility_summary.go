package dto

import "backend2/models"

// FeasibilityModelSummaryDTO is the list-row shape for FeasibilityModel.
type FeasibilityModelSummaryDTO struct {
	ID          uint    `json:"id"`
	Version     int     `json:"version"`
	CostSheetID uint    `json:"costSheetId"`
	BuyerID     *uint   `json:"buyerId"`
	Buyer       string  `json:"buyer"`
	Style       string  `json:"style"`
	Season      string  `json:"season"`
	ProjectedCM float64 `json:"projectedCM"`
}

func ToFeasibilityModelSummaryDTO(f *models.FeasibilityModel) FeasibilityModelSummaryDTO {
	return FeasibilityModelSummaryDTO{
		ID:          f.ID,
		Version:     f.Version,
		CostSheetID: f.CostSheetID,
		BuyerID:     f.BuyerID,
		Buyer:       f.Buyer,
		Style:       f.Style,
		Season:      f.Season,
		ProjectedCM: f.ProjectedCM,
	}
}

// FeasibilitySubModelSummaryDTO is the list-row shape for
// FeasibilitySubModel (per-day feasibility rows).
type FeasibilitySubModelSummaryDTO struct {
	ID            uint    `json:"id"`
	Version       int     `json:"version"`
	CostSheetID   uint    `json:"costSheetId"`
	Days          int     `json:"days"`
	ProductionDay int     `json:"productionDay"`
	TargetEff     float64 `json:"targetEff"`
}

func ToFeasibilitySubModelSummaryDTO(f *models.FeasibilitySubModel) FeasibilitySubModelSummaryDTO {
	return FeasibilitySubModelSummaryDTO{
		ID:            f.ID,
		Version:       f.Version,
		CostSheetID:   f.CostSheetID,
		Days:          f.Days,
		ProductionDay: f.ProductionDay,
		TargetEff:     f.TargetEff,
	}
}
