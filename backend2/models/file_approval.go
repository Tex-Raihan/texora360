package models

import (
	"fmt"

	"gorm.io/gorm"
)

// DefaultFileApprovalItems are the File & Approvals milestones every cost
// sheet's T&A tracks, in display order. New cost sheets get one
// FileApproval per entry (see controllers.AfterCreateCostSheet); migration
// 0034 backfilled the same list onto cost sheets that already existed.
var DefaultFileApprovalItems = []string{
	"PP Sample",
	"Production File",
	"Cutting Approval",
	"PP Meeting",
}

// FileApproval is one File & Approvals row on a cost sheet's T&A page.
type FileApproval struct {
	CostSheetID uint   `json:"costSheetId" gorm:"index;not null" validate:"required"`
	ItemName    string `json:"itemName" gorm:"not null" validate:"required,max=255"`
	SortOrder   int    `json:"sortOrder" gorm:"not null;default:0"`
	Usn         string `json:"usn" gorm:"uniqueIndex"`
	Status      string `json:"status"`
	BaseModel
}

func (FileApproval) TableName() string { return "file_approvals" }

func (f *FileApproval) Validate() error { return validateStruct(f) }

// ReadOnlyFields: usn is server-generated (see BeforeCreate).
func (f *FileApproval) ReadOnlyFields() []string { return []string{"usn"} }

// ImmutableFields: which cost sheet a row belongs to never changes.
func (f *FileApproval) ImmutableFields() []string { return []string{"costSheetId"} }

// BeforeCreate issues the usn: FA<cost sheet number>-<8 characters>, e.g.
// FA44-7K3M9QXA on cost sheet G26-44 (same number and suffix alphabet as
// Item's usn, see usnNumber).
func (f *FileApproval) BeforeCreate(tx *gorm.DB) error {
	f.Visibility = true
	if f.Usn == "" {
		number, err := usnNumber(tx, f.CostSheetID)
		if err != nil {
			return err
		}
		f.Usn = fmt.Sprintf("FA%s-%s", number, usnSuffix())
	}
	return f.Validate()
}
func (f *FileApproval) BeforeUpdate(_ *gorm.DB) error { return f.Validate() }

// NewDefaultFileApprovals returns the DefaultFileApprovalItems rows for a
// cost sheet, ready to create.
func NewDefaultFileApprovals(costSheet *CostSheet) []FileApproval {
	rows := make([]FileApproval, 0, len(DefaultFileApprovalItems))
	for i, name := range DefaultFileApprovalItems {
		row := FileApproval{CostSheetID: costSheet.ID, ItemName: name, SortOrder: i}
		row.OUId, row.OUName, row.OUGid = costSheet.OUId, costSheet.OUName, costSheet.OUGid
		row.CreatedByName, row.CreatedByRole = costSheet.CreatedByName, costSheet.CreatedByRole
		rows = append(rows, row)
	}
	return rows
}
