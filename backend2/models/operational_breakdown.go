package models

import (
	"fmt"

	"gorm.io/datatypes"
	"gorm.io/gorm"
)

type ItemSets struct {
	CostSheetID uint `json:"costSheetId" gorm:"uniqueIndex:ux_itemsets_costsheet_item,where:visibility = true AND deleted_at IS NULL" validate:"required"` // include in unique index
	// Usn is server-generated on create: O<cost sheet number>-<8 characters>,
	// e.g. O44-7K3M9QXA on cost sheet G26-44 (migration 0030, usnNumber).
	Usn           string  `json:"usn" gorm:"uniqueIndex"`
	ItemName      string  `json:"itemName" gorm:"uniqueIndex:ux_itemsets_costsheet_item,where:visibility = true AND deleted_at IS NULL" validate:"required"`
	SetSMV        float64 `json:"setSMV" validate:"gte=0"`
	SetMC         float64 `json:"setMC" validate:"gte=0"`
	ReqCM         float64 `json:"reqCM"`
	TargetPercent float64 `json:"targetPercent" validate:"gte=0,lte=100"`
	TargetEff     float64 `json:"targetEff"`
	Target        float64 `json:"target"`
	ReqDays       float64 `json:"reqDays" validate:"gte=0"`
	TargetCM      float64 `json:"targetCM"`
	EPM           float64 `json:"epm" gorm:"column:epm"`
	TotalCM       float64 `json:"totalCm" gorm:"column:total_cm"`
	RevenuePerMC  float64 `json:"revenuePerMc" gorm:"column:revenue_per_mc"`
	Department    string  `json:"department"`
	ProductType   string  `json:"productType"`
	HelperPerLine float64 `json:"helperPerLine" validate:"gte=0"`
	Revision      bool    `json:"revision" gorm:"not null;default:false"`
	// RevisionStatus is a Revision Log breakdown row's own standing, in
	// the same codes an Item carries (models.RevisionStatus*): raised at
	// "500_cs_revision", settled at 600 or 520. Blank on every ordinary
	// breakdown row. Nothing a revision says counts towards the sheet's
	// figures until it reaches 600.
	RevisionStatus string         `json:"revisionStatus" gorm:"index"`
	Extra          datatypes.JSON `json:"extra" gorm:"type:jsonb" validate:"-"`
	BaseModel
}

// ImmutableFields: costSheetId is chosen once at creation and never
// changed afterward — see registry.go's CheckCreate wiring for the
// parent-exists check.
func (i *ItemSets) ImmutableFields() []string { return []string{"costSheetId"} }

// ReadOnlyFields: usn is server-generated (see BeforeCreate), never
// client-supplied.
func (i *ItemSets) ReadOnlyFields() []string { return []string{"usn"} }

func (i *ItemSets) Validate() error { return validateStruct(i) }
func (i *ItemSets) BeforeCreate(tx *gorm.DB) error {
	// New rows start visible; "deleting" a breakdown row sets this false
	// (see controllers/cost_sheet_order_controller.go).
	i.Visibility = true
	// A Revision Log breakdown row is raised at 500 like any other
	// revision, and counts for nothing until it is settled.
	if i.RevisionStatus == "" && i.Revision {
		i.RevisionStatus = RevisionStatusRaised
	}
	if i.Usn == "" {
		number, err := usnNumber(tx, i.CostSheetID)
		if err != nil {
			return err
		}
		i.Usn = fmt.Sprintf("O%s-%s", number, usnSuffix())
	}
	return i.Validate()
}
func (i *ItemSets) BeforeUpdate(_ *gorm.DB) error { return i.Validate() }
