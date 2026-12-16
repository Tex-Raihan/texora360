package models

import "gorm.io/gorm"

// ReviewStage distinguishes which review step a ReviewInformation row
// belongs to. Replaces CADInformation and IEInformation, which captured
// the identical CAD/IE-review shape (revised consumption, size range,
// ratio, wash details, approval trail) against an item — the only real
// difference was a few CAD-only rejection/submission fields, which IE rows
// simply never populated.
type ReviewStage string

const (
	ReviewStageCAD ReviewStage = "cad"
	ReviewStageIE  ReviewStage = "ie"
)

// ReviewInformation is the unified replacement for CADInformation and
// IEInformation.
type ReviewInformation struct {
	ItemID uint        `json:"itemId" gorm:"index" validate:"required"`
	Stage  ReviewStage `json:"stage" gorm:"index;not null" validate:"required,oneof=cad ie"`

	ReviseConsumption string `json:"reviseConsumption"`
	SizeRange         string `json:"sizeRange"`
	Ratio             string `json:"ratio"`
	WashType          string `json:"washType"`
	WashShrinkage     string `json:"washShrinkage"`
	SpecificComments  string `json:"specificComments"`
	Comment           string `json:"comment"`
	Status            string `json:"status"`
	Um                string `json:"um"` // optional, mainly for CAD

	// Optional file uploads
	UploadCadDXFfile string `json:"uploadCadDXFfile,omitempty" validate:"omitempty,url"`
	UploadMiniMarker string `json:"uploadMiniMarker,omitempty" validate:"omitempty,url"`

	// Approval details, shared by both stages.
	ApprovedByName string `json:"approvedByName"`
	ApprovedByRole string `json:"approvedByRole"`
	ApprovedAt     string `json:"approvedAt"`

	// CAD-only — left blank on IE rows.
	SubmittedToMerchantBy string `json:"submittedToMerchantBy,omitempty"`
	RejectedByName        string `json:"rejectedByName,omitempty"`
	SubmitDate            string `json:"submitDate,omitempty"`
	RejectDate            string `json:"rejectDate,omitempty"`

	BaseModel
}

// ImmutableFields: itemId is chosen once at creation and never changed
// afterward — see registry.go's CheckCreate wiring for the parent-exists
// check.
func (r *ReviewInformation) ImmutableFields() []string { return []string{"itemId"} }

func (r *ReviewInformation) Validate() error         { return validateStruct(r) }
func (r *ReviewInformation) BeforeCreate(_ *gorm.DB) error { return r.Validate() }
func (r *ReviewInformation) BeforeUpdate(_ *gorm.DB) error { return r.Validate() }
