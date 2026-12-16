package models

import "time"

// ReviewStatusCadApproved is the status a fabric or trims line's CAD review
// takes when a CAD user submits it (FabricReview.Status, TrimsReview.Status).
// Blank before that.
const ReviewStatusCadApproved = "cad_approved"

// FabricReview is the CAD team's review of one fabric line of a cost sheet
// (controllers/fabric_review_details_controller.go): the Final Consumption
// card's values and when the line was submitted and by whom — the Fabric
// Review Details page's "Reviewed By" step. A line with no row has not been
// submitted.
//
// The table and its columns are created by AutoMigrate (config/database.go):
// the Final Consumption columns are nullable, so rows submitted before they
// existed read as "not recorded".
type FabricReview struct {
	ID          uint `json:"id" gorm:"primaryKey;autoIncrement"`
	ItemID      uint `json:"itemId" gorm:"not null;uniqueIndex:ux_fabric_reviews_item"`
	CostSheetID uint `json:"costSheetId" gorm:"not null;index"`

	// Set when the line is submitted; nil while it is still being reviewed.
	SubmittedAt     *time.Time `json:"submittedAt" gorm:"index"`
	SubmittedByID   uint       `json:"submittedById"`
	SubmittedByName string     `json:"submittedByName"`
	// Status is ReviewStatusCadApproved once submitted, blank before.
	Status string `json:"status" gorm:"index"`

	// The Final Consumption card, saved with the submit. ApprovedConsumption
	// is in ConsumptionUnit (YRD, MTR or KG); the percentages are 0–100.
	// Nil means not recorded.
	ApprovedConsumption *float64 `json:"approvedConsumption"`
	ConsumptionUnit     string   `json:"consumptionUnit" gorm:"size:8"`
	Wastage             *float64 `json:"wastage"`
	ShrinkageLength     *float64 `json:"shrinkageLength"`
	ShrinkageWidth      *float64 `json:"shrinkageWidth"`
	Comments            string   `json:"comments" gorm:"type:text"`

	CreatedAt time.Time `json:"createdAt"`
	UpdatedAt time.Time `json:"updatedAt"`
}
