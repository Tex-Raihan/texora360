package dto

import "backend2/models"

// ReviewInformationSummaryDTO is the list-row shape for ReviewInformation
// (the unified CAD/IE review rows).
type ReviewInformationSummaryDTO struct {
	ID             uint               `json:"id"`
	Version        int                `json:"version"`
	ItemID         uint               `json:"itemId"`
	Stage          models.ReviewStage `json:"stage"`
	Status         string             `json:"status"`
	ApprovedByName string             `json:"approvedByName"`
	ApprovedAt     string             `json:"approvedAt"`
}

func ToReviewInformationSummaryDTO(r *models.ReviewInformation) ReviewInformationSummaryDTO {
	return ReviewInformationSummaryDTO{
		ID:             r.ID,
		Version:        r.Version,
		ItemID:         r.ItemID,
		Stage:          r.Stage,
		Status:         r.Status,
		ApprovedByName: r.ApprovedByName,
		ApprovedAt:     r.ApprovedAt,
	}
}
