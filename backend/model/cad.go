package models

// CADInformation represents CAD details
type CADInformation struct {
	FabricID          *uint  `gorm:"default:null" json:"fabricId,omitempty"`
	TrimID            *uint  `gorm:"default:null" json:"trimId,omitempty"`
	PackingID         *uint  `gorm:"default:null" json:"packingId,omitempty"`
	MisID             *uint  `gorm:"default:null" json:"misId,omitempty"`
	OtherID           *uint  `gorm:"default:null" json:"otherId,omitempty"`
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
	UploadCadDXFfile string `json:"uploadCadDXFfile,omitempty"`
	UploadMiniMarker string `json:"uploadMiniMarker,omitempty"`

	// Approval details for CAD approval process
	ApprovedByName        string `json:"approvedByName"`
	ApprovedByRole        string `json:"approvedByRole"`
	ApprovedAt            string `json:"approvedAt"`
	SubmittedToMerchantBy string `json:"submittedToMerchantBy"`
	RejectedByName        string `json:"rejectedByName"`
	SubmitDate            string `json:"submitDate"`
	RejectDate            string `json:"rejectDate"`

	BaseModel
}
